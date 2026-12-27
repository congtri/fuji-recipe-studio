import SwiftUI

struct CameraProfilesView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        let compact = appState.isCompactHeight
        let outer: CGFloat = appState.areaSpacing

        PanelView(
            title: L("profiles.title"),
            hint: L("profiles.hint"),
            compact: compact,
            trailing: AnyView(
                Button {
                    appState.addProfile()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                        Text(L("profiles.new"))
                    }
                }
                .buttonStyle(.appBordered)
                .accessibilityIdentifier("profiles.new")
            ),
            footer: AnyView(footer),
            contentPadding: EdgeInsets(top: compact ? 8 : 12, leading: 17, bottom: compact ? 10 : 14, trailing: 17),
            footerPadding: EdgeInsets(top: 10, leading: 17, bottom: 11, trailing: 17)
        ) {
            GeometryReader { geometry in
                let gap: CGFloat = appState.areaSpacing
                let listWidth: CGFloat = min(300, max(220, geometry.size.width * 0.32))
                let detailWidth = max(0, geometry.size.width - listWidth - gap)
                HStack(alignment: .top, spacing: gap) {
                    profileList
                        .frame(width: listWidth)
                    if let profile = appState.selectedProfile {
                        ProfileDetailEditor(profile: profile, compact: compact)
                            .id(profile.id)
                            .frame(width: detailWidth)
                    } else {
                        Text(L("profiles.empty"))
                            .font(.system(size: 12))
                            .foregroundStyle(Color.textSecondary)
                            .frame(width: detailWidth, alignment: .leading)
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            }
        }
        .padding(outer)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bgApp)
    }

    private var profileList: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 8) {
                ForEach(Array(appState.profiles.enumerated()), id: \.element.id) { index, profile in
                    ProfileRow(
                        profile: profile,
                        isSelected: appState.selectedProfile?.id == profile.id,
                        index: index
                    )
                }
            }
            // Keep the card border and selected ring inside the scroll clip.
            .padding(2)
        }
        .scrollIndicators(.hidden)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            if let profile = appState.selectedProfile {
                Button {
                    appState.requestDeleteProfile(profile)
                } label: {
                    Text(L("profiles.delete"))
                }
                .buttonStyle(.appBordered)
                .disabled(appState.profiles.count <= 1)
                .accessibilityIdentifier("profiles.delete")

                Button {
                    appState.setDefaultProfile(profile.id)
                } label: {
                    Text(profile.isDefault ? L("profiles.defaultProfileButton") : L("profiles.setDefault"))
                }
                .buttonStyle(.appProminent)
                .disabled(profile.isDefault)
                .accessibilityIdentifier("profiles.setDefault")
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

private struct ProfileRow: View {
    let profile: CameraProfile
    let isSelected: Bool
    let index: Int
    @Environment(AppState.self) private var appState

    var body: some View {
        // Matches the custom slot button style (inner accent border plus outer
        // selected ring), sized to the profile row's own content.
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button {
            appState.selectProfile(profile.id)
        } label: {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(profile.model.displayName)
                        .font(.system(size: 10, weight: .regular))
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if profile.isDefault {
                    Text(L("profiles.defaultBadge"))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color.success)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule(style: .continuous).fill(Color.successBg))
                        .overlay(Capsule(style: .continuous).stroke(Color.successBorder, lineWidth: 1))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                shape.fill(isSelected ? Color.accentSoft : Color.bgPanel)
            )
            .overlay(
                shape.strokeBorder(isSelected ? Color.accent : Color.line, lineWidth: 1)
            )
            .padding(3)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? Color.selectedRing : Color.clear, lineWidth: 2)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityValue(Text(isSelected ? L("common.selected") : ""))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("profiles.row.\(index)")
    }

    private var accessibilityLabel: String {
        var parts = [profile.name, profile.model.displayName]
        if profile.isDefault { parts.append(L("profiles.defaultBadge")) }
        return parts.joined(separator: ", ")
    }
}

private struct ProfileDetailEditor: View {
    let profile: CameraProfile
    let compact: Bool
    @Environment(AppState.self) private var appState

    @State private var nameDraft: String
    @State private var firmwareDraft: String
    @State private var nameError = false

    init(profile: CameraProfile, compact: Bool) {
        self.profile = profile
        self.compact = compact
        _nameDraft = State(initialValue: profile.name)
        _firmwareDraft = State(initialValue: profile.firmwareVersion)
    }

    private var modelOptions: [PopUpOption] {
        CameraGeneration.allCases.flatMap { generation in
            generation.models.map { model in
                PopUpOption(
                    id: model.rawValue,
                    title: "\(model.displayName) — \(generation.groupName)",
                    groupTitle: generation.groupName
                )
            }
        }
    }

