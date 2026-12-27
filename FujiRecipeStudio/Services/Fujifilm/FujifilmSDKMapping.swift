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
        static let setWBMode = 0x1332

        // Model-dependent APIs (XAPIOpt.H)
        static let setSharpness = 0x2103
        static let setColorMode = 0x2105
        static let setFilmSimulationMode = 0x2121
        static let setNoiseReduction = 0x2131
        static let setHighLightTone = 0x2141
        static let setShadowTone = 0x2143
        static let setGrainEffect = 0x2152
        static let setShadowing = 0x2154
        static let setWideDynamicRange = 0x2156
        static let setSmoothSkinEffect = 0x2162
        static let setColorChromeBlue = 0x2168
        static let setMonochromaticColor = 0x216A
        static let setClarityMode = 0x216C
        static let setWhiteBalanceTune = 0x2304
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
}

// MARK: - Write planning

/// One SDK write command derived from the recipe's transfer plan.
struct FujifilmWriteCommand: Equatable, Sendable {
    enum Action: Equatable, Sendable {
        case setFilmSimulation(Int)
        case setWhiteBalance(Int)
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
            case .setWhiteBalance, .setDynamicRange:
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
            case .setWhiteBalance, .setDynamicRange:
                return nil
            }
        }

        var operationName: String {
            switch self {
            case .setFilmSimulation: return "SetFilmSimulationMode"
            case .setWhiteBalance: return "SetWBMode"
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
