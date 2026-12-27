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

    private var session: (any FujifilmCameraSession)?
    private var connectedModel: CameraModel?
    private var monitorTask: Task<Void, Never>?
    /// Last state emitted on `connectionState`.
    private(set) var lastConnectionState: CameraConnectionState?
    private var initialized = false
    private var switchedToPCPriority = false

    init(
        backend: any FujifilmSDKBackend = LiveFujifilmSDKBackend(),
        initialDetectionDelay: Duration = .seconds(3),
        pollInterval: Duration = .seconds(2)
    ) {
        let pair = AsyncStream.makeStream(of: CameraConnectionState.self)
        connectionState = pair.stream
        continuation = pair.continuation
        self.backend = backend
        self.initialDetectionDelay = initialDetectionDelay
        self.pollInterval = pollInterval
    }

    // MARK: Connection lifecycle

    func connect() async throws {
        guard monitorTask == nil, !initialized else { return }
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
            case .connecting, .failed, .none:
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
            switchedToPCPriority = false
            emit(.notConnected)
        }
    }

    // MARK: Reading

    /// Custom-slot presets are selected as camera modes when writing; the SDK
    /// does not expose a reliable slot read-back, so the app's own slot list is
    /// the source of truth for the transfer screen.
    func readSlots() async throws -> [CameraSlot] {
        (0..<7).map { CameraSlot(index: $0, recipe: nil) }
    }

    // MARK: Writing

    @discardableResult
    func write(_ recipe: SlotRecipe, to index: Int, model: CameraModel) async throws -> CameraWriteResult {
        guard (0..<7).contains(index) else { throw CameraTransportError.slotOutOfRange(index) }
        guard let session else { throw CameraTransportError.notConnected }

        let plan = try RecipeWriter.plan(
            parameters: recipe.parameters,
            filmSimulation: recipe.filmSimulation,
            generation: model.generation
        )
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
                    try await session.setWBMode(value)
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
                skipped.append(contentsOf: command.entryKeys)
            } catch {
                await handleWriteFailure(error, session: session)
                throw Self.writeError(from: error)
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
