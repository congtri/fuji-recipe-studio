import Foundation

/// In-memory implementation of `CameraTransport` used for demo mode and
/// tests. `connect()` moves to `.connected(model: .xt4)` after a short delay
/// and `write` always succeeds for a valid slot index. No data leaves the app.
actor StubCameraTransport: CameraTransport {
    nonisolated let isDemo = true
    nonisolated let connectionState: AsyncStream<CameraConnectionState>
    private let continuation: AsyncStream<CameraConnectionState>.Continuation
    private let connectionDelay: Duration
    private let backupPayload: Data
    private let backupError: CameraTransportError?
    private let info: CameraInformation
    private var infoError: CameraTransportError?
    private var colorTemperatureCapabilities: ColorTemperatureCapabilities
    private let kelvinVerificationOverride: KelvinVerification?
    private var connected = false
    private var slots: [CameraSlot]

    init(
        connectionDelay: Duration = .milliseconds(300),
        initialSlots: [CameraSlot]? = nil,
        backupPayload: Data? = nil,
        backupError: CameraTransportError? = nil,
        info: CameraInformation? = nil,
        infoError: CameraTransportError? = nil,
        colorTemperatureCapabilities: ColorTemperatureCapabilities? = nil,
        kelvinVerificationOverride: KelvinVerification? = nil
    ) {
        let pair = AsyncStream.makeStream(of: CameraConnectionState.self)
        connectionState = pair.stream
        continuation = pair.continuation
        self.connectionDelay = connectionDelay
        self.slots = CameraSlot.normalized(initialSlots ?? SeedData.slots())
        self.backupPayload = backupPayload ?? Self.defaultBackupPayload
        self.backupError = backupError
        self.info = info ?? Self.defaultInformation
        self.infoError = infoError
        self.colorTemperatureCapabilities = colorTemperatureCapabilities ?? .fallback(for: .xt4)
        self.kelvinVerificationOverride = kelvinVerificationOverride
    }

    /// Deterministic camera information used by demo mode and UI tests.
    nonisolated static let defaultInformation = CameraInformation(
        name: "X-T4",
        model: .xt4,
        series: "X Series",
        firmwareVersion: "1.42",
        serialNumber: "STUB-XT4",
        interfaceType: "Demo"
    )

    /// Minimal deterministic `FUJIFILMX-BACKUP` payload for demo mode and UI tests.
    nonisolated static let defaultBackupPayload: Data = {
        var data = Data("FUJIFILMX-BACKUP0100X-T4".utf8)
        data.append(Data(repeating: 0, count: max(0, 2048 - data.count)))
        return data
    }()

    func connect() async throws {
        continuation.yield(.connecting)
        if connectionDelay > .zero {
            do {
                try await Task.sleep(for: connectionDelay)
            } catch {
                return
            }
        }
        connected = true
        continuation.yield(.connected(model: .xt4))
    }

    func disconnect() async {
        connected = false
        continuation.yield(.notConnected)
    }

    func readSlots() async throws -> [CameraSlot] {
        slots
    }

    func readCameraInformation() async throws -> CameraInformation {
        guard connected else { throw CameraTransportError.notConnected }
        if let infoError { throw infoError }
        return info
    }

    func setInfoError(_ error: CameraTransportError?) {
        infoError = error
    }

    func readColorTemperatureCapabilities() async throws -> ColorTemperatureCapabilities {
        guard connected else { throw CameraTransportError.notConnected }
        return colorTemperatureCapabilities
    }

    func setColorTemperatureCapabilities(_ capabilities: ColorTemperatureCapabilities) {
        colorTemperatureCapabilities = capabilities
    }

    func backupAllSettings() async throws -> Data {
        guard connected else { throw CameraTransportError.notConnected }
        if let backupError { throw backupError }
        return backupPayload
    }

    @discardableResult
    func write(_ recipe: SlotRecipe, to index: Int, model: CameraModel) async throws -> CameraWriteResult {
        try await write(recipe, to: index, model: model) { _ in }
    }

    @discardableResult
    func write(
        _ recipe: SlotRecipe,
        to index: Int,
        model: CameraModel,
        progress: @escaping @Sendable (CameraWriteProgress) async -> Void
    ) async throws -> CameraWriteResult {
        guard (0..<7).contains(index) else { throw CameraTransportError.slotOutOfRange(index) }
        let plan = try RecipeWriter.plan(
            parameters: recipe.parameters,
            filmSimulation: recipe.filmSimulation,
            generation: model.generation
        )
        let parameters = plan.sanitizedParameters
        var verification: KelvinVerification?
        if parameters.whiteBalance == .colorTemperature {
            guard colorTemperatureCapabilities.isSupported else {
                throw CameraTransportError.unsupportedParameter(.whiteBalanceKelvin)
            }
            guard colorTemperatureCapabilities.supports(parameters.whiteBalanceKelvin) else {
                throw CameraTransportError.writeFailed(
                    LF(
                        "error.kelvinOutOfRange",
                        ParameterFormatter.kelvin(parameters.whiteBalanceKelvin),
                        ParameterFormatter.kelvin(colorTemperatureCapabilities.minimum ?? ColorTemperatureCapabilities.minimumKelvin),
                        ParameterFormatter.kelvin(colorTemperatureCapabilities.maximum ?? ColorTemperatureCapabilities.maximumKelvin)
                    )
                )
            }
            verification = kelvinVerificationOverride ?? .verified(
                requested: parameters.whiteBalanceKelvin,
                actual: parameters.whiteBalanceKelvin
            )
        }

        await progress(.preparing)
        await progress(.writingWhiteBalanceMode)
        if let verification {
            let requested = parameters.whiteBalanceKelvin
            await progress(.writingColorTemperature(requested))
            switch verification {
            case .verified:
                await progress(.verifyingColorTemperature(requested))
            case .appliedUnverified:
                break
            }
        }

        slots[index] = CameraSlot(index: index, recipe: recipe)
        return CameraWriteResult(
            writtenEntryKeys: plan.entries.map(\.key),
            skippedEntryKeys: [],
            kelvinVerification: verification
        )
    }
}
