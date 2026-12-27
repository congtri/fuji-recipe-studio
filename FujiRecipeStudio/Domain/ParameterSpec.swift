import Foundation

// MARK: - ParameterKey

/// One key for every parameter in the specification table.
enum ParameterKey: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case filmSimulation
    case whiteBalance
    case whiteBalanceKelvin
    case wbShift
    case dynamicRange
    case dRangePriority
    case areaOptimalDRange
    case highlight
    case shadow
    case color
    case sharpness
    case clarity
    case highISONR
    case monochromaticWC
    case monochromaticMG
    case colorChromeEffect
    case colorChromeFXBlue
    case grainRoughness
    case grainSize
    case smoothSkin

    var id: String { rawValue }

    var spec: ParameterSpec { ParameterSpec.spec(for: self) }

    /// Keys for the sliders in the Recipe Editor, in visual order.
    static let sliderKeys: [ParameterKey] = [
        .highlight, .shadow, .color, .sharpness, .clarity, .highISONR,
        .monochromaticWC, .monochromaticMG
    ]

    /// Keys for the two-column picker grid in the Recipe Editor, in order.
    static let gridKeys: [ParameterKey] = [
        .filmSimulation, .dynamicRange, .dRangePriority,
        .areaOptimalDRange, .colorChromeEffect, .colorChromeFXBlue,
        .grainRoughness, .grainSize, .smoothSkin
    ]

    /// Keys for the WB Shift panel. `whiteBalanceKelvin` is only written when
    /// `whiteBalance` is `.colorTemperature`.
    static let whiteBalanceKeys: [ParameterKey] = [.whiteBalance, .whiteBalanceKelvin, .wbShift]

    /// Every key in the order used by the editor and the transfer panel.
    static let editorOrder: [ParameterKey] = sliderKeys + gridKeys + whiteBalanceKeys
}

// MARK: - ParameterValue

enum ParameterValue: Equatable, Sendable {
    case filmSimulation(FilmSimulation)
    case whiteBalance(WhiteBalance)
    case whiteBalanceKelvin(Int)
    case wbShift(r: Int, b: Int)
    case dynamicRange(DynamicRange)
    case dRangePriority(DRangePriority)
    case areaOptimalDRange(OnOff)
    case highlight(Double)
    case shadow(Double)
    case color(Int)
    case sharpness(Int)
    case clarity(Int)
    case highISONR(Int)
    case monochromaticWC(Int)
    case monochromaticMG(Int)
    case colorChromeEffect(Strength)
    case colorChromeFXBlue(Strength)
    case grainRoughness(Strength)
    case grainSize(GrainSize)
    case smoothSkin(Strength)

    /// Formatted value used next to control labels.
    var displayText: String {
        switch self {
        case .filmSimulation(let v): return v.rawValue
        case .whiteBalance(let v): return v.rawValue
        case .whiteBalanceKelvin(let v): return ParameterFormatter.kelvin(v)
        case .wbShift(let r, let b): return ParameterFormatter.wbShiftReadout(r: r, b: b)
        case .dynamicRange(let v): return v.rawValue
        case .dRangePriority(let v): return v.rawValue
        case .areaOptimalDRange(let v): return v.rawValue
        case .highlight(let v), .shadow(let v): return ParameterFormatter.signedStep(v)
        case .color(let v), .sharpness(let v), .clarity(let v), .highISONR(let v),
             .monochromaticWC(let v), .monochromaticMG(let v):
            return ParameterFormatter.signedInt(v)
        case .colorChromeEffect(let v), .colorChromeFXBlue(let v),
             .grainRoughness(let v), .smoothSkin(let v):
            return v.rawValue
        case .grainSize(let v):
            return v.rawValue
        }
    }
}

enum ParameterFormatter {
    /// Signed integer with an explicit plus for positive values ("+2", "0", "-1").
    static func signedInt(_ value: Int) -> String {
        value > 0 ? "+\(value)" : "\(value)"
    }

