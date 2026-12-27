import Foundation

/// Small localization helper backed by the compiled String Catalog
/// (`Localizable.xcstrings`). Runtime keys are looked up in the bundle for the
/// resolved language, so switching languages takes effect after a restart.
enum L10n {
    nonisolated(unsafe) private static var bundle: Bundle = .main
    nonisolated(unsafe) private static var languageCode: String = "en"

    static var currentLanguageCode: String { languageCode }

    static func configure(language: AppLanguage) {
        let code: String
        switch language {
        case .english: code = "en"
        case .vietnamese: code = "vi"
        case .system: code = systemLanguageCode()
        }
        languageCode = code
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let localizedBundle = Bundle(path: path) {
            bundle = localizedBundle
        } else {
            bundle = .main
        }
    }

    private static func systemLanguageCode() -> String {
        let preferred = Locale.preferredLanguages.first ?? "en"
        return preferred.lowercased().hasPrefix("vi") ? "vi" : "en"
    }

    static func string(_ key: String) -> String {
        let value = bundle.localizedString(forKey: key, value: nil, table: nil)
        return value == key ? Bundle.main.localizedString(forKey: key, value: key, table: nil) : value
    }

    static func format(_ key: String, _ arguments: [CVarArg]) -> String {
        String(format: string(key), locale: Locale.current, arguments: arguments)
    }
}

/// Localized string lookup.
@inline(__always) func L(_ key: String) -> String { L10n.string(key) }

/// Localized format string with arguments.
@inline(__always) func LF(_ key: String, _ arguments: CVarArg...) -> String {
    L10n.format(key, arguments)
}
