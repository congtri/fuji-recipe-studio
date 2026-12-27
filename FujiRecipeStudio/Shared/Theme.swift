import SwiftUI
import AppKit

// MARK: - Color tokens (backed by Assets.xcassets color sets)

extension Color {
    static let bgApp = Color("bg.app")
    static let bgPanel = Color("bg.panel")
    static let bgPanelFooter = Color("bg.panelFooter")
    static let bgSidebar = Color("bg.sidebar")
    static let bgSidebarSelected = Color("bg.sidebarSelected")
    static let bgSidebarHover = Color("bg.sidebarHover")
    static let line = Color("line")
    static let lineSoft = Color("line.soft")
    static let textPrimary = Color("text.primary")
    static let textSecondary = Color("text.secondary")
    static let textTertiary = Color("text.tertiary")
    static let accent = Color("accent")
    static let accentSoft = Color("accent.soft")
    static let accentBorder = Color("accent.border")
    static let success = Color("success")
    static let successBg = Color("success.bg")
    static let successBorder = Color("success.border")
    static let dotConnected = Color("dot.connected")
    static let controlBg = Color("control.bg")
    static let darkButton = Color("dark.button")
    static let wbFrame = Color("wb.frame")
    static let wbFrameBorder = Color("wb.frameBorder")
    static let sidebarText = Color("sidebar.text")
    static let sidebarSecondary = Color("sidebar.secondary")
    static let sidebarSection = Color("sidebar.section")
    static let sidebarIconSelected = Color("sidebar.iconSelected")
    static let sidebarNote = Color("sidebar.note")
    static let selectedRing = Color("selected.ring")
    static let underline = Color("underline")
    static let borderedText = Color("button.bordered.text")
    static let danger = Color("danger")
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255
        let g = CGFloat((hex >> 8) & 0xFF) / 255
        let b = CGFloat(hex & 0xFF) / 255
        self.init(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    /// Dynamic catalog color (light/dark variants) for AppKit views.
    static func token(_ name: String) -> NSColor {
        NSColor(named: NSColor.Name(name)) ?? .windowBackgroundColor
    }
}

// MARK: - Typography

extension Font {
    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    static let screenTitle = Font.system(size: 15, weight: .bold)
    static let panelTitle = Font.system(size: 13, weight: .semibold)
    static let panelHint = Font.system(size: 11, weight: .regular)
    static let controlLabel = Font.system(size: 12, weight: .semibold)
    static let controlValue = Font.system(size: 11, weight: .regular)
    static let helperText = Font.system(size: 10, weight: .regular)
    static let sectionLabel = Font.system(size: 10, weight: .semibold)
    static let tableHeader = Font.system(size: 10, weight: .semibold)
    static let tableCell = Font.system(size: 12, weight: .regular)
    static let footnote = Font.system(size: 10, weight: .regular)
    static let previewTitle = Font.system(size: 18, weight: .bold)
}

// MARK: - Button styles

struct BorderedButtonStyle: ButtonStyle {
    var compact: Bool = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11 : 12, weight: .semibold))
            .foregroundStyle(Color.borderedText)
            .padding(.horizontal, compact ? 9 : 14)
            .padding(.vertical, compact ? 5 : 7)
            .background(
                RoundedRectangle(cornerRadius: compact ? 6 : 8, style: .continuous)
                    .fill(Color.bgPanel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 6 : 8, style: .continuous)
                    .stroke(Color.line, lineWidth: 1)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.78 : 1) : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: compact ? 6 : 8, style: .continuous))
    }
}

struct ProminentButtonStyle: ButtonStyle {
    var destructive: Bool = false
    var compact: Bool = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 6 : 8, style: .continuous)
        configuration.label
            .font(.system(size: compact ? 11 : 12, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, compact ? 9 : 14)
            .padding(.vertical, compact ? 5 : 7)
            .background(shape.fill(destructive ? Color.danger : Color.accent))
            .opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.4)
            .contentShape(shape)
    }
}

struct DarkButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(shape.fill(Color.darkButton))
            .opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.4)
            .contentShape(shape)
    }
}

extension ButtonStyle where Self == BorderedButtonStyle {
    static var appBordered: BorderedButtonStyle { BorderedButtonStyle() }
    static var smallBordered: BorderedButtonStyle { BorderedButtonStyle(compact: true) }
}

extension ButtonStyle where Self == ProminentButtonStyle {
    static var appProminent: ProminentButtonStyle { ProminentButtonStyle() }
    static var appDestructive: ProminentButtonStyle { ProminentButtonStyle(destructive: true) }
}

extension ButtonStyle where Self == DarkButtonStyle {
    static var appDark: DarkButtonStyle { DarkButtonStyle() }
}

// MARK: - Helpers

extension View {
    /// Applies a soft card shadow used by panels and floating bubbles.
    func panelShadow() -> some View {
        shadow(color: Color.black.opacity(0.06), radius: 14, x: 0, y: 8)
    }
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}
