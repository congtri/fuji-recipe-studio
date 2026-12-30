import SwiftUI
import AppKit

/// NSViewRepresentable that hands the hosting NSWindow to the app and reports
/// frame-size changes so the layout can adapt to compact heights and widths.
struct WindowAccessor: NSViewRepresentable {
    let onWindow: @MainActor (NSWindow) -> Void
    var onCloseRequest: (@MainActor () -> Void)? = nil

    func makeNSView(context: Context) -> WindowProbeView {
        let view = WindowProbeView()
        view.onWindow = onWindow
        view.onCloseRequest = onCloseRequest
        return view
    }

    func updateNSView(_ nsView: WindowProbeView, context: Context) {
        nsView.onWindow = onWindow
        nsView.onCloseRequest = onCloseRequest
        if let window = nsView.window {
            nsView.attach(to: window)
        }
    }

    @MainActor
    final class WindowProbeView: NSView {
        var onWindow: ((NSWindow) -> Void)?
        var onCloseRequest: (() -> Void)?
        private weak var observedWindow: NSWindow?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            attach(to: window)
        }

        @objc private func closeButtonPressed(_ sender: Any?) {
            onCloseRequest?()
        }

        /// Routes the titlebar close button through `onCloseRequest` so the app
        /// can ask for confirmation before exiting.
        private func installCloseButtonTarget(on window: NSWindow) {
            guard onCloseRequest != nil,
                  let button = window.standardWindowButton(.closeButton) else { return }
            button.target = self
            button.action = #selector(closeButtonPressed(_:))
        }

        func attach(to window: NSWindow?) {
            guard let window else { return }
            installCloseButtonTarget(on: window)
            if observedWindow === window { return }
            observedWindow = window

            window.styleMask.insert(.fullSizeContentView)
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.backgroundColor = NSColor.token("bg.app")
            window.tabbingMode = .disallowed
            // Minimum window frame: 1280 × 800 pt (content is ~748 pt tall).
            window.minSize = NSSize(width: 1280, height: 800)

            // Keep the window reachable. The system can place a new or restored
            // window outside every screen (e.g. a display was disconnected, or
            // the screen arrangement changed while launching); in that case
            // center it on the main screen's visible area.
            ensureWindowIsOnScreen(window)
            let observedWindow = window
            DispatchQueue.main.async { [weak self] in
                self?.ensureWindowIsOnScreen(observedWindow)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.ensureWindowIsOnScreen(observedWindow)
            }

            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(windowDidResize(_:)), name: NSWindow.didResizeNotification, object: window)
            center.addObserver(self, selector: #selector(windowDidResize(_:)), name: NSWindow.didChangeScreenNotification, object: window)
            center.addObserver(self, selector: #selector(windowDidMove(_:)), name: NSWindow.didMoveNotification, object: window)
            center.addObserver(self, selector: #selector(screenParametersDidChange(_:)), name: NSApplication.didChangeScreenParametersNotification, object: nil)

            onWindow?(window)
        }

        /// Centers `window` on the main screen when its frame (or its title
        /// strip) does not intersect any attached screen's visible area.
        func ensureWindowIsOnScreen(_ window: NSWindow) {
            let screens = NSScreen.screens
            guard !screens.isEmpty else { return }
            let frame = window.frame
            let titleStrip = NSRect(x: frame.minX, y: frame.maxY - 40, width: frame.width, height: 40)
            let isReachable = screens.contains { screen in
                let visible = screen.visibleFrame
                return visible.intersects(frame) && visible.intersects(titleStrip)
            }
            #if DEBUG
            // UI tests drive the app through the primary display (the one at
            // the screen origin); when the test data-directory override is
            // active, keep the window there even if the system launched it on
            // a secondary display.
            if ProcessInfo.processInfo.environment["FUJI_RECIPE_STUDIO_DATA_DIR"] != nil, let primary = screens.first {
                let onPrimary = window.screen.map { $0.frame == primary.frame } ?? false
                let visibleOnPrimary = primary.visibleFrame
                if !onPrimary || !visibleOnPrimary.intersects(frame) || !visibleOnPrimary.intersects(titleStrip) {
                    center(window, in: visibleOnPrimary)
                }
                return
            }
            #endif
            guard !isReachable else { return }
            center(window, in: (NSScreen.main ?? screens[0]).visibleFrame)
        }

        /// Resizes `window` to fit and centers it inside `visibleFrame`.
        private func center(_ window: NSWindow, in visible: NSRect) {
            let frame = window.frame
            let size = NSSize(width: min(frame.width, visible.width), height: min(frame.height, visible.height))
            let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
            window.setFrame(NSRect(origin: origin, size: size), display: true)
        }

        @objc private func windowDidMove(_ notification: Notification) {
            if let window {
                ensureWindowIsOnScreen(window)
            }
        }

        @objc private func screenParametersDidChange(_ notification: Notification) {
            if let window {
                ensureWindowIsOnScreen(window)
            }
        }

        @objc private func windowDidResize(_ notification: Notification) {
            if let window {
                onWindow?(window)
            }
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }
    }
}

/// Attaches the window's environment `UndoManager` to `AppState`.
struct UndoManagerBinder: View {
    @Environment(AppState.self) private var appState
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onAppear {
                if let undoManager {
                    appState.attachUndoManager(undoManager)
                }
            }
    }
}
