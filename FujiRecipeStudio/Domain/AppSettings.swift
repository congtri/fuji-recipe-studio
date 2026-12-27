import Foundation

enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case system, english, vietnamese

    var id: String { rawValue }
}

enum PreviewQuality: String, Codable, CaseIterable, Identifiable, Sendable {
    case fast = "Fast"
    case accurate = "Accurate"

    var id: String { rawValue }
}

enum AppAppearance: String, Codable, CaseIterable, Identifiable, Sendable {
    case system, light, dark

    var id: String { rawValue }
}

struct AppSettings: Codable, Equatable, Sendable {
    var appearance: AppAppearance = .system
    var language: AppLanguage = .system
    var showTooltips: Bool = true
    var saveOnLeaveEditor: Bool = false
    var defaultGeneration: CameraGeneration = .gen4
    var confirmOverwriteSlot: Bool = true
    var autoSelectProfileOnConnect: Bool = true
    var previewQuality: PreviewQuality = .fast
    var showGrainInPreview: Bool = true

    static let `default` = AppSettings()

    init() {}

    private enum CodingKeys: String, CodingKey {
        case appearance, language, showTooltips, saveOnLeaveEditor, defaultGeneration,
             confirmOverwriteSlot, autoSelectProfileOnConnect, previewQuality, showGrainInPreview
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        appearance = (try? c.decode(AppAppearance.self, forKey: .appearance)) ?? d.appearance
        language = (try? c.decode(AppLanguage.self, forKey: .language)) ?? d.language
        showTooltips = (try? c.decode(Bool.self, forKey: .showTooltips)) ?? d.showTooltips
        saveOnLeaveEditor = (try? c.decode(Bool.self, forKey: .saveOnLeaveEditor)) ?? d.saveOnLeaveEditor
        defaultGeneration = (try? c.decode(CameraGeneration.self, forKey: .defaultGeneration)) ?? d.defaultGeneration
        confirmOverwriteSlot = (try? c.decode(Bool.self, forKey: .confirmOverwriteSlot)) ?? d.confirmOverwriteSlot
        autoSelectProfileOnConnect = (try? c.decode(Bool.self, forKey: .autoSelectProfileOnConnect)) ?? d.autoSelectProfileOnConnect
        previewQuality = (try? c.decode(PreviewQuality.self, forKey: .previewQuality)) ?? d.previewQuality
        showGrainInPreview = (try? c.decode(Bool.self, forKey: .showGrainInPreview)) ?? d.showGrainInPreview
    }
}
