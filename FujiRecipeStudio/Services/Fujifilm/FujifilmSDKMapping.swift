import Foundation

/// Constants and values from the Fujifilm X/GFX Camera SDK
/// (headers `XAPI.H` / `XAPIOpt.H`, SDK Programming Reference v1.34).
enum FujifilmSDK {
    /// Interface bitmask for `XSDK_Detect` (`XSDK_DSC_IF_USB`).
    static let usbInterface = 0x0001

    enum Priority {
        static let camera = 0x0001   // XSDK_PRIORITY_CAMERA
        static let pc = 0x0002       // XSDK_PRIORITY_PC
    }

    enum WB {
        static let colorTemperature = 0x8007 // XSDK_WB_COLORTEMP
    }

    enum Mode {
        static let stillC0 = 0x0001  // XSDK_MODE_STILL_C0: P / S / A / M
        static let stillC1 = 0x0002
        static let stillC2 = 0x0003
        static let stillC3 = 0x0004
        static let stillC4 = 0x0005
        static let stillC5 = 0x0006
        static let stillC6 = 0x0007
        static let stillC7 = 0x0008

        /// `XSDK_MODE_STILL_C1` ... `XSDK_MODE_STILL_C7` for slot index 0...6.
        static func stillCustom(slotIndex: Int) -> Int {
            stillC1 + slotIndex
        }

        static func isStillCustom(_ mode: Int) -> Bool {
            (stillC1...stillC7).contains(mode)
        }

        static func isMovie(_ mode: Int) -> Bool {
            (mode & 0xFF00) == 0x0100
        }
    }

    enum DriveMode {
        static let still = 0x0004    // XSDK_DRIVE_MODE_S
        static let movie = 0x0008    // XSDK_DRIVE_MODE_MOVIE
    }

    /// API codes passed to the common functions and, for model-dependent
    /// settings, to `XSDK_SetProp`. Values match `XAPI.H` and `XAPIOpt.H`.
    enum API {
        // Common APIs
        static let setDriveMode = 0x1377
        static let getDriveMode = 0x1378
        static let setMode = 0x137B
        static let getMode = 0x137C
        static let setDynamicRange = 0x1315
        static let getDynamicRange = 0x1316
        static let capWBMode = 0x1331
        static let setWBMode = 0x1332
        static let getWBMode = 0x1333
        static let capWBColorTemp = 0x1334
        static let setWBColorTemp = 0x1335
        static let getWBColorTemp = 0x1336
        static let getBackupSettings = 0x1376

        // Model-dependent APIs (XAPIOpt.H)
        static let setSharpness = 0x2103
        static let getSharpness = 0x2104
        static let setColorMode = 0x2105
        static let getColorMode = 0x2106
        static let setFilmSimulationMode = 0x2121
        static let getFilmSimulationMode = 0x2122
        static let setNoiseReduction = 0x2131
        static let getNoiseReduction = 0x2132
        static let setHighLightTone = 0x2141
        static let getHighLightTone = 0x2142
        static let setShadowTone = 0x2143
        static let getShadowTone = 0x2144
        static let setGrainEffect = 0x2152
        static let getGrainEffect = 0x2153
        static let setShadowing = 0x2154
        static let getShadowing = 0x2155
        static let setWideDynamicRange = 0x2156
        static let getWideDynamicRange = 0x2157
        static let setSmoothSkinEffect = 0x2162
        static let getSmoothSkinEffect = 0x2163
        static let setColorChromeBlue = 0x2168
        static let getColorChromeBlue = 0x2169
        static let setMonochromaticColor = 0x216A
        static let getMonochromaticColor = 0x216B
        static let setClarityMode = 0x216C
        static let getClarityMode = 0x216D
        static let setWhiteBalanceTune = 0x2304
        static let getWhiteBalanceTune = 0x2305
    }

