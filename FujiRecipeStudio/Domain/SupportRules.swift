import Foundation

// MARK: - Film simulation and white balance availability

extension FilmSimulation {
    /// Minimum camera generation that supports this simulation.
    var minimumGeneration: CameraGeneration {
        switch self {
        case .provia, .velvia, .astia, .proNegHi, .proNegStd, .monochrome:
            return .gen2
        case .classicChrome:
            // Added to the X-T1 by firmware 3.00.
            return .gen2
        case .classicNeg, .acros:
            return .gen3
        case .eternaCinema, .eternaBleachBypass:
            return .gen4
        case .nostalgicNeg, .realaAce:
            return .gen5
        }
    }
}

extension WhiteBalance {
    /// Minimum camera generation that supports this white balance option.
    var minimumGeneration: CameraGeneration {
        switch self {
        case .autoAmbiancePriority, .autoWhitePriority:
            return .gen5
        case .daylight, .auto, .shade, .fluorescent1, .fluorescent2, .fluorescent3,
             .incandescent, .underwater, .colorTemperature:
            return .gen2
        }
    }
}

// MARK: - SupportRules

/// Single source of truth for what each camera generation supports. Used by
/// the editor, the profile feature lists, and the camera transfer plan.
enum SupportRules {

    static func isSupported(_ key: ParameterKey, on generation: CameraGeneration) -> Bool {
        let spec = ParameterSpec.spec(for: key)
        guard generation >= spec.minimumGeneration else { return false }
        if let maximum = spec.maximumGeneration, generation > maximum { return false }
        return true
    }

    static func isFilmSimulationSupported(_ film: FilmSimulation, on generation: CameraGeneration) -> Bool {
        generation >= film.minimumGeneration
    }

    static func isWhiteBalanceSupported(_ wb: WhiteBalance, on generation: CameraGeneration) -> Bool {
        generation >= wb.minimumGeneration
    }

    static func supportedFilmSimulations(on generation: CameraGeneration) -> [FilmSimulation] {
        FilmSimulation.allCases.filter { isFilmSimulationSupported($0, on: generation) }
    }

    static func supportedWhiteBalances(on generation: CameraGeneration) -> [WhiteBalance] {
        WhiteBalance.allCases.filter { isWhiteBalanceSupported($0, on: generation) }
    }

    /// Picker options for a key on a generation. Unsupported options are
    /// removed, not disabled. Returns nil for slider keys.
    static func options(for key: ParameterKey, on generation: CameraGeneration) -> [String]? {
        switch key {
        case .filmSimulation:
            return supportedFilmSimulations(on: generation).map(\.rawValue)
        case .whiteBalance:
            return supportedWhiteBalances(on: generation).map(\.rawValue)
        default:
            guard ParameterSpec.spec(for: key).control == .picker else { return nil }
            switch key {
            case .dynamicRange: return DynamicRange.allCases.map(\.rawValue)
            case .dRangePriority: return DRangePriority.allCases.map(\.rawValue)
            case .areaOptimalDRange: return OnOff.allCases.map(\.rawValue)
            case .colorChromeEffect, .colorChromeFXBlue, .grainRoughness, .smoothSkin:
                return Strength.allCases.map(\.rawValue)
            case .grainSize: return GrainSize.allCases.map(\.rawValue)
            default: return nil
            }
        }
    }

    /// The specification default value for a key (film simulation is handled
    /// separately because it lives on `Recipe`).
    static func defaultValue(for key: ParameterKey) -> ParameterValue {
        ParameterSpec.spec(for: key).defaultValue
    }

    /// Tooltip key; Highlight & Shadow wording changes by generation.
    static func tooltipKey(for key: ParameterKey, on generation: CameraGeneration) -> String {
        if key == .highlight || key == .shadow {
            return generation <= .gen4 ? "tooltip.highlightShadow.legacy" : "tooltip.highlightShadow.modern"
        }
        return ParameterSpec.spec(for: key).tooltipKey
    }

    /// Monochromatic Color sliders are only shown for ACROS and MONOCHROME.
    static func isMonochromaticKey(_ key: ParameterKey) -> Bool {
        key == .monochromaticWC || key == .monochromaticMG
    }

    static func showsMonochromaticRow(for film: FilmSimulation, on generation: CameraGeneration) -> Bool {
        film.isMonochromatic
            && isSupported(.monochromaticWC, on: generation)
            && isSupported(.monochromaticMG, on: generation)
    }

    /// Whether an option value is valid on a generation. Non film/WB pickers
    /// accept all options when the control itself is supported.
    static func isValueSupported(_ value: ParameterValue, for key: ParameterKey, on generation: CameraGeneration) -> Bool {
        switch (key, value) {
        case (.filmSimulation, .filmSimulation(let film)):
            return isFilmSimulationSupported(film, on: generation)
        case (.whiteBalance, .whiteBalance(let wb)):
            return isWhiteBalanceSupported(wb, on: generation)
        case (.whiteBalanceKelvin, .whiteBalanceKelvin(let kelvin)):
            return isSupported(key, on: generation)
                && ColorTemperatureCapabilities.referenceRange.contains(kelvin)
        default:
            return isSupported(key, on: generation)
        }
    }

    /// Minimum generation needed to open a recipe without discarding its
    /// film simulation or white balance. Used when opening a recipe whose
    /// options are newer than the editor's current generation.
    static func minimumGenerationRequired(filmSimulation: FilmSimulation, whiteBalance: WhiteBalance) -> CameraGeneration {
        let required = max(filmSimulation.minimumGeneration.rawValue, whiteBalance.minimumGeneration.rawValue)
        return CameraGeneration(rawValue: required) ?? .gen4
    }

    /// Feature rows for Camera Profiles, generated from the same spec.
    static func featureRows(for generation: CameraGeneration) -> (supported: [ParameterKey], unsupported: [ParameterKey]) {
        var supported: [ParameterKey] = []
        var unsupported: [ParameterKey] = []
        for key in ParameterKey.editorOrder {
            if isSupported(key, on: generation) {
                supported.append(key)
            } else {
                unsupported.append(key)
            }
        }
        return (supported, unsupported)
    }
}
