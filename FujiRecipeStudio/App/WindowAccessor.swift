import SwiftUI
import AppKit

/// NSViewRepresentable that hands the hosting NSWindow to the app and reports
/// frame-size changes so the layout can adapt to compact heights and widths.
struct WindowAccessor: NSViewRepresentable {
    let onWindow: @MainActor (NSWindow) -> Void

    func makeNSView(context: Context) -> WindowProbeView {
        let view = WindowProbeView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: WindowProbeView, context: Context) {
        nsView.onWindow = onWindow
        if let window = nsView.window {
            nsView.attach(to: window)
        }
    }

    @MainActor
    final class WindowProbeView: NSView {
        var onWindow: ((NSWindow) -> Void)?
        private weak var observedWindow: NSWindow?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            attach(to: window)
        }

        func attach(to window: NSWindow?) {
            guard let window else { return }
            if observedWindow === window { return }
            observedWindow = window

            window.styleMask.insert(.fullSizeContentView)
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 1.0)
            window.tabbingMode = .disallowed
            // Minimum window frame: 1280 × 800 pt (content is ~748 pt tall).
            window.minSize = NSSize(width: 1280, height: 800)

            NotificationCenter.default.addObserver(
                self,
                selector: #selector(windowDidResize(_:)),
                name: NSWindow.didResizeNotification,
                object: window
            )
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(windowDidResize(_:)),
                name: NSWindow.didChangeScreenNotification,
                object: window
            )

            if let undoManager = window.undoManager {
                onWindow?(window)
            } else {
                onWindow?(window)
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
