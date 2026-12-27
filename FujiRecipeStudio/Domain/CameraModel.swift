import Foundation

/// The supported camera generations.
///
/// Raw values are stable generation levels used by persistence and the
/// parameter support table: 0 = X-T1 (X-Trans II), 1 = X-T3 era (X-Trans III,
/// also X-T2), 2 = X-T4 era, 3 = X-T5 era, 4 = X-T6.
enum CameraGeneration: Int, Codable, Comparable, CaseIterable, Identifiable, Sendable {
    case gen2 = 0   // X-T1
    case gen3 = 1   // X-T2, X-T3, X-T30, X-Pro2
    case gen4 = 2   // X-T4, X-Pro3, X-E4, X-T30 II, X-S10, X100V
    case gen5 = 3   // X-T5, X-H2, X-H2S, X-T30 III, X100VI
    case gen6 = 4   // X-T6

    var id: Int { rawValue }

    static func < (lhs: CameraGeneration, rhs: CameraGeneration) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// User-facing group label (not localized: it names camera families).
    var groupName: String {
        switch self {
        case .gen2: return "Gen 2 (X-Trans II)"
        case .gen3: return "Gen 3 (X-Trans III)"
        case .gen4: return "Gen 4 (X-Trans IV)"
        case .gen5: return "Gen 5 (X-Trans V)"
        case .gen6: return "Gen 6 (X-Trans VI)"
        }
    }

    var familyName: String {
        switch self {
        case .gen2: return "X-T1"
        case .gen3: return "X-T2 / X-T3 / X-T30 / X-Pro2"
        case .gen4: return "X-T4 / X-Pro3 / X-E4 / X-T30 II / X-S10 / X100V"
        case .gen5: return "X-T5 / X-H2 / X-H2S / X-T30 III / X100VI"
        case .gen6: return "X-T6"
        }
    }

    var representativeModel: CameraModel {
        switch self {
        case .gen2: return .xt1
        case .gen3: return .xt3
        case .gen4: return .xt4
        case .gen5: return .xt5
        case .gen6: return .xt6
        }
    }

    var models: [CameraModel] {
        CameraModel.allCases.filter { $0.generation == self }
    }

    /// Title used in the editor generation picker.
    var pickerTitle: String {
        "\(groupName) · \(representativeModel.displayName)"
    }
}

enum CameraModel: String, Codable, CaseIterable, Identifiable, Sendable {
    case xt1
    case xt2, xt3, xt30, xpro2
    case xt4, xpro3, xe4, xt30ii, xs10, x100v
    case xt5, xh2, xh2s, xt30iii, x100vi
    case xt6
    // Additional cameras supported by the Fujifilm X/GFX Camera SDK
    // (SDK Programming Reference, section 1.2 "Supported Cameras").
    case gfx50s, gfx50r, gfx100, gfx100s, gfx50sii
    case xs20
    case gfx100ii, gfx100sii
    case xm5
    case gfx100rf
    case gfxEterna55

    var id: String { rawValue }

    var generation: CameraGeneration {
        switch self {
        case .xt1:
            return .gen2
        case .xt2, .xt3, .xt30, .xpro2, .gfx50s, .gfx50r:
            return .gen3
        case .xt4, .xpro3, .xe4, .xt30ii, .xs10, .x100v, .gfx100, .gfx100s, .gfx50sii:
            return .gen4
        case .xt5, .xh2, .xh2s, .xt30iii, .x100vi, .xs20, .xm5, .gfx100ii, .gfx100sii, .gfx100rf, .gfxEterna55:
            return .gen5
        case .xt6:
            return .gen6
        }
    }

    /// Product family used in camera information displays.
    var seriesName: String {
        switch self {
        case .gfx50s, .gfx50r, .gfx100, .gfx100s, .gfx50sii,
             .gfx100ii, .gfx100sii, .gfx100rf, .gfxEterna55:
            return "GFX Series"
        default:
            return "X Series"
        }
    }

    var displayName: String {
        switch self {
        case .xt1: return "X-T1"
        case .xt2: return "X-T2"
        case .xt3: return "X-T3"
        case .xt30: return "X-T30"
        case .xpro2: return "X-Pro2"
        case .xt4: return "X-T4"
        case .xpro3: return "X-Pro3"
        case .xe4: return "X-E4"
        case .xt30ii: return "X-T30 II"
        case .xs10: return "X-S10"
        case .x100v: return "X100V"
        case .xt5: return "X-T5"
        case .xh2: return "X-H2"
        case .xh2s: return "X-H2S"
        case .xt30iii: return "X-T30 III"
        case .x100vi: return "X100VI"
        case .xt6: return "X-T6"
        case .gfx50s: return "GFX 50S"
        case .gfx50r: return "GFX 50R"
        case .gfx100: return "GFX 100"
        case .gfx100s: return "GFX 100S"
        case .gfx50sii: return "GFX 50S II"
        case .xs20: return "X-S20"
        case .gfx100ii: return "GFX 100 II"
        case .gfx100sii: return "GFX 100S II"
        case .xm5: return "X-M5"
        case .gfx100rf: return "GFX 100RF"
        case .gfxEterna55: return "GFX ETERNA 55"
        }
    }

    var groupName: String { generation.groupName }
    var familyName: String { generation.familyName }

    /// Picker title that groups models by generation.
    var pickerTitle: String {
        "\(displayName) — \(groupName)"
    }

    /// Resolves the `<model>_strProduct` value reported by `XSDK_GetDeviceInfo`
    /// (for example "X-T4", "GFX100S" or "FUJIFILM X-T5") to a model.
    init?(productName: String) {
        let key = Self.productKey(productName)
        guard !key.isEmpty,
              let match = Self.allCases.first(where: { Self.productKey($0.displayName) == key }) else {
            return nil
        }
        self = match
    }

    private static func productKey(_ value: String) -> String {
        let uppercased = value.uppercased()
        var key = uppercased.filter { $0.isLetter || $0.isNumber }
        if key.hasPrefix("FUJIFILM") {
            key.removeFirst("FUJIFILM".count)
        }
        return key
    }
}
