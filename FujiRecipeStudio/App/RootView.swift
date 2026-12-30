import SwiftUI
import AppKit
import Dispatch
import UniformTypeIdentifiers

struct RootView: View {
    @Environment(AppState.self) private var appState
    @State private var isQuitConfirmationPresented = false

    var body: some View {
        @Bindable var state = appState

        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                SidebarView()
                VStack(spacing: 0) {
                    AppToolbarView()
                    screenContent
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.bgApp)
                }
            }
            TooltipLayer()
                .zIndex(10)
        }
        .coordinateSpace(name: RootCoordinateSpace.name)
        .ignoresSafeArea(.container, edges: .top)
        .frame(minWidth: 1280, minHeight: 740)
        .background(Color.bgApp)
        .background(UndoManagerBinder())
        .background(
            WindowAccessor(
                onWindow: { window in
                    window.titleVisibility = .hidden
                    window.titlebarAppearsTransparent = true
                    window.backgroundColor = NSColor.token("bg.app")
                    if let undoManager = window.undoManager {
                        appState.attachUndoManager(undoManager)
                    }
                    appState.updateWindowSize(window.frame.size)
                },
                onCloseRequest: {
                    isQuitConfirmationPresented = true
                }
            )
        )
        .sheet(item: $state.unsavedPrompt) { prompt in
            UnsavedChangesSheet(prompt: prompt)
        }
        .sheet(item: $state.pendingOverwrite) { pending in
            OverwriteSheet(pending: pending)
        }
        .sheet(item: $state.pendingDeletion) { deletion in
            DeleteConfirmationSheet(deletion: deletion)
        }
        .fileImporter(
            isPresented: $state.isImportPickerPresented,
            // `.frecipe` packages, `.zip` archives and legacy recipe JSON files.
            allowedContentTypes: [.json, .zip, .data],
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
        .alert(
            L("import.failedTitle"),
            isPresented: Binding(
                get: { appState.importErrorMessage != nil },
                set: { presented in
                    if !presented { appState.importErrorMessage = nil }
                }
            )
        ) {
            Button(L("common.ok"), role: .cancel) {
                appState.importErrorMessage = nil
            }
        } message: {
            Text(appState.importErrorMessage ?? "")
        }
        .alert(
            appState.packageNotice?.title ?? "",
            isPresented: Binding(
                get: { appState.packageNotice != nil },
                set: { presented in
                    if !presented { appState.packageNotice = nil }
                }
            )
        ) {
            Button(L("common.ok"), role: .cancel) {
                appState.packageNotice = nil
            }
        } message: {
            Text(appState.packageNotice?.message ?? "")
        }
        .alert(
            L("package.saveFailedTitle"),
            isPresented: Binding(
                get: { appState.packageErrorMessage != nil },
                set: { presented in
                    if !presented { appState.packageErrorMessage = nil }
                }
            )
        ) {
            Button(L("common.ok"), role: .cancel) {
                appState.packageErrorMessage = nil
            }
        } message: {
            Text(appState.packageErrorMessage ?? "")
        }
        .alert(
            L("quit.title"),
            isPresented: $isQuitConfirmationPresented
        ) {
            Button(L("common.cancel"), role: .cancel) {}
            Button(L("quit.confirm"), role: .destructive) {
                NSApp.terminate(nil)
            }
        } message: {
            Text(
                appState.isDirty
                    ? LF("quit.unsavedMessage", appState.currentRecipe.name)
                    : L("quit.message")
            )
        }
        .onChange(of: appState.screen) { _, _ in
            appState.hideAllTooltips()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            appState.flushPendingSaves()
            tearDownCameraSynchronously()
        }
    }

    @ViewBuilder
    private var screenContent: some View {
        switch appState.screen {
        case .editor:
            RecipeEditorView()
        case .transfer:
            CameraTransferView()
        case .library:
            RecipeLibraryView()
        case .profiles:
            CameraProfilesView()
        case .settings:
            SettingsView()
        }
    }

    /// Closes the camera session and finalizes the Fujifilm SDK on quit.
    /// `willTerminate` is synchronous, so wait briefly for the transport actor.
    private func tearDownCameraSynchronously() {
        let transport = appState.transport
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached {
            await transport.disconnect()
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 2.0)
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let url = urls.first {
                appState.importRecipe(from: url)
            }
        case .failure(let error):
            let nsError = error as NSError
            if nsError.code != NSUserCancelledError {
                appState.importErrorMessage = error.localizedDescription
            }
        }
    }
}
