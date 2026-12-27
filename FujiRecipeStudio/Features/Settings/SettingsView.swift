import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        GeometryReader { proxy in
            let compact = appState.isCompactHeight
            let area = appState.areaSpacing
            let gap: CGFloat = area
            let outer: CGFloat = area
            let width = max(0, (proxy.size.width - outer * 2 - gap) / 2)
            let height = max(0, (proxy.size.height - outer * 2 - gap) / 2)

            VStack(spacing: gap) {
                HStack(spacing: gap) {
                    GeneralSettingsPanel(compact: compact)
                        .frame(width: width, height: height)
                    CameraSettingsPanel(compact: compact)
                        .frame(width: width, height: height)
                }
                HStack(spacing: gap) {
                    PreviewSettingsPanel(compact: compact)
                        .frame(width: width, height: height)
                    AboutSettingsPanel(compact: compact)
                        .frame(width: width, height: height)
                }
            }
            .padding(outer)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .background(Color.bgApp)
    }
}

// MARK: - General

private struct GeneralSettingsPanel: View {
    let compact: Bool
    @Environment(AppState.self) private var appState

    private var appearanceOptions: [PopUpOption] {
        [AppAppearance.system, .light, .dark].map { appearance in
            PopUpOption(id: appearance.rawValue, title: appearanceTitle(appearance))
        }
    }

    private func appearanceTitle(_ appearance: AppAppearance) -> String {
        switch appearance {
        case .system: return L("settings.appearance.system")
        case .light: return L("settings.appearance.light")
        case .dark: return L("settings.appearance.dark")
        }
    }

    private var appearanceBinding: Binding<String> {
        Binding(
            get: { appState.settings.appearance.rawValue },
            set: { raw in
                if let appearance = AppAppearance(rawValue: raw) {
                    appState.setAppearance(appearance)
                }
            }
        )
    }

    private var languageOptions: [PopUpOption] {
        [AppLanguage.system, .english, .vietnamese].map { language in
            PopUpOption(id: language.rawValue, title: languageTitle(language))
        }
    }

    private func languageTitle(_ language: AppLanguage) -> String {
        switch language {
        case .system: return L("settings.language.system")
        case .english: return L("settings.language.english")
        case .vietnamese: return L("settings.language.vietnamese")
        }
    }

    private var languageBinding: Binding<String> {
        Binding(
            get: { appState.settings.language.rawValue },
            set: { raw in
                if let language = AppLanguage(rawValue: raw) {
                    appState.setLanguage(language)
                }
            }
        )
    }

    var body: some View {
        PanelView(
            title: L("settings.general.title"),
            compact: compact,
            contentPadding: EdgeInsets(top: compact ? 2 : 4, leading: 17, bottom: 8, trailing: 17)
        ) {
            VStack(spacing: 0) {
                SettingsRow(title: L("settings.general.appearance"), compact: compact) {
                    PopUpPicker(
                        options: appearanceOptions,
                        selection: appearanceBinding,
                        height: 28,
                        accessibilityLabel: L("settings.general.appearance"),
                        accessibilityIdentifier: "settings.appearance"
                    )
                    .frame(width: 140)
                }
                SettingsRow(title: L("settings.general.language"), compact: compact) {
                    HStack(spacing: 8) {
                        Text(L("settings.restartNote"))
                            .font(.system(size: 10, weight: .regular))
                            .foregroundStyle(Color.textTertiary)
                            .lineLimit(1)
                        PopUpPicker(
                            options: languageOptions,
                            selection: languageBinding,
                            height: 28,
                            accessibilityLabel: L("settings.general.language"),
                            accessibilityIdentifier: "settings.language"
                        )
                        .frame(width: 140)
                    }
                }
                SettingsRow(title: L("settings.general.tooltips"), compact: compact) {
                    AccentToggle(
                        isOn: Binding(
                            get: { appState.settings.showTooltips },
                            set: { appState.setShowTooltips($0) }
                        ),
                        label: L("settings.general.tooltips"),
                        identifier: "settings.tooltipsToggle"
                    )
                }
                SettingsRow(title: L("settings.general.saveOnLeave"), compact: compact, showDivider: false) {
                    AccentToggle(
                        isOn: Binding(
                            get: { appState.settings.saveOnLeaveEditor },
                            set: { appState.setSaveOnLeaveEditor($0) }
                        ),
                        label: L("settings.general.saveOnLeave"),
                        identifier: "settings.saveOnLeaveToggle"
                    )
                }
            }
        }
    }
}

// MARK: - Camera

private struct CameraSettingsPanel: View {
    let compact: Bool
    @Environment(AppState.self) private var appState

    private var generationOptions: [PopUpOption] {
        CameraGeneration.allCases.map { generation in
            PopUpOption(id: String(generation.rawValue), title: generation.pickerTitle)
        }
    }

