import SwiftUI
import AppKit

enum RootCoordinateSpace {
    static let name = "FujiRecipeStudioRoot"
}

/// Custom help cursor (arrow with a question mark badge). AppKit does not
/// expose the legacy help cursor, so it is drawn once from system shapes.
@MainActor
enum AppCursors {
    static let help: NSCursor = {
        let size = NSSize(width: 20, height: 20)
        let image = NSImage(size: size)
        image.lockFocus()
        let circle = NSBezierPath(ovalIn: NSRect(x: 2, y: 2, width: 16, height: 16))
        NSColor(hex: 0x20242B, alpha: 0.94).setFill()
        circle.fill()
        NSColor.white.setStroke()
        circle.lineWidth = 1.3
        circle.stroke()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .bold),
            .foregroundColor: NSColor.white
        ]
        let string = NSAttributedString(string: "?", attributes: attributes)
        let stringSize = string.size()
        string.draw(at: NSPoint(x: (20 - stringSize.width) / 2, y: (20 - stringSize.height) / 2 + 0.4))
        image.unlockFocus()
        return NSCursor(image: image, hotSpot: NSPoint(x: 10, y: 10))
    }()

    private static var isHelpPushed = false

    static func pushHelp() {
        guard !isHelpPushed else { return }
        help.push()
        isHelpPushed = true
    }

    static func popHelp() {
        guard isHelpPushed else { return }
        NSCursor.pop()
        isHelpPushed = false
    }
}

/// Dotted underline shown below labels that have an explanation.
struct DottedUnderline: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.width, y: rect.midY))
        return path
    }
}

/// Label with a dotted underline that shows a floating explanation bubble on
/// hover (after a short delay) and immediately on keyboard focus.
struct TooltipLabel: View {
    let text: String
    let tooltipKey: String
    var font: Font = .controlLabel
    var color: Color = .textPrimary

    @Environment(AppState.self) private var appState
    @State private var tooltipID = UUID()
    @State private var anchor: CGRect = .zero
    @State private var isHovering = false
    @State private var isCursorPushed = false
    @State private var hoverTask: Task<Void, Never>?
    @FocusState private var isFocused: Bool

    var body: some View {
        Text(text)
            .font(font)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .overlay(alignment: .bottom) {
                if appState.settings.showTooltips {
                    DottedUnderline()
                        .stroke(Color.underline, style: StrokeStyle(lineWidth: 1, lineCap: .butt, dash: [1.5, 2.2]))
                        .frame(height: 1)
                        .offset(y: 3)
                }
            }
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { anchor = proxy.frame(in: .named(RootCoordinateSpace.name)) }
                        .onChange(of: proxy.frame(in: .named(RootCoordinateSpace.name))) { _, newFrame in
                            anchor = newFrame
                            if appState.tooltip?.id == tooltipID {
                                showNow()
                            }
                        }
                }
            )
            .focusable(appState.settings.showTooltips)
            .focused($isFocused)
            .focusEffectDisabled()
            .onContinuousHover { phase in
                handleHover(phase)
            }
            .onChange(of: isFocused) { _, focused in
                if focused {
                    hoverTask?.cancel()
                    hoverTask = nil
                    showNow()
                } else if !isHovering {
                    appState.hideTooltip(tooltipID)
                }
            }
            .onChange(of: tooltipKey) { _, _ in
                if appState.tooltip?.id == tooltipID {
                    showNow()
                }
            }
            .onChange(of: appState.settings.showTooltips) { _, enabled in
                if !enabled {
                    cancelHover()
                    appState.hideTooltip(tooltipID)
                }
            }
            .onDisappear {
                cancelHover()
                appState.hideTooltip(tooltipID)
            }
    }

    private func handleHover(_ phase: HoverPhase) {
        guard appState.settings.showTooltips else { return }
        switch phase {
        case .active:
            guard !isHovering else { return }
            isHovering = true
            TooltipCursor.pushHelp()
            isCursorPushed = true
            hoverTask?.cancel()
            hoverTask = Task { @MainActor in
                do {
                    try await Task.sleep(for: .milliseconds(450))
                } catch {
                    return
                }
                guard isHovering, !Task.isCancelled else { return }
                showNow()
            }
        case .ended:
            isHovering = false
            cancelHover()
            if !isFocused {
                appState.hideTooltip(tooltipID)
            }
        }
    }

    private func showNow() {
        guard appState.settings.showTooltips, anchor.width > 0, anchor.height > 0 else { return }
        appState.showTooltip(tooltipID, text: L(tooltipKey), anchor: anchor)
    }

    private func cancelHover() {
        hoverTask?.cancel()
        hoverTask = nil
        if isCursorPushed {
            TooltipCursor.popHelp()
            isCursorPushed = false
        }
    }
}

@MainActor
enum TooltipCursor {
    static func pushHelp() { AppCursors.pushHelp() }
    static func popHelp() { AppCursors.popHelp() }
}

// MARK: - Floating bubble layer (root overlay)

private struct TooltipSizePreferenceKey: PreferenceKey {
    static let defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

struct TooltipLayer: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bubbleSize: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                if let tooltip = appState.tooltip {
                    let origin = bubbleOrigin(for: tooltip, container: proxy.size)
                    TooltipBubble(text: tooltip.text)
                        .background(
                            GeometryReader { geometry in
                                Color.clear.preference(key: TooltipSizePreferenceKey.self, value: geometry.size)
                            }
                        )
                        .offset(x: origin.x, y: origin.y)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onPreferenceChange(TooltipSizePreferenceKey.self) { size in
                if size != bubbleSize {
                    bubbleSize = size
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: appState.tooltip)
        }
        .allowsHitTesting(false)
    }

    private func bubbleOrigin(for tooltip: TooltipState, container: CGSize) -> CGPoint {
        let margin: CGFloat = 8
        let gap: CGFloat = 8
        let width = bubbleSize.width
        let height = bubbleSize.height
        let maxX = max(margin, container.width - width - margin)
        let x = min(max(tooltip.anchor.minX, margin), maxX)

        let below = tooltip.anchor.maxY + gap
        let above = tooltip.anchor.minY - gap - height
        let y: CGFloat
        if below + height <= container.height - margin {
            y = below
        } else if above >= margin {
            y = above
        } else {
            y = max(margin, container.height - height - margin)
        }
        return CGPoint(x: x, y: y)
    }
}

private struct TooltipBubble: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .regular))
            .foregroundStyle(Color.white)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 258, alignment: .leading)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(hex: 0x20242B))
            )
            .shadow(color: Color.black.opacity(0.22), radius: 8, x: 0, y: 3)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}
