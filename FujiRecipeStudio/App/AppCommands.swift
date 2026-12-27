import SwiftUI

/// Menu bar commands and keyboard shortcuts (implementation spec section 12).
struct AppCommands: Commands {
    let appState: AppState

    var body: some Commands {
        // File
        CommandGroup(replacing: .newItem) {
            Button(L("menu.newRecipe")) {
                appState.requestNewRecipe()
            }
            .keyboardShortcut("n", modifiers: .command)

            Button(L("menu.open")) {
                appState.requestOpenPackage()
            }
            .keyboardShortcut("o", modifiers: .command)

            Divider()

            Button(L("menu.saveRecipe")) {
                appState.save()
            }
            .keyboardShortcut("s", modifiers: .command)

            Button(L("menu.exportPackage")) {
                appState.requestPackageExport()
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])

            Button(L("menu.duplicateRecipe")) {
                appState.duplicate(appState.currentRecipe)
            }
            .keyboardShortcut("d", modifiers: [.command, .shift])

            Button(L("menu.deleteRecipe")) {
                deleteSelectedRecipe()
            }
        }

        // Edit
        CommandGroup(replacing: .undoRedo) {
            Button(L("menu.undo")) {
                appState.undo()
            }
            .keyboardShortcut("z", modifiers: .command)

            Button(L("menu.redo")) {
                appState.redo()
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])

            Divider()

            Button(L("menu.resetRecipe")) {
                appState.revert()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
        }

        // View (standard View menu items remain)
        CommandGroup(after: .toolbar) {
            Divider()
            Button(L("menu.showEditor")) {
                appState.screen = .editor
            }
            .keyboardShortcut("1", modifiers: .command)

            Button(L("menu.myRecipes")) {
                appState.screen = .recipes
            }
            .keyboardShortcut("2", modifiers: .command)

            Button(L("menu.cameraTransfer")) {
                appState.screen = .transfer
            }
            .keyboardShortcut("3", modifiers: .command)

            Button(L("menu.recipeLibrary")) {
                appState.screen = .library
            }
            .keyboardShortcut("4", modifiers: .command)

            Button(L("menu.cameraProfiles")) {
                appState.screen = .profiles
            }
            .keyboardShortcut("5", modifiers: .command)

            Button(L("menu.settings")) {
                appState.screen = .settings
            }
        }

        // macOS Settings menu item (⌘,)
        CommandGroup(replacing: .appSettings) {
            Button(L("menu.settings")) {
                appState.screen = .settings
            }
            .keyboardShortcut(",", modifiers: .command)
        }

        // Camera
        CommandMenu(L("menu.camera")) {
            Button(L("menu.sendToCamera")) {
                appState.screen = .transfer
            }
            .keyboardShortcut("t", modifiers: [.command, .shift])

            Button(L("menu.writeSelectedSlot")) {
                appState.requestWriteToSelectedSlot()
            }
            .keyboardShortcut(.return, modifiers: .command)
        }

        // Help
        CommandGroup(after: .help) {
            Divider()
            Link(L("menu.fujifilmDocs"), destination: URL(string: "https://fujifilm-x.com/")!)
        }
    }

    private func deleteSelectedRecipe() {
        guard appState.screen == .recipes,
              let id = appState.selectedRecipeID,
              let recipe = appState.recipes.first(where: { $0.id == id }) else {
            return
        }
        appState.requestDeleteRecipe(recipe)
    }
}
