import SwiftUI

@main
struct FujiRecipeStudioApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .preferredColorScheme(.light)
        }
        .defaultSize(width: 1440, height: 900)
        .commands {
            AppCommands(appState: appState)
        }
    }
}
