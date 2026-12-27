import SwiftUI

enum StatusPillKind {
    case success
    case neutral
    case danger
}

/// Capsule pill with a 7 pt dot and 12 pt text.
struct StatusPill: View {
    let text: String
    var kind: StatusPillKind = .success
    var helpText: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(textColor)
                .lineLimit(1)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(Capsule(style: .continuous).fill(backgroundColor))
        .overlay(Capsule(style: .continuous).stroke(borderColor, lineWidth: 1))
        .help(helpText ?? "")
        .accessibilityElement(children: .combine)
    }

    private var dotColor: Color {
        switch kind {
        case .success: return Color.dotConnected
        case .neutral: return Color.textTertiary
        case .danger: return Color.danger
        }
    }

    private var textColor: Color {
        switch kind {
        case .success: return Color.success
        case .neutral: return Color.textSecondary
        case .danger: return Color.danger
        }
    }

    private var backgroundColor: Color {
        switch kind {
        case .success: return Color.successBg
        case .neutral: return Color.bgPanelFooter
        case .danger: return Color.danger.opacity(0.08)
        }
    }

    private var borderColor: Color {
        switch kind {
        case .success: return Color.successBorder
        case .neutral: return Color.line
        case .danger: return Color.danger.opacity(0.3)
        }
    }
}