    /// Signed value with at most one decimal for half steps ("+1", "+0.5", "-0.5").
    static func signedStep(_ value: Double) -> String {
        let isWhole = value == value.rounded()
        let body: String
        if isWhole {
            body = "\(Int(value))"
        } else {
            body = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
        }
        return value > 0 ? "+\(body)" : body
    }

    /// "R: +3   B: -4" — ASCII hyphen-minus, three spaces between the values.
    static func wbShiftReadout(r: Int, b: Int) -> String {
        "R: \(signedInt(r))   B: \(signedInt(b))"
    }

    /// Manual white balance color temperature readout ("5600 K").
    static func kelvin(_ value: Int) -> String {
        "\(value) K"
    }
}

// MARK: - ParameterSpec

enum ParameterControl: String, Sendable {
    case slider
    case picker
    case wbShiftPad
}

struct ParameterSpec: Sendable {
    let key: ParameterKey
    let labelKey: String
    let tooltipKey: String
    let control: ParameterControl
    let minimumGeneration: CameraGeneration
    let maximumGeneration: CameraGeneration?
    let defaultValue: ParameterValue
    /// Closed range for sliders; nil for pickers.
    let doubleRange: ClosedRange<Double>?
    let intRange: ClosedRange<Int>?
    let step: Double

    var isSlider: Bool { control == .slider }

    /// Closed range used by the Recipe settings sliders. Double-valued sliders
    /// (Highlight, Shadow) use `doubleRange`; integer-valued sliders (Color,
    /// Sharpness, Clarity, High ISO NR, Monochromatic Color) use `intRange`
    /// converted to `Double` so the slider spans the full spec range.
    var sliderRange: ClosedRange<Double> {
        if let doubleRange { return doubleRange }
        if let intRange { return Double(intRange.lowerBound)...Double(intRange.upperBound) }
        return 0...1
    }

