import Foundation

/// Camera transport backed by the Fujifilm X/GFX Camera SDK.
///
/// Connection flow follows the SDK Programming Reference:
/// 1. `XSDK_Init` (S1), wait at least 3 s on Apple silicon macOS 15 before the
///    first `XSDK_Detect` (section 4.1.2.1 note).
/// 2. `XSDK_Detect` for USB cameras (S2) and `XSDK_OpenEx` with `ENUM:n` (S3).
/// 3. Read `XSDK_GetDeviceInfo`, switch legacy cameras to PC Priority when
///    supported, and report the connected model.
/// 4. Keep polling while disconnected so a camera plugged in later connects
///    automatically, and check the session periodically for communication
///    loss (section 4.1.2.2 note).
actor FujifilmCameraTransport: CameraTransport {
    nonisolated let isDemo = false
    nonisolated let connectionState: AsyncStream<CameraConnectionState>
    private let continuation: AsyncStream<CameraConnectionState>.Continuation

    private let backend: any FujifilmSDKBackend
    private let initialDetectionDelay: Duration
    private let pollInterval: Duration
    private let slotReadSettleDelay: Duration

    private var session: (any FujifilmCameraSession)?
    private var connectedModel: CameraModel?
    private var connectedDeviceInfo: FujifilmDeviceInfo?
    private var monitorTask: Task<Void, Never>?
    /// Last state emitted on `connectionState`.
    private(set) var lastConnectionState: CameraConnectionState?
    private var initialized = false
    private var switchedToPCPriority = false

    init(
        backend: any FujifilmSDKBackend = LiveFujifilmSDKBackend(),
        initialDetectionDelay: Duration = .seconds(3),
        pollInterval: Duration = .seconds(2),
        slotReadSettleDelay: Duration = .milliseconds(250)
    ) {
        let pair = AsyncStream.makeStream(of: CameraConnectionState.self)
        connectionState = pair.stream
        continuation = pair.continuation
        self.backend = backend
        self.initialDetectionDelay = initialDetectionDelay
        self.pollInterval = pollInterval
        self.slotReadSettleDelay = slotReadSettleDelay
    }

    // MARK: Connection lifecycle

    func connect() async throws {
        // Already monitoring (connected or polling for a camera): make a manual
        // retry visible to the user without starting a second loop.
        if monitorTask != nil {
            if session == nil {
                emit(.connecting, force: true)
            }
            return
        }

        if !initialized {
            emit(.connecting, force: true)
            do {
                try await backend.initialize()
            } catch {
                emit(.failed(message: Self.message(for: error)))
                return
            }
            initialized = true

            if initialDetectionDelay > .zero {
                do {
                    try await Task.sleep(for: initialDetectionDelay)
                } catch {
                    return
                }
            }
        } else {
            emit(.connecting, force: true)
        }

        if await scanAndConnect() {
            monitorTask = Task { [weak self] in
                await self?.monitorLoop()
            }
        }
    }

    func disconnect() async {
        monitorTask?.cancel()
        monitorTask = nil
        if let active = session {
            if switchedToPCPriority {
                // Leave the camera usable from its own controls after we disconnect.
                try? await active.setPriorityMode(FujifilmSDK.Priority.camera)
            }
            await active.close()
            session = nil
            connectedModel = nil
            connectedDeviceInfo = nil
        }
        switchedToPCPriority = false
        if initialized {
            await backend.shutdown()
            initialized = false
        }
        emit(.notConnected)
    }

    // MARK: Monitoring

    private func monitorLoop() async {
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: pollInterval)
            } catch {
                return
            }
            if let active = session {
                do {
                    _ = try await active.currentMode()
                } catch let error as FujifilmSDKError where error.isConnectionLost {
                    await dropSession(active)
                } catch {
                    // A busy camera can reject a poll without being disconnected.
                }
            } else {
                if !(await scanAndConnect()) { return }
            }
        }
    }

    /// Detects and opens the first available camera. Returns false when the
    /// connected camera model is unknown to the app and polling should stop.
    private func scanAndConnect() async -> Bool {
        let cameras: [FujifilmDetectedCamera]
        do {
            cameras = try await backend.detectCameras()
        } catch {
            emit(.failed(message: Self.message(for: error)))
            return true
        }

        guard let camera = cameras.first else {
            switch lastConnectionState {
            case .connecting, .disconnecting, .failed, .none:
                emit(.notConnected)
            case .notConnected, .connected:
                break
            }
            return true
        }

        var opened: (any FujifilmCameraSession)?
        do {
            let candidate = try await backend.openCamera(camera)
            opened = candidate
            let info = try await candidate.deviceInfo()
            guard let model = CameraModel(productName: info.product) else {
                await candidate.close()
                emit(.failed(message: LF("connection.unsupportedCamera", info.product)))
                return false
            }

            // Legacy models (X-T3, X-T4, X-Pro3, GFX 50/100 first generation,
            // X-S10, ...) need PC Priority mode before settings can be changed
            // from the computer. Recent models report only Camera Priority.
            if let modes = try? await candidate.priorityModes(),
               modes.contains(FujifilmSDK.Priority.pc) {
                do {
                    try await candidate.setPriorityMode(FujifilmSDK.Priority.pc)
                    switchedToPCPriority = true
                } catch {
                    // Recent models do not need PC Priority mode; carry on.
                }
            }

            session = candidate
            connectedModel = model
            connectedDeviceInfo = info
            opened = nil
            emit(.connected(model: model))
            return true
        } catch {
            if let opened {
                await opened.close()
            }
            emit(.failed(message: Self.message(for: error)))
            return true
        }
    }

    private func dropSession(_ active: any FujifilmCameraSession) async {
        await active.close()
        if session != nil {
            session = nil
            connectedModel = nil
            connectedDeviceInfo = nil
            switchedToPCPriority = false
            emit(.notConnected)
        }
    }

    // MARK: Reading

    /// Camera identity, series and firmware reported when the session opened.
    func readCameraInformation() async throws -> CameraInformation {
        guard let session, let model = connectedModel else {
            throw CameraTransportError.notConnected
        }
        let info: FujifilmDeviceInfo
        if let connectedDeviceInfo {
            info = connectedDeviceInfo
        } else {
            do {
                info = try await session.deviceInfo()
                connectedDeviceInfo = info
            } catch let error as FujifilmSDKError {
                if error.isConnectionLost {
                    await dropSession(session)
                    throw CameraTransportError.backupFailed(L("error.cameraDisconnected"))
                }
                throw CameraTransportError.backupFailed(error.errorDescription ?? error.localizedDescription)
            }
        }
        let name = info.product.trimmingCharacters(in: .whitespacesAndNewlines)
        return CameraInformation(
            name: name.isEmpty ? model.displayName : name,
            model: model,
            series: model.seriesName,
            firmwareVersion: info.firmware,
            serialNumber: info.serialNumber,
            interfaceType: info.interfaceType
        )
    }

    /// Reads the camera's White Balance Color Temperature capabilities through
    /// the documented SDK capability queries.
    func readColorTemperatureCapabilities() async throws -> ColorTemperatureCapabilities {
        guard let session else { throw CameraTransportError.notConnected }
        do {
            let modes = try await session.whiteBalanceModes()
            let temperatures = try await session.whiteBalanceColorTemperatures()
            return ColorTemperatureCapabilities.fromCamera(
                supportsColorTemperatureMode: modes.contains(FujifilmSDK.WB.colorTemperature),
                temperatures: temperatures
            )
        } catch let error as FujifilmSDKError {
            if error.isConnectionLost {
                await dropSession(session)
                throw CameraTransportError.backupFailed(L("error.cameraDisconnected"))
            }
            if error.isOptionalReadUnsupported {
                return .unsupported
            }
            throw CameraTransportError.backupFailed(error.errorDescription ?? error.localizedDescription)
        }
    }

    /// Reads every camera custom slot C1–C7.
    ///
    /// Two read-only paths are supported:
    /// - In USB TETHER SHOOTING mode, temporarily selects each still custom
    ///   mode, reads its image-quality settings through the getters, and
    ///   restores the camera's original mode afterward.
    /// - In USB RAW CONV./BACKUP RESTORE mode (where cameras such as the X-T4
    ///   reject `XSDK_GetMode`/`XSDK_SetMode`), reads each stored slot with
    ///   `XSDK_GetCustomSettingParameter`, including the slot's camera name.
    ///
    /// Neither path writes a recipe setting. Cameras that expose neither path
    /// report `CameraTransportError.slotReadUnsupported`.
    func readSlots() async throws -> [CameraSlot] {
        guard let session else { throw CameraTransportError.notConnected }

        let originalMode: Int?
        do {
            originalMode = try await session.currentMode()
        } catch let error as FujifilmSDKError where error.isOptionalReadUnsupported {
            return try await readStoredCustomSlots(from: session)
        } catch let error as FujifilmSDKError where error.isConnectionLost {
            await dropSession(session)
            throw error
        }
        let originalDrive = try? await session.driveMode()

        do {
            if originalDrive == FujifilmSDK.DriveMode.movie {
                try? await session.setDriveMode(FujifilmSDK.DriveMode.still)
            }

            var result: [CameraSlot] = (0..<7).map { CameraSlot(index: $0, recipe: nil) }
            for index in 0..<7 {
                let target = FujifilmSDK.Mode.stillCustom(slotIndex: index)
                do {
                    try await session.setMode(target)
                } catch let error as FujifilmSDKError where error.isOptionalReadUnsupported {
                    throw CameraTransportError.slotReadUnsupported
                }
                if slotReadSettleDelay > .zero {
                    try? await Task.sleep(for: slotReadSettleDelay)
                }
                let settings = try await Self.readSlotSettings(from: session)
                let name = LF("transfer.cameraSlotName", index + 1)
                result[index] = CameraSlot(index: index, recipe: settings.makeSlotRecipe(name: name))
            }

            await Self.restoreCameraAfterSlotRead(
                session: session,
                mode: originalMode,
                drive: originalDrive
            )
            return result
        } catch {
            await Self.restoreCameraAfterSlotRead(
                session: session,
                mode: originalMode,
                drive: originalDrive
            )
            if let sdkError = error as? FujifilmSDKError, sdkError.isConnectionLost {
                await dropSession(session)
            }
            throw error
        }
    }

    /// Reads C1–C7 from the stored custom-setting bank through
    /// `XSDK_GetCustomSettingParameter`. Used in USB RAW CONV./BACKUP RESTORE
    /// mode, where the camera does not allow switching modes over USB. This
    /// path only reads stored slots; no mode or recipe setting is changed.
    private func readStoredCustomSlots(
        from session: any FujifilmCameraSession
    ) async throws -> [CameraSlot] {
        var result: [CameraSlot] = []
        result.reserveCapacity(7)
        for index in 0..<7 {
            let stored: FujifilmCustomSetting
            do {
                stored = try await session.customSetting(slot: index + 1)
            } catch let error as FujifilmSDKError where error.isOptionalReadUnsupported {
                if index == 0 {
                    throw CameraTransportError.slotReadUnsupported
                }
                throw error
            } catch let error as FujifilmSDKError where error.isConnectionLost {
                await dropSession(session)
                throw error
            }
            let settings = FujifilmSlotSettings(customSetting: stored)
            let storedName = stored.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = storedName.isEmpty ? LF("transfer.cameraSlotName", index + 1) : storedName
            result.append(CameraSlot(index: index, recipe: settings.makeSlotRecipe(name: name)))
        }
        return result
    }

    private static func restoreCameraAfterSlotRead(
        session: any FujifilmCameraSession,
        mode: Int?,
        drive: Int?
    ) async {
        if let mode {
            try? await session.setMode(mode)
        }
        if let drive, drive == FujifilmSDK.DriveMode.movie {
            try? await session.setDriveMode(drive)
        }
    }

    private static func readOptional<T>(
        _ operation: String,
        _ body: () async throws -> T
    ) async throws -> T? {
        do {
            return try await body()
        } catch let error as FujifilmSDKError where error.isOptionalReadUnsupported {
            return nil
        }
    }

    private static func readSlotSettings(
        from session: any FujifilmCameraSession
    ) async throws -> FujifilmSlotSettings {
        var settings = FujifilmSlotSettings()

        settings.filmSimulationCode = try await readOptional("GetFilmSimulationMode") {
            try await session.readPropValue(
                operation: "GetFilmSimulationMode",
                apiCode: FujifilmSDK.API.getFilmSimulationMode,
                param: 1
            )
        }

        let wbMode = try await readOptional("GetWBMode") {
            try await session.wbMode()
        }
        settings.whiteBalanceCode = wbMode
        if let wbMode {
            if wbMode == FujifilmSDK.WB.colorTemperature {
                settings.whiteBalanceKelvin = try await readOptional("GetWBColorTemp") {
                    try await session.colorTemperature()
                }
            }
            if let tune = try await readOptional("GetWhiteBalanceTune", {
                try await session.whiteBalanceTune(wbMode: wbMode)
            }) {
                settings.wbShiftR = tune.r
                settings.wbShiftB = tune.b
            }
        }

        settings.dynamicRangeCode = try await readOptional("GetDynamicRange") {
            try await session.dynamicRange()
        }
        settings.dRangePriorityCode = try await readOptional("GetWideDynamicRange") {
            try await session.readPropValue(
                operation: "GetWideDynamicRange",
                apiCode: FujifilmSDK.API.getWideDynamicRange,
                param: 1
            )
        }
        settings.highlightCode = try await readOptional("GetHighLightTone") {
            try await session.readPropValue(
                operation: "GetHighLightTone",
                apiCode: FujifilmSDK.API.getHighLightTone,
                param: 1
            )
        }
        settings.shadowCode = try await readOptional("GetShadowTone") {
            try await session.readPropValue(
                operation: "GetShadowTone",
                apiCode: FujifilmSDK.API.getShadowTone,
                param: 1
            )
        }
        settings.colorCode = try await readOptional("GetColorMode") {
            try await session.readPropValue(
                operation: "GetColorMode",
                apiCode: FujifilmSDK.API.getColorMode,
                param: 1
            )
        }
        settings.sharpnessCode = try await readOptional("GetSharpness") {
            try await session.readPropValue(
                operation: "GetSharpness",
                apiCode: FujifilmSDK.API.getSharpness,
                param: 1
            )
        }
        settings.clarityCode = try await readOptional("GetClarityMode") {
            try await session.readPropValue(
                operation: "GetClarityMode",
                apiCode: FujifilmSDK.API.getClarityMode,
                param: 1
            )
        }
        settings.highISONRCode = try await readOptional("GetNoiseReduction") {
            try await session.readPropValue(
                operation: "GetNoiseReduction",
                apiCode: FujifilmSDK.API.getNoiseReduction,
                param: 1
            )
        }
        if let mono = try await readOptional("GetMonochromaticColor", {
            try await session.readPropPair(
                operation: "GetMonochromaticColor",
                apiCode: FujifilmSDK.API.getMonochromaticColor,
                param: 2
            )
        }) {
            settings.monochromaticWCCode = mono.0
            settings.monochromaticMGCode = mono.1
        }
        settings.colorChromeEffectCode = try await readOptional("GetShadowing") {
            try await session.readPropValue(
                operation: "GetShadowing",
                apiCode: FujifilmSDK.API.getShadowing,
                param: 1
            )
        }
        settings.colorChromeFXBlueCode = try await readOptional("GetColorChromeBlue") {
            try await session.readPropValue(
                operation: "GetColorChromeBlue",
                apiCode: FujifilmSDK.API.getColorChromeBlue,
                param: 1
            )
        }
        settings.grainEffectCode = try await readOptional("GetGrainEffect") {
            try await session.readPropValue(
                operation: "GetGrainEffect",
                apiCode: FujifilmSDK.API.getGrainEffect,
                param: 1
            )
        }
        settings.smoothSkinCode = try await readOptional("GetSmoothSkinEffect") {
            try await session.readPropValue(
                operation: "GetSmoothSkinEffect",
                apiCode: FujifilmSDK.API.getSmoothSkinEffect,
                param: 1
            )
        }
        return settings
    }

    // MARK: Complete camera settings backup

    /// Downloads the camera's complete settings backup blob
    /// (`FUJIFILMX-BACKUP...`) through the SDK. Read-only: no camera setting
    /// is changed.
    func backupAllSettings() async throws -> Data {
        guard let session else { throw CameraTransportError.notConnected }
        do {
            return try await session.backupSettings()
        } catch let error as FujifilmSDKError {
            if error.isConnectionLost {
                await dropSession(session)
                throw CameraTransportError.backupFailed(L("error.cameraDisconnected"))
            }
            throw CameraTransportError.backupFailed(error.errorDescription ?? error.localizedDescription)
        } catch {
            throw CameraTransportError.backupFailed(error.localizedDescription)
        }
    }

    // MARK: Writing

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
        guard let session else { throw CameraTransportError.notConnected }

        let plan = try RecipeWriter.plan(
            parameters: recipe.parameters,
            filmSimulation: recipe.filmSimulation,
            generation: model.generation
        )
        await progress(.preparing)

        let needsColorTemperature = plan.entries.contains { $0.key == .parameter(.whiteBalanceKelvin) }
        if needsColorTemperature {
            try await validateColorTemperature(
                plan.sanitizedParameters.whiteBalanceKelvin,
                session: session
            )
        }

        // In USB RAW CONV./BACKUP RESTORE mode (and on bodies such as the
        // X-T4), mode switching is unavailable. Write the stored slot block
        // through XSDK_SetCustomSettingParameter instead.
        do {
            _ = try await session.currentMode()
        } catch let error as FujifilmSDKError where error.isOptionalReadUnsupported {
            return try await writeStoredCustomSlot(recipe, plan: plan, index: index, session: session)
        } catch let error as FujifilmSDKError where error.isConnectionLost {
            await dropSession(session)
            throw Self.writeError(from: error)
        } catch {
            await handleWriteFailure(error, session: session)
            throw Self.writeError(from: error)
        }

        let commands = FujifilmSDKPlanner.commands(for: plan)
        let covered = Set(commands.flatMap(\.entryKeys))
        var written: [WriteEntryKey] = []
        var skipped: [WriteEntryKey] = plan.entries.map(\.key).filter { !covered.contains($0) }

        do {
            try await prepareCameraForSlot(index, session: session)
        } catch let error as CameraTransportError {
            throw error
        } catch {
            await handleWriteFailure(error, session: session)
            throw Self.writeError(from: error)
        }

        let capabilities = (try? await session.supportedAPICodes()) ?? []
        // Only trust the capability list for model-dependent filtering when it
        // actually contains model-dependent setter codes.
        let canCheckPropCapabilities = !capabilities.isDisjoint(
            with: FujifilmSDKPlanner.modelDependentSetterAPIs
        )

        for command in commands {
            // XSDK_GetDeviceInfoEx lists the API codes the camera firmware
            // supports. Skip settings it does not have instead of failing the
            // whole write.
            if command.action.isModelDependent,
               let apiCode = command.apiCode,
               canCheckPropCapabilities,
               !capabilities.contains(apiCode) {
                skipped.append(contentsOf: command.entryKeys)
                continue
            }

            do {
                switch command.action {
                case .setDynamicRange(let value):
                    try await session.setDynamicRange(value)
                case .setWhiteBalance(let value):
                    await progress(.writingWhiteBalanceMode)
                    try await session.setWBMode(value)
                case .setColorTemperature(let value):
                    await progress(.writingColorTemperature(value))
                    try await session.setColorTemperature(value)
                default:
                    try await session.setProp(
                        operation: command.operationName,
                        apiCode: command.apiCode ?? 0,
                        param: command.apiParam,
                        values: command.propValues ?? []
                    )
                }
                written.append(contentsOf: command.entryKeys)
            } catch let error as FujifilmSDKError where error.isUnsupported {
                // Manual Kelvin must never be silently skipped: a transfer
                // that asked for Color Temperature is not successful unless
                // both the WB mode and the Kelvin value were applied.
                if case .setColorTemperature = command.action {
                    throw CameraTransportError.writeFailed(
                        LF(
                            "error.kelvinRejected",
                            ParameterFormatter.kelvin(plan.sanitizedParameters.whiteBalanceKelvin)
                        )
                    )
                }
                if case .setWhiteBalance = command.action,
                   plan.sanitizedParameters.whiteBalance == .colorTemperature {
                    throw CameraTransportError.unsupportedParameter(.whiteBalanceKelvin)
                }
                skipped.append(contentsOf: command.entryKeys)
            } catch {
                await handleWriteFailure(error, session: session)
                throw Self.writeError(from: error)
            }
        }

        var kelvinVerification: KelvinVerification?
        if needsColorTemperature {
            let requested = plan.sanitizedParameters.whiteBalanceKelvin
            await progress(.verifyingColorTemperature(requested))
            kelvinVerification = try await verifyColorTemperature(
                requested: requested,
                session: session
            )
        }

        return CameraWriteResult(
            writtenEntryKeys: written,
            skippedEntryKeys: skipped,
            kelvinVerification: kelvinVerification
        )
    }

    /// Validates that the connected camera advertises Color Temperature WB and
    /// that the requested Kelvin value is one of its settable values.
    private func validateColorTemperature(
        _ kelvin: Int,
        session: any FujifilmCameraSession
    ) async throws {
        let capabilities: ColorTemperatureCapabilities
        do {
            let modes = try await session.whiteBalanceModes()
            let temperatures = try await session.whiteBalanceColorTemperatures()
            capabilities = ColorTemperatureCapabilities.fromCamera(
                supportsColorTemperatureMode: modes.contains(FujifilmSDK.WB.colorTemperature),
                temperatures: temperatures
            )
        } catch let error as FujifilmSDKError where error.isOptionalReadUnsupported {
            throw CameraTransportError.unsupportedParameter(.whiteBalanceKelvin)
        } catch let error as FujifilmSDKError {
            await handleWriteFailure(error, session: session)
            throw Self.writeError(from: error)
        }
        guard capabilities.isSupported else {
            throw CameraTransportError.unsupportedParameter(.whiteBalanceKelvin)
        }
        guard capabilities.supports(kelvin) else {
            throw CameraTransportError.writeFailed(
                LF(
                    "error.kelvinOutOfRange",
                    ParameterFormatter.kelvin(kelvin),
                    ParameterFormatter.kelvin(capabilities.minimum ?? ColorTemperatureCapabilities.minimumKelvin),
                    ParameterFormatter.kelvin(capabilities.maximum ?? ColorTemperatureCapabilities.maximumKelvin)
                )
            )
        }
    }

    /// Reads back the WB mode and Kelvin value after writing. Reports
    /// applied-unverified only when the SDK getters themselves are unavailable.
    private func verifyColorTemperature(
        requested: Int,
        session: any FujifilmCameraSession
    ) async throws -> KelvinVerification {
        do {
            let mode = try await session.wbMode()
            guard mode == FujifilmSDK.WB.colorTemperature else {
                throw CameraTransportError.writeFailed(L("error.kelvinModeVerificationFailed"))
            }
            let actual = try await session.colorTemperature()
            guard actual == requested else {
                throw CameraTransportError.writeFailed(
                    LF(
                        "error.kelvinVerificationFailed",
                        ParameterFormatter.kelvin(requested),
                        ParameterFormatter.kelvin(actual)
                    )
                )
            }
            return .verified(requested: requested, actual: actual)
        } catch let error as CameraTransportError {
            throw error
        } catch let error as FujifilmSDKError where error.isOptionalReadUnsupported {
            return .appliedUnverified(requested: requested)
        } catch let error as FujifilmSDKError {
            await handleWriteFailure(error, session: session)
            throw Self.writeError(from: error)
        } catch {
            throw Self.writeError(from: error)
        }
    }

    /// Writes a recipe into one stored custom slot using the SDK's
    /// `XSDK_SetCustomSettingParameter` (USB RAW CONV./BACKUP RESTORE mode).
    /// Existing raw values are preserved for fields the recipe does not set.
    private func writeStoredCustomSlot(
        _ recipe: SlotRecipe,
        plan: WritePlan,
        index: Int,
        session: any FujifilmCameraSession
    ) async throws -> CameraWriteResult {
        // The stored-slot block does not have a documented Kelvin property;
        // never silently drop manual Color Temperature and claim success.
        if plan.entries.contains(where: { $0.key == .parameter(.whiteBalanceKelvin) }) {
            throw CameraTransportError.unsupportedParameter(.whiteBalanceKelvin)
        }
        let slot = index + 1
        let base = FujifilmSDK.CustomSetting.firstPropertyCode
        let count = FujifilmSDK.CustomSetting.propertyCount

        let existing: FujifilmCustomSetting
        do {
            existing = try await session.customSetting(slot: slot)
        } catch let error as FujifilmSDKError where error.isConnectionLost {
            await dropSession(session)
            throw Self.writeError(from: error)
        } catch {
            throw Self.writeError(from: error)
        }

        var existingValues = existing.values.map { $0 ?? 0 }
        if existingValues.count < count {
            existingValues.append(contentsOf: Array(repeating: 0, count: count - existingValues.count))
        }
        var values = existingValues
        let entries = Set(plan.entries.map(\.key))
        let p = plan.sanitizedParameters

        func setValue(_ code: Int, _ value: Int) {
            let offset = code - base
            guard values.indices.contains(offset) else { return }
            values[offset] = value
        }

        if entries.contains(.parameter(.filmSimulation)) {
            setValue(
                FujifilmSDK.CustomSetting.filmSimulation,
                FujifilmSDKMapping.filmSimulationCode(plan.writtenFilmSimulation)
            )
        }
        if entries.contains(.parameter(.whiteBalance)) {
            setValue(FujifilmSDK.CustomSetting.whiteBalance, FujifilmSDKMapping.whiteBalanceCode(p.whiteBalance))
        }
        if entries.contains(.parameter(.dynamicRange)) {
            setValue(FujifilmSDK.CustomSetting.dynamicRange, FujifilmSDKMapping.dynamicRangeCode(p.dynamicRange))
        }
        if entries.contains(.parameter(.dRangePriority)) {
            setValue(FujifilmSDK.CustomSetting.dRangePriority, FujifilmSDKMapping.dRangePriorityCode(p.dRangePriority))
        }
        if entries.contains(.parameter(.highlight)) {
            setValue(FujifilmSDK.CustomSetting.highlight, FujifilmSDKMapping.highlightShadowCode(p.highlight))
        }
        if entries.contains(.parameter(.shadow)) {
            setValue(FujifilmSDK.CustomSetting.shadow, FujifilmSDKMapping.highlightShadowCode(p.shadow))
        }
        if entries.contains(.parameter(.color)) {
            setValue(FujifilmSDK.CustomSetting.color, FujifilmSDKMapping.scaledIntCode(p.color))
        }
        if entries.contains(.parameter(.sharpness)) {
            setValue(FujifilmSDK.CustomSetting.sharpness, FujifilmSDKMapping.scaledIntCode(p.sharpness))
        }
        if entries.contains(.parameter(.clarity)) {
            setValue(FujifilmSDK.CustomSetting.clarity, FujifilmSDKMapping.scaledIntCode(p.clarity))
        }
        if entries.contains(.parameter(.highISONR)) {
            setValue(FujifilmSDK.CustomSetting.highISONR, FujifilmSDKMapping.highISONRCode(p.highISONR))
        }
        if entries.contains(.parameter(.monochromaticWC)) || entries.contains(.parameter(.monochromaticMG)) {
            setValue(FujifilmSDK.CustomSetting.monochromaticWC, FujifilmSDKMapping.scaledIntCode(p.monochromaticWC))
            setValue(FujifilmSDK.CustomSetting.monochromaticMG, FujifilmSDKMapping.scaledIntCode(p.monochromaticMG))
        }
        if entries.contains(.parameter(.colorChromeEffect)) {
            setValue(FujifilmSDK.CustomSetting.colorChromeEffect, FujifilmSDKMapping.strengthCode(p.colorChromeEffect))
        }
        if entries.contains(.parameter(.colorChromeFXBlue)) {
            setValue(FujifilmSDK.CustomSetting.colorChromeFXBlue, FujifilmSDKMapping.strengthCode(p.colorChromeFXBlue))
        }
        if entries.contains(.parameter(.grainRoughness)) || entries.contains(.parameter(.grainSize)) {
            setValue(
                FujifilmSDK.CustomSetting.grainEffect,
                FujifilmSDKMapping.grainEffectCode(roughness: p.grainRoughness, size: p.grainSize)
            )
        }
        if entries.contains(.parameter(.smoothSkin)) {
            setValue(FujifilmSDK.CustomSetting.smoothSkinEffect, FujifilmSDKMapping.strengthCode(p.smoothSkin))
        }
        if entries.contains(.wbShiftR) || entries.contains(.wbShiftB) {
            setValue(FujifilmSDK.CustomSetting.wbShiftR, p.wbShiftR)
            setValue(FujifilmSDK.CustomSetting.wbShiftB, p.wbShiftB)
        }

        // SDK writes properties in fixed order (D190 before D191). If the slot
        // currently has D-Range Priority enabled and the new recipe turns it
        // off, clear priority first so the camera accepts the new DR/tones.
        let priorityOffset = FujifilmSDK.CustomSetting.dRangePriority - base
        if existingValues[priorityOffset] != 0, values[priorityOffset] == 0 {
            var clearing = existingValues
            clearing[priorityOffset] = 0
            do {
                _ = try await session.setCustomSetting(slot: slot, name: existing.name, values: clearing)
            } catch let error as FujifilmSDKError where error.isConnectionLost {
                await dropSession(session)
                throw Self.writeError(from: error)
            } catch {
                throw Self.writeError(from: error)
            }
        }

        let cameraName = String(recipe.name.prefix(25))
        let verified: FujifilmCustomSetting
        do {
            _ = try await session.setCustomSetting(slot: slot, name: cameraName, values: values)
            verified = try await session.customSetting(slot: slot)
        } catch let error as FujifilmSDKError where error.isConnectionLost {
            await dropSession(session)
            throw Self.writeError(from: error)
        } catch {
            throw Self.writeError(from: error)
        }

        return Self.verifyStoredWrite(plan: plan, expected: values, actual: verified)
    }

    private static func verifyStoredWrite(
        plan: WritePlan,
        expected: [Int],
        actual: FujifilmCustomSetting
    ) -> CameraWriteResult {
        let base = FujifilmSDK.CustomSetting.firstPropertyCode
        func want(_ code: Int) -> Int {
            let offset = code - base
            return expected.indices.contains(offset) ? expected[offset] : 0
        }
        func got(_ code: Int) -> Int? {
            FujifilmSDK.CustomSetting.value(in: actual.values, for: code)
        }
        func matches(_ code: Int) -> Bool {
            got(code) == want(code)
        }

        var written: [WriteEntryKey] = []
        var skipped: [WriteEntryKey] = []
        for entry in plan.entries {
            let ok: Bool
            switch entry.key {
            case .parameter(.filmSimulation):
                ok = matches(FujifilmSDK.CustomSetting.filmSimulation)
            case .parameter(.whiteBalance):
                ok = matches(FujifilmSDK.CustomSetting.whiteBalance)
            case .parameter(.whiteBalanceKelvin):
                ok = false
            case .parameter(.dynamicRange):
                ok = matches(FujifilmSDK.CustomSetting.dynamicRange)
            case .parameter(.dRangePriority):
                ok = matches(FujifilmSDK.CustomSetting.dRangePriority)
            case .parameter(.highlight):
                ok = matches(FujifilmSDK.CustomSetting.highlight)
            case .parameter(.shadow):
                ok = matches(FujifilmSDK.CustomSetting.shadow)
            case .parameter(.color):
                ok = matches(FujifilmSDK.CustomSetting.color)
            case .parameter(.sharpness):
                ok = matches(FujifilmSDK.CustomSetting.sharpness)
            case .parameter(.clarity):
                ok = matches(FujifilmSDK.CustomSetting.clarity)
            case .parameter(.highISONR):
                ok = matches(FujifilmSDK.CustomSetting.highISONR)
            case .parameter(.monochromaticWC):
                ok = matches(FujifilmSDK.CustomSetting.monochromaticWC)
            case .parameter(.monochromaticMG):
                ok = matches(FujifilmSDK.CustomSetting.monochromaticMG)
            case .parameter(.colorChromeEffect):
                ok = matches(FujifilmSDK.CustomSetting.colorChromeEffect)
            case .parameter(.colorChromeFXBlue):
                ok = matches(FujifilmSDK.CustomSetting.colorChromeFXBlue)
            case .parameter(.grainRoughness), .parameter(.grainSize):
                if let grain = got(FujifilmSDK.CustomSetting.grainEffect) {
                    let expectedGrain = want(FujifilmSDK.CustomSetting.grainEffect)
                    // Grain Off may read back as Off-Small (6) or Off-Large (7).
                    ok = grain == expectedGrain
                        || (expectedGrain == 1 && (grain == 6 || grain == 7))
                } else {
                    ok = false
                }
            case .parameter(.smoothSkin):
                ok = matches(FujifilmSDK.CustomSetting.smoothSkinEffect)
            case .parameter(.areaOptimalDRange), .parameter(.wbShift):
                ok = false
            case .wbShiftR:
                ok = matches(FujifilmSDK.CustomSetting.wbShiftR)
            case .wbShiftB:
                ok = matches(FujifilmSDK.CustomSetting.wbShiftB)
            }
            if ok {
                written.append(entry.key)
            } else {
                skipped.append(entry.key)
            }
        }
        return CameraWriteResult(writtenEntryKeys: written, skippedEntryKeys: skipped)
    }

    /// Selects the camera mode for the target custom slot (C1–C7). Cameras
    /// with a mechanical mode dial cannot switch modes through the SDK, so they
    /// must already be set to the target slot.
    private func prepareCameraForSlot(_ index: Int, session: any FujifilmCameraSession) async throws {
        let target = FujifilmSDK.Mode.stillCustom(slotIndex: index)
        let current = try await session.currentMode()

        if current != target {
            var switched = false
            do {
                try await session.setMode(target)
                switched = true
            } catch let error as FujifilmSDKError where error.isConnectionLost {
                throw error
            } catch {
                let after = try await session.currentMode()
                if after == target {
                    switched = true
                } else if FujifilmSDK.Mode.isMovie(after) {
                    throw CameraTransportError.writeFailed(L("error.cameraMovieMode"))
                }
            }
            if !switched {
                throw CameraTransportError.writeFailed(LF("error.cameraSelectSlot", index + 1))
            }
        }

        // Most still image-quality controls are rejected in movie drive mode.
        if let drive = try? await session.driveMode(), drive == FujifilmSDK.DriveMode.movie {
            do {
                try await session.setDriveMode(FujifilmSDK.DriveMode.still)
            } catch let error as FujifilmSDKError where error.isConnectionLost {
                throw error
            } catch {
                throw CameraTransportError.writeFailed(L("error.cameraMovieMode"))
            }
        }
    }

    private func handleWriteFailure(_ error: Error, session: any FujifilmCameraSession) async {
        if let sdkError = error as? FujifilmSDKError, sdkError.isConnectionLost {
            await dropSession(session)
        }
    }

    // MARK: Helpers

    private func emit(_ state: CameraConnectionState, force: Bool = false) {
        if !force, lastConnectionState == state { return }
        lastConnectionState = state
        continuation.yield(state)
    }

    private static func message(for error: Error) -> String {
        if let sdkError = error as? FujifilmSDKError {
            return sdkError.errorDescription ?? sdkError.localizedDescription
        }
        return error.localizedDescription
    }

    private static func writeError(from error: Error) -> CameraTransportError {
        if let transportError = error as? CameraTransportError { return transportError }
        if let sdkError = error as? FujifilmSDKError {
            return .writeFailed(sdkError.isConnectionLost ? L("error.cameraDisconnected") : (sdkError.errorDescription ?? sdkError.localizedDescription))
        }
        return .writeFailed(error.localizedDescription)
    }
}