    /// Property codes of the stored C1–C7 block read by
    /// `XSDK_GetCustomSettingParameter` (in USB RAW CONV./BACKUP RESTORE mode).
    enum CustomSetting {
        static let firstPropertyCode = 0xD18E
        static let propertyCount = 23 // 0xD18E...0xD1A4
        static let dynamicRange = 0xD190
        static let dRangePriority = 0xD191
        static let filmSimulation = 0xD192
        static let monochromaticWC = 0xD193
        static let monochromaticMG = 0xD194
        static let grainEffect = 0xD195
        static let colorChromeEffect = 0xD196
        static let colorChromeFXBlue = 0xD197
        static let smoothSkinEffect = 0xD198
        static let whiteBalance = 0xD199
        static let wbShiftR = 0xD19A
        static let wbShiftB = 0xD19B
        static let highlight = 0xD19D
        static let shadow = 0xD19E
        static let color = 0xD19F
        static let sharpness = 0xD1A0
        static let highISONR = 0xD1A1
        static let clarity = 0xD1A2

        /// Returns the value for a property code, or nil when the camera
        /// rejected that property for this slot.
        static func value(in values: [Int?], for code: Int) -> Int? {
            let index = code - firstPropertyCode
            guard values.indices.contains(index) else { return nil }
            return values[index]
        }
    }
}

/// SDK error numbers returned by `XSDK_GetErrorNumber` (XAPI.H).
enum FujifilmSDKErrorCode {
    static let sequence = 0x1001
    static let parameter = 0x1002
    static let unsupported = 0x1005
    static let busy = 0x1006
    static let apiNotFound = 0x1013
    static let apiMismatch = 0x1014
    static let invalidUSBMode = 0x1015
    static let runningOtherFunction = 0x1017
    static let communication = 0x2001
    static let timeout = 0x2002
}

/// Pure value conversions between the app model and SDK codes.
enum FujifilmSDKMapping {

    // MARK: Film simulation (XAPIOpt.H FILMSIMULATION constants)

    static func filmSimulationCode(_ film: FilmSimulation) -> Int {
        switch film {
        case .provia: return 1
        case .velvia: return 2
        case .astia: return 3
        case .proNegHi: return 4
        case .proNegStd: return 5
        case .monochrome: return 6
        case .classicChrome: return 11
        case .acros: return 12
        case .eternaCinema: return 16
        case .classicNeg: return 17
        case .eternaBleachBypass: return 18
        case .nostalgicNeg: return 19
        case .realaAce: return 20
        }
    }

    // MARK: White balance (XSDK_WB_* in XAPI.H)

    static func whiteBalanceCode(_ wb: WhiteBalance) -> Int {
        switch wb {
        case .auto: return 0x0002
        case .autoWhitePriority: return 0x8020
        case .autoAmbiancePriority: return 0x8021
        case .daylight: return 0x0004
        case .incandescent: return 0x0006
        case .underwater: return 0x0008
        case .fluorescent1: return 0x8001
        case .fluorescent2: return 0x8002
        case .fluorescent3: return 0x8003
        case .shade: return 0x8006
        case .colorTemperature: return FujifilmSDK.WB.colorTemperature
        }
    }

    // MARK: Dynamic range (XSDK_DRANGE_*)

    static func dynamicRangeCode(_ dr: DynamicRange) -> Int {
        switch dr {
        case .auto: return 0xFFFF
        case .dr100: return 100
        case .dr200: return 200
        case .dr400: return 400
        }
    }

    // MARK: D-range priority (WIDEDYNAMICRANGE constants)

    static func dRangePriorityCode(_ priority: DRangePriority) -> Int {
        switch priority {
        case .off: return 0
        case .weak: return 1
        case .strong: return 2
        case .auto: return 0x8000
        }
    }

    // MARK: Tone and image quality values

    /// Highlight / Shadow use half stops and the SDK expects value × 10
    /// (-2 → -20 ... +4 → +40).
    static func highlightShadowCode(_ value: Double) -> Int {
        Int((value * 10).rounded())
    }

    /// Color, Sharpness, Clarity and Monochromatic Color use whole steps and
    /// the SDK expects value × 10.
    static func scaledIntCode(_ value: Int) -> Int {
        value * 10
    }

