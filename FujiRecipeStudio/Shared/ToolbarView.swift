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
            configureBackground()
        }

        required init?(coder: NSCoder) {
            super.init(coder: coder)
            configureBackground()
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            applyBackground()
        }

        private func configureBackground() {
            wantsLayer = true
            applyBackground()
        }

        private func applyBackground() {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                layer?.backgroundColor = NSColor.token("bg.panel").cgColor
            }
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
///
/// In the editor, double-clicking the recipe name turns it into an inline text
/// field: Return (or clicking away) commits the new name, Escape cancels.
struct ToolbarTitleView: View {
    @Environment(AppState.self) private var appState
    @State private var isRenaming = false
    @State private var draftName = ""
    @FocusState private var nameFieldFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            if appState.screen == .editor {
                if isRenaming {
                    renameField
                } else {
                    recipeNameLabel
                }

                if appState.isDirty {
                    Text("● " + L("toolbar.unsaved"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.accent)
                        .lineLimit(1)
                        .fixedSize()
                        .allowsHitTesting(false)
                        .accessibilityIdentifier("toolbar.unsaved")
                }
            } else {
                Text(L(appState.screen.titleKey))
                    .font(.screenTitle)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("toolbar.screenTitle")
            }
        }
        // Topbar text is window chrome, not selectable content; clicks outside
        // the recipe name fall through to the window-drag background.
        .textSelection(.disabled)
        .onChange(of: appState.screen) { _, screen in
            if screen != .editor { cancelRename() }
        }
        .onChange(of: appState.currentRecipe.id) { _, _ in
            cancelRename()
        }
    }

    private var recipeNameLabel: some View {
        Text(appState.currentRecipe.name)
            .font(.screenTitle)
            .foregroundStyle(Color.textPrimary)
            .lineLimit(1)
            .truncationMode(.tail)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                beginRename()
            }
            .help(L("toolbar.renameHelp"))
            .accessibilityLabel(Text(L("toolbar.recipeName")))
            .accessibilityValue(Text(appState.currentRecipe.name))
            .accessibilityHint(Text(L("toolbar.renameHelp")))
            .accessibilityIdentifier("toolbar.recipeName")
    }

    private var renameField: some View {
        TextField("", text: $draftName)
            .textFieldStyle(.plain)
            .font(.screenTitle)
            .foregroundStyle(Color.textPrimary)
            .frame(minWidth: 140, maxWidth: 360)
            .focused($nameFieldFocused)
            .onSubmit {
                commitRename()
            }
            .onExitCommand {
                cancelRename()
            }
            .onAppear {
                nameFieldFocused = true
            }
            .onChange(of: nameFieldFocused) { _, focused in
                if !focused, isRenaming {
                    commitRename()
                }
            }
            .accessibilityLabel(Text(L("toolbar.recipeName")))
            .accessibilityIdentifier("toolbar.recipeNameField")
    }

    private func beginRename() {
        guard appState.screen == .editor else { return }
        draftName = appState.currentRecipe.name
        isRenaming = true
    }

    /// Applies the typed name through the existing rename path (undoable,
    /// marks the recipe as unsaved). Blank names are ignored.
    private func commitRename() {
        guard isRenaming else { return }
        let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        isRenaming = false
        nameFieldFocused = false
        if !trimmed.isEmpty, trimmed != appState.currentRecipe.name {
            appState.setRecipeName(trimmed)
        }
    }

    private func cancelRename() {
        guard isRenaming else { return }
        isRenaming = false
        nameFieldFocused = false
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

    private var connectionPill: some View {
        let pill = connectionPillContent
        return Button {
            appState.toggleConnection()
        } label: {
            StatusPill(text: pill.text, kind: pill.kind, helpText: pill.detail)
        }
        .buttonStyle(.plain)
        .disabled(pill.isBusy)
        .help(pill.detail ?? pill.actionHelp ?? "")
        .accessibilityLabel(Text(pill.text))
        .accessibilityHint(Text(pill.actionHelp ?? ""))
    }

    private var connectionPillContent: (
        text: String,
        kind: StatusPillKind,
        detail: String?,
        actionHelp: String?,
        isBusy: Bool
    ) {
        switch appState.connectionState {
        case .connected(let model):
            return (
                LF("connection.connectedFormat", model.displayName),
                .success,
                nil,
                appState.usesDemoTransport ? nil : L("connection.action.disconnect"),
                false
            )
        case .connecting:
            return (L("connection.connecting"), .neutral, nil, nil, true)
        case .disconnecting:
            return (L("connection.disconnecting"), .neutral, nil, nil, true)
        case .notConnected:
            return (
                L("connection.notConnected"),
                .neutral,
                nil,
                L("connection.action.connect"),
                false
            )
        case .failed(let message):
            return (L("connection.failed"), .danger, message, L("connection.action.connect"), false)
        }
    }
}
