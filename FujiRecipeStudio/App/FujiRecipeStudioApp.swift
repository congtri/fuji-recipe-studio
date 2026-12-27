import Foundation
import SwiftUI

@main
struct FujiRecipeStudioApp: App {
    /// Unit tests are hosted inside the app. Do not let the idle app instance
    /// auto-connect to a real camera there: its SDK polling would race with
    /// SDK lifecycle changes made by the tests.
    private static var isUnitTestHost: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    @State private var appState = AppState(autoConnect: !FujiRecipeStudioApp.isUnitTestHost)

    private var preferredColorScheme: ColorScheme? {
        switch appState.settings.appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .preferredColorScheme(preferredColorScheme)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
        .commands {
            AppCommands(appState: appState)
        }
    }
}