    /// Noise reduction +4...-4 → SDK_NOISEREDUCTION_P4...M4.
    static func highISONRCode(_ value: Int) -> Int {
        switch value {
        case 4: return 0x5000
        case 3: return 0x6000
        case 2: return 0x0000
        case 1: return 0x1000
        case 0: return 0x2000
        case -1: return 0x3000
        case -2: return 0x4000
        case -3: return 0x7000
        default: return 0x8000 // -4
        }
    }

    /// Color Chrome Effect, Color Chrome FX Blue and Smooth Skin share the
    /// same OFF=1 / WEAK=2 / STRONG=3 encoding.
    static func strengthCode(_ strength: Strength) -> Int {
        switch strength {
        case .off: return 0x0001
        case .weak: return 0x0002
        case .strong: return 0x0003
        }
    }

    /// Grain Effect combines roughness and size in one SDK value.
    static func grainEffectCode(roughness: Strength, size: GrainSize) -> Int {
        switch (roughness, size) {
        case (.off, .small): return 0x0001
        case (.weak, .small): return 0x0002
        case (.strong, .small): return 0x0003
        case (.weak, .large): return 0x0004
        case (.strong, .large): return 0x0005
        case (.off, .large): return 0x0007
        }
    }

    // MARK: Decoding values read from the camera

    static func filmSimulation(fromCode code: Int) -> FilmSimulation? {
        switch code {
        case 1: return .provia
        case 2: return .velvia
        case 3: return .astia
        case 4: return .proNegHi
        case 5: return .proNegStd
        case 6, 7, 8, 9, 10: return .monochrome
        case 11: return .classicChrome
        case 12, 13, 14, 15: return .acros
        case 16: return .eternaCinema
        case 17: return .classicNeg
        case 18: return .eternaBleachBypass
        case 19: return .nostalgicNeg
        case 20: return .realaAce
        default: return nil
        }
    }

    static func whiteBalance(fromCode code: Int) -> WhiteBalance? {
        switch code {
        case 0x0002: return .auto
        case 0x8020: return .autoWhitePriority
        case 0x8021: return .autoAmbiancePriority
        case 0x0004: return .daylight
        case 0x0006: return .incandescent
        case 0x0008: return .underwater
        case 0x8001: return .fluorescent1
        case 0x8002: return .fluorescent2
        case 0x8003: return .fluorescent3
        case 0x8006: return .shade
        case 0x8007: return .colorTemperature
        default: return nil
        }
    }

    static func dynamicRange(fromCode code: Int) -> DynamicRange {
        switch code {
        case 0xFFFF: return .auto
        case 200: return .dr200
        case 400: return .dr400
        default: return .dr100
        }
    }

    static func dRangePriority(fromCode code: Int) -> DRangePriority {
        switch code {
        case 0x8000: return .auto
        case 1: return .weak
        case 2, 3: return .strong
        default: return .off
        }
    }

    /// Highlight / Shadow are returned as value × 10 (for example -20 → -2.0).
    static func highlightShadowValue(fromCode code: Int) -> Double {
        let value = Double(code) / 10.0
        return min(max(value, -2), 4)
    }

    /// Color, Sharpness, Clarity and Monochromatic Color are returned as value × 10.
    static func scaledIntValue(fromCode code: Int) -> Int {
        Int((Double(code) / 10.0).rounded())
    }

    static func highISONR(fromCode code: Int) -> Int {
        switch code {
        case 0x5000: return 4
        case 0x6000: return 3
        case 0x0000: return 2
        case 0x1000: return 1
        case 0x2000: return 0
        case 0x3000: return -1
        case 0x4000: return -2
        case 0x7000: return -3
        case 0x8000: return -4
        default: return 0
        }
    }

    static func strength(fromCode code: Int) -> Strength? {
        switch code {
        case 0x0001: return .off
        case 0x0002: return .weak
        case 0x0003: return .strong
        default: return nil
        }
    }

