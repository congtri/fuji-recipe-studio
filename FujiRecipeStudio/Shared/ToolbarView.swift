import SwiftUI
import AppKit

/// 52 pt content toolbar to the right of the sidebar. It holds the
/// recipe/screen title on the left and the connection pill + action buttons on
/// the right, with `Spacing.area` horizontal padding on both edges.
struct AppToolbarView: View {
    @Environment(AppState.self) private var appState

    static let height: CGFloat = 52

    var body: some View {
        let area = appState.areaSpacing
        ZStack(alignment: .leading) {
            // Dragging the empty toolbar background moves the window like the
            // native titlebar did.
            WindowDragView()
            HStack(spacing: 0) {
                ToolbarTitleView()
                Spacer(minLength: 8)
                ToolbarActionsView()
            }
            .padding(.horizontal, area)
            .textSelection(.disabled)
        }
        .frame(height: Self.height)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.line)
                .frame(height: 1)
        }
    }
}

/// Invisible AppKit view behind the toolbar content that lets a click-drag on
/// empty toolbar space move the window.
private struct WindowDragView: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            layer?.backgroundColor = NSColor.white.cgColor
        }

        required init?(coder: NSCoder) {
            super.init(coder: coder)
            wantsLayer = true
            layer?.backgroundColor = NSColor.white.cgColor
        }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }

    func makeNSView(context: Context) -> DragView {
        DragView()
    }

    func updateNSView(_ nsView: DragView, context: Context) {}
}

/// Leading toolbar content: non-selectable screen title (the recipe name in
/// the editor) followed by the "● Unsaved changes" accent label when needed.
struct ToolbarTitleView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        HStack(spacing: 10) {
            if appState.screen == .editor {
                Text(appState.currentRecipe.name)
                    .font(.screenTitle)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .accessibilityLabel(Text(L("toolbar.recipeName")))
                    .accessibilityValue(Text(appState.currentRecipe.name))
                    .accessibilityIdentifier("toolbar.recipeName")

                if appState.isDirty {
                    Text("● " + L("toolbar.unsaved"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.accent)
                        .lineLimit(1)
                        .fixedSize()
                        .accessibilityIdentifier("toolbar.unsaved")
                }
            } else {
                Text(L(appState.screen.titleKey))
                    .font(.screenTitle)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityIdentifier("toolbar.screenTitle")
            }
        }
        // Topbar text is window chrome, not selectable content; clicks and
        // drags on the title fall through to the window-drag background.
        .textSelection(.disabled)
        .allowsHitTesting(false)
    }
}

/// Trailing toolbar content: camera status pill + Import / Reset / Send to
/// camera / Save recipe.
struct ToolbarActionsView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        HStack(spacing: 8) {
            if appState.showsConnectionPill {
                connectionPill
                    .accessibilityIdentifier("toolbar.connectionPill")
            }

            Button {
                appState.isImportPickerPresented = true
            } label: {
                Text(L("toolbar.import"))
            }
            .buttonStyle(.appBordered)
            .accessibilityIdentifier("toolbar.import")
            .help(L("toolbar.importHelp"))

            Button {
                appState.requestPackageExport()
            } label: {
                Text(L("toolbar.export"))
            }
            .buttonStyle(.appBordered)
            .accessibilityIdentifier("toolbar.export")
            .help(L("toolbar.exportHelp"))

            Button {
                appState.revert()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 10, weight: .semibold))
                    Text(L("toolbar.reset"))
                }
            }
            .buttonStyle(.appBordered)
            .disabled(!appState.isDirty)
            .accessibilityIdentifier("toolbar.reset")
            .help(L("toolbar.resetHelp"))

            Button {
                appState.screen = .transfer
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 10, weight: .bold))
                    Text(L("toolbar.sendToCamera"))
                }
            }
            .buttonStyle(.appDark)
            .accessibilityIdentifier("toolbar.send")
            .help(L("toolbar.sendHelp"))

            Button {
                appState.save()
            } label: {
                Text(L("toolbar.saveRecipe"))
            }
            .buttonStyle(.appProminent)
            .accessibilityIdentifier("toolbar.save")
            .help(L("toolbar.saveHelp"))
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private var connectionPill: some View {
        switch appState.connectionState {
        case .connected(let model):
            StatusPill(text: LF("connection.connectedFormat", model.displayName), kind: .success)
        case .connecting:
            StatusPill(text: L("connection.connecting"), kind: .neutral)
        case .notConnected:
            StatusPill(text: L("connection.notConnected"), kind: .neutral)
        case .failed(let message):
            StatusPill(text: L("connection.failed"), kind: .danger, helpText: message)
        }
    }
}
