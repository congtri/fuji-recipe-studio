import Foundation

enum WriteEntryKey: Hashable, Sendable {
    case parameter(ParameterKey)
    case wbShiftR
    case wbShiftB
}

extension WriteEntryKey {
    /// Localization key for the setting's display name.
    var labelKey: String {
        switch self {
        case .parameter(let key): return ParameterSpec.spec(for: key).labelKey
        case .wbShiftR: return "param.wbShiftR.label"
        case .wbShiftB: return "param.wbShiftB.label"
        }
    }
}

struct WriteEntry: Identifiable, Equatable, Sendable {
    let key: WriteEntryKey
    let labelKey: String
    let valueText: String

    var id: String {
        switch key {
        case .parameter(let key): return key.rawValue
        case .wbShiftR: return "wbShiftR"
        case .wbShiftB: return "wbShiftB"
        }
    }
}

struct SkippedParameter: Identifiable, Equatable, Sendable {
    let key: ParameterKey
    let labelKey: String

    var id: String { key.rawValue }
}

/// The exact list of values that will be written to a camera for a given
/// recipe and generation, plus the values that are dropped and why.
struct WritePlan: Equatable, Sendable {
    let entries: [WriteEntry]
    let skipped: [SkippedParameter]
    let sanitizedParameters: RecipeParameters
    let writtenFilmSimulation: FilmSimulation
    /// False when the recipe's film simulation itself is not supported.
    let isFilmSimulationSupported: Bool

    var writtenCount: Int { entries.count }

    var skippedLabelKeys: [String] { skipped.map(\.labelKey) }
}

enum RecipeWriter {

    /// Builds the transfer plan from section 7.4 of the implementation spec.
    /// Throws when a value that would be written is outside its spec range.
    static func plan(parameters: RecipeParameters, filmSimulation: FilmSimulation, generation: CameraGeneration) throws -> WritePlan {
        var entries: [WriteEntry] = []
        var skipped: [SkippedParameter] = []
        var sanitized = parameters

        let filmSupported = SupportRules.isFilmSimulationSupported(filmSimulation, on: generation)
        let writtenFilm: FilmSimulation = filmSupported ? filmSimulation : .classicChrome

        for key in ParameterKey.editorOrder {
            if key == .filmSimulation {
                if filmSupported {
                    entries.append(WriteEntry(key: .parameter(.filmSimulation), labelKey: "param.filmSimulation.label", valueText: filmSimulation.rawValue))
                } else {
                    skipped.append(SkippedParameter(key: .filmSimulation, labelKey: "param.filmSimulation.label"))
                }
                continue
            }

            // Skip keys the model does not support.
            guard SupportRules.isSupported(key, on: generation) else {
                skipped.append(SkippedParameter(key: key, labelKey: ParameterSpec.spec(for: key).labelKey))
                if key != .wbShift {
                    sanitized.set(SupportRules.defaultValue(for: key), for: key)
                }
                continue
            }

            // Monochromatic values are only used with ACROS / MONOCHROME.
            if SupportRules.isMonochromaticKey(key), !filmSimulation.isMonochromatic {
                skipped.append(SkippedParameter(key: key, labelKey: ParameterSpec.spec(for: key).labelKey))
                sanitized.set(SupportRules.defaultValue(for: key), for: key)
                continue
            }

            if key == .wbShift {
                let r = sanitized.wbShiftR
                let b = sanitized.wbShiftB
                guard (-9...9).contains(r) else {
                    throw CameraTransportError.writeFailed(LF("error.invalidParameter", L("param.wbShiftR.label")))
                }
                guard (-9...9).contains(b) else {
                    throw CameraTransportError.writeFailed(LF("error.invalidParameter", L("param.wbShiftB.label")))
                }
                entries.append(WriteEntry(key: .wbShiftR, labelKey: "param.wbShiftR.label", valueText: ParameterFormatter.signedInt(r)))
                entries.append(WriteEntry(key: .wbShiftB, labelKey: "param.wbShiftB.label", valueText: ParameterFormatter.signedInt(b)))
                continue
            }

            if key == .whiteBalance, !SupportRules.isWhiteBalanceSupported(sanitized.whiteBalance, on: generation) {
                sanitized.whiteBalance = .daylight
            }

            // Kelvin is only part of the transfer when Color Temperature WB is
            // active. Other modes neither write nor report it, and the stored
            // Kelvin value is kept for when the user switches back.
            if key == .whiteBalanceKelvin, sanitized.whiteBalance != .colorTemperature {
                continue
            }

            let value = sanitized.value(for: key)
            try validate(value, for: key, generation: generation)
            entries.append(WriteEntry(
                key: .parameter(key),
                labelKey: ParameterSpec.spec(for: key).labelKey,
                valueText: value.displayText
            ))
        }

        return WritePlan(
            entries: entries,
            skipped: skipped,
            sanitizedParameters: sanitized,
            writtenFilmSimulation: writtenFilm,
            isFilmSimulationSupported: filmSupported
        )
    }

    static func plan(for recipe: Recipe, generation: CameraGeneration) throws -> WritePlan {
        try plan(parameters: recipe.parameters, filmSimulation: recipe.filmSimulation, generation: generation)
    }

    /// Validates a value that will actually be written.
    static func validate(_ value: ParameterValue, for key: ParameterKey, generation: CameraGeneration) throws {
        let spec = ParameterSpec.spec(for: key)
        switch (key, value) {
        case (.filmSimulation, .filmSimulation(let film)):
            guard SupportRules.isFilmSimulationSupported(film, on: generation) else {
                throw CameraTransportError.unsupportedParameter(key)
            }
        case (.whiteBalance, .whiteBalance(let wb)):
            guard SupportRules.isWhiteBalanceSupported(wb, on: generation) else {
                throw CameraTransportError.unsupportedParameter(key)
            }
        case (_, let value):
            if let range = spec.doubleRange, let v = value.doubleValue {
                guard range.contains(v) else {
                    throw CameraTransportError.writeFailed(LF("error.invalidParameter", L(spec.labelKey)))
                }
            } else if let range = spec.intRange, let v = value.intValue {
                guard range.contains(v) else {
                    throw CameraTransportError.writeFailed(LF("error.invalidParameter", L(spec.labelKey)))
                }
            } else if key == .wbShift {
                guard case .wbShift(let r, let b) = value, (-9...9).contains(r), (-9...9).contains(b) else {
                    throw CameraTransportError.writeFailed(LF("error.invalidParameter", L(spec.labelKey)))
                }
            }
        }
    }
}