    static func grainEffect(fromCode code: Int) -> (roughness: Strength, size: GrainSize)? {
        switch code {
        case 0x0001, 0x0006: return (.off, .small)
        case 0x0002: return (.weak, .small)
        case 0x0003: return (.strong, .small)
        case 0x0004: return (.weak, .large)
        case 0x0005: return (.strong, .large)
        case 0x0007: return (.off, .large)
        default: return nil
        }
    }
}

extension FujifilmSlotSettings {
    /// Decodes the raw block returned by `XSDK_GetCustomSettingParameter`.
    /// Properties the camera rejected (for example Smooth Skin on an X-T4)
    /// stay nil so the recipe decoder falls back to the app default.
    init(customSetting: FujifilmCustomSetting) {
        self.init()
        let values = customSetting.values
        func value(_ code: Int) -> Int? {
            FujifilmSDK.CustomSetting.value(in: values, for: code)
        }
        filmSimulationCode = value(FujifilmSDK.CustomSetting.filmSimulation)
        whiteBalanceCode = value(FujifilmSDK.CustomSetting.whiteBalance)
        wbShiftR = value(FujifilmSDK.CustomSetting.wbShiftR)
        wbShiftB = value(FujifilmSDK.CustomSetting.wbShiftB)
        dynamicRangeCode = value(FujifilmSDK.CustomSetting.dynamicRange)
        dRangePriorityCode = value(FujifilmSDK.CustomSetting.dRangePriority)
        highlightCode = value(FujifilmSDK.CustomSetting.highlight)
        shadowCode = value(FujifilmSDK.CustomSetting.shadow)
        colorCode = value(FujifilmSDK.CustomSetting.color)
        sharpnessCode = value(FujifilmSDK.CustomSetting.sharpness)
        clarityCode = value(FujifilmSDK.CustomSetting.clarity)
        highISONRCode = value(FujifilmSDK.CustomSetting.highISONR)
        monochromaticWCCode = value(FujifilmSDK.CustomSetting.monochromaticWC)
        monochromaticMGCode = value(FujifilmSDK.CustomSetting.monochromaticMG)
        colorChromeEffectCode = value(FujifilmSDK.CustomSetting.colorChromeEffect)
        colorChromeFXBlueCode = value(FujifilmSDK.CustomSetting.colorChromeFXBlue)
        grainEffectCode = value(FujifilmSDK.CustomSetting.grainEffect)
        smoothSkinCode = value(FujifilmSDK.CustomSetting.smoothSkinEffect)
    }
}

/// Raw property values read from one camera custom slot (C1–C7). Missing
/// values mean the camera does not expose that setting (or rejected the getter);
/// the decoder falls back to the app's parameter default for those fields.
struct FujifilmSlotSettings: Equatable, Sendable {
    var filmSimulationCode: Int? = nil
    var whiteBalanceCode: Int? = nil
    var whiteBalanceKelvin: Int? = nil
    var wbShiftR: Int? = nil
    var wbShiftB: Int? = nil
    var dynamicRangeCode: Int? = nil
    var dRangePriorityCode: Int? = nil
    var highlightCode: Int? = nil
    var shadowCode: Int? = nil
    var colorCode: Int? = nil
    var sharpnessCode: Int? = nil
    var clarityCode: Int? = nil
    var highISONRCode: Int? = nil
    var monochromaticWCCode: Int? = nil
    var monochromaticMGCode: Int? = nil
    var colorChromeEffectCode: Int? = nil
    var colorChromeFXBlueCode: Int? = nil
    var grainEffectCode: Int? = nil
    var smoothSkinCode: Int? = nil