    private var modelBinding: Binding<String> {
        Binding(
            get: { profile.model.rawValue },
            set: { raw in
                if let model = CameraModel(rawValue: raw) {
                    appState.setProfileModel(profile.id, to: model)
                }
            }
        )
    }

    var body: some View {
        let rows = SupportRules.featureRows(for: profile.model.generation)

        VStack(alignment: .leading, spacing: compact ? 9 : 12) {
            fieldGroup(labelKey: "profiles.field.name") {
                FormTextField(
                    placeholder: L("profiles.field.namePlaceholder"),
                    text: $nameDraft,
                    identifier: "profiles.nameField",
                    accessibilityLabel: L("profiles.field.name"),
                    onSubmit: commitName
                )
                if nameError {
                    Text(L("profiles.nameError"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.danger)
                        .accessibilityIdentifier("profiles.nameError")
                }
            }

            fieldGroup(labelKey: "profiles.field.model") {
                PopUpPicker(
                    options: modelOptions,
                    selection: modelBinding,
                    height: 28,
                    accessibilityLabel: L("profiles.field.model"),
                    accessibilityIdentifier: "profiles.modelPicker"
                )
            }

            fieldGroup(labelKey: "profiles.field.firmware") {
                FormTextField(
                    placeholder: L("profiles.firmwarePlaceholder"),
                    text: $firmwareDraft,
                    identifier: "profiles.firmwareField",
                    accessibilityLabel: L("profiles.field.firmware"),
                    onSubmit: commitFirmware
                )
            }

            fieldGroup(labelKey: "profiles.backup.section") {
                VStack(alignment: .leading, spacing: 5) {
                    Button {
                        appState.backupSettingsToProfile(profile.id)
                    } label: {
                        HStack(spacing: 5) {
                            if appState.backingUpProfileID == profile.id {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.down.circle")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            Text(L(appState.backingUpProfileID == profile.id ? "profiles.backup.inProgressButton" : "profiles.backup.button"))
                        }
                    }
                    .buttonStyle(.appBordered)
                    .disabled(!appState.canBackupProfile(profile))
                    .help(L("profiles.backup.help"))
                    .accessibilityIdentifier("profiles.backupButton")

                    Text(backupStatusText(for: profile))
                        .font(.system(size: 10, weight: .regular))
                        .foregroundStyle(appState.profileBackupStatusIsError ? Color.danger : Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("profiles.backupStatus")
                }
            }

            HStack(alignment: .top, spacing: 24) {
                FeatureList(
                    title: L("profiles.supported"),
                    keys: rows.supported,
                    isSupported: true,
                    identifier: "profiles.supportedList"
                )
                FeatureList(
                    title: L("profiles.notSupported"),
                    keys: rows.unsupported,
                    isSupported: false,
                    identifier: "profiles.unsupportedList"
                )
            }
            .padding(.top, compact ? 4 : 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: nameDraft) { _, newValue in
            if nameError, !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                nameError = false
            }
        }
    }

    private func fieldGroup<Content: View>(labelKey: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L(labelKey))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.textPrimary)
            content()
        }
    }

    private func backupStatusText(for profile: CameraProfile) -> String {
        if let status = appState.profileBackupStatus, !status.isEmpty {
            return status
        }
        if appState.backingUpProfileID == profile.id {
            return L("profiles.backup.inProgress")
        }
        if let backup = profile.backup {
            return backup.summary
        }
        guard let connected = appState.connectedModel else {
            return L("profiles.backup.notConnected")
        }
        if profile.model != connected {
            return LF("profiles.backup.modelMismatch", profile.model.displayName, connected.displayName)
        }
        return L("profiles.backup.none")
    }

    private func commitName() {
        let trimmed = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            nameError = true
            return
        }
        nameError = false
        nameDraft = trimmed
        appState.renameProfile(profile.id, to: trimmed)
    }

    private func commitFirmware() {
        let trimmed = firmwareDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        firmwareDraft = trimmed
        appState.setProfileFirmware(profile.id, to: trimmed)
    }
}

private struct FeatureList: View {
    let title: String
    let keys: [ParameterKey]
    let isSupported: Bool
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: compactSpacing) {
                ForEach(keys, id: \.self) { key in
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Circle()
                            .fill(isSupported ? Color.dotConnected : Color.textTertiary)
                            .frame(width: 6, height: 6)
                        Text(L(ParameterSpec.spec(for: key).labelKey))
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(isSupported ? Color.textPrimary : Color.textTertiary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private var compactSpacing: CGFloat { 4 }
}
