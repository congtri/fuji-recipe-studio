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

/// Summary of a transport write. `writtenEntryKeys` are the transfer-plan
/// entries that actually reached the camera; `skippedEntryKeys` are entries
/// the camera rejected as unsupported.
struct CameraWriteResult: Equatable, Sendable {
    let writtenEntryKeys: [WriteEntryKey]
    let skippedEntryKeys: [WriteEntryKey]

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
    @discardableResult
    func write(_ recipe: SlotRecipe, to index: Int, model: CameraModel) async throws -> CameraWriteResult
    /// Downloads the camera's complete settings backup without changing any
    /// camera setting.
    func backupAllSettings() async throws -> Data
}
