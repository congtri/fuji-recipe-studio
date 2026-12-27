import AppKit
import XCTest

final class FujiRecipeStudioUITests: XCTestCase {
    private var app: XCUIApplication!
    private var dataDirectoryName: String!

    override func setUpWithError() throws {
        continueAfterFailure = false
        dataDirectoryName = "uitest-\(UUID().uuidString)"
        launchFreshApp()
    }

    override func tearDownWithError() throws {
        app?.terminate()
        if let dataDirectoryName {
            let containerTmp = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Containers/com.example.FujiRecipeStudio/Data/tmp", isDirectory: true)
            try? FileManager.default.removeItem(at: containerTmp.appendingPathComponent(dataDirectoryName, isDirectory: true))
        }
    }

    private func launchFreshApp() {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES"]
        app.launchEnvironment["FUJI_RECIPE_STUDIO_DATA_DIR"] = dataDirectoryName
        // Keep UI tests deterministic: use the in-memory demo transport instead
        // of probing real cameras through the Fujifilm SDK.
        app.launchEnvironment["FUJI_RECIPE_STUDIO_TRANSPORT"] = "stub"
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "App did not reach the foreground")
    }

    // MARK: - Helpers

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// SwiftUI exposes text content either as the accessibility label or as the
    /// accessibility value depending on how the `Text` was constructed. Tests
    /// care about the visible text, so accept whichever one is populated.
    private func text(of target: XCUIElement) -> String {
        guard target.exists else { return "" }
        let label = target.label
        if !label.isEmpty { return label }
        if let value = target.value as? String { return value }
        return ""
    }

    private func text(_ identifier: String) -> String {
        text(of: element(identifier))
    }

    /// True when a visible static text shows `expected` as its label or value.
    /// Uses `.count` rather than `.firstMatch` because predicate-based
    /// `firstMatch` elements do not resolve `.exists` reliably on macOS.
    private func hasStaticText(_ expected: String) -> Bool {
        app.staticTexts.matching(NSPredicate(format: "label == %@", expected)).count > 0
            || app.staticTexts.matching(NSPredicate(format: "value == %@", expected)).count > 0
    }

    private func waitForStaticText(_ expected: String, timeout: TimeInterval = 6) {
        if waitUntil(timeout: timeout, { self.hasStaticText(expected) }) { return }
        XCTFail("Static text '\(expected)' did not appear")
    }

    @discardableResult
    private func waitFor(_ target: XCUIElement, timeout: TimeInterval = 6, _ message: String = "") -> Bool {
        let exists = target.waitForExistence(timeout: timeout)
        if !exists {
            XCTFail("Element did not appear: \(target)\(message.isEmpty ? "" : " — \(message)")")
        }
        return exists
    }

    private func waitUntil(timeout: TimeInterval = 6, _ condition: @escaping () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return condition()
    }

    private func waitForText(_ identifier: String, equals expected: String, timeout: TimeInterval = 6) {
        let target = element(identifier)
        if waitUntil(timeout: timeout, { target.exists && self.text(of: target) == expected }) { return }
        let actual = target.exists ? text(of: target) : "<missing>"
        XCTFail("Expected \(identifier) to show '\(expected)', got '\(actual)'")
    }

    private func waitForTextContaining(_ identifier: String, _ needle: String, timeout: TimeInterval = 6) {
        let target = element(identifier)
        if waitUntil(timeout: timeout, { target.exists && self.text(of: target).contains(needle) }) { return }
        let actual = target.exists ? text(of: target) : "<missing>"
        XCTFail("Expected \(identifier) to contain '\(needle)', got '\(actual)'")
    }

    /// Opens a SwiftUI `Menu` picker and selects the item with the given title.
    /// The popup is a transient `NSMenu`; if the first click only activates the
    /// window, retry before failing.
    private func clickMenuOption(identifier: String, optionTitle: String) {
        let picker = element(identifier)
        waitFor(picker)
        let item = app.menuItems.matching(NSPredicate(format: "title == %@", optionTitle)).firstMatch
        for _ in 1...4 {
            picker.click()
            if item.waitForExistence(timeout: 2.5) {
                item.click()
                return
            }
            app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        let visible = app.menuItems.matching(NSPredicate(format: "frame.size.width > 0")).allElementsBoundByIndex.map { $0.title }
        XCTFail("Menu option '\(optionTitle)' not found for \(identifier) after 4 attempts. Visible items: \(visible)")
    }

    private func pressCommand(_ key: String, shift: Bool = false) {
        app.typeKey(key, modifierFlags: shift ? [.command, .shift] : .command)
    }

    // MARK: - 1. Launch and navigate all six screens

    func testLaunchSwitchThroughAllSixScreensWithSidebarAndShortcuts() {
        // Editor opens on the first demo recipe.
        waitFor(element("toolbar.recipeName"))
        XCTAssertEqual(element("toolbar.recipeName").value as? String, "Coastal Walk")

        // The stub transport connects automatically and reports its own model.
        XCTAssertTrue(
            waitUntil(timeout: 8) { self.text("toolbar.connectionPill").contains("X-T4 Connected") },
            "Connection pill should show X-T4 Connected, got '\(text("toolbar.connectionPill"))'"
        )

        // Sidebar navigation through all screens.
        let sidebarDestinations: [(String, String)] = [
            ("sidebar.recipes", "My Recipes"),
            ("sidebar.transfer", "Camera Transfer"),
            ("sidebar.library", "Recipe Library"),
            ("sidebar.profiles", "Camera Profiles"),
            ("sidebar.settings", "Settings")
        ]
        for (sidebarID, expected) in sidebarDestinations {
            let button = element(sidebarID)
            waitFor(button)
            button.click()
            waitForText("toolbar.screenTitle", equals: expected)
        }

        // ⌘1–⌘5 activate the same screens.
        let shortcutDestinations: [(String, String)] = [
            ("2", "My Recipes"),
            ("3", "Camera Transfer"),
            ("4", "Recipe Library"),
            ("5", "Camera Profiles")
        ]
        for (key, expected) in shortcutDestinations {
            pressCommand(key)
            waitForText("toolbar.screenTitle", equals: expected)
        }
        pressCommand("1")
        XCTAssertTrue(
            waitUntil { self.element("toolbar.recipeName").exists && (self.element("toolbar.recipeName").value as? String) == "Coastal Walk" },
            "⌘1 should return to the Recipe Editor"
        )
    }

    // MARK: - 2. Camera generation support

    func testChangeCameraGenerationToGen1ShowsNotSupportedOnClarityAndColorChromeFXBlue() {
        waitFor(element("editor.cameraModel"))
        XCTAssertFalse(element("param.clarity.notSupported").exists)
        XCTAssertFalse(element("param.colorChromeFXBlue.notSupported").exists)
        XCTAssertTrue(element("param.colorChromeFXBlue.value").exists)

        clickMenuOption(identifier: "editor.cameraModel", optionTitle: "Gen 3 (X-Trans III) · X-T3")

        // Clarity is unsupported on gen 1 (raw generation 1) and shows the badge.
        let clarityBadge = element("param.clarity.notSupported")
        waitFor(clarityBadge)
        let clarityBadgeText = text(of: clarityBadge)
        XCTAssertTrue(
            clarityBadgeText.contains("Not supported"),
            "badge text was '\(clarityBadgeText)' (label '\(clarityBadge.label)', value '\(String(describing: clarityBadge.value))')"
        )
        XCTAssertFalse(element("param.clarity.value").exists, "Unsupported control hides its value")

        // Color Chrome FX Blue is dimmed / unsupported.
        waitFor(element("param.colorChromeFXBlue.notSupported"))
        XCTAssertTrue(text("param.colorChromeFXBlue.notSupported").contains("Not supported"))
        XCTAssertFalse(element("param.colorChromeFXBlue.value").exists)
        XCTAssertFalse(element("param.colorChromeFXBlue.picker").isEnabled)

        // Grain Size and Smooth Skin Effect are also unsupported on gen 1.
        waitFor(element("param.grainSize.notSupported"))
        waitFor(element("param.smoothSkin.notSupported"))

        // Controls that remain supported are still interactive and show values.
        XCTAssertTrue(element("param.sharpness.value").exists)
        XCTAssertTrue(element("param.dRangePriority.picker").isEnabled)

        // The editor marks the recipe as unsaved and the transport pill does not change.
        waitFor(element("toolbar.unsaved"))
        XCTAssertTrue(text("toolbar.unsaved").contains("Unsaved changes"))
        waitForTextContaining("toolbar.connectionPill", "X-T4 Connected")

        // Reset restores the last save and clears the unsaved label.
        element("toolbar.reset").click()
        XCTAssertTrue(waitUntil { !self.element("toolbar.unsaved").exists })
        XCTAssertTrue(waitUntil { !self.element("param.clarity.notSupported").exists })
        XCTAssertTrue(element("param.colorChromeFXBlue.value").exists)
        XCTAssertTrue(element("param.colorChromeFXBlue.picker").isEnabled)
    }

    // MARK: - 3. Film simulation / Monochromatic Color

    func testSelectACROSShowsMonochromaticColorRow() {
        waitFor(element("param.filmSimulation.picker"))
        XCTAssertFalse(element("param.monochromaticWC.group").exists)
        XCTAssertFalse(element("param.monochromaticMG.group").exists)

        clickMenuOption(identifier: "param.filmSimulation.picker", optionTitle: "ACROS")

        waitFor(element("param.monochromaticWC.group"))
        waitFor(element("param.monochromaticMG.group"))
        waitForTextContaining("param.filmSimulation.value", "ACROS")
        waitFor(element("toolbar.unsaved"))

        // Switching back to a color film hides the row again.
        clickMenuOption(identifier: "param.filmSimulation.picker", optionTitle: "Classic Chrome")
        XCTAssertTrue(waitUntil { !self.element("param.monochromaticWC.group").exists })
        XCTAssertTrue(waitUntil { !self.element("param.monochromaticMG.group").exists })
    }

    // MARK: - 4. Write to an empty slot

    func testWriteToEmptySlotUpdatesSlotAndShowsStatus() {
        let transfer = element("sidebar.transfer")
        waitFor(transfer)
        transfer.click()
        waitForText("toolbar.screenTitle", equals: "Camera Transfer")

        // C4 is empty and selected by default.
        let slot4 = element("transfer.slot.4")
        waitFor(slot4)
        XCTAssertTrue(slot4.label.contains("Empty"), "slot 4 label was '\(slot4.label)'")
        XCTAssertTrue(text("transfer.usedPill").contains("3 / 7 used"), "used pill was '\(text("transfer.usedPill"))'")
        let writeButton = element("transfer.writeButton")
        waitFor(writeButton)
        XCTAssertEqual(writeButton.label, "Write to C4")

        writeButton.click()

        // Status line and empty-slot write happen without a confirmation sheet.
        waitFor(element("transfer.status"))
        XCTAssertTrue(text("transfer.status").contains("Wrote \"Coastal Walk\""), "status was '\(text("transfer.status"))'")
        XCTAssertTrue(text("transfer.status").contains("to C4."))
        XCTAssertTrue(waitUntil { self.text("transfer.slot.4").contains("Coastal Walk") })
        XCTAssertTrue(text("transfer.slot.4").contains("Classic Chrome"))
        XCTAssertTrue(text("transfer.usedPill").contains("4 / 7 used"))
        XCTAssertEqual(element("transfer.writeButton").label, "Overwrite C4")
    }

    // MARK: - 5. Overwrite a filled slot with confirmation

    func testOverwriteFilledSlotCancelKeepsSlotAndConfirmUpdatesIt() {
        // Make a visible change first: switch the film simulation to ACROS.
        waitFor(element("param.filmSimulation.picker"))
        clickMenuOption(identifier: "param.filmSimulation.picker", optionTitle: "ACROS")
        waitFor(element("param.monochromaticWC.group"))

        element("sidebar.transfer").click()
        waitForText("toolbar.screenTitle", equals: "Camera Transfer")

        // Select the filled slot C1.
        let slot1 = element("transfer.slot.1")
        waitFor(slot1)
        slot1.click()
        XCTAssertTrue(waitUntil { self.element("transfer.writeButton").label == "Overwrite C1" })
        XCTAssertTrue(text("transfer.slot.1").contains("Classic Chrome"), "slot 1 label was '\(text("transfer.slot.1"))'")

        // First attempt: cancel the overwrite sheet.
        element("transfer.writeButton").click()
        waitFor(element("sheet.overwrite.cancel"))
        waitForStaticText("Overwrite C1?")
        element("sheet.overwrite.cancel").click()
        XCTAssertTrue(waitUntil { !self.element("sheet.overwrite.cancel").exists })
        XCTAssertFalse(element("transfer.status").exists, "Cancelling must not write")
        XCTAssertTrue(text("transfer.slot.1").contains("Classic Chrome"), "Slot must be unchanged after cancel")

        // Second attempt: confirm the overwrite.
        element("transfer.writeButton").click()
        waitFor(element("sheet.overwrite.overwrite"))
        element("sheet.overwrite.overwrite").click()
        waitFor(element("transfer.status"))
        XCTAssertTrue(text("transfer.status").contains("Wrote \"Coastal Walk\""), "status was '\(text("transfer.status"))'")
        XCTAssertTrue(text("transfer.status").contains("to C1."))
        XCTAssertTrue(waitUntil { self.text("transfer.slot.1").contains("ACROS") }, "slot 1 label was '\(text("transfer.slot.1"))'")
        XCTAssertTrue(text("transfer.usedPill").contains("3 / 7 used"))
        XCTAssertEqual(element("transfer.writeButton").label, "Overwrite C1")
    }

    // MARK: - 6. Create, duplicate and delete a recipe in My Recipes

    func testCreateDuplicateAndDeleteRecipeInMyRecipes() {
        element("sidebar.recipes").click()
        waitForText("toolbar.screenTitle", equals: "My Recipes")
        waitForText("recipes.count", equals: "5 recipes")

        // Create a new recipe and save it.
        element("recipes.new").click()
        waitFor(element("toolbar.recipeName"))
        XCTAssertTrue(
            waitUntil { (self.element("toolbar.recipeName").value as? String) == "Untitled" },
            "New recipe should be named Untitled, got '\(String(describing: element("toolbar.recipeName").value))'"
        )
        element("toolbar.save").click()
        element("sidebar.recipes").click()
        waitForText("toolbar.screenTitle", equals: "My Recipes")
        waitForText("recipes.count", equals: "6 recipes")
        waitFor(element("recipes.row.Untitled"))

        // Duplicate it.
        element("recipes.duplicate.Untitled").click()
        waitForText("recipes.count", equals: "7 recipes")
        waitFor(element("recipes.row.Untitled (copy)"))

        // Delete the copy: confirmation sheet, then removal.
        element("recipes.delete.Untitled (copy)").click()
        waitFor(element("sheet.delete.confirm"))
        waitForStaticText("Delete recipe?")
        element("sheet.delete.confirm").click()
        XCTAssertTrue(waitUntil { !self.element("sheet.delete.confirm").exists })
        waitForText("recipes.count", equals: "6 recipes")
        XCTAssertTrue(waitUntil { !self.element("recipes.row.Untitled (copy)").exists })
        XCTAssertTrue(element("recipes.row.Untitled").exists)

        // Search with no matches shows the empty state.
        let search = element("recipes.search.field")
        waitFor(search)
        search.click()
        search.typeText("zzz-no-such-recipe")
        waitForText("recipes.count", equals: "0 recipes")
        waitFor(element("recipes.empty"))
    }

    // MARK: - 7. Library search, add and duplicate prevention

    func testLibrarySearchAndAddToMyRecipesPreventsDuplicates() {
        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        waitFor(element("library.card.Kodachrome Skies"))

        let add = element("library.add.Kodachrome Skies")
        waitFor(add)
        XCTAssertEqual(add.label, "Add to My Recipes")
        add.click()
        XCTAssertTrue(waitUntil { self.element("library.add.Kodachrome Skies").label == "Added" })
        XCTAssertFalse(element("library.add.Kodachrome Skies").isEnabled)

        // My Recipes now has the added recipe, and it cannot be added again.
        element("sidebar.recipes").click()
        waitForText("toolbar.screenTitle", equals: "My Recipes")
        waitForText("recipes.count", equals: "6 recipes")
        waitFor(element("recipes.row.Kodachrome Skies"))
        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        waitFor(element("library.add.Kodachrome Skies"))
        XCTAssertEqual(element("library.add.Kodachrome Skies").label, "Added")
        XCTAssertFalse(element("library.add.Kodachrome Skies").isEnabled)

        // Empty library search.
        let search = element("library.search.field")
        waitFor(search)
        search.click()
        search.typeText("no-such-library-recipe")
        waitFor(element("library.empty"))
    }

    // MARK: - 8. Profiles: rename validation and default

    func testProfilesRenameValidationAndSetDefault() {
        element("sidebar.profiles").click()
        waitForText("toolbar.screenTitle", equals: "Camera Profiles")
        waitFor(element("profiles.row.0"))
        waitFor(element("profiles.nameField"))

        // Default profile: Set as default is disabled with the "Default profile" label.
        XCTAssertEqual(element("profiles.setDefault").label, "Default profile")
        XCTAssertFalse(element("profiles.setDefault").isEnabled)
        XCTAssertEqual(element("profiles.nameField").value as? String, "X-T4 · Default")

        // Empty name is rejected with an inline message.
        let nameField = element("profiles.nameField")
        nameField.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        waitFor(element("profiles.nameError"))

        // Restore a valid name on submit.
        nameField.click()
        app.typeKey("a", modifierFlags: .command)
        nameField.typeText("Studio Camera")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(waitUntil { !self.element("profiles.nameError").exists }, "Name error should clear after a valid name")
        XCTAssertTrue(waitUntil { self.element("profiles.row.0").label.contains("Studio Camera") }, "Renamed profile should update its row")

        // Select the second profile and make it default.
        element("profiles.row.1").click()
        XCTAssertTrue(waitUntil { self.element("profiles.setDefault").label == "Set as default" })
        element("profiles.setDefault").click()
        XCTAssertTrue(waitUntil { self.element("profiles.setDefault").label == "Default profile" })
        XCTAssertTrue(waitUntil { self.element("profiles.row.1").label.contains("Default") })
        XCTAssertTrue(waitUntil { !self.element("profiles.row.0").label.contains("Default") })
    }

    // MARK: - 9. Settings: language applies after restart

    func testLanguageChangeTakesEffectAfterRelaunch() {
        element("sidebar.settings").click()
        waitForText("toolbar.screenTitle", equals: "Settings")
        waitFor(element("settings.language"))
        clickMenuOption(identifier: "settings.language", optionTitle: "Tiếng Việt")
        XCTAssertTrue(
            waitUntil { ((self.element("settings.language").value as? String) ?? "").contains("Tiếng Việt") },
            "Language picker should show Tiếng Việt, got '\(String(describing: element("settings.language").value))'"
        )
        // Let the debounce save the setting before quitting.
        RunLoop.current.run(until: Date().addingTimeInterval(0.9))

        app.terminate()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))

        // The window opens on the editor; UI strings are now Vietnamese.
        waitFor(element("toolbar.recipeName"))
        waitForText("toolbar.save", equals: "Lưu công thức")
        XCTAssertTrue(element("sidebar.settings").label.contains("Cài đặt"), "Sidebar should be localized, got '\(element("sidebar.settings").label)'")
        waitFor(element("editor.cameraModel"))
        waitForStaticText("Thiết lập công thức")
    }

    /// True when the top-left corner of the window shows the dark sidebar
    /// extending behind the titlebar area (rather than the light system
    /// titlebar strip that appears when the window loses full-size content).
    private func topLeftIsDarkSidebar(_ window: XCUIElement) -> Bool {
        let image = window.screenshot().image
        var rect = CGRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil),
              cgImage.width > 0, cgImage.height > 0 else {
            return false
        }
        let scale = CGFloat(cgImage.width) / max(window.frame.width, 1)
        let x = min(cgImage.width - 1, max(0, Int(90 * scale)))
        let y = min(cgImage.height - 1, max(0, Int(10 * scale)))
        guard let pixel = cgImage.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else {
            return false
        }
        let color = NSBitmapImageRep(cgImage: pixel).colorAt(x: 0, y: 0)?.usingColorSpace(.deviceRGB)
        guard let color else { return false }
        // Sidebar background #202329; a visible system titlebar is light gray.
        return color.redComponent < 0.35 && color.greenComponent < 0.35 && color.blueComponent < 0.4
    }

    // MARK: - 12. Preview mode toggle and Change photo are clickable

    func testPreviewHeaderControlsRespondToClicks() {
        let reference = element("editor.previewMode.reference")
        waitFor(reference)
        XCTAssertFalse(reference.isSelected, "Live mode should be selected by default")
        reference.click()
        XCTAssertTrue(waitUntil(timeout: 3) { reference.isSelected }, "Reference mode toggle should respond to clicks")

        let preview = element("editor.previewImage")
        waitFor(preview)
        XCTAssertTrue(text(of: preview).contains("Reference image"),
                      "Preview should announce reference mode, got '\(text(of: preview))'")

        let changePhoto = element("editor.changePhoto")
        waitFor(changePhoto)
        changePhoto.click()
        let cancel = app.sheets.buttons["Cancel"].firstMatch
        waitFor(cancel, timeout: 8, "Change photo panel Cancel button")
        cancel.click()
        XCTAssertTrue(waitUntil(timeout: 5) { !cancel.exists }, "Change photo panel should close after Cancel")

        let live = element("editor.previewMode.live")
        waitFor(live)
        live.click()
        XCTAssertTrue(waitUntil(timeout: 3) { live.isSelected }, "Live mode toggle should respond to clicks")
    }

    // MARK: - 11. Import cancel keeps the topbar anchored

    func testImportCancelKeepsTopbarAnchored() {
        let title = element("toolbar.recipeName")
        waitFor(title)
        let window = app.windows.firstMatch
        waitFor(window)
        let beforeOffset = title.frame.minY - window.frame.minY
        XCTAssertLessThan(beforeOffset, 40, "Topbar title should sit at the top of the window")
        XCTAssertEqual(title.elementType, .staticText, "Recipe title in the topbar must be non-editable display text")
        XCTAssertEqual(app.textFields.matching(identifier: "toolbar.recipeName").count, 0,
                       "Topbar recipe title must not be a selectable text field")
        XCTAssertTrue(topLeftIsDarkSidebar(window), "Sidebar should extend behind the titlebar at launch")

        element("toolbar.import").click()

        let cancel = app.sheets.buttons["Cancel"].firstMatch
        waitFor(cancel, timeout: 8, "Import panel Cancel button")
        cancel.click()
        XCTAssertTrue(waitUntil(timeout: 6) { !cancel.exists }, "Import panel should close after Cancel")

        let afterOffset = title.frame.minY - window.frame.minY
        XCTAssertTrue(waitUntil(timeout: 3) {
            abs((title.frame.minY - window.frame.minY) - beforeOffset) < 2
        }, "Topbar shifted after cancelling import (before \(beforeOffset), after \(afterOffset))")
        XCTAssertLessThan(title.frame.minY - window.frame.minY, 40, "Topbar should remain at the top of the window")
        XCTAssertTrue(waitUntil(timeout: 3) { self.topLeftIsDarkSidebar(window) },
                      "Window titlebar strip reappeared after cancelling import")
    }

    // MARK: - 10. Tooltip on hover

    func testTooltipAppearsOnHover() {
        let highlight = app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", "Highlight", "Highlight")).firstMatch
        waitFor(highlight)
        highlight.hover()
        // Tooltip text is exposed as a static text with the legacy generation wording by default.
        let needle = "Called H Tone / S Tone on this model"
        let appears = waitUntil(timeout: 5) {
            self.app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", needle, needle)).count > 0
        }
        XCTAssertTrue(appears, "Hovering Highlight should show its explanation tooltip")
    }

    // MARK: - 13. Library thumbnails and .frecipe export panel

    func testRecipeThumbnailSlotsAndExportPanel() {
        // Every row in My Recipes has a dedicated 4:3 thumbnail slot (the
        // placeholder is shown for recipes without a saved thumbnail).
        element("sidebar.recipes").click()
        waitForText("toolbar.screenTitle", equals: "My Recipes")
        let rowThumbnail = element("recipes.thumbnail.Coastal Walk")
        waitFor(rowThumbnail)
        XCTAssertEqual(rowThumbnail.frame.width / rowThumbnail.frame.height, 4.0 / 3.0, accuracy: 0.08,
                       "My Recipes thumbnails use a consistent 4:3 container")

        // Recipe Library cards have a thumbnail slot too.
        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        let cardThumbnail = element("library.thumbnail.Kodachrome Skies")
        waitFor(cardThumbnail)
        XCTAssertEqual(cardThumbnail.frame.width / cardThumbnail.frame.height, 4.0 / 3.0, accuracy: 0.08,
                       "Recipe Library thumbnails use a consistent 4:3 container")

        // Back in the editor, Export opens the native save panel; cancelling
        // leaves the recipe untouched and unsaved state unchanged.
        element("sidebar.editor").click()
        waitFor(element("toolbar.recipeName"))
        XCTAssertFalse(element("toolbar.unsaved").exists)

        let export = element("toolbar.export")
        waitFor(export)
        export.click()
        let cancel = app.sheets.buttons["Cancel"].firstMatch
        waitFor(cancel, timeout: 8, "Export panel Cancel button")
        cancel.click()
        XCTAssertTrue(waitUntil(timeout: 6) { !cancel.exists }, "Export panel should close after Cancel")
        XCTAssertFalse(element("toolbar.unsaved").exists, "Cancelling export must not modify the recipe")
    }
}
