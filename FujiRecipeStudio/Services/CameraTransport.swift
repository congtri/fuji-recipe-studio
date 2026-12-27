import Foundation

enum CameraConnectionState: Equatable, Sendable {
    case notConnected
    case connecting
    case disconnecting
    case connected(model: CameraModel)
    case failed(message: String)

    /// True while a connect or disconnect operation is in progress.
    var isBusy: Bool {
        self == .connecting || self == .disconnecting
    }
}

enum CameraTransportError: Error, Equatable, Sendable {
    case notConnected
    case slotOutOfRange(Int)
    case unsupportedParameter(ParameterKey)
    case writeFailed(String)
    case backupFailed(String)
    /// The camera cannot switch between C1–C7 over USB, so its custom slots
    /// cannot be read automatically without changing settings on the camera.
    case slotReadUnsupported
}

extension CameraTransportError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .notConnected:
            return L("error.notConnected")
        case .slotOutOfRange(let index):
            return LF("error.slotOutOfRange", index + 1)
        case .unsupportedParameter(let key):
            return LF("error.unsupportedParameter", L(ParameterSpec.spec(for: key).labelKey))
        case .writeFailed(let message):
            return message
        case .backupFailed(let message):
            return message
        case .slotReadUnsupported:
            return L("error.slotReadUnsupported")
        }
    }
}

/// Camera identity and firmware information reported by the connected body.
struct CameraInformation: Equatable, Sendable {
    /// Camera name as reported by the device (falls back to the model name).
    let name: String
    let model: CameraModel
    /// Product family, for example "X Series" or "GFX Series".
    let series: String
    let firmwareVersion: String
    let serialNumber: String
    let interfaceType: String
}

/// Progress reported while a recipe is being written. The UI maps these to
/// human-readable status lines; transports only emit steps they actually run.
enum CameraWriteProgress: Equatable, Sendable {
    case preparing
    case writingWhiteBalanceMode
    case writingColorTemperature(Int)
    case verifyingColorTemperature(Int)
}

/// Outcome of the manual Color Temperature read-back check.
enum KelvinVerification: Equatable, Sendable {
    /// The camera reported the requested mode and Kelvin value.
    case verified(requested: Int, actual: Int)
    /// The value was written, but the SDK did not provide a read-back getter.
    case appliedUnverified(requested: Int)
}

/// Summary of a transport write. `writtenEntryKeys` are the transfer-plan
/// entries that actually reached the camera; `skippedEntryKeys` are entries
/// the camera rejected as unsupported. `kelvinVerification` is set only when
/// the transfer included manual Color Temperature white balance.
struct CameraWriteResult: Equatable, Sendable {
    let writtenEntryKeys: [WriteEntryKey]
    let skippedEntryKeys: [WriteEntryKey]
    let kelvinVerification: KelvinVerification?

    init(
        writtenEntryKeys: [WriteEntryKey],
        skippedEntryKeys: [WriteEntryKey],
        kelvinVerification: KelvinVerification? = nil
    ) {
        self.writtenEntryKeys = writtenEntryKeys
        self.skippedEntryKeys = skippedEntryKeys
        self.kelvinVerification = kelvinVerification
    }

    static let empty = CameraWriteResult(writtenEntryKeys: [], skippedEntryKeys: [])
}

/// Boundary between the app and a camera. `FujifilmCameraTransport` talks to
/// real cameras through the Fujifilm SDK; `StubCameraTransport` remains for
/// demo mode and tests.
protocol CameraTransport: Sendable {
    /// True for the in-memory demo transport.
    var isDemo: Bool { get }
    var connectionState: AsyncStream<CameraConnectionState> { get }
    func connect() async throws
    func disconnect() async
    func readSlots() async throws -> [CameraSlot]
    /// Read-only camera identity, series and firmware information.
    func readCameraInformation() async throws -> CameraInformation
    /// White-balance Color Temperature capabilities reported by the camera.
    func readColorTemperatureCapabilities() async throws -> ColorTemperatureCapabilities
    @discardableResult
    func write(_ recipe: SlotRecipe, to index: Int, model: CameraModel) async throws -> CameraWriteResult
    /// Same write with progress callbacks for the transfer UI.
    @discardableResult
    func write(
        _ recipe: SlotRecipe,
        to index: Int,
        model: CameraModel,
        progress: @escaping @Sendable (CameraWriteProgress) async -> Void
    ) async throws -> CameraWriteResult
    /// Downloads the camera's complete settings backup without changing any
    /// camera setting.
    func backupAllSettings() async throws -> Data
}


extension CameraTransport {
    /// Transports that do not expose Color Temperature capabilities report
    /// them as unsupported instead of guessing.
    func readColorTemperatureCapabilities() async throws -> ColorTemperatureCapabilities {
        throw CameraTransportError.unsupportedParameter(.whiteBalanceKelvin)
    }

    /// Default progress-aware write for transports that only implement the
    /// plain write method.
    @discardableResult
    func write(
        _ recipe: SlotRecipe,
        to index: Int,
        model: CameraModel,
        progress: @escaping @Sendable (CameraWriteProgress) async -> Void
    ) async throws -> CameraWriteResult {
        await progress(.preparing)
        return try await write(recipe, to: index, model: model)
    }
}
