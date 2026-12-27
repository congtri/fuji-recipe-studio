import XCTest
@testable import FujiRecipeStudio

// MARK: - Mocks

private actor MockFujifilmSession: FujifilmCameraSession {
    enum RecordedAction: Equatable {
        case priorityMode(Int)
        case mode(Int)
        case driveMode(Int)
        case dynamicRange(Int)
        case wbMode(Int)
        case prop(apiCode: Int, param: Int, values: [Int])
    }

    let info: FujifilmDeviceInfo
    var capabilities: Set<Int>
    var priorityModeList: [Int]
    var currentModeValue: Int
    var modeAfterFailedSet: Int?
    var setModeError: FujifilmSDKError?
    var driveModeValue: Int
    var setDriveModeError: FujifilmSDKError?
    var propErrors: [Int: FujifilmSDKError] = [:]
    var dynamicRangeError: FujifilmSDKError?
    var wbModeError: FujifilmSDKError?
    var currentModeError: FujifilmSDKError?
    private(set) var actions: [RecordedAction] = []
    private(set) var closed = false

    init(
        info: FujifilmDeviceInfo = FujifilmDeviceInfo(product: "X-T4", firmware: "1.42", serialNumber: "SN0001", interfaceType: "USB"),
        capabilities: Set<Int> = [],
        priorityModeList: [Int] = [FujifilmSDK.Priority.camera, FujifilmSDK.Priority.pc],
        currentMode: Int = FujifilmSDK.Mode.stillC0,
        driveMode: Int = FujifilmSDK.DriveMode.still
    ) {
        self.info = info
        self.capabilities = capabilities
        self.priorityModeList = priorityModeList
        self.currentModeValue = currentMode
        self.driveModeValue = driveMode
    }

    func resetActions() {
        actions = []
    }

    func setCurrentModeValue(_ mode: Int) {
        currentModeValue = mode
    }

    func setSetModeError(_ error: FujifilmSDKError?, modeAfter: Int?) {
        setModeError = error
        modeAfterFailedSet = modeAfter
    }

    func setPropError(_ error: FujifilmSDKError?, for apiCode: Int) {
        propErrors[apiCode] = error
    }

    func setCurrentModeError(_ error: FujifilmSDKError?) {
        currentModeError = error
    }

    func recordedActions() -> [RecordedAction] { actions }
    func isClosed() -> Bool { closed }

    func deviceInfo() async throws -> FujifilmDeviceInfo { info }
    func supportedAPICodes() async throws -> Set<Int> { capabilities }
    func priorityModes() async throws -> [Int] { priorityModeList }

    func setPriorityMode(_ mode: Int) async throws {
        actions.append(.priorityMode(mode))
    }

    func currentMode() async throws -> Int {
        if let currentModeError { throw currentModeError }
        return currentModeValue
    }

    func setMode(_ mode: Int) async throws {
        if let setModeError {
            if let modeAfterFailedSet { currentModeValue = modeAfterFailedSet }
            throw setModeError
        }
        currentModeValue = mode
        actions.append(.mode(mode))
    }

    func driveMode() async throws -> Int { driveModeValue }

    func setDriveMode(_ mode: Int) async throws {
        if let setDriveModeError { throw setDriveModeError }
        driveModeValue = mode
        actions.append(.driveMode(mode))
    }

    func setDynamicRange(_ value: Int) async throws {
        if let dynamicRangeError { throw dynamicRangeError }
        actions.append(.dynamicRange(value))
    }

    func setWBMode(_ value: Int) async throws {
        if let wbModeError { throw wbModeError }
        actions.append(.wbMode(value))
    }

    func setProp(operation: String, apiCode: Int, param: Int, values: [Int]) async throws {
        if let error = propErrors[apiCode] { throw error }
        actions.append(.prop(apiCode: apiCode, param: param, values: values))
    }

    func close() async {
        closed = true
    }
}

private actor MockFujifilmBackend: FujifilmSDKBackend {
    var cameras: [FujifilmDetectedCamera]
    var session: MockFujifilmSession?
    var initializeError: FujifilmSDKError?
    var openError: FujifilmSDKError?
    private(set) var initializeCount = 0
    private(set) var shutdownCount = 0
    private(set) var detectCount = 0
    private(set) var openCount = 0

    init(
        cameras: [FujifilmDetectedCamera] = [FujifilmDetectedCamera(index: 0)],
        session: MockFujifilmSession? = nil,
        initializeError: FujifilmSDKError? = nil,
        openError: FujifilmSDKError? = nil
    ) {
        self.cameras = cameras
        self.session = session
        self.initializeError = initializeError
        self.openError = openError
    }

    func setCameras(_ cameras: [FujifilmDetectedCamera]) {
        self.cameras = cameras
    }

    func setOpenError(_ error: FujifilmSDKError?) {
        openError = error
    }

    func initialize() async throws {
        initializeCount += 1
        if let initializeError { throw initializeError }
    }

    func shutdown() async {
        shutdownCount += 1
    }

    func detectCameras() async throws -> [FujifilmDetectedCamera] {
        detectCount += 1
        return cameras
    }

    func openCamera(_ camera: FujifilmDetectedCamera) async throws -> any FujifilmCameraSession {
        openCount += 1
        if let openError { throw openError }
        guard let session else { throw FujifilmSDKError.notInitialized }
        return session
    }
}