    static func spec(for key: ParameterKey) -> ParameterSpec {
        switch key {
        case .filmSimulation:
            return .init(key: key, labelKey: "param.filmSimulation.label", tooltipKey: "tooltip.filmSimulation",
                         control: .picker, minimumGeneration: .gen2, maximumGeneration: nil,
                         defaultValue: .filmSimulation(.classicChrome), doubleRange: nil, intRange: nil, step: 1)
        case .whiteBalance:
            return .init(key: key, labelKey: "param.whiteBalance.label", tooltipKey: "tooltip.whiteBalance",
                         control: .picker, minimumGeneration: .gen2, maximumGeneration: nil,
                         defaultValue: .whiteBalance(.daylight), doubleRange: nil, intRange: nil, step: 1)
        case .whiteBalanceKelvin:
            return .init(key: key, labelKey: "param.whiteBalanceKelvin.label", tooltipKey: "tooltip.whiteBalanceKelvin",
                         control: .slider, minimumGeneration: .gen2, maximumGeneration: nil,
                         defaultValue: .whiteBalanceKelvin(RecipeParameters.defaultWhiteBalanceKelvin),
                         doubleRange: nil, intRange: ColorTemperatureCapabilities.referenceRange, step: 10)
        case .wbShift:
            return .init(key: key, labelKey: "param.wbShift.label", tooltipKey: "tooltip.wbShift",
                         control: .wbShiftPad, minimumGeneration: .gen2, maximumGeneration: nil,
                         defaultValue: .wbShift(r: 3, b: -4), doubleRange: nil, intRange: -9...9, step: 1)
        case .dynamicRange:
            return .init(key: key, labelKey: "param.dynamicRange.label", tooltipKey: "tooltip.dynamicRange",
                         control: .picker, minimumGeneration: .gen2, maximumGeneration: nil,
                         defaultValue: .dynamicRange(.dr400), doubleRange: nil, intRange: nil, step: 1)
        case .dRangePriority:
            return .init(key: key, labelKey: "param.dRangePriority.label", tooltipKey: "tooltip.dRangePriority",
                         control: .picker, minimumGeneration: .gen3, maximumGeneration: .gen5,
                         defaultValue: .dRangePriority(.off), doubleRange: nil, intRange: nil, step: 1)
        case .areaOptimalDRange:
            return .init(key: key, labelKey: "param.areaOptimalDRange.label", tooltipKey: "tooltip.areaOptimalDRange",
                         control: .picker, minimumGeneration: .gen6, maximumGeneration: nil,
                         defaultValue: .areaOptimalDRange(.on), doubleRange: nil, intRange: nil, step: 1)
        case .highlight:
            return .init(key: key, labelKey: "param.highlight.label", tooltipKey: "tooltip.highlightShadow.legacy",
                         control: .slider, minimumGeneration: .gen2, maximumGeneration: nil,
                         defaultValue: .highlight(1), doubleRange: -2...4, intRange: nil, step: 0.5)
        case .shadow:
            return .init(key: key, labelKey: "param.shadow.label", tooltipKey: "tooltip.highlightShadow.legacy",
                         control: .slider, minimumGeneration: .gen2, maximumGeneration: nil,
                         defaultValue: .shadow(0), doubleRange: -2...4, intRange: nil, step: 0.5)
        case .color:
            return .init(key: key, labelKey: "param.color.label", tooltipKey: "tooltip.color",
                         control: .slider, minimumGeneration: .gen2, maximumGeneration: nil,
                         defaultValue: .color(2), doubleRange: nil, intRange: -4...4, step: 1)
        case .sharpness:
            return .init(key: key, labelKey: "param.sharpness.label", tooltipKey: "tooltip.sharpness",
                         control: .slider, minimumGeneration: .gen2, maximumGeneration: nil,
                         defaultValue: .sharpness(-1), doubleRange: nil, intRange: -4...4, step: 1)
        case .clarity:
            return .init(key: key, labelKey: "param.clarity.label", tooltipKey: "tooltip.clarity",
                         control: .slider, minimumGeneration: .gen4, maximumGeneration: nil,
                         defaultValue: .clarity(-2), doubleRange: nil, intRange: -5...5, step: 1)
        case .highISONR:
            return .init(key: key, labelKey: "param.highISONR.label", tooltipKey: "tooltip.highISONR",
                         control: .slider, minimumGeneration: .gen2, maximumGeneration: nil,
                         defaultValue: .highISONR(-4), doubleRange: nil, intRange: -4...4, step: 1)
        case .monochromaticWC:
            return .init(key: key, labelKey: "param.monochromaticWC.label", tooltipKey: "tooltip.monochromaticWC",
                         control: .slider, minimumGeneration: .gen3, maximumGeneration: nil,
                         defaultValue: .monochromaticWC(0), doubleRange: nil, intRange: -9...9, step: 1)
        case .monochromaticMG:
            return .init(key: key, labelKey: "param.monochromaticMG.label", tooltipKey: "tooltip.monochromaticMG",
                         control: .slider, minimumGeneration: .gen3, maximumGeneration: nil,
                         defaultValue: .monochromaticMG(0), doubleRange: nil, intRange: -9...9, step: 1)
        case .colorChromeEffect:
            return .init(key: key, labelKey: "param.colorChromeEffect.label", tooltipKey: "tooltip.colorChromeEffect",
                         control: .picker, minimumGeneration: .gen3, maximumGeneration: nil,
                         defaultValue: .colorChromeEffect(.strong), doubleRange: nil, intRange: nil, step: 1)
        case .colorChromeFXBlue:
            return .init(key: key, labelKey: "param.colorChromeFXBlue.label", tooltipKey: "tooltip.colorChromeFXBlue",
                         control: .picker, minimumGeneration: .gen4, maximumGeneration: nil,
                         defaultValue: .colorChromeFXBlue(.weak), doubleRange: nil, intRange: nil, step: 1)
        case .grainRoughness:
            return .init(key: key, labelKey: "param.grainRoughness.label", tooltipKey: "tooltip.grainRoughness",
                         control: .picker, minimumGeneration: .gen3, maximumGeneration: nil,
                         defaultValue: .grainRoughness(.weak), doubleRange: nil, intRange: nil, step: 1)
        case .grainSize:
            return .init(key: key, labelKey: "param.grainSize.label", tooltipKey: "tooltip.grainSize",
                         control: .picker, minimumGeneration: .gen4, maximumGeneration: nil,
                         defaultValue: .grainSize(.small), doubleRange: nil, intRange: nil, step: 1)
        case .smoothSkin:
            return .init(key: key, labelKey: "param.smoothSkin.label", tooltipKey: "tooltip.smoothSkin",
                         control: .picker, minimumGeneration: .gen5, maximumGeneration: nil,
                         defaultValue: .smoothSkin(.off), doubleRange: nil, intRange: nil, step: 1)
        }
    }
}

