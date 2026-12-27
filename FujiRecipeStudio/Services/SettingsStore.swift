import Foundation

/// Persistence boundary for `AppSettings`, backed by `RecipeStore`'s
/// `settings.json`.
final class SettingsStore: @unchecked Sendable {
    private let store: RecipeStore

    init(store: RecipeStore) {
        self.store = store
    }

    func load() -> AppSettings {
        store.loadSettings()
    }

    func save(_ settings: AppSettings) {
        store.saveSettings(settings)
    }

    func saveSync(_ settings: AppSettings) {
        store.saveSettingsSync(settings)
    }
}