private actor PartialWriteTransport: CameraTransport {
    nonisolated let isDemo = true
    nonisolated let connectionState: AsyncStream<CameraConnectionState>
    private let continuation: AsyncStream<CameraConnectionState>.Continuation

    init() {
        let pair = AsyncStream.makeStream(of: CameraConnectionState.self)
        connectionState = pair.stream
        continuation = pair.continuation
    }

    func connect() async throws { continuation.yield(.connected(model: .xt4)) }
    func disconnect() async { continuation.yield(.notConnected) }
    func readSlots() async throws -> [CameraSlot] { (0..<7).map { CameraSlot(index: $0) } }

    @discardableResult
    func write(_ recipe: SlotRecipe, to index: Int, model: CameraModel) async throws -> CameraWriteResult {
        CameraWriteResult(
            writtenEntryKeys: [.parameter(.filmSimulation), .parameter(.color)],
            skippedEntryKeys: [.parameter(.clarity), .parameter(.monochromaticWC)]
        )
    }
}

// MARK: - Tests

final class FujifilmSDKTests: XCTestCase {

    private static let allSetterAPIs: Set<Int> = [
        FujifilmSDK.API.setSharpness,
        FujifilmSDK.API.setColorMode,
        FujifilmSDK.API.setFilmSimulationMode,
        FujifilmSDK.API.setNoiseReduction,
        FujifilmSDK.API.setHighLightTone,
        FujifilmSDK.API.setShadowTone,
        FujifilmSDK.API.setGrainEffect,
        FujifilmSDK.API.setShadowing,
        FujifilmSDK.API.setWideDynamicRange,
        FujifilmSDK.API.setSmoothSkinEffect,
        FujifilmSDK.API.setColorChromeBlue,
        FujifilmSDK.API.setMonochromaticColor,
        FujifilmSDK.API.setClarityMode,
        FujifilmSDK.API.setWhiteBalanceTune
    ]

    private func waitUntil(
        timeout: TimeInterval = 2,
        _ condition: @escaping @Sendable () async -> Bool
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return await condition()
    }

    // MARK: Mapping

    func testFilmSimulationMapping() {
        let expected: [(FilmSimulation, Int)] = [
            (.provia, 1), (.velvia, 2), (.astia, 3), (.proNegHi, 4), (.proNegStd, 5),
            (.monochrome, 6), (.classicChrome, 11), (.acros, 12), (.eternaCinema, 16),
            (.classicNeg, 17), (.eternaBleachBypass, 18), (.nostalgicNeg, 19), (.realaAce, 20)
        ]
        XCTAssertEqual(Set(expected.map(\.0)), Set(FilmSimulation.allCases))
        for (film, code) in expected {
            XCTAssertEqual(FujifilmSDKMapping.filmSimulationCode(film), code, "\(film)")
        }
    }

    func testWhiteBalanceMapping() {
        let expected: [(WhiteBalance, Int)] = [
            (.auto, 0x0002), (.autoWhitePriority, 0x8020), (.autoAmbiancePriority, 0x8021),
            (.daylight, 0x0004), (.incandescent, 0x0006), (.underwater, 0x0008),
            (.fluorescent1, 0x8001), (.fluorescent2, 0x8002), (.fluorescent3, 0x8003),
            (.shade, 0x8006)
        ]
        XCTAssertEqual(Set(expected.map(\.0)), Set(WhiteBalance.allCases))
        for (wb, code) in expected {
            XCTAssertEqual(FujifilmSDKMapping.whiteBalanceCode(wb), code, "\(wb)")
        }
    }

    func testDynamicRangeAndPriorityMapping() {
        XCTAssertEqual(FujifilmSDKMapping.dynamicRangeCode(.auto), 0xFFFF)
        XCTAssertEqual(FujifilmSDKMapping.dynamicRangeCode(.dr100), 100)
        XCTAssertEqual(FujifilmSDKMapping.dynamicRangeCode(.dr200), 200)
        XCTAssertEqual(FujifilmSDKMapping.dynamicRangeCode(.dr400), 400)

        XCTAssertEqual(FujifilmSDKMapping.dRangePriorityCode(.off), 0)
        XCTAssertEqual(FujifilmSDKMapping.dRangePriorityCode(.weak), 1)
        XCTAssertEqual(FujifilmSDKMapping.dRangePriorityCode(.strong), 2)
        XCTAssertEqual(FujifilmSDKMapping.dRangePriorityCode(.auto), 0x8000)
    }

