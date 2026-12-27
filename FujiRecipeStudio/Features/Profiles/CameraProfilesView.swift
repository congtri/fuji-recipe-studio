import SwiftUI

struct CameraProfilesView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        let compact = appState.isCompactHeight
        let outer = appState.areaSpacing

        PanelView(
            title: L("profiles.title"),
            hint: L("profiles.hint"),
            compact: compact,
            trailing: AnyView(connectionPill),
            contentPadding: EdgeInsets(top: compact ? 10 : 14, leading: 18, bottom: compact ? 10 : 14, trailing: 18)
        ) {
            content
        }
        .padding(outer)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bgApp)
    }

    // MARK: Header status

    @ViewBuilder
    private var connectionPill: some View {
        switch appState.connectionState {
        case .connected(let model):
            StatusPill(text: LF("connection.connectedFormat", model.displayName), kind: .success)
                .accessibilityIdentifier("profiles.connectionPill")
        case .connecting:
            StatusPill(text: L("connection.connecting"), kind: .neutral)
                .accessibilityIdentifier("profiles.connectionPill")
        case .disconnecting:
            StatusPill(text: L("connection.disconnecting"), kind: .neutral)
                .accessibilityIdentifier("profiles.connectionPill")
        case .notConnected:
            StatusPill(text: L("connection.notConnected"), kind: .neutral)
                .accessibilityIdentifier("profiles.connectionPill")
        case .failed(let message):
            StatusPill(text: L("connection.failed"), kind: .danger, helpText: message)
                .accessibilityIdentifier("profiles.connectionPill")
        }
    }

    // MARK: Connection states

    @ViewBuilder
    private var content: some View {
        switch appState.connectionState {
        case .notConnected:
            messageState(
                icon: "camera",
                iconColor: Color.accent,
                title: L("profiles.empty.title"),
                message: L("profiles.empty.message"),
                identifier: "profiles.emptyState"
            )
        case .connecting:
            loadingState(title: L("profiles.state.connecting"), identifier: "profiles.connectingState")
        case .disconnecting:
            loadingState(title: L("connection.disconnecting"), identifier: "profiles.disconnectingState")
        case .failed(let message):
            errorState(
                title: L("profiles.error.title"),
                message: message,
                actionTitle: L("connection.action.connect"),
                actionIdentifier: "profiles.connectButton",
                identifier: "profiles.failedState",
                action: { appState.connectCamera() }
            )
        case .connected:
            connectedContent
        }
    }

    @ViewBuilder
    private var connectedContent: some View {
        if let info = appState.cameraInfo {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: appState.areaSpacing) {
                    cameraHeader(info)
                    HStack(alignment: .top, spacing: appState.areaSpacing) {
                        deviceInfoCard(info)
                            .frame(maxWidth: .infinity, alignment: .top)
                        supportedSettingsCard(for: info.model)
                            .frame(maxWidth: .infinity, alignment: .top)
                    }
                    if let profile = appState.connectedCameraProfile {
                        backupCard(profile: profile)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if appState.isLoadingCameraData {
            loadingState(title: L("profiles.state.loading"), identifier: "profiles.loadingState")
        } else {
            errorState(
                title: L("profiles.error.infoTitle"),
                message: appState.cameraInfoError ?? L("profiles.info.unavailableMessage"),
                actionTitle: L("profiles.action.retry"),
                actionIdentifier: "profiles.retryButton",
                identifier: "profiles.infoErrorState",
                action: { appState.retryCameraDataLoad() }
            )
        }
    }

    // MARK: State placeholders

    private func messageState(
        icon: String,
        iconColor: Color,
        title: String,
        message: String,
        identifier: String
    ) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(iconColor)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.textPrimary)
            Text(message)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 420)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func loadingState(title: String, identifier: String) -> some View {
        VStack(spacing: 10) {
            ProgressView()
                .controlSize(.regular)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func errorState(
        title: String,
        message: String,
        actionTitle: String,
        actionIdentifier: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(Color.danger)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.textPrimary)
            Text(message)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 460)
            Button(actionTitle, action: action)
                .buttonStyle(.appBordered)
                .accessibilityIdentifier(actionIdentifier)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    // MARK: Connected camera cards

    private func cameraHeader(_ info: CameraInformation) -> some View {
        HStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.accent)
                .frame(width: 64, height: 64)
                .overlay(
                    Image(systemName: "camera")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Color.white)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(displayValue(info.name))
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityIdentifier("profiles.cameraName")
                Text(displayValue(info.series))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
                    .accessibilityIdentifier("profiles.cameraSeries")
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardShape.fill(Color.bgApp))
        .overlay(cardShape.stroke(Color.line, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profiles.cameraHeader")
    }

    private func deviceInfoCard(_ info: CameraInformation) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle(L("profiles.section.device"))
            infoRow(label: L("profiles.info.name"), value: displayValue(info.name), identifier: "profiles.info.name")
            infoRow(label: L("profiles.field.model"), value: displayValue(info.model.displayName), identifier: "profiles.info.model")
            infoRow(label: L("profiles.info.series"), value: displayValue(info.series), identifier: "profiles.info.series")
            infoRow(label: L("profiles.field.firmware"), value: displayValue(info.firmwareVersion), identifier: "profiles.info.firmware")
            infoRow(label: L("profiles.info.serial"), value: displayValue(info.serialNumber), identifier: "profiles.info.serial")
            infoRow(label: L("profiles.info.connection"), value: displayValue(info.interfaceType), identifier: "profiles.info.connection", showDivider: false)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardShape.fill(Color.bgApp))
        .overlay(cardShape.stroke(Color.line, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profiles.deviceInfo")
    }

    private func supportedSettingsCard(for model: CameraModel) -> some View {
        let rows = SupportRules.featureRows(for: model.generation)
        return VStack(alignment: .leading, spacing: 0) {
            sectionTitle(L("profiles.section.settings"))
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
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardShape.fill(Color.bgApp))
        .overlay(cardShape.stroke(Color.line, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profiles.supportedSettings")
    }

    private func backupCard(profile: CameraProfile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(L("profiles.backup.section"))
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
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardShape.fill(Color.bgApp))
        .overlay(cardShape.stroke(Color.line, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profiles.backupCard")
    }

    // MARK: Helpers

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.textPrimary)
            .padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }

    private func infoRow(
        label: String,
        value: String,
        identifier: String,
        showDivider: Bool = true
    ) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(label)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(value)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.textPrimary)
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
                    .accessibilityIdentifier(identifier)
            }
            .padding(.vertical, 8)
            if showDivider {
                Rectangle()
                    .fill(Color.lineSoft)
                    .frame(height: 1)
            }
        }
    }

    private func displayValue(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? L("profiles.info.unavailable") : trimmed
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
        return L("profiles.backup.none")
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
            VStack(alignment: .leading, spacing: 4) {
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
}