    private var generationBinding: Binding<String> {
        Binding(
            get: { String(appState.settings.defaultGeneration.rawValue) },
            set: { raw in
                if let value = Int(raw), let generation = CameraGeneration(rawValue: value) {
                    appState.setDefaultGeneration(generation)
                }
            }
        )
    }

    var body: some View {
        PanelView(
            title: L("settings.camera.title"),
            compact: compact,
            contentPadding: EdgeInsets(top: compact ? 2 : 4, leading: 17, bottom: 8, trailing: 17)
        ) {
            VStack(spacing: 0) {
                SettingsRow(
                    title: L("settings.camera.defaultModel"),
                    subtitle: L("settings.camera.defaultModelSubtitle"),
                    compact: compact
                ) {
                    PopUpPicker(
                        options: generationOptions,
                        selection: generationBinding,
                        height: 28,
                        accessibilityLabel: L("settings.camera.defaultModel"),
                        accessibilityIdentifier: "settings.defaultGeneration"
                    )
                    .frame(width: 228)
                }
                SettingsRow(title: L("settings.camera.confirmOverwrite"), compact: compact) {
                    AccentToggle(
                        isOn: Binding(
                            get: { appState.settings.confirmOverwriteSlot },
                            set: { appState.setConfirmOverwriteSlot($0) }
                        ),
                        label: L("settings.camera.confirmOverwrite"),
                        identifier: "settings.confirmOverwriteToggle"
                    )
                }
                SettingsRow(title: L("settings.camera.autoProfile"), compact: compact, showDivider: false) {
                    AccentToggle(
                        isOn: Binding(
                            get: { appState.settings.autoSelectProfileOnConnect },
                            set: { appState.setAutoSelectProfileOnConnect($0) }
                        ),
                        label: L("settings.camera.autoProfile"),
                        identifier: "settings.autoProfileToggle"
                    )
                }
            }
        }
    }
}

// MARK: - Preview

private struct PreviewSettingsPanel: View {
    let compact: Bool
    @Environment(AppState.self) private var appState

    private var qualityOptions: [PopUpOption] {
        PreviewQuality.allCases.map { quality in
            let title = quality == .fast ? L("settings.preview.fast") : L("settings.preview.accurate")
            return PopUpOption(id: quality.rawValue, title: title)
        }
    }

    private var qualityBinding: Binding<String> {
        Binding(
            get: { appState.settings.previewQuality.rawValue },
            set: { raw in
                if let quality = PreviewQuality(rawValue: raw) {
                    appState.setPreviewQuality(quality)
                }
            }
        )
    }

    var body: some View {
        PanelView(
            title: L("settings.preview.title"),
            compact: compact,
            contentPadding: EdgeInsets(top: compact ? 2 : 4, leading: 17, bottom: 8, trailing: 17)
        ) {
            VStack(spacing: 0) {
                SettingsRow(
                    title: L("settings.preview.quality"),
                    subtitle: L("settings.preview.qualitySubtitle"),
                    compact: compact
                ) {
                    PopUpPicker(
                        options: qualityOptions,
                        selection: qualityBinding,
                        height: 28,
                        accessibilityLabel: L("settings.preview.quality"),
                        accessibilityIdentifier: "settings.previewQuality"
                    )
                    .frame(width: 150)
                }
                SettingsRow(title: L("settings.preview.showGrain"), compact: compact, showDivider: false) {
                    AccentToggle(
                        isOn: Binding(
                            get: { appState.settings.showGrainInPreview },
                            set: { appState.setShowGrainInPreview($0) }
                        ),
                        label: L("settings.preview.showGrain"),
                        identifier: "settings.showGrainToggle"
                    )
                }
            }
        }
    }
}

// MARK: - About

private struct AboutSettingsPanel: View {
    let compact: Bool
    @Environment(AppState.self) private var appState

    private var versionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        return version
    }

    private var connectionText: String {
        switch appState.connectionState {
        case .connected(let model):
            return LF("connection.connectedFormat", model.displayName)
        case .connecting:
            return L("connection.connecting")
        case .disconnecting:
            return L("connection.disconnecting")
        case .notConnected:
            return L("connection.notConnected")
        case .failed:
            return L("connection.failed")
        }
    }

    var body: some View {
        PanelView(
            title: L("settings.about.title"),
            compact: compact,
            contentPadding: EdgeInsets(top: compact ? 2 : 4, leading: 17, bottom: 8, trailing: 17)
        ) {
            VStack(spacing: 0) {
                SettingsRow(title: L("settings.about.version"), compact: compact) {
                    Text(versionText)
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.textPrimary)
                        .accessibilityIdentifier("settings.versionValue")
                }
                SettingsRow(title: L("settings.about.connection"), compact: compact, showDivider: false) {
                    Text(connectionText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.textSecondary)
                        .accessibilityIdentifier("settings.connectionValue")
                }
            }
        }
    }
}