    func testToneAndImageQualityMappings() {
        // Highlight / shadow half steps.
        XCTAssertEqual(FujifilmSDKMapping.highlightShadowCode(-2), -20)
        XCTAssertEqual(FujifilmSDKMapping.highlightShadowCode(-0.5), -5)
        XCTAssertEqual(FujifilmSDKMapping.highlightShadowCode(0), 0)
        XCTAssertEqual(FujifilmSDKMapping.highlightShadowCode(0.5), 5)
        XCTAssertEqual(FujifilmSDKMapping.highlightShadowCode(4), 40)

        // Color / sharpness / clarity / monochromatic whole steps.
        for value in -5...5 {
            XCTAssertEqual(FujifilmSDKMapping.scaledIntCode(value), value * 10)
        }

        // High ISO NR table from XAPIOpt.H.
        let expectedNR: [Int: Int] = [
            4: 0x5000, 3: 0x6000, 2: 0x0000, 1: 0x1000, 0: 0x2000,
            -1: 0x3000, -2: 0x4000, -3: 0x7000, -4: 0x8000
        ]
        for (value, code) in expectedNR {
            XCTAssertEqual(FujifilmSDKMapping.highISONRCode(value), code, "NR \(value)")
        }

        // Strength-based settings.
        XCTAssertEqual(FujifilmSDKMapping.strengthCode(.off), 1)
        XCTAssertEqual(FujifilmSDKMapping.strengthCode(.weak), 2)
        XCTAssertEqual(FujifilmSDKMapping.strengthCode(.strong), 3)

        // Grain combines roughness and size.
        XCTAssertEqual(FujifilmSDKMapping.grainEffectCode(roughness: .off, size: .small), 0x0001)
        XCTAssertEqual(FujifilmSDKMapping.grainEffectCode(roughness: .weak, size: .small), 0x0002)
        XCTAssertEqual(FujifilmSDKMapping.grainEffectCode(roughness: .strong, size: .small), 0x0003)
        XCTAssertEqual(FujifilmSDKMapping.grainEffectCode(roughness: .off, size: .large), 0x0007)
        XCTAssertEqual(FujifilmSDKMapping.grainEffectCode(roughness: .weak, size: .large), 0x0004)
        XCTAssertEqual(FujifilmSDKMapping.grainEffectCode(roughness: .strong, size: .large), 0x0005)
    }

    func testCameraModelProductNameParsing() {
        XCTAssertEqual(CameraModel(productName: "X-T1"), .xt1)
        XCTAssertEqual(CameraModel(productName: "X-T2"), .xt2)
        XCTAssertEqual(CameraModel(productName: "X-T3"), .xt3)
        XCTAssertEqual(CameraModel(productName: "FUJIFILM X-T4"), .xt4)
        XCTAssertEqual(CameraModel(productName: "GFX100S"), .gfx100s)
        XCTAssertEqual(CameraModel(productName: "GFX 100S II"), .gfx100sii)
        XCTAssertEqual(CameraModel(productName: "GFX 100 II"), .gfx100ii)
        XCTAssertEqual(CameraModel(productName: "X-S20"), .xs20)
        XCTAssertEqual(CameraModel(productName: "X-M5"), .xm5)
        XCTAssertEqual(CameraModel(productName: "GFX 50S II"), .gfx50sii)
        XCTAssertEqual(CameraModel(productName: "GFX ETERNA 55"), .gfxEterna55)
        XCTAssertNil(CameraModel(productName: "X-T99"))
        XCTAssertNil(CameraModel(productName: ""))
        XCTAssertNil(CameraModel(productName: "FUJIFILM"))

        for model in CameraModel.allCases {
            XCTAssertEqual(CameraModel(productName: model.displayName), model, "\(model)")
            XCTAssertEqual(CameraModel(productName: "FUJIFILM " + model.displayName.uppercased()), model, "\(model)")
            XCTAssertEqual(CameraModel(productName: model.displayName.replacingOccurrences(of: " ", with: "")), model)
        }
    }

    // MARK: Write planner

