import SwiftUI

struct PopUpOption: Identifiable, Equatable {
    let id: String
    let title: String
    var groupTitle: String? = nil
}

/// Styled dropdown matching the design: control background, 1 pt line border,
/// 7 pt corner radius, 12 pt text and a chevron on the right. Unsupported
/// options are simply absent from `options`.
struct PopUpPicker: View {
    let options: [PopUpOption]
    @Binding var selection: String
    var placeholder: String = ""
    var height: CGFloat = 28
    var fontSize: CGFloat = 12
    var isEnabled: Bool = true
    /// Set false when an enclosing unsupported group already applies 38% opacity.
    var dimsWhenDisabled: Bool = true
    var accessibilityLabel: String = ""
    var accessibilityIdentifier: String? = nil

    private var selectedTitle: String {
        if let match = options.first(where: { $0.id == selection }) {
            return match.title
        }
        return placeholder.isEmpty ? selection : placeholder
    }

    var body: some View {
        Menu {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                if index > 0, let group = option.groupTitle,
                   group != options[index - 1].groupTitle {
                    Divider()
                }
                Button {
                    selection = option.id
                } label: {
                    if option.id == selection {
                        Label(option.title, systemImage: "checkmark")
                    } else {
                        Text(option.title)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(selectedTitle)
                    .font(.system(size: fontSize))
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(Color.textSecondary)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.controlBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Color.line, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .disabled(!isEnabled)
        .opacity(isEnabled || !dimsWhenDisabled ? 1 : 0.38)
        .allowsHitTesting(isEnabled)
        .accessibilityLabel(Text(accessibilityLabel.isEmpty ? selectedTitle : accessibilityLabel))
        .accessibilityValue(Text(selectedTitle))
        .modifier(OptionalAccessibilityIdentifier(identifier: accessibilityIdentifier))
    }
}

struct OptionalAccessibilityIdentifier: ViewModifier {
    let identifier: String?

    func body(content: Content) -> some View {
        if let identifier {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }
}

extension View {
    func accessibilityIdentifier(optional identifier: String?) -> some View {
        modifier(OptionalAccessibilityIdentifier(identifier: identifier))
    }
}