    /// Converts the raw camera values into the app's recipe model.
    func makeSlotRecipe(name: String, writtenAt: Date = Date()) -> SlotRecipe {
        var p = RecipeParameters()

        if let code = whiteBalanceCode {
            p.whiteBalance = FujifilmSDKMapping.whiteBalance(fromCode: code) ?? .auto
        } else {
            p.whiteBalance = .auto
        }
        if let kelvin = whiteBalanceKelvin {
            p.whiteBalanceKelvin = min(
                max(kelvin, ColorTemperatureCapabilities.minimumKelvin),
                ColorTemperatureCapabilities.maximumKelvin
            )
        }
        if let r = wbShiftR, let b = wbShiftB {
            p.wbShiftR = min(max(r, -9), 9)
            p.wbShiftB = min(max(b, -9), 9)
        } else {
            p.wbShiftR = 0
            p.wbShiftB = 0
        }
        if let code = dynamicRangeCode {
            p.dynamicRange = FujifilmSDKMapping.dynamicRange(fromCode: code)
        }
        if let code = dRangePriorityCode {
            p.dRangePriority = FujifilmSDKMapping.dRangePriority(fromCode: code)
        }
        if let code = highlightCode {
            p.highlight = FujifilmSDKMapping.highlightShadowValue(fromCode: code)
        }
        if let code = shadowCode {
            p.shadow = FujifilmSDKMapping.highlightShadowValue(fromCode: code)
        }
        if let code = colorCode {
            p.color = min(max(FujifilmSDKMapping.scaledIntValue(fromCode: code), -4), 4)
        }
        if let code = sharpnessCode {
            p.sharpness = min(max(FujifilmSDKMapping.scaledIntValue(fromCode: code), -4), 4)
        }
        if let code = clarityCode {
            p.clarity = min(max(FujifilmSDKMapping.scaledIntValue(fromCode: code), -5), 5)
        }
        if let code = highISONRCode {
            p.highISONR = min(max(FujifilmSDKMapping.highISONR(fromCode: code), -4), 4)
        }
        if let code = monochromaticWCCode {
            p.monochromaticWC = min(max(FujifilmSDKMapping.scaledIntValue(fromCode: code), -9), 9)
        }
        if let code = monochromaticMGCode {
            p.monochromaticMG = min(max(FujifilmSDKMapping.scaledIntValue(fromCode: code), -9), 9)
        }
        if let code = colorChromeEffectCode, let strength = FujifilmSDKMapping.strength(fromCode: code) {
            p.colorChromeEffect = strength
        }
        if let code = colorChromeFXBlueCode, let strength = FujifilmSDKMapping.strength(fromCode: code) {
            p.colorChromeFXBlue = strength
        }
        if let code = grainEffectCode, let grain = FujifilmSDKMapping.grainEffect(fromCode: code) {
            p.grainRoughness = grain.roughness
            p.grainSize = grain.size
        }
        if let code = smoothSkinCode, let strength = FujifilmSDKMapping.strength(fromCode: code) {
            p.smoothSkin = strength
        }

        let filmSimulation = filmSimulationCode.flatMap { FujifilmSDKMapping.filmSimulation(fromCode: $0) } ?? .classicChrome
        return SlotRecipe(name: name, filmSimulation: filmSimulation, writtenAt: writtenAt, parameters: p)
    }
}

// MARK: - Write planning

/// One SDK write command derived from the recipe's transfer plan.
struct FujifilmWriteCommand: Equatable, Sendable {
    enum Action: Equatable, Sendable {
        case setFilmSimulation(Int)
        case setWhiteBalance(Int)
        case setColorTemperature(Int)
        case setDynamicRange(Int)
        case setDRangePriority(Int)
        case setHighlight(Int)
        case setShadow(Int)
        case setColor(Int)
        case setSharpness(Int)
        case setClarity(Int)
        case setHighISONR(Int)
        case setMonochromaticColor(wc: Int, mg: Int)
        case setColorChromeEffect(Int)
        case setColorChromeFXBlue(Int)
        case setGrainEffect(Int)
        case setSmoothSkin(Int)
        case setWhiteBalanceTune(wbMode: Int, r: Int, b: Int)

        /// True for commands issued through `XSDK_SetProp`.
        var isModelDependent: Bool {
            switch self {
            case .setWhiteBalance, .setColorTemperature, .setDynamicRange:
                return false
            default:
                return true
            }
        }