    func testPlannerForDefaultGen4Recipe() throws {
        let recipe = Recipe(name: "Coastal Walk", filmSimulation: .classicChrome)
        let plan = try RecipeWriter.plan(for: recipe, generation: .gen4)
        let commands = FujifilmSDKPlanner.commands(for: plan)

        XCTAssertEqual(plan.entries.count, 16)
        XCTAssertTrue(FujifilmSDKPlanner.uncoveredEntryKeys(for: plan).isEmpty)

        let expectedActions: [FujifilmWriteCommand.Action] = [
            .setFilmSimulation(11),
            .setWhiteBalance(0x0004),
            .setDynamicRange(400),
            .setDRangePriority(0),
            .setHighlight(10),
            .setShadow(0),
            .setColor(20),
            .setSharpness(-10),
            .setClarity(-20),
            .setHighISONR(0x8000),
            .setColorChromeEffect(3),
            .setColorChromeFXBlue(2),
            .setGrainEffect(2),
            .setWhiteBalanceTune(wbMode: 0x0004, r: 3, b: -4)
        ]
        XCTAssertEqual(commands.map(\.action), expectedActions)

        // Grain covers two plan entries even though it is a single SDK call.
        let grain = try XCTUnwrap(commands.first(where: { $0.action == .setGrainEffect(2) }))
        XCTAssertEqual(grain.entryKeys, [.parameter(.grainRoughness), .parameter(.grainSize)])

        // Every plan entry is covered exactly once.
        let covered = commands.flatMap(\.entryKeys)
        XCTAssertEqual(covered.count, plan.entries.count)
        XCTAssertEqual(Set(covered), Set(plan.entries.map(\.key)))
    }

    func testPlannerForGen3OmitsGen4FeaturesAndKeepsGrainRoughnessOnly() throws {
        let recipe = Recipe(name: "Coastal Walk", filmSimulation: .classicChrome, cameraModel: .xt3)
        let plan = try RecipeWriter.plan(for: recipe, generation: .gen3)
        let commands = FujifilmSDKPlanner.commands(for: plan)
        let actions = commands.map(\.action)

        XCTAssertFalse(actions.contains(.setClarity(-20)))
        XCTAssertFalse(actions.contains(.setColorChromeFXBlue(2)))
        XCTAssertFalse(actions.contains(.setSmoothSkin(1)))
        XCTAssertTrue(actions.contains(.setGrainEffect(2)))

        let grain = try XCTUnwrap(commands.first(where: { $0.action == .setGrainEffect(2) }))
        XCTAssertEqual(grain.entryKeys, [.parameter(.grainRoughness)])
        XCTAssertEqual(Set(commands.flatMap(\.entryKeys)), Set(plan.entries.map(\.key)))
    }

    func testPlannerForAcrosAddsMonochromaticColorAfterFilmSimulation() throws {
        let recipe = Recipe(name: "Mono", filmSimulation: .acros)
        let plan = try RecipeWriter.plan(for: recipe, generation: .gen4)
        let commands = FujifilmSDKPlanner.commands(for: plan)
        let actions = commands.map(\.action)

        let filmIndex = try XCTUnwrap(actions.firstIndex(of: .setFilmSimulation(12)))
        let monoIndex = try XCTUnwrap(actions.firstIndex(of: .setMonochromaticColor(wc: 0, mg: 0)))
        XCTAssertLessThan(filmIndex, monoIndex)

        let mono = try XCTUnwrap(commands.first(where: { $0.action == .setMonochromaticColor(wc: 0, mg: 0) }))
        XCTAssertEqual(mono.entryKeys, [.parameter(.monochromaticWC), .parameter(.monochromaticMG)])
        XCTAssertEqual(mono.apiParam, 2)
        XCTAssertEqual(mono.apiCode, FujifilmSDK.API.setMonochromaticColor)
        XCTAssertEqual(Set(commands.flatMap(\.entryKeys)), Set(plan.entries.map(\.key)))
    }

    func testPlannerScalesAllValuesAndCoversEverySettingOnce() throws {
        var parameters = RecipeParameters()
        parameters.whiteBalance = .shade
        parameters.wbShiftR = -9
        parameters.wbShiftB = 9
        parameters.dynamicRange = .dr200
        parameters.dRangePriority = .strong
        parameters.highlight = -1.5
        parameters.shadow = 2.5
        parameters.color = -4
        parameters.sharpness = 4
        parameters.clarity = 5
        parameters.highISONR = 3
        parameters.monochromaticWC = 7
        parameters.monochromaticMG = -8
        parameters.colorChromeEffect = .off
        parameters.colorChromeFXBlue = .strong
        parameters.grainRoughness = .strong
        parameters.grainSize = .large
        parameters.smoothSkin = .weak
        let recipe = Recipe(name: "Everything", filmSimulation: .monochrome, parameters: parameters, cameraModel: .xt5)
        let plan = try RecipeWriter.plan(for: recipe, generation: .gen5)
        let commands = FujifilmSDKPlanner.commands(for: plan)

        let expected: [FujifilmWriteCommand.Action] = [
            .setFilmSimulation(6),
            .setWhiteBalance(0x8006),
            .setDynamicRange(200),
            .setDRangePriority(2),
            .setHighlight(-15),
            .setShadow(25),
            .setColor(-40),
            .setSharpness(40),
            .setClarity(50),
            .setHighISONR(0x6000),
            .setMonochromaticColor(wc: 70, mg: -80),
            .setColorChromeEffect(1),
            .setColorChromeFXBlue(3),
            .setGrainEffect(5),
            .setSmoothSkin(2),
            .setWhiteBalanceTune(wbMode: 0x8006, r: -9, b: 9)
        ]
        XCTAssertEqual(commands.map(\.action), expected)
        XCTAssertEqual(Set(commands.flatMap(\.entryKeys)), Set(plan.entries.map(\.key)))

        // Verify API codes/params/values sent for representative commands.
        let film = try XCTUnwrap(commands.first(where: { $0.action == .setFilmSimulation(6) }))
        XCTAssertEqual(film.apiCode, FujifilmSDK.API.setFilmSimulationMode)
        XCTAssertEqual(film.propValues, [6])
        let tune = try XCTUnwrap(commands.last)
        XCTAssertEqual(tune.apiCode, FujifilmSDK.API.setWhiteBalanceTune)
        XCTAssertEqual(tune.apiParam, 3)
        XCTAssertEqual(tune.propValues, [0x8006, -9, 9])
    }

