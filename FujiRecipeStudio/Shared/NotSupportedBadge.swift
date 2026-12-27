import SwiftUI

/// Small outlined label shown at the trailing edge of an unsupported control
/// group's header.
struct NotSupportedBadge: View {
    var modelDisplayName: String? = nil

    var body: some View {
        Text(L("common.notSupported"))
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(Color.textTertiary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(Color.line, lineWidth: 1)
            )
            .layoutPriority(1)
            .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        if let modelDisplayName {
            return LF("common.notSupportedOn", modelDisplayName)
        }
        return L("common.notSupported")
    }
}