// MARK: - RecipeParameters + ParameterKey bridging

extension RecipeParameters {
    func value(for key: ParameterKey) -> ParameterValue {
        switch key {
        case .filmSimulation: return .filmSimulation(.classicChrome) // owned by Recipe, not RecipeParameters
        case .whiteBalance: return .whiteBalance(whiteBalance)
        case .whiteBalanceKelvin: return .whiteBalanceKelvin(whiteBalanceKelvin)
        case .wbShift: return .wbShift(r: wbShiftR, b: wbShiftB)
        case .dynamicRange: return .dynamicRange(dynamicRange)
        case .dRangePriority: return .dRangePriority(dRangePriority)
        case .areaOptimalDRange: return .areaOptimalDRange(areaOptimalDRange)
        case .highlight: return .highlight(highlight)
        case .shadow: return .shadow(shadow)
        case .color: return .color(color)
        case .sharpness: return .sharpness(sharpness)
        case .clarity: return .clarity(clarity)
        case .highISONR: return .highISONR(highISONR)
        case .monochromaticWC: return .monochromaticWC(monochromaticWC)
        case .monochromaticMG: return .monochromaticMG(monochromaticMG)
        case .colorChromeEffect: return .colorChromeEffect(colorChromeEffect)
        case .colorChromeFXBlue: return .colorChromeFXBlue(colorChromeFXBlue)
        case .grainRoughness: return .grainRoughness(grainRoughness)
        case .grainSize: return .grainSize(grainSize)
        case .smoothSkin: return .smoothSkin(smoothSkin)
        }
    }

    /// Sets a value after clamping it to the spec range. Unknown value kinds
    /// are ignored.
    mutating func set(_ value: ParameterValue, for key: ParameterKey) {
        switch (key, value) {
        case (.whiteBalance, .whiteBalance(let v)): whiteBalance = v
        case (.whiteBalanceKelvin, .whiteBalanceKelvin(let v)):
            whiteBalanceKelvin = min(max(v, ColorTemperatureCapabilities.minimumKelvin), ColorTemperatureCapabilities.maximumKelvin)
        case (.wbShift, .wbShift(let r, let b)): wbShiftR = min(max(r, -9), 9); wbShiftB = min(max(b, -9), 9)
        case (.dynamicRange, .dynamicRange(let v)): dynamicRange = v
        case (.dRangePriority, .dRangePriority(let v)): dRangePriority = v
        case (.areaOptimalDRange, .areaOptimalDRange(let v)): areaOptimalDRange = v
        case (.highlight, .highlight(let v)): highlight = Self.clampStep(v, -2...4)
        case (.shadow, .shadow(let v)): shadow = Self.clampStep(v, -2...4)
        case (.color, .color(let v)): color = min(max(v, -4), 4)
        case (.sharpness, .sharpness(let v)): sharpness = min(max(v, -4), 4)
        case (.clarity, .clarity(let v)): clarity = min(max(v, -5), 5)
        case (.highISONR, .highISONR(let v)): highISONR = min(max(v, -4), 4)
        case (.monochromaticWC, .monochromaticWC(let v)): monochromaticWC = min(max(v, -9), 9)
        case (.monochromaticMG, .monochromaticMG(let v)): monochromaticMG = min(max(v, -9), 9)
        case (.colorChromeEffect, .colorChromeEffect(let v)): colorChromeEffect = v
        case (.colorChromeFXBlue, .colorChromeFXBlue(let v)): colorChromeFXBlue = v
        case (.grainRoughness, .grainRoughness(let v)): grainRoughness = v
        case (.grainSize, .grainSize(let v)): grainSize = v
        case (.smoothSkin, .smoothSkin(let v)): smoothSkin = v
        default: break // .filmSimulation lives on Recipe, not RecipeParameters
        }
    }