        /// API code used for the camera capability check and for debugging.
        var apiCode: Int? {
            switch self {
            case .setFilmSimulation: return FujifilmSDK.API.setFilmSimulationMode
            case .setWhiteBalance: return FujifilmSDK.API.setWBMode
            case .setColorTemperature: return FujifilmSDK.API.setWBColorTemp
            case .setDynamicRange: return FujifilmSDK.API.setDynamicRange
            case .setDRangePriority: return FujifilmSDK.API.setWideDynamicRange
            case .setHighlight: return FujifilmSDK.API.setHighLightTone
            case .setShadow: return FujifilmSDK.API.setShadowTone
            case .setColor: return FujifilmSDK.API.setColorMode
            case .setSharpness: return FujifilmSDK.API.setSharpness
            case .setClarity: return FujifilmSDK.API.setClarityMode
            case .setHighISONR: return FujifilmSDK.API.setNoiseReduction
            case .setMonochromaticColor: return FujifilmSDK.API.setMonochromaticColor
            case .setColorChromeEffect: return FujifilmSDK.API.setShadowing
            case .setColorChromeFXBlue: return FujifilmSDK.API.setColorChromeBlue
            case .setGrainEffect: return FujifilmSDK.API.setGrainEffect
            case .setSmoothSkin: return FujifilmSDK.API.setSmoothSkinEffect
            case .setWhiteBalanceTune: return FujifilmSDK.API.setWhiteBalanceTune
            }
        }

        /// `lAPIParam` argument for `XSDK_SetProp`.
        var apiParam: Int {
            switch self {
            case .setMonochromaticColor: return 2
            case .setWhiteBalanceTune: return 3
            default: return 1
            }
        }

        /// Variable arguments for `XSDK_SetProp`; nil for common APIs.
        var propValues: [Int]? {
            switch self {
            case .setFilmSimulation(let value),
                 .setDRangePriority(let value),
                 .setHighlight(let value),
                 .setShadow(let value),
                 .setColor(let value),
                 .setSharpness(let value),
                 .setClarity(let value),
                 .setHighISONR(let value),
                 .setColorChromeEffect(let value),
                 .setColorChromeFXBlue(let value),
                 .setGrainEffect(let value),
                 .setSmoothSkin(let value):
                return [value]
            case .setMonochromaticColor(let wc, let mg):
                return [wc, mg]
            case .setWhiteBalanceTune(let wbMode, let r, let b):
                return [wbMode, r, b]
            case .setWhiteBalance, .setColorTemperature, .setDynamicRange:
                return nil
            }
        }

        var operationName: String {
            switch self {
            case .setFilmSimulation: return "SetFilmSimulationMode"
            case .setWhiteBalance: return "SetWBMode"
            case .setColorTemperature: return "SetWBColorTemp"
            case .setDynamicRange: return "SetDynamicRange"
            case .setDRangePriority: return "SetWideDynamicRange"
            case .setHighlight: return "SetHighLightTone"
            case .setShadow: return "SetShadowTone"
            case .setColor: return "SetColorMode"
            case .setSharpness: return "SetSharpness"
            case .setClarity: return "SetClarityMode"
            case .setHighISONR: return "SetNoiseReduction"
            case .setMonochromaticColor: return "SetMonochromaticColor"
            case .setColorChromeEffect: return "SetShadowing"
            case .setColorChromeFXBlue: return "SetColorChromeBlue"
            case .setGrainEffect: return "SetGrainEffect"
            case .setSmoothSkin: return "SetSmoothSkinEffect"
            case .setWhiteBalanceTune: return "SetWhiteBalanceTune"
            }
        }
    }

    let action: Action
    /// Transfer-plan entries fulfilled by this command.
    let entryKeys: [WriteEntryKey]

    var apiCode: Int? { action.apiCode }
    var apiParam: Int { action.apiParam }
    var propValues: [Int]? { action.propValues }
    var operationName: String { action.operationName }
}

enum FujifilmSDKPlanner {

