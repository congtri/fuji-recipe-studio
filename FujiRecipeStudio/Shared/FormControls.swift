import SwiftUI

/// Search field styled with the control background, line border and a
/// magnifying glass icon.
struct SearchField: View {
    let placeholder: String
    @Binding var text: String
    var identifier: String = "search"
    var accessibilityLabel: String? = nil
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.textSecondary)
                .accessibilityHidden(true)
            TextField(
                "",
                text: $text,
                prompt: Text(placeholder).foregroundStyle(Color.textTertiary)
            )
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(Color.textPrimary)
            .focused($isFocused)
            .accessibilityLabel(Text(accessibilityLabel ?? placeholder))
            .accessibilityIdentifier("\(identifier).field")
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L("common.clearSearch")))
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.controlBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(isFocused ? Color.accent.opacity(0.75) : Color.line, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .onTapGesture { isFocused = true }
    }
}

/// Horizontal settings row with a label (and optional subtitle) on the left
/// and a control on the right, followed by a soft divider.
struct SettingsRow<Control: View>: View {
    let title: String
    let subtitle: String?
    let compact: Bool
    let showDivider: Bool
    @ViewBuilder let control: () -> Control

    init(
        title: String,
        subtitle: String? = nil,
        compact: Bool = false,
        showDivider: Bool = true,
        @ViewBuilder control: @escaping () -> Control
    ) {
        self.title = title
        self.subtitle = subtitle
        self.compact = compact
        self.showDivider = showDivider
        self.control = control
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 10, weight: .regular))
                            .foregroundStyle(Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                control()
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.vertical, compact ? 9 : 12)
            if showDivider {
                Rectangle()
                    .fill(Color.lineSoft)
                    .frame(height: 1)
            }
        }
    }
}

/// Native macOS switch tinted with the accent color.
struct AccentToggle: View {
    let isOn: Binding<Bool>
    let label: String
    let identifier: String

    var body: some View {
        Toggle("", isOn: isOn)
            .toggleStyle(.switch)
            .labelsHidden()
            .tint(Color.accent)
            .controlSize(.small)
            .accessibilityLabel(Text(label))
            .accessibilityIdentifier(identifier)
    }
}

/// Native text field styled like the dropdowns: control background, 1 pt line
/// border, 7 pt corner radius and 12 pt text.
struct FormTextField: View {
    let placeholder: String
    @Binding var text: String
    var identifier: String = ""
    var accessibilityLabel: String = ""
    var onSubmit: (() -> Void)? = nil

    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(
            "",
            text: $text,
            prompt: Text(placeholder).foregroundStyle(Color.textTertiary)
        )
        .textFieldStyle(.plain)
        .font(.system(size: 12))
        .foregroundStyle(Color.textPrimary)
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.controlBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(isFocused ? Color.accent.opacity(0.75) : Color.line, lineWidth: 1)
        )
        .focused($isFocused)
        .onSubmit { onSubmit?() }
        .onChange(of: isFocused) { _, focused in
            if !focused { onSubmit?() }
        }
        .accessibilityLabel(Text(accessibilityLabel.isEmpty ? placeholder : accessibilityLabel))
        .accessibilityIdentifier(identifier)
    }
}