    private static func clampStep(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return (clamped * 2).rounded() / 2
    }
}

extension ParameterValue {
    /// Rebuilds a picker value from a raw option string (camera-facing name).
    static func fromPickerString(_ raw: String, for key: ParameterKey) -> ParameterValue {
        switch key {
        case .filmSimulation: return .filmSimulation(FilmSimulation(rawValue: raw) ?? .classicChrome)
        case .whiteBalance: return .whiteBalance(WhiteBalance(rawValue: raw) ?? .daylight)
        case .dynamicRange: return .dynamicRange(DynamicRange(rawValue: raw) ?? .dr400)
        case .dRangePriority: return .dRangePriority(DRangePriority(rawValue: raw) ?? .off)
        case .areaOptimalDRange: return .areaOptimalDRange(OnOff(rawValue: raw) ?? .on)
        case .colorChromeEffect: return .colorChromeEffect(Strength(rawValue: raw) ?? .strong)
        case .colorChromeFXBlue: return .colorChromeFXBlue(Strength(rawValue: raw) ?? .weak)
        case .grainRoughness: return .grainRoughness(Strength(rawValue: raw) ?? .weak)
        case .grainSize: return .grainSize(GrainSize(rawValue: raw) ?? .small)
        case .smoothSkin: return .smoothSkin(Strength(rawValue: raw) ?? .off)
        default: return SupportRules.defaultValue(for: key)
        }
    }

    /// Raw option identifier for pickers.
    var pickerID: String {
        switch self {
        case .filmSimulation(let v): return v.rawValue
        case .whiteBalance(let v): return v.rawValue
        case .dynamicRange(let v): return v.rawValue
        case .dRangePriority(let v): return v.rawValue
        case .areaOptimalDRange(let v): return v.rawValue
        case .colorChromeEffect(let v), .colorChromeFXBlue(let v), .grainRoughness(let v), .smoothSkin(let v):
            return v.rawValue
        case .grainSize(let v):
            return v.rawValue
        default:
            return displayText
        }
    }

    static func sliderValue(_ double: Double, for key: ParameterKey) -> ParameterValue {
        let snapped = (double * 2).rounded() / 2
        let integer = Int(double.rounded())
        switch key {
        case .highlight: return .highlight(snapped)
        case .shadow: return .shadow(snapped)
        case .color: return .color(integer)
        case .whiteBalanceKelvin: return .whiteBalanceKelvin(integer)
        case .sharpness: return .sharpness(integer)
        case .clarity: return .clarity(integer)
        case .highISONR: return .highISONR(integer)
        case .monochromaticWC: return .monochromaticWC(integer)
        case .monochromaticMG: return .monochromaticMG(integer)
        default: return SupportRules.defaultValue(for: key)
        }
    }

    var isDoubleValued: Bool {
        switch self {
        case .highlight, .shadow: return true
        default: return false
        }
    }

    var doubleValue: Double? {
        switch self {
        case .highlight(let v), .shadow(let v): return v
        default: return nil
        }
    }

    var intValue: Int? {
        switch self {
        case .color(let v), .sharpness(let v), .clarity(let v), .highISONR(let v),
             .monochromaticWC(let v), .monochromaticMG(let v), .whiteBalanceKelvin(let v):
            return v
        default:
            return nil
        }
    }
}
