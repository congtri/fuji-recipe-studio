import Foundation

// MARK: - Camera-facing enums
// Raw values are the display strings and are never localized.

enum FilmSimulation: String, Codable, CaseIterable, Identifiable, Sendable {
    case classicChrome = "Classic Chrome"
    case provia = "PROVIA / Standard"
    case velvia = "Velvia / Vivid"
    case astia = "ASTIA / Soft"
    case proNegHi = "PRO Neg. Hi"
    case proNegStd = "PRO Neg. Std"
    case classicNeg = "Classic Neg."
    case nostalgicNeg = "Nostalgic Neg."
    case realaAce = "REALA ACE"
    case eternaCinema = "ETERNA / Cinema"
    case eternaBleachBypass = "ETERNA Bleach Bypass"
    case acros = "ACROS"
    case monochrome = "MONOCHROME"

    var id: String { rawValue }

    var isMonochromatic: Bool { self == .acros || self == .monochrome }
}

enum WhiteBalance: String, Codable, CaseIterable, Identifiable, Sendable {
    case daylight = "Daylight"
    case auto = "Auto"
    case autoAmbiancePriority = "Auto Ambiance Priority"
    case autoWhitePriority = "Auto White Priority"
    case shade = "Shade"
    case fluorescent1 = "Fluorescent 1"
    case fluorescent2 = "Fluorescent 2"
    case fluorescent3 = "Fluorescent 3"
    case incandescent = "Incandescent"
    case underwater = "Underwater"
    case colorTemperature = "Color Temperature"

    var id: String { rawValue }
}

enum DynamicRange: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto = "Auto"
    case dr100 = "DR100"
    case dr200 = "DR200"
    case dr400 = "DR400"

    var id: String { rawValue }
}

enum DRangePriority: String, Codable, CaseIterable, Identifiable, Sendable {
    case off = "Off"
    case auto = "Auto"
    case weak = "Weak"
    case strong = "Strong"

    var id: String { rawValue }
}

enum OnOff: String, Codable, CaseIterable, Identifiable, Sendable {
    case on = "On"
    case off = "Off"

    var id: String { rawValue }
}

enum Strength: String, Codable, CaseIterable, Identifiable, Sendable {
    case off = "Off"
    case weak = "Weak"
    case strong = "Strong"

    var id: String { rawValue }
}

enum GrainSize: String, Codable, CaseIterable, Identifiable, Sendable {
    case small = "Small"
    case large = "Large"

    var id: String { rawValue }
}

// MARK: - RecipeParameters

/// Every parameter is stored, even when the current camera model does not
/// support it, so switching models never loses data.
struct RecipeParameters: Codable, Equatable, Sendable {
    /// Default manual Color Temperature used by recipes that do not store
    /// their own Kelvin value. 5600 K is a documented SDK constant.
    static let defaultWhiteBalanceKelvin = 5600

    // The initial values describe a neutral recipe: every numeric adjustment
    // is 0, automatic options are Auto, and effects are Off. New recipes start
    // from this baseline (with the PROVIA / Standard film simulation).
    var whiteBalance: WhiteBalance = .auto
    /// Manual white balance color temperature in Kelvin (2500...10000).
    /// Stored separately from the White Balance mode so switching modes keeps
    /// the last configured value.
    var whiteBalanceKelvin: Int = RecipeParameters.defaultWhiteBalanceKelvin
    var wbShiftR: Int = 0                     // -9...9
    var wbShiftB: Int = 0                     // -9...9
    var dynamicRange: DynamicRange = .auto
    var dRangePriority: DRangePriority = .off
    var areaOptimalDRange: OnOff = .off
    var highlight: Double = 0                 // -2...4, step 0.5
    var shadow: Double = 0                    // -2...4, step 0.5
    var color: Int = 0                        // -4...4
    var sharpness: Int = 0                    // -4...4
    var clarity: Int = 0                      // -5...5
    var highISONR: Int = 0                    // -4...4
    var monochromaticWC: Int = 0              // -9...9
    var monochromaticMG: Int = 0              // -9...9
    var colorChromeEffect: Strength = .off
    var colorChromeFXBlue: Strength = .off
    var grainRoughness: Strength = .off
    var grainSize: GrainSize = .small
    var smoothSkin: Strength = .off