    func testPlannerReportsAreaOptimalAsUncovered() throws {
        let recipe = Recipe(name: "Next Gen", filmSimulation: .realaAce, cameraModel: .xt6)
        let plan = try RecipeWriter.plan(for: recipe, generation: .gen6)
        let commands = FujifilmSDKPlanner.commands(for: plan)

        XCTAssertEqual(FujifilmSDKPlanner.uncoveredEntryKeys(for: plan), [.parameter(.areaOptimalDRange)])
        XCTAssertEqual(Set(commands.flatMap(\.entryKeys)), Set(plan.entries.map(\.key)).subtracting([.parameter(.areaOptimalDRange)]))
    }

    // MARK: Transport connection

    func testConnectWithCameraReportsModelAndSelectsPCPriority() async throws {
        let session = MockFujifilmSession(
            info: FujifilmDeviceInfo(product: "FUJIFILM X-T5", firmware: "2.10", serialNumber: "ABC", interfaceType: "USB")
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .seconds(60)
        )
        var iterator = transport.connectionState.makeAsyncIterator()

        try await transport.connect()

        let first = await iterator.next()
        let second = await iterator.next()
        XCTAssertEqual(first, .connecting)
        XCTAssertEqual(second, .connected(model: .xt5))
        let last = await transport.lastConnectionState
        XCTAssertEqual(last, .connected(model: .xt5))

        let actions = await session.recordedActions()
        XCTAssertEqual(actions, [.priorityMode(FujifilmSDK.Priority.pc)])
        let slots = try await transport.readSlots()
        XCTAssertEqual(slots.count, 7)

        await transport.disconnect()
        let third = await iterator.next()
        XCTAssertEqual(third, .notConnected)
        let closed = await session.isClosed()
        XCTAssertTrue(closed)
        let shutdowns = await backend.shutdownCount
        XCTAssertEqual(shutdowns, 1)
        let finalActions = await session.recordedActions()
        XCTAssertEqual(finalActions.last, .priorityMode(FujifilmSDK.Priority.camera))
    }

