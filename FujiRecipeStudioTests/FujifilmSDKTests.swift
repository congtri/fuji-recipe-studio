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
        case wbColorTemp(Int)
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
    var slotSettingsByMode: [Int: FujifilmSlotSettings] = [:]
    var defaultSlotSettings: FujifilmSlotSettings?
    var customSettingsBySlot: [Int: FujifilmCustomSetting] = [:]
    var customSettingError: FujifilmSDKError?
    var setCustomSettingError: FujifilmSDKError?
    private(set) var customSettingWrites: [(slot: Int, name: String, values: [Int])] = []
    var backupData = Data("FUJIFILMX-BACKUP0100X-T4-test-payload".utf8)
    var backupError: FujifilmSDKError?
    var supportedWBModes: [Int] = [0x0002, 0x0004, 0x0006, 0x8007]
    var supportedColorTemperatures: [Int] = Array(stride(from: 2500, through: 10000, by: 10))
    var whiteBalanceModesError: FujifilmSDKError?
    var colorTemperaturesError: FujifilmSDKError?
    var setColorTemperatureError: FujifilmSDKError?
    var colorTemperatureError: FujifilmSDKError?
    var wbColorTempValue: Int = 5600
    var colorTemperatureReadbackOverride: Int?
    private(set) var currentWBModeValue: Int?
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

    func setSlotSettings(_ settings: FujifilmSlotSettings, forMode mode: Int) {
        slotSettingsByMode[mode] = settings
    }

    func setDefaultSlotSettings(_ settings: FujifilmSlotSettings?) {
        defaultSlotSettings = settings
    }

    func setCustomSetting(_ setting: FujifilmCustomSetting, forSlot slot: Int) {
        customSettingsBySlot[slot] = setting
    }

    func setCustomSettingError(_ error: FujifilmSDKError?) {
        customSettingError = error
    }

    func setSetCustomSettingError(_ error: FujifilmSDKError?) {
        setCustomSettingError = error
    }

    func customSettingWriteCount() -> Int { customSettingWrites.count }

    func setBackupData(_ data: Data) {
        backupData = data
    }

    func setBackupError(_ error: FujifilmSDKError?) {
        backupError = error
    }

    func setSupportedWBModes(_ modes: [Int]) {
        supportedWBModes = modes
    }

    func setSupportedColorTemperatures(_ values: [Int]) {
        supportedColorTemperatures = values
    }

    func setWhiteBalanceModesError(_ error: FujifilmSDKError?) {
        whiteBalanceModesError = error
    }

    func setColorTemperaturesError(_ error: FujifilmSDKError?) {
        colorTemperaturesError = error
    }

    func setSetColorTemperatureError(_ error: FujifilmSDKError?) {
        setColorTemperatureError = error
    }

    func setColorTemperatureGetterError(_ error: FujifilmSDKError?) {
        colorTemperatureError = error
    }

    func setColorTemperatureReadbackOverride(_ value: Int?) {
        colorTemperatureReadbackOverride = value
    }

    func setWBModeError(_ error: FujifilmSDKError?) {
        wbModeError = error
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
        currentWBModeValue = value
        actions.append(.wbMode(value))
    }

    func setColorTemperature(_ kelvin: Int) async throws {
        if let setColorTemperatureError { throw setColorTemperatureError }
        wbColorTempValue = kelvin
        actions.append(.wbColorTemp(kelvin))
    }

    func whiteBalanceModes() async throws -> [Int] {
        if let whiteBalanceModesError { throw whiteBalanceModesError }
        return supportedWBModes
    }

    func whiteBalanceColorTemperatures() async throws -> [Int] {
        if let colorTemperaturesError { throw colorTemperaturesError }
        return supportedColorTemperatures
    }

    func colorTemperature() async throws -> Int {
        if let colorTemperatureError { throw colorTemperatureError }
        if let colorTemperatureReadbackOverride { return colorTemperatureReadbackOverride }
        return wbColorTempValue
    }

    func setProp(operation: String, apiCode: Int, param: Int, values: [Int]) async throws {
        if let error = propErrors[apiCode] { throw error }
        actions.append(.prop(apiCode: apiCode, param: param, values: values))
    }

    func close() async {
        closed = true
    }

    // MARK: Read-only getters

    private func currentReadSettings() throws -> FujifilmSlotSettings {
        if let settings = slotSettingsByMode[currentModeValue] { return settings }
        if let defaultSlotSettings { return defaultSlotSettings }
        throw FujifilmSDKError.callFailed(
            operation: "GetProp",
            apiCode: 0,
            errorCode: FujifilmSDKErrorCode.unsupported
        )
    }

    func dynamicRange() async throws -> Int {
        if let dynamicRangeError { throw dynamicRangeError }
        guard let value = try currentReadSettings().dynamicRangeCode else {
            throw FujifilmSDKError.callFailed(
                operation: "GetDynamicRange",
                apiCode: FujifilmSDK.API.getDynamicRange,
                errorCode: FujifilmSDKErrorCode.unsupported
            )
        }
        return value
    }

    func wbMode() async throws -> Int {
        if let wbModeError { throw wbModeError }
        if let currentWBModeValue { return currentWBModeValue }
        guard let value = try currentReadSettings().whiteBalanceCode else {
            throw FujifilmSDKError.callFailed(
                operation: "GetWBMode",
                apiCode: FujifilmSDK.API.getWBMode,
                errorCode: FujifilmSDKErrorCode.unsupported
            )
        }
        return value
    }

    func readPropValue(operation: String, apiCode: Int, param: Int) async throws -> Int {
        if let error = propErrors[apiCode] { throw error }
        let settings = try currentReadSettings()
        let value: Int?
        switch apiCode {
        case FujifilmSDK.API.getFilmSimulationMode: value = settings.filmSimulationCode
        case FujifilmSDK.API.getWideDynamicRange: value = settings.dRangePriorityCode
        case FujifilmSDK.API.getHighLightTone: value = settings.highlightCode
        case FujifilmSDK.API.getShadowTone: value = settings.shadowCode
        case FujifilmSDK.API.getColorMode: value = settings.colorCode
        case FujifilmSDK.API.getSharpness: value = settings.sharpnessCode
        case FujifilmSDK.API.getClarityMode: value = settings.clarityCode
        case FujifilmSDK.API.getNoiseReduction: value = settings.highISONRCode
        case FujifilmSDK.API.getShadowing: value = settings.colorChromeEffectCode
        case FujifilmSDK.API.getColorChromeBlue: value = settings.colorChromeFXBlueCode
        case FujifilmSDK.API.getGrainEffect: value = settings.grainEffectCode
        case FujifilmSDK.API.getSmoothSkinEffect: value = settings.smoothSkinCode
        default: value = nil
        }
        guard let value else {
            throw FujifilmSDKError.callFailed(
                operation: operation,
                apiCode: apiCode,
                errorCode: FujifilmSDKErrorCode.unsupported
            )
        }
        return value
    }

    func readPropPair(operation: String, apiCode: Int, param: Int) async throws -> (Int, Int) {
        if let error = propErrors[apiCode] { throw error }
        let settings = try currentReadSettings()
        guard apiCode == FujifilmSDK.API.getMonochromaticColor,
              let wc = settings.monochromaticWCCode,
              let mg = settings.monochromaticMGCode else {
            throw FujifilmSDKError.callFailed(
                operation: operation,
                apiCode: apiCode,
                errorCode: FujifilmSDKErrorCode.unsupported
            )
        }
        return (wc, mg)
    }

    func whiteBalanceTune(wbMode: Int) async throws -> (r: Int, b: Int) {
        let settings = try currentReadSettings()
        guard let r = settings.wbShiftR, let b = settings.wbShiftB else {
            throw FujifilmSDKError.callFailed(
                operation: "GetWhiteBalanceTune",
                apiCode: FujifilmSDK.API.getWhiteBalanceTune,
                errorCode: FujifilmSDKErrorCode.unsupported
            )
        }
        return (r, b)
    }

    func customSetting(slot: Int) async throws -> FujifilmCustomSetting {
        if let customSettingError { throw customSettingError }
        if let setting = customSettingsBySlot[slot] { return setting }
        throw FujifilmSDKError.callFailed(
            operation: "GetCustomSettingParameter",
            apiCode: 0x1389,
            errorCode: FujifilmSDKErrorCode.unsupported
        )
    }

    func setCustomSetting(slot: Int, name: String, values: [Int]) async throws -> [Int] {
        if let setCustomSettingError { throw setCustomSettingError }
        customSettingWrites.append((slot: slot, name: name, values: values))
        customSettingsBySlot[slot] = FujifilmCustomSetting(
            name: name,
            values: values.map { Optional($0) }
        )
        return [Int](repeating: 0, count: 23)
    }

    func backupSettings() async throws -> Data {
        if let backupError { throw backupError }
        return backupData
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

    func setInitializeError(_ error: FujifilmSDKError?) {
        initializeError = error
    }

    func setSession(_ session: MockFujifilmSession?) {
        self.session = session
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

    func readCameraInformation() async throws -> CameraInformation {
        CameraInformation(
            name: "X-T4",
            model: .xt4,
            series: "X Series",
            firmwareVersion: "1.42",
            serialNumber: "TEST",
            interfaceType: "USB"
        )
    }

    func backupAllSettings() async throws -> Data {
        StubCameraTransport.defaultBackupPayload
    }

    @discardableResult
    func write(_ recipe: SlotRecipe, to index: Int, model: CameraModel) async throws -> CameraWriteResult {
        CameraWriteResult(
            writtenEntryKeys: [.parameter(.filmSimulation), .parameter(.color)],
            skippedEntryKeys: [.parameter(.clarity), .parameter(.monochromaticWC)]
        )
    }
}

private actor WriteProgressRecorder {
    private var events: [CameraWriteProgress] = []
    func record(_ event: CameraWriteProgress) { events.append(event) }
    func recorded() -> [CameraWriteProgress] { events }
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
            (.shade, 0x8006), (.colorTemperature, 0x8007)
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

    func testDecodingValuesReadFromCamera() {
        let expectedFilms: [(Int, FilmSimulation)] = [
            (1, .provia), (2, .velvia), (3, .astia), (4, .proNegHi), (5, .proNegStd),
            (6, .monochrome), (7, .monochrome), (10, .monochrome), (11, .classicChrome),
            (12, .acros), (15, .acros), (16, .eternaCinema), (17, .classicNeg),
            (18, .eternaBleachBypass), (19, .nostalgicNeg), (20, .realaAce)
        ]
        for (code, film) in expectedFilms {
            XCTAssertEqual(FujifilmSDKMapping.filmSimulation(fromCode: code), film, "film code \(code)")
        }
        XCTAssertNil(FujifilmSDKMapping.filmSimulation(fromCode: 0x8000))

        let expectedWB: [(Int, WhiteBalance)] = [
            (0x0002, .auto), (0x8020, .autoWhitePriority), (0x8021, .autoAmbiancePriority),
            (0x0004, .daylight), (0x0006, .incandescent), (0x0008, .underwater),
            (0x8001, .fluorescent1), (0x8002, .fluorescent2), (0x8003, .fluorescent3), (0x8006, .shade),
            (0x8007, .colorTemperature)
        ]
        for (code, wb) in expectedWB {
            XCTAssertEqual(FujifilmSDKMapping.whiteBalance(fromCode: code), wb, "WB code \(code)")
        }
        XCTAssertNil(FujifilmSDKMapping.whiteBalance(fromCode: 0x8008))

        XCTAssertEqual(FujifilmSDKMapping.dynamicRange(fromCode: 0xFFFF), .auto)
        XCTAssertEqual(FujifilmSDKMapping.dynamicRange(fromCode: 100), .dr100)
        XCTAssertEqual(FujifilmSDKMapping.dynamicRange(fromCode: 200), .dr200)
        XCTAssertEqual(FujifilmSDKMapping.dynamicRange(fromCode: 400), .dr400)
        XCTAssertEqual(FujifilmSDKMapping.dRangePriority(fromCode: 0), .off)
        XCTAssertEqual(FujifilmSDKMapping.dRangePriority(fromCode: 1), .weak)
        XCTAssertEqual(FujifilmSDKMapping.dRangePriority(fromCode: 2), .strong)
        XCTAssertEqual(FujifilmSDKMapping.dRangePriority(fromCode: 0x8000), .auto)

        XCTAssertEqual(FujifilmSDKMapping.highlightShadowValue(fromCode: -20), -2)
        XCTAssertEqual(FujifilmSDKMapping.highlightShadowValue(fromCode: 15), 1.5)
        XCTAssertEqual(FujifilmSDKMapping.highlightShadowValue(fromCode: 40), 4)
        XCTAssertEqual(FujifilmSDKMapping.scaledIntValue(fromCode: 40), 4)
        XCTAssertEqual(FujifilmSDKMapping.scaledIntValue(fromCode: -40), -4)

        let expectedNR: [Int: Int] = [
            0x5000: 4, 0x6000: 3, 0x0000: 2, 0x1000: 1, 0x2000: 0,
            0x3000: -1, 0x4000: -2, 0x7000: -3, 0x8000: -4
        ]
        for (code, value) in expectedNR {
            XCTAssertEqual(FujifilmSDKMapping.highISONR(fromCode: code), value, "NR code \(code)")
        }

        XCTAssertEqual(FujifilmSDKMapping.strength(fromCode: 1), .off)
        XCTAssertEqual(FujifilmSDKMapping.strength(fromCode: 2), .weak)
        XCTAssertEqual(FujifilmSDKMapping.strength(fromCode: 3), .strong)
        XCTAssertNil(FujifilmSDKMapping.strength(fromCode: 9))

        XCTAssertEqual(FujifilmSDKMapping.grainEffect(fromCode: 1)?.roughness, .off)
        XCTAssertEqual(FujifilmSDKMapping.grainEffect(fromCode: 1)?.size, .small)
        XCTAssertEqual(FujifilmSDKMapping.grainEffect(fromCode: 4)?.roughness, .weak)
        XCTAssertEqual(FujifilmSDKMapping.grainEffect(fromCode: 4)?.size, .large)
        XCTAssertEqual(FujifilmSDKMapping.grainEffect(fromCode: 5)?.roughness, .strong)
        XCTAssertEqual(FujifilmSDKMapping.grainEffect(fromCode: 5)?.size, .large)
        XCTAssertEqual(FujifilmSDKMapping.grainEffect(fromCode: 7)?.roughness, .off)
        XCTAssertEqual(FujifilmSDKMapping.grainEffect(fromCode: 7)?.size, .large)
        XCTAssertNil(FujifilmSDKMapping.grainEffect(fromCode: 99))
    }

    func testSlotSettingsDecodeIntoRecipe() {
        let settings = FujifilmSlotSettings(
            filmSimulationCode: 17,
            whiteBalanceCode: 0x0002,
            wbShiftR: 4,
            wbShiftB: -5,
            dynamicRangeCode: 400,
            dRangePriorityCode: 0,
            highlightCode: -20,
            shadowCode: 10,
            colorCode: 40,
            sharpnessCode: 0,
            clarityCode: -40,
            highISONRCode: 0x8000,
            monochromaticWCCode: 0,
            monochromaticMGCode: 0,
            colorChromeEffectCode: 3,
            colorChromeFXBlueCode: 3,
            grainEffectCode: 5,
            smoothSkinCode: 1
        )
        let recipe = settings.makeSlotRecipe(name: "Camera C1", writtenAt: Date(timeIntervalSince1970: 100))
        XCTAssertEqual(recipe.name, "Camera C1")
        XCTAssertEqual(recipe.filmSimulation, .classicNeg)
        XCTAssertEqual(recipe.writtenAt, Date(timeIntervalSince1970: 100))
        XCTAssertEqual(recipe.parameters.whiteBalance, .auto)
        XCTAssertEqual(recipe.parameters.wbShiftR, 4)
        XCTAssertEqual(recipe.parameters.wbShiftB, -5)
        XCTAssertEqual(recipe.parameters.dynamicRange, .dr400)
        XCTAssertEqual(recipe.parameters.dRangePriority, .off)
        XCTAssertEqual(recipe.parameters.highlight, -2)
        XCTAssertEqual(recipe.parameters.shadow, 1)
        XCTAssertEqual(recipe.parameters.color, 4)
        XCTAssertEqual(recipe.parameters.sharpness, 0)
        XCTAssertEqual(recipe.parameters.clarity, -4)
        XCTAssertEqual(recipe.parameters.highISONR, -4)
        XCTAssertEqual(recipe.parameters.monochromaticWC, 0)
        XCTAssertEqual(recipe.parameters.monochromaticMG, 0)
        XCTAssertEqual(recipe.parameters.colorChromeEffect, .strong)
        XCTAssertEqual(recipe.parameters.colorChromeFXBlue, .strong)
        XCTAssertEqual(recipe.parameters.grainRoughness, .strong)
        XCTAssertEqual(recipe.parameters.grainSize, .large)
        XCTAssertEqual(recipe.parameters.smoothSkin, .off)

        // Missing/unsupported fields fall back safely instead of failing the slot.
        let partial = FujifilmSlotSettings(
            filmSimulationCode: 11,
            whiteBalanceCode: 0x0004,
            wbShiftR: 2,
            wbShiftB: -3,
            dynamicRangeCode: 200,
            highlightCode: -15,
            shadowCode: 0,
            colorCode: 10,
            sharpnessCode: -20,
            highISONRCode: 0x8000,
            colorChromeEffectCode: 2,
            colorChromeFXBlueCode: 2,
            grainEffectCode: 2
        )
        let partialRecipe = partial.makeSlotRecipe(name: "Camera C2")
        XCTAssertEqual(partialRecipe.filmSimulation, .classicChrome)
        XCTAssertEqual(partialRecipe.parameters.whiteBalance, .daylight)
        XCTAssertEqual(partialRecipe.parameters.highlight, -1.5)
        XCTAssertEqual(partialRecipe.parameters.clarity, 0, "Missing optional getter keeps the neutral default")
        XCTAssertEqual(partialRecipe.parameters.grainRoughness, .weak)
        XCTAssertEqual(partialRecipe.parameters.grainSize, .small)
    }

    func testSlotSettingsColorTemperatureDecodesKelvin() {
        let settings = FujifilmSlotSettings(
            filmSimulationCode: 17,
            whiteBalanceCode: 0x8007,
            whiteBalanceKelvin: 6300
        )
        let recipe = settings.makeSlotRecipe(name: "Kelvin Slot")
        XCTAssertEqual(recipe.parameters.whiteBalance, .colorTemperature)
        XCTAssertEqual(recipe.parameters.whiteBalanceKelvin, 6300)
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
        let recipe = Recipe(name: "Coastal Walk")
        let plan = try RecipeWriter.plan(for: recipe, generation: .gen4)
        let commands = FujifilmSDKPlanner.commands(for: plan)

        XCTAssertEqual(plan.entries.count, 16)
        XCTAssertTrue(FujifilmSDKPlanner.uncoveredEntryKeys(for: plan).isEmpty)

        // A new recipe is neutral: PROVIA, Auto options, 0 adjustments and Off effects.
        let expectedActions: [FujifilmWriteCommand.Action] = [
            .setFilmSimulation(1),
            .setWhiteBalance(2),
            .setDynamicRange(0xFFFF),
            .setDRangePriority(0),
            .setHighlight(0),
            .setShadow(0),
            .setColor(0),
            .setSharpness(0),
            .setClarity(0),
            .setHighISONR(0x2000),
            .setColorChromeEffect(1),
            .setColorChromeFXBlue(1),
            .setGrainEffect(1),
            .setWhiteBalanceTune(wbMode: 2, r: 0, b: 0)
        ]
        XCTAssertEqual(commands.map(\.action), expectedActions)

        // Grain covers two plan entries even though it is a single SDK call.
        let grain = try XCTUnwrap(commands.first(where: { $0.action == .setGrainEffect(1) }))
        XCTAssertEqual(grain.entryKeys, [.parameter(.grainRoughness), .parameter(.grainSize)])

        // Every plan entry is covered exactly once.
        let covered = commands.flatMap(\.entryKeys)
        XCTAssertEqual(covered.count, plan.entries.count)
        XCTAssertEqual(Set(covered), Set(plan.entries.map(\.key)))
    }

    func testPlannerForGen3OmitsGen4FeaturesAndKeepsGrainRoughnessOnly() throws {
        var parameters = RecipeParameters()
        parameters.grainRoughness = .weak
        let recipe = Recipe(name: "Coastal Walk", filmSimulation: .classicChrome, parameters: parameters, cameraModel: .xt3)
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
            pollInterval: .seconds(60),
            slotReadSettleDelay: .zero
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

    // MARK: Reading C1–C7 from the camera

    func testReadSlotsReadsEveryCustomSlotAndRestoresOriginalMode() async throws {
        let session = MockFujifilmSession(
            capabilities: Self.allSetterAPIs,
            currentMode: FujifilmSDK.Mode.stillC0
        )
        let slot1 = FujifilmSlotSettings(
            filmSimulationCode: 17,
            whiteBalanceCode: 0x0002,
            wbShiftR: 4,
            wbShiftB: -5,
            dynamicRangeCode: 400,
            dRangePriorityCode: 0,
            highlightCode: -20,
            shadowCode: 10,
            colorCode: 40,
            sharpnessCode: 0,
            clarityCode: -40,
            highISONRCode: 0x8000,
            monochromaticWCCode: 0,
            monochromaticMGCode: 0,
            colorChromeEffectCode: 3,
            colorChromeFXBlueCode: 3,
            grainEffectCode: 5,
            smoothSkinCode: 1
        )
        let slot7 = FujifilmSlotSettings(
            filmSimulationCode: 3,
            whiteBalanceCode: 0x0002,
            wbShiftR: 2,
            wbShiftB: -2,
            dynamicRangeCode: 400,
            dRangePriorityCode: 0,
            highlightCode: -20,
            shadowCode: 10,
            colorCode: 10,
            sharpnessCode: -20,
            clarityCode: -40,
            highISONRCode: 0x8000,
            monochromaticWCCode: 0,
            monochromaticMGCode: 0,
            colorChromeEffectCode: 3,
            colorChromeFXBlueCode: 2,
            grainEffectCode: 5,
            smoothSkinCode: 1
        )
        await session.setDefaultSlotSettings(FujifilmSlotSettings(filmSimulationCode: 11, whiteBalanceCode: 0x0002, wbShiftR: 0, wbShiftB: 0))
        await session.setSlotSettings(slot1, forMode: FujifilmSDK.Mode.stillC1)
        await session.setSlotSettings(slot7, forMode: FujifilmSDK.Mode.stillC7)

        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .seconds(60),
            slotReadSettleDelay: .zero
        )
        try await transport.connect()
        await session.resetActions()

        let slots = try await transport.readSlots()
        XCTAssertEqual(slots.count, 7)
        XCTAssertEqual(slots.map(\.index), Array(0..<7))
        XCTAssertEqual(slots.map { $0.recipe?.name }, (1...7).map { LF("transfer.cameraSlotName", $0) })

        let first = try XCTUnwrap(slots[0].recipe)
        XCTAssertEqual(first.filmSimulation, .classicNeg)
        XCTAssertEqual(first.parameters.whiteBalance, .auto)
        XCTAssertEqual(first.parameters.wbShiftR, 4)
        XCTAssertEqual(first.parameters.wbShiftB, -5)
        XCTAssertEqual(first.parameters.dynamicRange, .dr400)
        XCTAssertEqual(first.parameters.dRangePriority, .off)
        XCTAssertEqual(first.parameters.highlight, -2)
        XCTAssertEqual(first.parameters.shadow, 1)
        XCTAssertEqual(first.parameters.color, 4)
        XCTAssertEqual(first.parameters.sharpness, 0)
        XCTAssertEqual(first.parameters.clarity, -4)
        XCTAssertEqual(first.parameters.highISONR, -4)
        XCTAssertEqual(first.parameters.colorChromeEffect, .strong)
        XCTAssertEqual(first.parameters.colorChromeFXBlue, .strong)
        XCTAssertEqual(first.parameters.grainRoughness, .strong)
        XCTAssertEqual(first.parameters.grainSize, .large)
        XCTAssertEqual(first.parameters.smoothSkin, .off)

        let seventh = try XCTUnwrap(slots[6].recipe)
        XCTAssertEqual(seventh.filmSimulation, .astia)
        XCTAssertEqual(seventh.parameters.whiteBalance, .auto)
        XCTAssertEqual(seventh.parameters.wbShiftR, 2)
        XCTAssertEqual(seventh.parameters.wbShiftB, -2)
        XCTAssertEqual(seventh.parameters.color, 1)
        XCTAssertEqual(seventh.parameters.sharpness, -2)
        XCTAssertEqual(seventh.parameters.colorChromeFXBlue, .weak)

        // Only mode selection happens: C1..C7, then the original mode restored.
        let actions = await session.recordedActions()
        XCTAssertEqual(actions, [
            .mode(FujifilmSDK.Mode.stillC1),
            .mode(FujifilmSDK.Mode.stillC2),
            .mode(FujifilmSDK.Mode.stillC3),
            .mode(FujifilmSDK.Mode.stillC4),
            .mode(FujifilmSDK.Mode.stillC5),
            .mode(FujifilmSDK.Mode.stillC6),
            .mode(FujifilmSDK.Mode.stillC7),
            .mode(FujifilmSDK.Mode.stillC0)
        ])
        let currentMode = await session.currentModeValue
        XCTAssertEqual(currentMode, FujifilmSDK.Mode.stillC0, "Original camera mode is restored")

        await transport.disconnect()
    }

    func testReadSlotsToleratesUnsupportedOptionalGetters() async throws {
        let session = MockFujifilmSession(currentMode: FujifilmSDK.Mode.stillC2)
        // Only the film simulation and white balance are exposed; every other
        // getter is rejected as unsupported and must not fail the read.
        await session.setDefaultSlotSettings(FujifilmSlotSettings(
            filmSimulationCode: 2,
            whiteBalanceCode: 0x0004,
            wbShiftR: 1,
            wbShiftB: -1
        ))
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .seconds(60),
            slotReadSettleDelay: .zero
        )
        try await transport.connect()

        let slots = try await transport.readSlots()
        XCTAssertEqual(slots.count, 7)
        let recipe = try XCTUnwrap(slots[0].recipe)
        XCTAssertEqual(recipe.filmSimulation, .velvia)
        XCTAssertEqual(recipe.parameters.whiteBalance, .daylight)
        XCTAssertEqual(recipe.parameters.wbShiftR, 1)
        XCTAssertEqual(recipe.parameters.wbShiftB, -1)
        let currentMode = await session.currentModeValue
        XCTAssertEqual(currentMode, FujifilmSDK.Mode.stillC2)

        await transport.disconnect()
    }

    func testReadSlotsRequiresConnection() async {
        let backend = MockFujifilmBackend()
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .seconds(60),
            slotReadSettleDelay: .zero
        )
        do {
            _ = try await transport.readSlots()
            XCTFail("Expected notConnected")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .notConnected)
        }
    }

    func testReadSlotsReportsUnsupportedWhenCameraCannotReportMode() async throws {
        // The X-T4 rejects XSDK_GetMode and XSDK_SetMode with UNSUPPORTED.
        // Reading must stop before any mode or setting call is attempted.
        let session = MockFujifilmSession(currentMode: FujifilmSDK.Mode.stillC0)
        await session.setCurrentModeError(FujifilmSDKError.callFailed(
            operation: "XSDK_GetMode",
            apiCode: FujifilmSDK.API.getMode,
            errorCode: FujifilmSDKErrorCode.unsupported
        ))
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .seconds(60),
            slotReadSettleDelay: .zero
        )
        try await transport.connect()
        await session.resetActions()

        do {
            _ = try await transport.readSlots()
            XCTFail("Expected slotReadUnsupported")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .slotReadUnsupported)
        }

        let actions = await session.recordedActions()
        XCTAssertTrue(actions.isEmpty, "No camera mode or setting change may be attempted")
        let state = await transport.lastConnectionState
        XCTAssertEqual(state, .connected(model: .xt4))
        await transport.disconnect()
    }

    func testReadSlotsReportsUnsupportedWhenCameraRejectsSlotSelection() async throws {
        let session = MockFujifilmSession(currentMode: FujifilmSDK.Mode.stillC0)
        await session.setSetModeError(
            FujifilmSDKError.callFailed(
                operation: "XSDK_SetMode",
                apiCode: FujifilmSDK.API.setMode,
                errorCode: FujifilmSDKErrorCode.unsupported
            ),
            modeAfter: nil
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .seconds(60),
            slotReadSettleDelay: .zero
        )
        try await transport.connect()
        await session.resetActions()

        do {
            _ = try await transport.readSlots()
            XCTFail("Expected slotReadUnsupported")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .slotReadUnsupported)
        }

        let actions = await session.recordedActions()
        XCTAssertTrue(actions.isEmpty, "No setting setter may run during a failed read")
        let mode = await session.currentModeValue
        XCTAssertEqual(mode, FujifilmSDK.Mode.stillC0)
        await transport.disconnect()
    }

    func testReadSlotsUsesStoredCustomSettingsWhenModesAreUnavailable() async throws {
        // USB RAW CONV./BACKUP RESTORE mode (X-T4): GetMode/SetMode are
        // unsupported, but XSDK_GetCustomSettingParameter returns each stored
        // slot including its camera name.
        let session = MockFujifilmSession(currentMode: FujifilmSDK.Mode.stillC0)
        await session.setCurrentModeError(FujifilmSDKError.callFailed(
            operation: "XSDK_GetMode",
            apiCode: FujifilmSDK.API.getMode,
            errorCode: FujifilmSDKErrorCode.unsupported
        ))

        var values = [Int?](repeating: nil, count: FujifilmSDK.CustomSetting.propertyCount)
        func set(_ code: Int, _ value: Int) {
            values[code - FujifilmSDK.CustomSetting.firstPropertyCode] = value
        }
        set(FujifilmSDK.CustomSetting.dynamicRange, 400)
        set(FujifilmSDK.CustomSetting.dRangePriority, 0)
        set(FujifilmSDK.CustomSetting.filmSimulation, 17)
        set(FujifilmSDK.CustomSetting.grainEffect, 0x0006) // Off / Small read-back code
        set(FujifilmSDK.CustomSetting.colorChromeEffect, 3)
        set(FujifilmSDK.CustomSetting.colorChromeFXBlue, 2)
        set(FujifilmSDK.CustomSetting.whiteBalance, 0x0004)
        set(FujifilmSDK.CustomSetting.wbShiftR, 4)
        set(FujifilmSDK.CustomSetting.wbShiftB, -5)
        set(FujifilmSDK.CustomSetting.highlight, -20)
        set(FujifilmSDK.CustomSetting.shadow, 10)
        set(FujifilmSDK.CustomSetting.color, 20)
        set(FujifilmSDK.CustomSetting.sharpness, 0)
        set(FujifilmSDK.CustomSetting.highISONR, 0x8000)
        set(FujifilmSDK.CustomSetting.clarity, -40)
        // Smooth Skin (0xD198) stays nil: X-T4 rejects that property.

        await session.setCustomSetting(FujifilmCustomSetting(name: "My Recipe", values: values), forSlot: 1)
        await session.setCustomSetting(FujifilmCustomSetting(name: "", values: values), forSlot: 2)
        for slot in 3...7 {
            await session.setCustomSetting(FujifilmCustomSetting(name: "Stored C\(slot)", values: values), forSlot: slot)
        }

        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .seconds(60),
            slotReadSettleDelay: .zero
        )
        try await transport.connect()
        await session.resetActions()

        let slots = try await transport.readSlots()
        XCTAssertEqual(slots.count, 7)
        XCTAssertEqual(slots.map(\.index), Array(0..<7))
        XCTAssertEqual(slots[0].recipe?.name, "My Recipe")
        XCTAssertEqual(slots[1].recipe?.name, LF("transfer.cameraSlotName", 2))
        XCTAssertEqual(slots.map { $0.recipe?.name }, ["My Recipe", LF("transfer.cameraSlotName", 2), "Stored C3", "Stored C4", "Stored C5", "Stored C6", "Stored C7"])

        let first = try XCTUnwrap(slots[0].recipe)
        XCTAssertEqual(first.filmSimulation, .classicNeg)
        XCTAssertEqual(first.parameters.whiteBalance, .daylight)
        XCTAssertEqual(first.parameters.wbShiftR, 4)
        XCTAssertEqual(first.parameters.wbShiftB, -5)
        XCTAssertEqual(first.parameters.dynamicRange, .dr400)
        XCTAssertEqual(first.parameters.dRangePriority, .off)
        XCTAssertEqual(first.parameters.highlight, -2)
        XCTAssertEqual(first.parameters.shadow, 1)
        XCTAssertEqual(first.parameters.color, 2)
        XCTAssertEqual(first.parameters.sharpness, 0)
        XCTAssertEqual(first.parameters.clarity, -4)
        XCTAssertEqual(first.parameters.highISONR, -4)
        XCTAssertEqual(first.parameters.grainRoughness, .off)
        XCTAssertEqual(first.parameters.grainSize, .small)
        XCTAssertEqual(first.parameters.colorChromeEffect, .strong)
        XCTAssertEqual(first.parameters.colorChromeFXBlue, .weak)
        XCTAssertEqual(first.parameters.smoothSkin, .off)

        let actions = await session.recordedActions()
        XCTAssertTrue(actions.isEmpty, "Stored-slot read must not switch modes or write settings")
        let state = await transport.lastConnectionState
        XCTAssertEqual(state, .connected(model: .xt4))
        await transport.disconnect()
    }

    func testWriteStoredSlotUsesCustomSettingAPIWhenModesAreUnavailable() async throws {
        let session = MockFujifilmSession(currentMode: FujifilmSDK.Mode.stillC0)
        await session.setCurrentModeError(FujifilmSDKError.callFailed(
            operation: "XSDK_GetMode",
            apiCode: FujifilmSDK.API.getMode,
            errorCode: FujifilmSDKErrorCode.unsupported
        ))
        let base = FujifilmSDK.CustomSetting.firstPropertyCode
        var existing = [Int?](repeating: 0, count: FujifilmSDK.CustomSetting.propertyCount)
        existing[FujifilmSDK.CustomSetting.filmSimulation - base] = 7
        existing[FujifilmSDK.CustomSetting.dynamicRange - base] = 200
        for slot in 1...7 {
            await session.setCustomSetting(FujifilmCustomSetting(name: "Slot \(slot)", values: existing), forSlot: slot)
        }

        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .seconds(60),
            slotReadSettleDelay: .zero
        )
        try await transport.connect()
        await session.resetActions()

        var parameters = RecipeParameters()
        parameters.whiteBalance = .auto
        parameters.wbShiftR = 4
        parameters.wbShiftB = -5
        parameters.dynamicRange = .dr400
        parameters.dRangePriority = .off
        parameters.highlight = -2
        parameters.shadow = 1
        parameters.color = 4
        parameters.sharpness = 0
        parameters.clarity = -4
        parameters.highISONR = -4
        parameters.colorChromeEffect = .strong
        parameters.colorChromeFXBlue = .strong
        parameters.grainRoughness = .strong
        parameters.grainSize = .large
        parameters.smoothSkin = .off
        let recipe = SlotRecipe(
            name: "Classic Cuban Negative",
            filmSimulation: .classicNeg,
            parameters: parameters
        )
        let plan = try RecipeWriter.plan(
            parameters: recipe.parameters,
            filmSimulation: recipe.filmSimulation,
            generation: .gen4
        )

        let result = try await transport.write(recipe, to: 6, model: .xt4) // C7
        XCTAssertEqual(Set(result.writtenEntryKeys), Set(plan.entries.map(\.key)))
        XCTAssertTrue(result.skippedEntryKeys.isEmpty)

        let actions = await session.recordedActions()
        XCTAssertTrue(actions.isEmpty, "Stored-slot write must not use mode or picker setters")
        let writes = await session.customSettingWriteCount()
        XCTAssertEqual(writes, 1)

        let settingsBySlot = await session.customSettingsBySlot
        let c7 = try XCTUnwrap(settingsBySlot[7])
        XCTAssertEqual(c7.name, "Classic Cuban Negative")
        func raw(_ code: Int) -> Int? { c7.values[code - base] }
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.filmSimulation), 17)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.whiteBalance), 0x0002)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.wbShiftR), 4)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.wbShiftB), -5)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.dynamicRange), 400)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.highlight), -20)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.shadow), 10)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.color), 40)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.sharpness), 0)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.clarity), -40)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.highISONR), 0x8000)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.colorChromeEffect), 3)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.colorChromeFXBlue), 3)
        XCTAssertEqual(raw(FujifilmSDK.CustomSetting.grainEffect), 5)

        // Only C7 changed; C1–C6 keep their stored name and values.
        for slot in 1...6 {
            let untouched = try XCTUnwrap(settingsBySlot[slot])
            XCTAssertEqual(untouched.name, "Slot \(slot)")
            XCTAssertEqual(untouched.values, existing)
        }
        let state = await transport.lastConnectionState
        XCTAssertEqual(state, .connected(model: .xt4))
        await transport.disconnect()
    }

    func testManualRetryConnectsAfterInitialFailure() async throws {
        let backend = MockFujifilmBackend(initializeError: .libraryUnavailable)
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .seconds(60),
            slotReadSettleDelay: .zero
        )
        try await transport.connect()
        guard case .failed = await transport.lastConnectionState else {
            return XCTFail("Expected initial failure")
        }

        await backend.setInitializeError(nil)
        let session = MockFujifilmSession()
        await backend.setSession(session)
        try await transport.connect()
        let state = await transport.lastConnectionState
        XCTAssertEqual(state, .connected(model: .xt4))
        await transport.disconnect()
    }

    func testReadSlotsReadsColorTemperatureKelvinForColorTempSlot() async throws {
        let session = MockFujifilmSession()
        let settings = FujifilmSlotSettings(
            filmSimulationCode: 17,
            whiteBalanceCode: 0x8007,
            wbShiftR: 0,
            wbShiftB: 0
        )
        await session.setDefaultSlotSettings(settings)
        _ = try await session.setColorTemperature(6300)
        await session.resetActions()
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .seconds(60),
            slotReadSettleDelay: .zero
        )
        try await transport.connect()
        let slots = try await transport.readSlots()
        XCTAssertEqual(slots.count, 7)
        XCTAssertEqual(slots[0].recipe?.parameters.whiteBalance, .colorTemperature)
        XCTAssertEqual(slots[0].recipe?.parameters.whiteBalanceKelvin, 6300)
        await transport.disconnect()
    }

    // MARK: Camera information

    func testReadCameraInformationRequiresConnection() async {
        let backend = MockFujifilmBackend()
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        do {
            _ = try await transport.readCameraInformation()
            XCTFail("Expected notConnected")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .notConnected)
        }
    }

    func testReadCameraInformationReportsIdentitySeriesAndFirmware() async throws {
        let session = MockFujifilmSession(
            info: FujifilmDeviceInfo(product: "X-T4", firmware: "2.12", serialNumber: "SN0001", interfaceType: "USB")
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .seconds(60),
            slotReadSettleDelay: .zero
        )
        try await transport.connect()

        let info = try await transport.readCameraInformation()
        XCTAssertEqual(info.name, "X-T4")
        XCTAssertEqual(info.model, .xt4)
        XCTAssertEqual(info.series, "X Series")
        XCTAssertEqual(info.firmwareVersion, "2.12")
        XCTAssertEqual(info.serialNumber, "SN0001")
        XCTAssertEqual(info.interfaceType, "USB")
        await transport.disconnect()
    }

    func testCameraModelSeriesNames() {
        XCTAssertEqual(CameraModel.xt4.seriesName, "X Series")
        XCTAssertEqual(CameraModel.xh2s.seriesName, "X Series")
        XCTAssertEqual(CameraModel.gfx100ii.seriesName, "GFX Series")
        XCTAssertEqual(CameraModel.gfx50s.seriesName, "GFX Series")
    }

    // MARK: Complete camera settings backup

    func testBackupAllSettingsRequiresConnection() async {
        let backend = MockFujifilmBackend()
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        do {
            _ = try await transport.backupAllSettings()
            XCTFail("Expected notConnected")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .notConnected)
        }
    }

    func testBackupAllSettingsReturnsCameraDataWithoutSettingActions() async throws {
        let session = MockFujifilmSession()
        let payload = Data("FUJIFILMX-BACKUP0100X-T4-backup-bytes".utf8)
        await session.setBackupData(payload)
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(
            backend: backend,
            initialDetectionDelay: .zero,
            pollInterval: .seconds(60),
            slotReadSettleDelay: .zero
        )
        try await transport.connect()
        await session.resetActions()

        let data = try await transport.backupAllSettings()
        XCTAssertEqual(data, payload)
        let actions = await session.recordedActions()
        XCTAssertTrue(actions.isEmpty, "Backup must not change camera settings or mode")
        await transport.disconnect()
    }

    func testBackupAllSettingsReportsCameraFailure() async throws {
        let session = MockFujifilmSession()
        await session.setBackupError(.callFailed(
            operation: "GetBackupSettings",
            apiCode: FujifilmSDK.API.getBackupSettings,
            errorCode: FujifilmSDKErrorCode.unsupported
        ))
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()

        do {
            _ = try await transport.backupAllSettings()
            XCTFail("Expected backupFailed")
        } catch let error as CameraTransportError {
            guard case .backupFailed(let message) = error else {
                return XCTFail("Expected backupFailed, got \(error)")
            }
            XCTAssertTrue(message.contains("GetBackupSettings"))
        }
        let state = await transport.lastConnectionState
        XCTAssertEqual(state, .connected(model: .xt4))
        await transport.disconnect()
    }

    func testBackupAllSettingsDropsSessionWhenConnectionIsLost() async throws {
        let session = MockFujifilmSession()
        await session.setBackupError(.connectionLost(operation: "GetBackupSettings"))
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()

        do {
            _ = try await transport.backupAllSettings()
            XCTFail("Expected backupFailed")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .backupFailed(L("error.cameraDisconnected")))
        }
        let state = await transport.lastConnectionState
        XCTAssertEqual(state, .notConnected)
        let closed = await session.isClosed()
        XCTAssertTrue(closed)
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
            .wbMode(2),
            .dynamicRange(0xFFFF),
            .prop(apiCode: 0x2156, param: 1, values: [0]),
            .prop(apiCode: 0x2141, param: 1, values: [0]),
            .prop(apiCode: 0x2143, param: 1, values: [0]),
            .prop(apiCode: 0x2105, param: 1, values: [0]),
            .prop(apiCode: 0x2103, param: 1, values: [0]),
            .prop(apiCode: 0x216C, param: 1, values: [0]),
            .prop(apiCode: 0x2131, param: 1, values: [0x2000]),
            .prop(apiCode: 0x2154, param: 1, values: [1]),
            .prop(apiCode: 0x2168, param: 1, values: [1]),
            .prop(apiCode: 0x2152, param: 1, values: [1]),
            .prop(apiCode: 0x2304, param: 3, values: [2, 0, 0])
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
        XCTAssertEqual(actions.last, .prop(apiCode: 0x2304, param: 3, values: [2, 0, 0]))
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

    // MARK: Color Temperature (Kelvin)

    func testReadColorTemperatureCapabilitiesReportsCameraValues() async throws {
        let session = MockFujifilmSession()
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))

        do {
            _ = try await transport.readColorTemperatureCapabilities()
            XCTFail("Expected notConnected")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .notConnected)
        }

        await session.setSupportedWBModes([0x0004, 0x8007])
        await session.setSupportedColorTemperatures([3200, 5600, 6300])
        try await transport.connect()
        let capabilities = try await transport.readColorTemperatureCapabilities()
        XCTAssertTrue(capabilities.isSupported)
        XCTAssertEqual(capabilities.supportedValues, [3200, 5600, 6300])

        // Missing Color Temperature in CapWBMode means unsupported even if a
        // temperature list was returned.
        await session.setSupportedWBModes([0x0004])
        let modeUnsupported = try await transport.readColorTemperatureCapabilities()
        XCTAssertFalse(modeUnsupported.isSupported)

        // An SDK capability getter that is unavailable also reports unsupported.
        await session.setSupportedWBModes([0x0004, 0x8007])
        await session.setColorTemperaturesError(
            .callFailed(operation: "CapWBColorTemp", apiCode: FujifilmSDK.API.capWBColorTemp, errorCode: FujifilmSDKErrorCode.unsupported)
        )
        let queryUnsupported = try await transport.readColorTemperatureCapabilities()
        XCTAssertFalse(queryUnsupported.isSupported)
        await transport.disconnect()
    }

    func testWriteColorTemperatureSetsModeThenKelvinAndVerifies() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        await session.setSupportedWBModes([0x0004, 0x8007])
        await session.setSupportedColorTemperatures([2500, 5600, 6300])
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        var parameters = RecipeParameters()
        parameters.whiteBalance = .colorTemperature
        parameters.whiteBalanceKelvin = 5600
        let recipe = SlotRecipe(name: "Kelvin", filmSimulation: .classicChrome, parameters: parameters)
        let recorder = WriteProgressRecorder()
        let result = try await transport.write(recipe, to: 3, model: .xt4) { event in
            await recorder.record(event)
        }

        XCTAssertEqual(result.kelvinVerification, .verified(requested: 5600, actual: 5600))
        XCTAssertTrue(result.writtenEntryKeys.contains(.parameter(.whiteBalanceKelvin)))
        XCTAssertTrue(result.skippedEntryKeys.isEmpty)

        let actions = await session.recordedActions()
        let wbIndex = try XCTUnwrap(actions.firstIndex(of: .wbMode(0x8007)))
        let kelvinIndex = try XCTUnwrap(actions.firstIndex(of: .wbColorTemp(5600)))
        XCTAssertLessThan(wbIndex, kelvinIndex, "White Balance mode must be selected before Kelvin is written")
        XCTAssertEqual(actions.last, .prop(apiCode: 0x2304, param: 3, values: [0x8007, 0, 0]))

        let progress = await recorder.recorded()
        XCTAssertEqual(progress, [
            .preparing,
            .writingWhiteBalanceMode,
            .writingColorTemperature(5600),
            .verifyingColorTemperature(5600)
        ])
        await transport.disconnect()
    }

    func testWriteNonColorTemperatureDoesNotWriteKelvin() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        var parameters = RecipeParameters()
        parameters.whiteBalance = .daylight
        parameters.whiteBalanceKelvin = 6300
        let recipe = SlotRecipe(name: "Daylight", filmSimulation: .classicChrome, parameters: parameters)
        let recorder = WriteProgressRecorder()
        let result = try await transport.write(recipe, to: 3, model: .xt4) { event in
            await recorder.record(event)
        }

        XCTAssertNil(result.kelvinVerification)
        XCTAssertFalse(result.writtenEntryKeys.contains(.parameter(.whiteBalanceKelvin)))
        XCTAssertEqual(result.writtenEntryKeys.count, 16)
        let actions = await session.recordedActions()
        XCTAssertFalse(actions.contains { action in
            if case .wbColorTemp = action { return true }
            return false
        })
        let progress = await recorder.recorded()
        XCTAssertFalse(progress.contains { event in
            switch event {
            case .writingColorTemperature, .verifyingColorTemperature:
                return true
            default:
                return false
            }
        })
        await transport.disconnect()
    }

    func testWriteColorTemperatureUnsupportedCameraFailsBeforeChangingSettings() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        await session.setSupportedWBModes([0x0004])
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        var parameters = RecipeParameters()
        parameters.whiteBalance = .colorTemperature
        parameters.whiteBalanceKelvin = 5600
        do {
            _ = try await transport.write(
                SlotRecipe(name: "Kelvin", filmSimulation: .classicChrome, parameters: parameters),
                to: 3,
                model: .xt4
            )
            XCTFail("Expected unsupported Color Temperature")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .unsupportedParameter(.whiteBalanceKelvin))
        }
        let actions = await session.recordedActions()
        XCTAssertTrue(actions.isEmpty, "Capability validation must happen before any camera setting is changed")
        await transport.disconnect()
    }

    func testWriteColorTemperatureOutOfSupportedListFails() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        await session.setSupportedColorTemperatures([2500, 5600])
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        var parameters = RecipeParameters()
        parameters.whiteBalance = .colorTemperature
        parameters.whiteBalanceKelvin = 6300
        do {
            _ = try await transport.write(
                SlotRecipe(name: "Kelvin", filmSimulation: .classicChrome, parameters: parameters),
                to: 3,
                model: .xt4
            )
            XCTFail("Expected out-of-range Kelvin failure")
        } catch {
            XCTAssertEqual(
                error as? CameraTransportError,
                .writeFailed(LF("error.kelvinOutOfRange", "6300 K", "2500 K", "5600 K"))
            )
        }
        let actions = await session.recordedActions()
        XCTAssertTrue(actions.isEmpty)
        await transport.disconnect()
    }

    func testWriteColorTemperatureRejectedByCameraFails() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        await session.setSetColorTemperatureError(
            .callFailed(operation: "SetWBColorTemp", apiCode: FujifilmSDK.API.setWBColorTemp, errorCode: FujifilmSDKErrorCode.unsupported)
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        var parameters = RecipeParameters()
        parameters.whiteBalance = .colorTemperature
        parameters.whiteBalanceKelvin = 5600
        do {
            _ = try await transport.write(
                SlotRecipe(name: "Kelvin", filmSimulation: .classicChrome, parameters: parameters),
                to: 3,
                model: .xt4
            )
            XCTFail("Expected rejected Kelvin failure")
        } catch {
            XCTAssertEqual(
                error as? CameraTransportError,
                .writeFailed(LF("error.kelvinRejected", "5600 K"))
            )
        }
        let actions = await session.recordedActions()
        XCTAssertTrue(actions.contains(.wbMode(0x8007)), "Mode is attempted before the Kelvin write")
        await transport.disconnect()
    }

    func testWriteColorTemperatureVerificationUnavailableReportsAppliedUnverified() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        await session.setColorTemperatureGetterError(
            .callFailed(operation: "GetWBColorTemp", apiCode: FujifilmSDK.API.getWBColorTemp, errorCode: FujifilmSDKErrorCode.unsupported)
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        var parameters = RecipeParameters()
        parameters.whiteBalance = .colorTemperature
        parameters.whiteBalanceKelvin = 5600
        let result = try await transport.write(
            SlotRecipe(name: "Kelvin", filmSimulation: .classicChrome, parameters: parameters),
            to: 3,
            model: .xt4
        )
        XCTAssertEqual(result.kelvinVerification, .appliedUnverified(requested: 5600))
        XCTAssertTrue(result.writtenEntryKeys.contains(.parameter(.whiteBalanceKelvin)))
        let actions = await session.recordedActions()
        XCTAssertTrue(actions.contains(.wbColorTemp(5600)))
        await transport.disconnect()
    }

    func testWriteColorTemperatureVerificationMismatchFails() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        await session.setColorTemperatureReadbackOverride(5500)
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        var parameters = RecipeParameters()
        parameters.whiteBalance = .colorTemperature
        parameters.whiteBalanceKelvin = 5600
        do {
            _ = try await transport.write(
                SlotRecipe(name: "Kelvin", filmSimulation: .classicChrome, parameters: parameters),
                to: 3,
                model: .xt4
            )
            XCTFail("Expected read-back verification failure")
        } catch {
            XCTAssertEqual(
                error as? CameraTransportError,
                .writeFailed(LF("error.kelvinVerificationFailed", "5600 K", "5500 K"))
            )
        }
        await transport.disconnect()
    }

    func testWriteColorTemperatureConnectionLossDropsSession() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        await session.setSetColorTemperatureError(.connectionLost(operation: "SetWBColorTemp"))
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await backend.setOpenError(.notInitialized)

        var parameters = RecipeParameters()
        parameters.whiteBalance = .colorTemperature
        parameters.whiteBalanceKelvin = 5600
        do {
            _ = try await transport.write(
                SlotRecipe(name: "Kelvin", filmSimulation: .classicChrome, parameters: parameters),
                to: 3,
                model: .xt4
            )
            XCTFail("Expected connection loss failure")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .writeFailed(L("error.cameraDisconnected")))
        }
        let closed = await session.isClosed()
        XCTAssertTrue(closed)
        let state = await transport.lastConnectionState
        XCTAssertEqual(state, .notConnected)
        await transport.disconnect()
    }

    func testWriteColorTemperatureStoredSlotModeReportsUnsupported() async throws {
        let session = MockFujifilmSession(capabilities: Self.allSetterAPIs, currentMode: FujifilmSDK.Mode.stillC4)
        await session.setCurrentModeError(
            .callFailed(operation: "GetMode", apiCode: FujifilmSDK.API.getMode, errorCode: FujifilmSDKErrorCode.unsupported)
        )
        let backend = MockFujifilmBackend(session: session)
        let transport = FujifilmCameraTransport(backend: backend, initialDetectionDelay: .zero, pollInterval: .seconds(60))
        try await transport.connect()
        await session.resetActions()

        var parameters = RecipeParameters()
        parameters.whiteBalance = .colorTemperature
        parameters.whiteBalanceKelvin = 5600
        do {
            _ = try await transport.write(
                SlotRecipe(name: "Kelvin", filmSimulation: .classicChrome, parameters: parameters),
                to: 3,
                model: .xt4
            )
            XCTFail("Expected stored-slot Kelvin write to be unsupported")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .unsupportedParameter(.whiteBalanceKelvin))
        }
        let writes = await session.customSettingWriteCount()
        XCTAssertEqual(writes, 0)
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
