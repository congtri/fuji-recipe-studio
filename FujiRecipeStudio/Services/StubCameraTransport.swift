import Foundation

/// In-memory implementation of `CameraTransport` used for demo mode and
/// tests. `connect()` moves to `.connected(model: .xt4)` after a short delay
/// and `write` always succeeds for a valid slot index. No data leaves the app.
actor StubCameraTransport: CameraTransport {
    nonisolated let isDemo = true
    nonisolated let connectionState: AsyncStream<CameraConnectionState>
    private let continuation: AsyncStream<CameraConnectionState>.Continuation
    private let connectionDelay: Duration
    private var connected = false
    private var slots: [CameraSlot] = (0..<7).map { CameraSlot(index: $0, recipe: nil) }

    init(connectionDelay: Duration = .milliseconds(300)) {
        let pair = AsyncStream.makeStream(of: CameraConnectionState.self)
        connectionState = pair.stream
        continuation = pair.continuation
        self.connectionDelay = connectionDelay
    }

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

    @discardableResult
    func write(_ recipe: SlotRecipe, to index: Int, model: CameraModel) async throws -> CameraWriteResult {
        guard (0..<7).contains(index) else { throw CameraTransportError.slotOutOfRange(index) }
        let plan = try RecipeWriter.plan(
            parameters: recipe.parameters,
            filmSimulation: recipe.filmSimulation,
            generation: model.generation
        )
        slots[index] = CameraSlot(index: index, recipe: recipe)
        return CameraWriteResult(
            writtenEntryKeys: plan.entries.map(\.key),
            skippedEntryKeys: []
        )
    }
}