    func testConnectDoesNotSetPCPriorityWhenOnlyCameraPriorityIsSupported() async throws {
        let session = MockFujifilmSession(priorityModeList: [FujifilmSDK.Priority.camera])
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))

        try await transport.connect()
        let state = await transport.lastConnectionState
        XCTAssertEqual(state, .connected(model: .xt4))
        let actions = await session.recordedActions()
        XCTAssertTrue(actions.isEmpty)
        await transport.disconnect()
    }

    func testConnectWithoutCameraReportsNotConnectedAndKeepsPolling() async throws {
        let session = MockFujifilmSession()
        let backend = MockFujifilmBackend(cameras: [], session: session)
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .milliseconds(10)
        )
        var iterator = transport.connectionState.makeAsyncIterator()

        try await transport.connect()
        let first = await iterator.next()
        let second = await iterator.next()
        XCTAssertEqual(first, .connecting)
        XCTAssertEqual(second, .notConnected)
        let initCount = await backend.initializeCount
        XCTAssertEqual(initCount, 1)

        // A camera plugged in after launch is picked up by the monitor loop.
        await backend.setCameras([FujifilmDetectedCamera(index: 0)])
        let connected = await waitUntil {
            await transport.lastConnectionState == .connected(model: .xt4)
        }
        XCTAssertTrue(connected)
        await transport.disconnect()
    }

    func testConnectReportsSDKInitializationFailure() async throws {
        let backend = MockFujifilmBackend(initializeError: .libraryUnavailable)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        var iterator = transport.connectionState.makeAsyncIterator()

        try await transport.connect()
        let first = await iterator.next()
        let second = await iterator.next()
        XCTAssertEqual(first, .connecting)
        guard case .failed(let message) = second else {
            return XCTFail("Expected failed state, got \(String(describing: second))")
        }
        XCTAssertEqual(message, L("connection.sdkLoadFailed"))
        let detects = await backend.detectCount
        XCTAssertEqual(detects, 0, "Detection must not run when initialization fails")
    }

    func testConnectReportsUnsupportedCameraModel() async throws {
        let session = MockFujifilmSession(
            info: FujifilmDeviceInfo(product: "X-T99", firmware: "1.00", serialNumber: "X", interfaceType: "USB")
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .milliseconds(10))

        try await transport.connect()
        let state = await transport.lastConnectionState
        XCTAssertEqual(state, .failed(message: LF("connection.unsupportedCamera", "X-T99")))
        let closed = await session.isClosed()
        XCTAssertTrue(closed)
        // Polling stops for an unsupported model.
        try await Task.sleep(for: .milliseconds(50))
        let detects = await backend.detectCount
        XCTAssertEqual(detects, 1)
        await transport.disconnect()
    }

    func testConnectReportsOpenFailureAndRetriesWhenCameraIsAvailable() async throws {
        let session = MockFujifilmSession()
        let backend = MockFujifilmBackend(session: session, openError: .callFailed(operation: "XSDK_OpenEx", apiCode: 0x1024, errorCode: 0x1006))
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .milliseconds(10))

        try await transport.connect()
        guard case .failed = await transport.lastConnectionState else {
            return XCTFail("Expected a failed state on open error")
        }

        await backend.setOpenError(nil)
        let connected = await waitUntil {
            await transport.lastConnectionState == .connected(model: .xt4)
        }
        XCTAssertTrue(connected)
        await transport.disconnect()
    }

    // MARK: Transport writing

    func testWriteRequiresConnection() async {
        let session = MockFujifilmSession()
        let backend = MockFujifilmBackend(cameras: [], session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        do {
            _ = try await transport.write(SlotRecipe(name: "R", filmSimulation: .classicChrome, parameters: RecipeParameters()), to: 3, model: .xt4)
            XCTFail("Expected notConnected")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .notConnected)
        }
    }

    func testWriteRejectsOutOfRangeSlot() async throws {
        let session = MockFujifilmSession()
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        do {
            _ = try await transport.write(SlotRecipe(name: "R", filmSimulation: .classicChrome, parameters: RecipeParameters()), to: 7, model: .xt4)
            XCTFail("Expected slotOutOfRange")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .slotOutOfRange(7))
        }
        await transport.disconnect()
    }

    func testWriteExecutesSDKCallsInSafeOrder() async throws {
        let session = MockFujifilmSession(
            capabilities: Self.allSetterAPIs,
            currentMode: FujifilmSDK.Mode.stillC4
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        let recipe = SlotRecipe(name: "Coastal Walk", filmSimulation: .classicChrome, parameters: RecipeParameters())
        let result = try await transport.write(recipe, to: 3, model: .xt4)

        XCTAssertEqual(result.writtenEntryKeys.count, 16)
        XCTAssertTrue(result.skippedEntryKeys.isEmpty)
        XCTAssertEqual(result.writtenEntryKeys, [
            .parameter(.filmSimulation),
            .parameter(.whiteBalance),
            .parameter(.dynamicRange),
            .parameter(.dRangePriority),
            .parameter(.highlight),
            .parameter(.shadow),
            .parameter(.color),
            .parameter(.sharpness),
            .parameter(.clarity),
            .parameter(.highISONR),
            .parameter(.colorChromeEffect),
            .parameter(.colorChromeFXBlue),
            .parameter(.grainRoughness),
            .parameter(.grainSize),
            .wbShiftR,
            .wbShiftB
        ])

        let actions = await session.recordedActions()
        XCTAssertEqual(actions, [
            .prop(apiCode: 0x2121, param: 1, values: [11]),
            .wbMode(0x0004),
            .dynamicRange(400),
            .prop(apiCode: 0x2156, param: 1, values: [0]),
            .prop(apiCode: 0x2141, param: 1, values: [10]),
            .prop(apiCode: 0x2143, param: 1, values: [0]),
            .prop(apiCode: 0x2105, param: 1, values: [20]),
            .prop(apiCode: 0x2103, param: 1, values: [-10]),
            .prop(apiCode: 0x216C, param: 1, values: [-20]),
            .prop(apiCode: 0x2131, param: 1, values: [0x8000]),
            .prop(apiCode: 0x2154, param: 1, values: [3]),
            .prop(apiCode: 0x2168, param: 1, values: [2]),
            .prop(apiCode: 0x2152, param: 1, values: [2]),
            .prop(apiCode: 0x2304, param: 3, values: [0x0004, 3, -4])
        ])
        await transport.disconnect()
    }

    func testWriteWritesMonochromaticColorAsSinglePair() async throws {
        var parameters = RecipeParameters()
        parameters.monochromaticWC = 3
        parameters.monochromaticMG = -2
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        let recipe = SlotRecipe(name: "Mono", filmSimulation: .acros, parameters: parameters)
        let result = try await transport.write(recipe, to: 3, model: .xt4)

        XCTAssertEqual(result.writtenEntryKeys.count, 18)
        let actions = await session.recordedActions()
        XCTAssertEqual(actions.first, .prop(apiCode: 0x2121, param: 1, values: [12]))
        let monoActions = actions.filter {
            if case .prop(apiCode: 0x216A, param: 2, values: [30, -20]) = $0 { return true }
            return false
        }
        XCTAssertEqual(monoActions.count, 1)
        let filmIndex = try XCTUnwrap(actions.firstIndex(of: .prop(apiCode: 0x2121, param: 1, values: [12])))
        let monoIndex = try XCTUnwrap(actions.firstIndex(of: .prop(apiCode: 0x216A, param: 2, values: [30, -20])))
        XCTAssertLessThan(filmIndex, monoIndex)
        await transport.disconnect()
    }

    func testWriteSelectsTargetSlotModeWhenCurrentModeDiffers() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC0)
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        _ = try await transport.write(
            SlotRecipe(name: "R", filmSimulation: .classicChrome, parameters: RecipeParameters()),
            to: 0,
            model: .xt4
        )
        let actions = await session.recordedActions()
        XCTAssertEqual(actions.first, .mode(FujifilmSDK.Mode.stillC1))
        await transport.disconnect()
    }

    func testWriteFailsWithSlotHintWhenCameraModeCannotBeSelected() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC0)
        await session.setSetModeError(
            .callFailed(operation: "XSDK_SetMode", apiCode: 0x137B, errorCode: 0x1005),
            modeAfter: FujifilmSDK.Mode.stillC0
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        do {
            _ = try await transport.write(
                SlotRecipe(name: "R", filmSimulation: .classicChrome, parameters: RecipeParameters()),
                to: 3,
                model: .xt4
            )
            XCTFail("Expected write failure")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .writeFailed(LF("error.cameraSelectSlot", 4)))
        }
        let actions = await session.recordedActions()
        XCTAssertTrue(actions.isEmpty, "No settings should be written to the wrong slot")
        let state = await transport.lastConnectionState
        XCTAssertEqual(state, .connected(model: .xt4))
        let closed = await session.isClosed()
        XCTAssertFalse(closed)
        await transport.disconnect()
    }

    func testWriteFailsWithMovieModeHintWhenCameraIsInMovieMode() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC0)
        await session.setSetModeError(
            .callFailed(operation: "XSDK_SetMode", apiCode: 0x137B, errorCode: 0x1005),
            modeAfter: 0x0101
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()

        do {
            _ = try await transport.write(
                SlotRecipe(name: "R", filmSimulation: .classicChrome, parameters: RecipeParameters()),
                to: 3,
                model: .xt4
            )
            XCTFail("Expected write failure")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .writeFailed(L("error.cameraMovieMode")))
        }
        await transport.disconnect()
    }

    func testWriteLeavesMovieDriveModeBeforeApplyingSettings() async throws {
        let session = MockFujifilmSession(
            capabilities: Self.allSetterAPIs,
            currentMode: FujifilmSDK.Mode.stillC4,
            driveMode: FujifilmSDK.DriveMode.movie
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        _ = try await transport.write(
            SlotRecipe(name: "R", filmSimulation: .classicChrome, parameters: RecipeParameters()),
            to: 3,
            model: .xt4
        )
        let actions = await session.recordedActions()
        XCTAssertEqual(actions.first, .driveMode(FujifilmSDK.DriveMode.still))
        await transport.disconnect()
    }

    func testWriteSkipsSettingsMissingFromCameraCapabilities() async throws {
        var capabilities = Self.allSetterAPIs
        capabilities.remove(FujifilmSDK.API.setGrainEffect)
        let session = MockFujifilmSession(capabilities: capabilities, currentMode: FujifilmSDK.Mode.stillC4)
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        let result = try await transport.write(
            SlotRecipe(name: "R", filmSimulation: .classicChrome, parameters: RecipeParameters()),
            to: 3,
            model: .xt4
        )
        XCTAssertEqual(Set(result.skippedEntryKeys), [.parameter(.grainRoughness), .parameter(.grainSize)])
        XCTAssertEqual(result.writtenEntryKeys.count, 14)
        let actions = await session.recordedActions()
        XCTAssertFalse(actions.contains { action in
            if case .prop(apiCode: FujifilmSDK.API.setGrainEffect, param: _, values: _) = action { return true }
            return false
        })
        await transport.disconnect()
    }

    func testWriteIgnoresCapabilityListWithoutModelDependentSetterCodes() async throws {
        // Some firmware lists only common API codes; in that case all planned
        // settings are attempted and any unsupported one is skipped on error.
        let session = MockFujifilmSession(
            capabilities: [0x1031, 0x1332, 0x137C],
            currentMode: FujifilmSDK.Mode.stillC4
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        let result = try await transport.write(
            SlotRecipe(name: "R", filmSimulation: .classicChrome, parameters: RecipeParameters()),
            to: 3,
            model: .xt4
        )
        XCTAssertTrue(result.skippedEntryKeys.isEmpty)
        XCTAssertEqual(result.writtenEntryKeys.count, 16)
        let actions = await session.recordedActions()
        XCTAssertEqual(actions.count, 14)
        await transport.disconnect()
    }

    func testWriteSkipsSettingWhenCameraReportsUnsupportedAPI() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        await session.setPropError(
            .callFailed(operation: "SetShadowing", apiCode: FujifilmSDK.API.setShadowing, errorCode: FujifilmSDKErrorCode.unsupported),
            for: FujifilmSDK.API.setShadowing
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        let result = try await transport.write(
            SlotRecipe(name: "R", filmSimulation: .classicChrome, parameters: RecipeParameters()),
            to: 3,
            model: .xt4
        )
        XCTAssertEqual(result.skippedEntryKeys, [.parameter(.colorChromeEffect)])
        XCTAssertEqual(result.writtenEntryKeys.count, 15)
        // Later commands are still executed after a skipped one.
        let actions = await session.recordedActions()
        XCTAssertEqual(actions.last, .prop(apiCode: 0x2304, param: 3, values: [0x0004, 3, -4]))
        await transport.disconnect()
    }

    func testWriteSkipsPlanEntriesWithoutAnSDKSetting() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()

        let result = try await transport.write(
            SlotRecipe(name: "Next", filmSimulation: .realaAce, parameters: RecipeParameters()),
            to: 3,
            model: .xt6
        )
        XCTAssertEqual(result.skippedEntryKeys, [.parameter(.areaOptimalDRange)])
        XCTAssertEqual(result.writtenEntryKeys.count, 16)
        await transport.disconnect()
    }

    func testWriteFailureDisconnectsCameraAndReportsLostConnection() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        await session.setPropError(
            .connectionLost(operation: "SetNoiseReduction"),
            for: FujifilmSDK.API.setNoiseReduction
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        // Keep the monitor loop from immediately reconnecting after the drop.
        await backend.setOpenError(.notInitialized)

        do {
            _ = try await transport.write(
                SlotRecipe(name: "R", filmSimulation: .classicChrome, parameters: RecipeParameters()),
                to: 3,
                model: .xt4
            )
            XCTFail("Expected write failure")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .writeFailed(L("error.cameraDisconnected")))
        }
        let closed = await session.isClosed()
        XCTAssertTrue(closed)
        let state = await transport.lastConnectionState
        XCTAssertEqual(state, .notConnected)
        await transport.disconnect()
    }

    // MARK: AppState integration

    @MainActor
    func testAppStateReportsSettingsSkippedByCamera() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FujiSDKAppState-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        let state = AppState(
            store: RecipeStore(directory: directory),
            transport: PartialWriteTransport(),
            autoConnect: false
        )
        XCTAssertTrue(state.usesDemoTransport)

        try await state.writeToSlot(3)
        XCTAssertEqual(
            state.transferStatus,
            "Wrote \"Classic Cuban Negative\" (2 settings) to C4. Skipped by camera: Clarity, WC (Warm–Cool)."
        )
        XCTAssertFalse(state.transferStatusIsError)
        XCTAssertEqual(state.slots[3].recipe?.name, "Classic Cuban Negative")
    }

    // MARK: Live SDK resources

    func testBundledFujifilmSDKLoadsInitializesAndDetects() async throws {
        guard Bundle.main.path(forResource: "XAPI", ofType: "bundle") != nil else {
            throw XCTSkip("Fujifilm SDK is not bundled in this build")
        }
        let backend = LiveFujifilmSDKBackend()
        try await backend.initialize()
        // SDK manual section 4.1.2.1: keep at least 3000 ms between
        // XSDK_Init() and XSDK_Detect() on Apple silicon running macOS 15.
        try await Task.sleep(for: .seconds(3))
        let cameras = try await backend.detectCameras()
        XCTAssertGreaterThanOrEqual(cameras.count, 0)
        await backend.shutdown()
    }
}