    /// Model-dependent setter API codes used by the write planner.
    static let modelDependentSetterAPIs: Set<Int> = [
        FujifilmSDK.API.setFilmSimulationMode,
        FujifilmSDK.API.setSharpness,
        FujifilmSDK.API.setColorMode,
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

    /// Converts a transfer plan into SDK write commands in a safe order:
    /// film simulation and white balance first, then image quality settings,
    /// and WB fine tuning last. `areaOptimalDRange` has no documented SDK
    /// setting and is intentionally not covered.
    static func commands(for plan: WritePlan) -> [FujifilmWriteCommand] {
        let keys = Set(plan.entries.map(\.key))
        let p = plan.sanitizedParameters
        let wbCode = FujifilmSDKMapping.whiteBalanceCode(p.whiteBalance)
        var result: [FujifilmWriteCommand] = []

        func add(_ action: FujifilmWriteCommand.Action, _ candidates: [WriteEntryKey]) {
            let present = candidates.filter { keys.contains($0) }
            if !present.isEmpty {
                result.append(FujifilmWriteCommand(action: action, entryKeys: present))
            }
        }

        add(
            .setFilmSimulation(FujifilmSDKMapping.filmSimulationCode(plan.writtenFilmSimulation)),
            [.parameter(.filmSimulation)]
        )
        add(.setWhiteBalance(wbCode), [.parameter(.whiteBalance)])
        add(.setColorTemperature(p.whiteBalanceKelvin), [.parameter(.whiteBalanceKelvin)])
        add(
            .setDynamicRange(FujifilmSDKMapping.dynamicRangeCode(p.dynamicRange)),
            [.parameter(.dynamicRange)]
        )
        add(
            .setDRangePriority(FujifilmSDKMapping.dRangePriorityCode(p.dRangePriority)),
            [.parameter(.dRangePriority)]
        )
        add(
            .setHighlight(FujifilmSDKMapping.highlightShadowCode(p.highlight)),
            [.parameter(.highlight)]
        )
        add(
            .setShadow(FujifilmSDKMapping.highlightShadowCode(p.shadow)),
            [.parameter(.shadow)]
        )
        add(
            .setColor(FujifilmSDKMapping.scaledIntCode(p.color)),
            [.parameter(.color)]
        )
        add(
            .setSharpness(FujifilmSDKMapping.scaledIntCode(p.sharpness)),
            [.parameter(.sharpness)]
        )
        add(
            .setClarity(FujifilmSDKMapping.scaledIntCode(p.clarity)),
            [.parameter(.clarity)]
        )
        add(
            .setHighISONR(FujifilmSDKMapping.highISONRCode(p.highISONR)),
            [.parameter(.highISONR)]
        )
        add(
            .setMonochromaticColor(
                wc: FujifilmSDKMapping.scaledIntCode(p.monochromaticWC),
                mg: FujifilmSDKMapping.scaledIntCode(p.monochromaticMG)
            ),
            [.parameter(.monochromaticWC), .parameter(.monochromaticMG)]
        )
        add(
            .setColorChromeEffect(FujifilmSDKMapping.strengthCode(p.colorChromeEffect)),
            [.parameter(.colorChromeEffect)]
        )
        add(
            .setColorChromeFXBlue(FujifilmSDKMapping.strengthCode(p.colorChromeFXBlue)),
            [.parameter(.colorChromeFXBlue)]
        )
        add(
            .setGrainEffect(
                FujifilmSDKMapping.grainEffectCode(roughness: p.grainRoughness, size: p.grainSize)
            ),
            [.parameter(.grainRoughness), .parameter(.grainSize)]
        )
        add(
            .setSmoothSkin(FujifilmSDKMapping.strengthCode(p.smoothSkin)),
            [.parameter(.smoothSkin)]
        )
        add(
            .setWhiteBalanceTune(wbMode: wbCode, r: p.wbShiftR, b: p.wbShiftB),
            [.wbShiftR, .wbShiftB]
        )
        return result
    }

    static func coveredEntryKeys(for plan: WritePlan) -> Set<WriteEntryKey> {
        Set(commands(for: plan).flatMap(\.entryKeys))
    }

    /// Plan entries that cannot be sent through the SDK (for example
    /// `areaOptimalDRange`).
    static func uncoveredEntryKeys(for plan: WritePlan) -> [WriteEntryKey] {
        let covered = coveredEntryKeys(for: plan)
        return plan.entries.map(\.key).filter { !covered.contains($0) }
    }
}