    init() {}

    private enum CodingKeys: String, CodingKey {
        case whiteBalance, whiteBalanceKelvin, wbShiftR, wbShiftB, dynamicRange, dRangePriority, areaOptimalDRange
        case highlight, shadow, color, sharpness, clarity, highISONR
        case monochromaticWC, monochromaticMG
        case colorChromeEffect, colorChromeFXBlue, grainRoughness, grainSize, smoothSkin
    }

    /// Defensive decoder: missing or unknown enum values fall back to the
    /// parameter defaults instead of failing the whole file.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = RecipeParameters()

        whiteBalance = (try? c.decode(WhiteBalance.self, forKey: .whiteBalance)) ?? defaults.whiteBalance
        whiteBalanceKelvin = Self.decodeClamped(
            c,
            .whiteBalanceKelvin,
            default: defaults.whiteBalanceKelvin,
            range: ColorTemperatureCapabilities.referenceRange
        )
        wbShiftR = Self.decodeClamped(c, .wbShiftR, default: defaults.wbShiftR, range: -9...9)
        wbShiftB = Self.decodeClamped(c, .wbShiftB, default: defaults.wbShiftB, range: -9...9)
        dynamicRange = (try? c.decode(DynamicRange.self, forKey: .dynamicRange)) ?? defaults.dynamicRange
        dRangePriority = (try? c.decode(DRangePriority.self, forKey: .dRangePriority)) ?? defaults.dRangePriority
        areaOptimalDRange = (try? c.decode(OnOff.self, forKey: .areaOptimalDRange)) ?? defaults.areaOptimalDRange

        highlight = Self.decodeStepClamped(c, .highlight, default: defaults.highlight, range: -2...4)
        shadow = Self.decodeStepClamped(c, .shadow, default: defaults.shadow, range: -2...4)
        color = Self.decodeClamped(c, .color, default: defaults.color, range: -4...4)
        sharpness = Self.decodeClamped(c, .sharpness, default: defaults.sharpness, range: -4...4)
        clarity = Self.decodeClamped(c, .clarity, default: defaults.clarity, range: -5...5)
        highISONR = Self.decodeClamped(c, .highISONR, default: defaults.highISONR, range: -4...4)
        monochromaticWC = Self.decodeClamped(c, .monochromaticWC, default: defaults.monochromaticWC, range: -9...9)
        monochromaticMG = Self.decodeClamped(c, .monochromaticMG, default: defaults.monochromaticMG, range: -9...9)

        colorChromeEffect = (try? c.decode(Strength.self, forKey: .colorChromeEffect)) ?? defaults.colorChromeEffect
        colorChromeFXBlue = (try? c.decode(Strength.self, forKey: .colorChromeFXBlue)) ?? defaults.colorChromeFXBlue
        grainRoughness = (try? c.decode(Strength.self, forKey: .grainRoughness)) ?? defaults.grainRoughness
        grainSize = (try? c.decode(GrainSize.self, forKey: .grainSize)) ?? defaults.grainSize
        smoothSkin = (try? c.decode(Strength.self, forKey: .smoothSkin)) ?? defaults.smoothSkin
    }

    private static func decodeClamped(
        _ c: KeyedDecodingContainer<CodingKeys>,
        _ key: CodingKeys,
        default fallback: Int,
        range: ClosedRange<Int>
    ) -> Int {
        guard let value = try? c.decodeIfPresent(Int.self, forKey: key) else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    private static func decodeStepClamped(
        _ c: KeyedDecodingContainer<CodingKeys>,
        _ key: CodingKeys,
        default fallback: Double,
        range: ClosedRange<Double>
    ) -> Double {
        guard let value = try? c.decodeIfPresent(Double.self, forKey: key) else { return fallback }
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return (clamped * 2).rounded() / 2
    }
}
