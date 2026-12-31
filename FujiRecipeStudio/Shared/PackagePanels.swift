import AppKit
import UniformTypeIdentifiers

/// Native open/save panels for `.frecipe` packages. The package services are
/// UI-independent; only this helper talks to AppKit panels.
@MainActor
enum PackagePanels {
    /// Content type for the custom `.frecipe` extension.
    static var packageContentType: UTType {
        UTType(filenameExtension: RecipePackageConstants.fileExtension) ?? .zip
    }

    /// Save panel used by "Export": the caller writes the validated package to
    /// the returned destination. Presented as a sheet on the key window, like
    /// the import and photo panels.
    static func chooseExportDestination(
        suggestedFileName: String,
        completion: @escaping @MainActor (URL?) -> Void
    ) {
        let panel = NSSavePanel()
        panel.title = L("menu.exportPackage")
        panel.nameFieldStringValue = suggestedFileName
        panel.allowedContentTypes = [packageContentType]
        panel.allowsOtherFileTypes = false
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false

        let handleSelection: (NSApplication.ModalResponse) -> Void = { response in
            let chosen = response == .OK ? panel.url : nil
            Task { @MainActor in
                completion(normalizedExportURL(chosen))
            }
        }
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: window, completionHandler: handleSelection)
        } else {
            handleSelection(panel.runModal())
        }
    }

    /// The `.frecipe` extension is dynamic (not declared in Info.plist), so
    /// make sure it is present even if the panel did not append it.
    private static func normalizedExportURL(_ url: URL?) -> URL? {
        guard let url else { return nil }
        if url.pathExtension.lowercased() != RecipePackageConstants.fileExtension {
            return url.appendingPathExtension(RecipePackageConstants.fileExtension)
        }
        return url
    }

    /// Folder chooser used by the camera recipe backup. The caller writes one
    /// `.frecipe` package per non-empty C1–C7 slot into the selected folder.
    static func chooseBackupFolder(completion: @escaping @MainActor (URL?) -> Void) {
        let panel = NSOpenPanel()
        panel.title = L("transfer.backupFolderTitle")
        panel.message = L("transfer.backupFolderMessage")
        panel.prompt = L("transfer.backupFolderPrompt")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        let handleSelection: (NSApplication.ModalResponse) -> Void = { response in
            let chosen = response == .OK ? panel.url : nil
            Task { @MainActor in
                completion(chosen)
            }
        }
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: window, completionHandler: handleSelection)
        } else {
            handleSelection(panel.runModal())
        }
    }

    /// Open panel used by File > Open…: accepts `.frecipe` packages, `.zip`
    /// archives and legacy recipe JSON files. The importer validates content.
    static func chooseRecipeToOpen() -> URL? {
        let panel = NSOpenPanel()
        panel.title = L("menu.open")
        panel.allowedContentTypes = [.json, .zip, .data]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        return panel.runModal() == .OK ? panel.url : nil
    }
}
