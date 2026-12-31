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

    private func launchFreshApp(fixture: String? = nil) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES"]
        app.launchEnvironment["FUJI_RECIPE_STUDIO_DATA_DIR"] = dataDirectoryName
        // Keep UI tests deterministic: use the in-memory demo transport instead
        // of probing real cameras through the Fujifilm SDK.
        app.launchEnvironment["FUJI_RECIPE_STUDIO_TRANSPORT"] = "stub"
        // Optional debug-only fixture that seeds sample photos into the demo
        // recipes (used by the Recipe Library carousel test).
        if let fixture {
            app.launchEnvironment["FUJI_RECIPE_STUDIO_UI_FIXTURE"] = fixture
        }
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

    /// Types `query` into a search field and verifies the field really contains
    /// it. Window focus can occasionally be stolen during UI test runs, so the
    /// clear + type sequence is retried once before failing.
    private func typeSearch(_ query: String, into identifier: String = "library.search.field") {
        let field = element(identifier)
        waitFor(field)
        for attempt in 0..<2 {
            field.click()
            pressCommand("a")
            app.typeKey(.delete, modifierFlags: [])
            field.typeText(query)
            if waitUntil(timeout: attempt == 0 ? 2.5 : 4, { (self.element(identifier).value as? String) == query }) {
                return
            }
        }
        XCTFail("Search field \(identifier) should contain '\(query)', got '\(String(describing: element(identifier).value))'")
    }

    /// Clicks the visual center of an element using window-relative coordinates.
    /// Used for the carousel's left/right image zones: XCUITest's accessibility
    /// hit test reports them as not hittable even though real mouse and trackpad
    /// clicks work, so the click is synthesized at the element's center instead.
    private func clickCenter(of target: XCUIElement) {
        let window = app.windows.firstMatch
        let windowFrame = window.frame
        let frame = target.frame
        window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX - windowFrame.minX, dy: frame.midY - windowFrame.minY))
            .click()
    }

    // MARK: - 1. Launch and navigate all five screens

    func testLaunchSwitchThroughAllScreensWithSidebarAndShortcuts() {
        // Editor opens on the first demo recipe.
        waitFor(element("toolbar.recipeName"))
        XCTAssertEqual(element("toolbar.recipeName").value as? String, "Classic Cuban Negative")

        // The stub transport connects automatically and reports its own model.
        XCTAssertTrue(
            waitUntil(timeout: 8) { self.text("toolbar.connectionPill").contains("X-T4 Connected") },
            "Connection pill should show X-T4 Connected, got '\(text("toolbar.connectionPill"))'"
        )

        // My Recipes was merged into the Recipe Library: its sidebar entry is gone.
        XCTAssertFalse(element("sidebar.recipes").exists, "The My Recipes screen should no longer exist")

        // Sidebar navigation through all screens.
        let sidebarDestinations: [(String, String)] = [
            ("sidebar.transfer", "Camera Transfer"),
            ("sidebar.library", "Recipe Library"),
            ("sidebar.profiles", "Camera Profile"),
            ("sidebar.settings", "Settings")
        ]
        for (sidebarID, expected) in sidebarDestinations {
            let button = element(sidebarID)
            waitFor(button)
            button.click()
            waitForText("toolbar.screenTitle", equals: expected)
        }

        // ⌘1 and ⌘3–⌘5 activate the same screens (⌘2 belonged to My Recipes).
        let shortcutDestinations: [(String, String)] = [
            ("3", "Camera Transfer"),
            ("4", "Recipe Library"),
            ("5", "Camera Profile")
        ]
        for (key, expected) in shortcutDestinations {
            pressCommand(key)
            waitForText("toolbar.screenTitle", equals: expected)
        }
        pressCommand("1")
        XCTAssertTrue(
            waitUntil { self.element("toolbar.recipeName").exists && (self.element("toolbar.recipeName").value as? String) == "Classic Cuban Negative" },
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

    // MARK: - 3b. White Balance Color Temperature (Kelvin)

    func testColorTemperatureShowsKelvinSliderPreservesValueAndTransfersKelvin() {
        waitFor(element("param.whiteBalance.picker"))
        XCTAssertFalse(element("param.whiteBalanceKelvin.group").exists, "Kelvin slider is hidden for non-Kelvin modes")

        clickMenuOption(identifier: "param.whiteBalance.picker", optionTitle: "Color Temperature")
        waitFor(element("param.whiteBalanceKelvin.slider"))
        waitForText("param.whiteBalanceKelvin.value", equals: "5600 K")

        // Adjusting the slider updates the readout and recipe state immediately.
        let slider = element("param.whiteBalanceKelvin.slider")
        slider.adjust(toNormalizedSliderPosition: 0.5)
        XCTAssertTrue(
            waitUntil(timeout: 4) { self.text("param.whiteBalanceKelvin.value") != "5600 K" },
            "Moving the Kelvin slider should update the value, got '\(text("param.whiteBalanceKelvin.value"))'"
        )
        let adjustedKelvin = text("param.whiteBalanceKelvin.value")
        XCTAssertTrue(adjustedKelvin.hasSuffix(" K"), "Kelvin readout was '\(adjustedKelvin)'")

        // Switching away hides the slider but keeps the configured Kelvin value.
        clickMenuOption(identifier: "param.whiteBalance.picker", optionTitle: "Daylight")
        XCTAssertTrue(waitUntil { !self.element("param.whiteBalanceKelvin.slider").exists })
        clickMenuOption(identifier: "param.whiteBalance.picker", optionTitle: "Color Temperature")
        waitFor(element("param.whiteBalanceKelvin.slider"))
        waitForText("param.whiteBalanceKelvin.value", equals: adjustedKelvin)

        // Saving and reopening the recipe restores the Kelvin value.
        element("toolbar.save").click()
        let noticeOK = app.sheets.buttons["OK"].firstMatch
        if noticeOK.waitForExistence(timeout: 1.5) {
            noticeOK.click()
            XCTAssertTrue(waitUntil(timeout: 4) { !noticeOK.exists })
        }
        XCTAssertTrue(waitUntil { !self.element("toolbar.unsaved").exists })
        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        waitFor(element("library.open.Classic Cuban Negative"))
        element("library.open.Classic Cuban Negative").click()
        waitFor(element("toolbar.recipeName"))
        waitFor(element("param.whiteBalanceKelvin.slider"))
        waitForText("param.whiteBalanceKelvin.value", equals: adjustedKelvin)

        // The transfer summary includes WB mode and Kelvin; writing verifies it.
        element("sidebar.transfer").click()
        waitForText("toolbar.screenTitle", equals: "Camera Transfer")
        waitFor(element("transfer.newParameterList"))
        XCTAssertTrue(hasStaticText("Color Temperature"))
        XCTAssertTrue(hasStaticText(adjustedKelvin), "Transfer summary should show '\(adjustedKelvin)'")
        let writeButton = element("transfer.writeButton")
        waitFor(writeButton)
        writeButton.click()
        waitFor(element("transfer.status"))
        XCTAssertTrue(
            waitUntil(timeout: 5) {
                self.text("transfer.status").contains("Verified: Color Temperature \(adjustedKelvin).")
            },
            "Transfer status was '\(text("transfer.status"))'"
        )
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
        XCTAssertTrue(text("transfer.status").contains("Wrote \"Classic Cuban Negative\""), "status was '\(text("transfer.status"))'")
        XCTAssertTrue(text("transfer.status").contains("to C4."))
        XCTAssertTrue(waitUntil { self.text("transfer.slot.4").contains("Classic Cuban Negative") })
        XCTAssertTrue(text("transfer.slot.4").contains("Classic Neg."))
        XCTAssertTrue(text("transfer.usedPill").contains("4 / 7 used"))
        XCTAssertEqual(element("transfer.writeButton").label, "Overwrite C4")
    }

    func testTransferShowsRecipeStoredInSelectedSlot() {
        element("sidebar.transfer").click()
        waitForText("toolbar.screenTitle", equals: "Camera Transfer")

        // Camera information belongs to the Camera Profile tab, not here.
        XCTAssertFalse(element("transfer.cameraInfo").exists)
        XCTAssertFalse(hasStaticText("Serial number"), "Camera Transfer must not show camera information")
        XCTAssertFalse(hasStaticText("STUB-XT4"), "Camera Transfer must not show camera information")

        // Connected with C4 empty and selected by default: the current recipe
        // line includes the slot state, and the new recipe line includes the
        // Recipe Editor recipe name.
        waitForText("transfer.currentRecipeSummary", equals: "Current recipe of camera: Empty")
        waitForText("transfer.newRecipeSummary", equals: "New recipe to write: Classic Cuban Negative")
        waitFor(element("transfer.newParameterList"))

        // Selecting C3 shows the recipe stored in that slot in the current
        // section, while the new recipe section keeps the editor recipe.
        element("transfer.slot.3").click()
        waitForText("transfer.currentRecipeSummary", equals: "Current recipe of camera: Nostalgic Negative")
        XCTAssertTrue(hasStaticText("Classic Chrome"), "C3's stored film simulation should be shown")
        XCTAssertEqual(text("transfer.newRecipeSummary"), "New recipe to write: Classic Cuban Negative")

        // Selecting C1 shows C1's stored recipe.
        element("transfer.slot.1").click()
        waitForText("transfer.currentRecipeSummary", equals: "Current recipe of camera: Classic Cuban Negative")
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
        XCTAssertTrue(text("transfer.slot.1").contains("Classic Neg."), "slot 1 label was '\(text("transfer.slot.1"))'")

        // First attempt: cancel the overwrite sheet.
        element("transfer.writeButton").click()
        waitFor(element("sheet.overwrite.cancel"))
        waitForStaticText("Overwrite C1?")
        element("sheet.overwrite.cancel").click()
        XCTAssertTrue(waitUntil { !self.element("sheet.overwrite.cancel").exists })
        XCTAssertFalse(element("transfer.status").exists, "Cancelling must not write")
        XCTAssertTrue(text("transfer.slot.1").contains("Classic Neg."), "Slot must be unchanged after cancel")

        // Second attempt: confirm the overwrite.
        element("transfer.writeButton").click()
        waitFor(element("sheet.overwrite.overwrite"))
        element("sheet.overwrite.overwrite").click()
        waitFor(element("transfer.status"))
        XCTAssertTrue(text("transfer.status").contains("Wrote \"Classic Cuban Negative\""), "status was '\(text("transfer.status"))'")
        XCTAssertTrue(text("transfer.status").contains("to C1."))
        XCTAssertTrue(waitUntil { self.text("transfer.slot.1").contains("ACROS") }, "slot 1 label was '\(text("transfer.slot.1"))'")
        XCTAssertTrue(text("transfer.usedPill").contains("3 / 7 used"))
        XCTAssertEqual(element("transfer.writeButton").label, "Overwrite C1")
    }

    // MARK: - 6. Create, duplicate and delete a recipe in the Recipe Library

    func testCreateDuplicateAndDeleteRecipeInRecipeLibrary() {
        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        waitForText("library.count", equals: "5 recipes")
        waitFor(element("library.card.Classic Cuban Negative"))
        waitFor(element("library.card.Summer Chrome"))
        XCTAssertFalse(element("library.pageIndicator").exists, "Five recipes fit on a single page")

        // Create a new recipe from the Library and save it.
        element("library.newRecipe").click()
        waitFor(element("toolbar.recipeName"))
        XCTAssertTrue(
            waitUntil { (self.element("toolbar.recipeName").value as? String) == "Untitled" },
            "New recipe should be named Untitled, got '\(String(describing: element("toolbar.recipeName").value))'"
        )
        element("toolbar.save").click()
        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        waitForText("library.count", equals: "6 recipes")
        waitFor(element("library.card.Untitled"))

        // Duplicate it from its Library card. The seventh recipe lands on page 2.
        element("library.duplicate.Untitled").click()
        waitForText("library.count", equals: "7 recipes")
        waitForText("library.pageIndicator", equals: "Page 1 of 2")
        element("library.nextPage").click()
        waitForText("library.pageIndicator", equals: "Page 2 of 2")
        waitFor(element("library.card.Untitled (copy)"))

        // Delete the copy: confirmation sheet, then removal. With six recipes
        // left everything fits on one page, so the pager disappears.
        element("library.delete.Untitled (copy)").click()
        waitFor(element("sheet.delete.confirm"))
        waitForStaticText("Delete recipe?")
        element("sheet.delete.confirm").click()
        XCTAssertTrue(waitUntil { !self.element("sheet.delete.confirm").exists })
        waitForText("library.count", equals: "6 recipes")
        XCTAssertTrue(waitUntil { !self.element("library.pageIndicator").exists },
                      "The pager is hidden again when every recipe fits on one page")
        XCTAssertTrue(waitUntil { !self.element("library.card.Untitled (copy)").exists })
        XCTAssertTrue(element("library.card.Untitled").exists)

        // Search with no matches shows the empty state.
        let search = element("library.search.field")
        waitFor(search)
        search.click()
        search.typeText("zzz-no-such-recipe")
        waitForText("library.count", equals: "0 recipes")
        waitFor(element("library.empty"))
    }

    // MARK: - 7. Library search filters saved recipes

    func testLibrarySearchFiltersSavedRecipes() {
        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        waitFor(element("library.card.Classic Cuban Negative"))
        waitForText("library.count", equals: "5 recipes")

        typeSearch("Classic Cuban")
        waitForText("library.count", equals: "1 recipe")
        XCTAssertTrue(waitUntil { !self.element("library.card.CubanAce").exists })
        XCTAssertTrue(element("library.card.Classic Cuban Negative").exists)

        // Clear the query with the keyboard (select all, then delete).
        let search = element("library.search.field")
        search.click()
        pressCommand("a")
        app.typeKey(.delete, modifierFlags: [])
        waitForText("library.count", equals: "5 recipes")
        waitFor(element("library.card.CubanAce"))

        typeSearch("no-such-library-recipe")
        waitForText("library.count", equals: "0 recipes")
        waitFor(element("library.empty"))
    }

    // MARK: - 8. Camera Profile: connected camera information

    func testCameraProfileShowsConnectedCameraInformation() {
        element("sidebar.profiles").click()
        waitForText("toolbar.screenTitle", equals: "Camera Profile")

        // The demo camera's real transport-reported information is loaded
        // automatically once the connection is established.
        waitFor(element("profiles.cameraHeader"))
        waitForText("profiles.cameraName", equals: "X-T4")
        waitForText("profiles.cameraSeries", equals: "X Series")
        waitForText("profiles.info.name", equals: "X-T4")
        waitForText("profiles.info.model", equals: "X-T4")
        waitForText("profiles.info.series", equals: "X Series")
        waitForText("profiles.info.firmware", equals: "1.42")
        waitForText("profiles.info.serial", equals: "STUB-XT4")
        waitForText("profiles.info.connection", equals: "Demo")
        waitFor(element("profiles.supportedSettings"))

        // The static profile editor is gone.
        XCTAssertFalse(element("profiles.row.0").exists)
        XCTAssertFalse(element("profiles.nameField").exists)
        XCTAssertFalse(element("profiles.setDefault").exists)
        XCTAssertFalse(element("profiles.emptyState").exists)
    }

    func testProfileBackupSavesAllCameraSettings() {
        element("sidebar.profiles").click()
        waitForText("toolbar.screenTitle", equals: "Camera Profile")
        waitFor(element("profiles.backupButton"))
        let button = element("profiles.backupButton")
        XCTAssertTrue(waitUntil(timeout: 8) { button.isEnabled }, "Backup button should be enabled once the matching camera is connected")
        waitFor(element("profiles.backupStatus"))

        button.click()
        XCTAssertTrue(
            waitUntil(timeout: 5) { self.text("profiles.backupStatus").contains("Last backup:") },
            "Backup status was '\(text("profiles.backupStatus"))'"
        )
        XCTAssertTrue(waitUntil(timeout: 5) { button.isEnabled })
    }

    // MARK: - 9. Settings: appearance and language

    func testAppearanceSettingSelectsDarkMode() {
        element("sidebar.settings").click()
        waitForText("toolbar.screenTitle", equals: "Settings")
        let picker = element("settings.appearance")
        waitFor(picker)
        XCTAssertEqual(picker.value as? String, "System")

        clickMenuOption(identifier: "settings.appearance", optionTitle: "Dark")
        XCTAssertTrue(
            waitUntil { (picker.value as? String) == "Dark" },
            "Appearance picker should show Dark, got '\(String(describing: picker.value))'"
        )

        clickMenuOption(identifier: "settings.appearance", optionTitle: "Light")
        XCTAssertTrue(
            waitUntil { (picker.value as? String) == "Light" },
            "Appearance picker should show Light, got '\(String(describing: picker.value))'"
        )
    }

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
        let live = element("editor.previewMode.live")
        waitFor(reference)
        waitFor(live)

        // Reference is the default preview mode: its segment is selected and the
        // preview announces reference mode without any interaction.
        XCTAssertTrue(reference.isSelected, "Reference mode should be selected by default")
        XCTAssertFalse(live.isSelected)
        let preview = element("editor.previewImage")
        waitFor(preview)
        XCTAssertTrue(text(of: preview).contains("Reference image"),
                      "Preview should announce reference mode, got '\(text(of: preview))'")

        // Switching to Live updates the selected segment and the preview label.
        live.click()
        XCTAssertTrue(waitUntil(timeout: 3) { live.isSelected }, "Live mode toggle should respond to clicks")
        XCTAssertFalse(reference.isSelected)
        XCTAssertTrue(waitUntil(timeout: 3) { !self.text(of: preview).contains("Reference image") },
                      "Preview should leave reference mode when Live is selected, got '\(text(of: preview))'")

        // And back to Reference.
        reference.click()
        XCTAssertTrue(waitUntil(timeout: 3) { reference.isSelected }, "Reference mode toggle should respond to clicks")
        XCTAssertFalse(live.isSelected)
        XCTAssertTrue(waitUntil(timeout: 3) { self.text(of: preview).contains("Reference image") },
                      "Preview should announce reference mode again, got '\(text(of: preview))'")

        let changePhoto = element("editor.changePhoto")
        waitFor(changePhoto)
        changePhoto.click()
        let cancel = app.sheets.buttons["Cancel"].firstMatch
        waitFor(cancel, timeout: 8, "Change photo panel Cancel button")
        cancel.click()
        XCTAssertTrue(waitUntil(timeout: 5) { !cancel.exists }, "Change photo panel should close after Cancel")
    }

    // MARK: - 12b. Editor preview image carousel

    func testEditorPreviewCarouselNavigatesPhotosWithZonesDotsAndSwipe() {
        let preview = element("editor.previewImage")
        waitFor(preview)

        // The default recipe has six embedded photos, with sample_01 as cover.
        let dot1 = element("editor.carousel.dot.1")
        let dot2 = element("editor.carousel.dot.2")
        let dot4 = element("editor.carousel.dot.4")
        let dot6 = element("editor.carousel.dot.6")
        waitFor(dot1)
        for index in 1...6 {
            XCTAssertTrue(element("editor.carousel.dot.\(index)").exists)
        }
        XCTAssertFalse(element("editor.carousel.dot.7").exists)
        XCTAssertTrue(dot1.isSelected, "The cover photo is the initial preview image")
        XCTAssertTrue(element("editor.samplePhoto.1").isSelected)

        // Right zone → next photo; dots and the existing thumbnail strip stay in sync.
        let next = element("editor.carousel.next")
        let previous = element("editor.carousel.previous")
        waitFor(next)
        waitFor(previous)
        clickCenter(of: next)
        XCTAssertTrue(waitUntil(timeout: 2) { dot2.isSelected })
        XCTAssertTrue(element("editor.samplePhoto.2").isSelected)
        XCTAssertTrue(waitUntil(timeout: 2) { self.text("editor.samplePhotoCaption") == "Photo 2 of 6" })

        // Left zone wraps from the first photo to the last; next wraps back to the first.
        clickCenter(of: dot1)
        XCTAssertTrue(waitUntil(timeout: 2) { dot1.isSelected })
        clickCenter(of: previous)
        XCTAssertTrue(waitUntil(timeout: 2) { dot6.isSelected }, "Previous from the first photo wraps to the last")
        clickCenter(of: next)
        XCTAssertTrue(waitUntil(timeout: 2) { dot1.isSelected }, "Next from the last photo wraps to the first")

        // Clicking a dot jumps directly to that photo.
        clickCenter(of: dot4)
        XCTAssertTrue(waitUntil(timeout: 2) { dot4.isSelected })
        XCTAssertTrue(element("editor.samplePhoto.4").isSelected)

        // Horizontal swipe moves one photo in each direction.
        preview.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.45))
            .press(forDuration: 0.05, thenDragTo: preview.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.45)))
        XCTAssertTrue(waitUntil(timeout: 2) { self.element("editor.carousel.dot.5").isSelected }, "Swiping left shows the next photo")
        preview.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.45))
            .press(forDuration: 0.05, thenDragTo: preview.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.45)))
        XCTAssertTrue(waitUntil(timeout: 2) { dot4.isSelected }, "Swiping right shows the previous photo")
    }

    func testEditorPreviewCarouselIncludesBundledSamplesForNewRecipe() {
        pressCommand("n")
        XCTAssertTrue(
            waitUntil(timeout: 5) { (self.element("toolbar.recipeName").value as? String) == "Untitled" },
            "New recipe should open in the editor"
        )

        // A new recipe has no embedded photos, so the preview carousel switches
        // the three bundled sample images.
        let dot1 = element("editor.carousel.dot.1")
        let dot2 = element("editor.carousel.dot.2")
        waitFor(dot1)
        XCTAssertTrue(dot1.isSelected)
        XCTAssertTrue(element("editor.carousel.dot.3").exists)
        XCTAssertFalse(element("editor.carousel.dot.4").exists)
        waitForText("editor.sampleCaption", equals: "Sample image 01 / 03")

        clickCenter(of: element("editor.carousel.next"))
        XCTAssertTrue(waitUntil(timeout: 2) { dot2.isSelected })
        waitForText("editor.sampleCaption", equals: "Sample image 02 / 03")

        clickCenter(of: element("editor.carousel.dot.3"))
        XCTAssertTrue(waitUntil(timeout: 2) { self.element("editor.carousel.dot.3").isSelected })
        waitForText("editor.sampleCaption", equals: "Sample image 03 / 03")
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

    /// Renames the open recipe by double-clicking its topbar title.
    private func renameTopbarRecipe(to newName: String) {
        let title = element("toolbar.recipeName")
        waitFor(title)
        title.doubleClick()
        let field = element("toolbar.recipeNameField")
        waitFor(field, "Double-clicking the topbar recipe name should open the rename field")
        pressCommand("a")
        field.typeText(newName)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(
            waitUntil(timeout: 3) {
                self.element("toolbar.recipeName").exists && (self.element("toolbar.recipeName").value as? String) == newName
            },
            "Topbar rename should commit '\(newName)'"
        )
    }

    func testRecipeThumbnailSlotsAndExportPanel() {
        // Every Recipe Library card has a dedicated 4:3 thumbnail slot (the
        // placeholder is shown for recipes without a saved thumbnail).
        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        let cardThumbnail = element("library.thumbnail.Classic Cuban Negative")
        waitFor(cardThumbnail)
        XCTAssertEqual(cardThumbnail.frame.width / cardThumbnail.frame.height, 4.0 / 3.0, accuracy: 0.06,
                       "Recipe Library thumbnails use a consistent 4:3 container")
        waitFor(element("library.card.Classic Cuban Negative"))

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

    private func exportUsingSavePanel(toFolder exportDir: URL, navigateToFolder: Bool, replacingExisting: Bool) {
        waitFor(element("toolbar.export"))
        element("toolbar.export").click()
        let sheet = app.sheets.firstMatch
        waitFor(sheet, timeout: 8, "Save panel sheet")

        if navigateToFolder {
            app.typeKey("g", modifierFlags: [.command, .shift])
            let goField = app.textFields["PathTextField"].firstMatch
            waitFor(goField, timeout: 5, "Go to folder path field")
            goField.typeText(exportDir.path)
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            goField.typeKey(.return, modifierFlags: [])
            XCTAssertTrue(waitUntil(timeout: 5) { !goField.exists }, "Go to folder sheet should close after Return")
        }

        let saveButton = app.sheets.buttons["Save"].firstMatch
        waitFor(saveButton, timeout: 4, "Save button")
        saveButton.click()

        let replaceButton = app.sheets.buttons["Replace"].firstMatch
        if replaceButton.waitForExistence(timeout: 3) {
            XCTAssertTrue(replacingExisting, "Unexpected replace confirmation")
            replaceButton.click()
        }

        // A successful export reports completion with an alert; dismiss it so
        // the next interaction is not blocked by the modal sheet.
        let noticeOK = app.sheets.buttons["OK"].firstMatch
        XCTAssertTrue(noticeOK.waitForExistence(timeout: 6), "Export should report completion")
        noticeOK.click()
        XCTAssertTrue(waitUntil(timeout: 4) { !noticeOK.exists }, "Export completion alert should close")
    }

    func testExportRecipePackageActuallySaves() throws {
        let baseDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let baseName = "uitest-export-\(UUID().uuidString)"
        let exportDir = baseDir.appendingPathComponent(baseName, isDirectory: true)
        try FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)
        // The save panel may either enter the chosen folder or use its name as
        // the suggested file name in the parent folder; accept either result.
        let candidates = [
            exportDir.appendingPathComponent("Classic Cuban Negative.frecipe"),
            baseDir.appendingPathComponent("\(baseName).frecipe")
        ]
        defer {
            try? FileManager.default.removeItem(at: exportDir)
            for candidate in candidates where candidate.deletingLastPathComponent() == baseDir {
                try? FileManager.default.removeItem(at: candidate)
            }
        }
        func waitForExportedFile() -> URL? {
            var found: URL?
            _ = waitUntil(timeout: 8) {
                found = candidates.first { FileManager.default.fileExists(atPath: $0.path) }
                return found != nil
            }
            return found
        }
        func assertValidPackage(at url: URL?) throws {
            let resolved = try XCTUnwrap(url)
            let data = try Data(contentsOf: resolved)
            XCTAssertGreaterThan(data.count, 0, "Exported package must not be empty")
            XCTAssertEqual(Array(data.prefix(2)), [0x50, 0x4B], "Exported package should be a ZIP-based .frecipe archive")
        }

        exportUsingSavePanel(toFolder: exportDir, navigateToFolder: true, replacingExisting: false)
        let firstURL = waitForExportedFile()
        XCTAssertNotNil(firstURL, "Export should write the package to the chosen destination. Save failed alert: \(app.sheets.staticTexts.allElementsBoundByIndex.map { $0.value ?? $0.label })")
        XCTAssertFalse(app.sheets.buttons["Save"].firstMatch.exists, "Save panel should close after a successful export")
        try assertValidPackage(at: firstURL)

        // Exporting again over the same file replaces it atomically inside the sandbox.
        let existingURL = try XCTUnwrap(firstURL)
        try Data("OLD".utf8).write(to: existingURL)
        // The save panel reopens in the folder from the previous export.
        exportUsingSavePanel(toFolder: exportDir, navigateToFolder: false, replacingExisting: true)
        XCTAssertTrue(
            waitUntil(timeout: 8) { ((try? Data(contentsOf: existingURL))?.count ?? 0) > 3 },
            "Replacing an existing destination should write the new package"
        )
        XCTAssertFalse(app.sheets.buttons["Save"].firstMatch.exists, "Save panel should close after replacing an export")
        try assertValidPackage(at: existingURL)
    }

    func testNewRecipeStartsWithAllDefaultParameters() {
        waitFor(element("toolbar.recipeName"))
        XCTAssertEqual(element("toolbar.recipeName").value as? String, "Classic Cuban Negative")

        // Change the current recipe away from the defaults before creating a new one.
        clickMenuOption(identifier: "param.whiteBalance.picker", optionTitle: "Color Temperature")
        waitForText("param.whiteBalanceKelvin.value", equals: "5600 K")
        clickMenuOption(identifier: "param.dynamicRange.picker", optionTitle: "DR200")
        clickMenuOption(identifier: "param.grainSize.picker", optionTitle: "Large")
        clickMenuOption(identifier: "editor.cameraModel", optionTitle: "Gen 6 (X-Trans VI) · X-T6")

        // New Recipe from the current (non-default, modified) recipe.
        pressCommand("n")
        let discard = element("sheet.unsaved.discard")
        waitFor(discard, timeout: 5, "Unsaved changes sheet")
        discard.click()
        XCTAssertTrue(
            waitUntil(timeout: 5) { (self.element("toolbar.recipeName").value as? String) == "Untitled" },
            "New recipe should be Untitled, got '\(String(describing: element("toolbar.recipeName").value))'"
        )

        // Every configuration returns to the neutral baseline: 0, Auto, Off
        // and PROVIA / Standard.
        XCTAssertEqual(text("param.filmSimulation.value"), "PROVIA / Standard")
        XCTAssertEqual(text("param.whiteBalance.value"), "Auto")
        XCTAssertEqual(text("param.dynamicRange.value"), "Auto")
        XCTAssertEqual(text("param.dRangePriority.value"), "Off", "Camera model should return to the default generation")
        XCTAssertEqual(text("param.highlight.value"), "0")
        XCTAssertEqual(text("param.shadow.value"), "0")
        XCTAssertEqual(text("param.color.value"), "0")
        XCTAssertEqual(text("param.sharpness.value"), "0")
        XCTAssertEqual(text("param.clarity.value"), "0")
        XCTAssertEqual(text("param.highISONR.value"), "0")
        XCTAssertEqual(text("param.colorChromeEffect.value"), "Off")
        XCTAssertEqual(text("param.colorChromeFXBlue.value"), "Off")
        XCTAssertEqual(text("param.grainRoughness.value"), "Off")
        XCTAssertEqual(text("param.grainSize.value"), "Small")
        // Smooth Skin needs Gen 5; its "Not supported" badge proves the camera
        // generation also returned to the default Gen 4, not the previous Gen 6.
        XCTAssertTrue(element("param.smoothSkin.notSupported").exists)
        XCTAssertEqual(text("editor.wbReadout"), "R: 0   B: 0")
        XCTAssertFalse(element("param.whiteBalanceKelvin.value").exists, "Kelvin slider should be hidden for the default Auto WB")

        // Switching to Color Temperature shows the default 5600 K, not the previous value.
        clickMenuOption(identifier: "param.whiteBalance.picker", optionTitle: "Color Temperature")
        waitForText("param.whiteBalanceKelvin.value", equals: "5600 K")
    }

    // MARK: - 14. Recipe Library pagination

    func testRecipeLibraryPaginationAndSearchReset() {
        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        waitFor(element("library.card.Classic Cuban Negative"))
        XCTAssertFalse(element("library.pageIndicator").exists, "No pager is shown while every recipe fits on one page")
        waitForText("library.count", equals: "5 recipes")

        // Add two recipes (named through the topbar title) → 7 recipes → 2 pages.
        for name in ["Page One Extra", "Page Two Extra"] {
            element("library.newRecipe").click()
            waitFor(element("toolbar.recipeName"))
            renameTopbarRecipe(to: name)
            element("toolbar.save").click()
            element("sidebar.library").click()
            waitForText("toolbar.screenTitle", equals: "Recipe Library")
        }
        waitForText("library.count", equals: "7 recipes")
        waitForText("library.pageIndicator", equals: "Page 1 of 2")
        waitFor(element("library.card.Page One Extra"))
        XCTAssertFalse(element("library.card.Page Two Extra").exists, "The seventh recipe is on page 2")
        XCTAssertFalse(element("library.previousPage").isEnabled, "Previous is disabled on the first page")
        XCTAssertTrue(element("library.nextPage").isEnabled)

        // ">" shows the next page; "<" flips back.
        element("library.nextPage").click()
        waitForText("library.pageIndicator", equals: "Page 2 of 2")
        waitFor(element("library.card.Page Two Extra"))
        XCTAssertTrue(waitUntil { !self.element("library.card.Classic Cuban Negative").exists })
        XCTAssertFalse(element("library.nextPage").isEnabled, "Next is disabled on the last page")
        XCTAssertTrue(element("library.previousPage").isEnabled)
        element("library.previousPage").click()
        waitForText("library.pageIndicator", equals: "Page 1 of 2")
        waitFor(element("library.card.Classic Cuban Negative"))
        XCTAssertFalse(element("library.card.Page Two Extra").exists)

        // Changing the search while on page 2 resets to the first page.
        element("library.nextPage").click()
        waitForText("library.pageIndicator", equals: "Page 2 of 2")
        typeSearch("Page Two")
        waitForText("library.count", equals: "1 recipe")
        waitFor(element("library.card.Page Two Extra"))
        XCTAssertFalse(element("library.pageIndicator").exists, "A filtered single page hides the pager")
    }

    // MARK: - 15. Double-click the topbar recipe title to rename

    func testDoubleClickTopbarTitleRenamesRecipe() {
        let title = element("toolbar.recipeName")
        waitFor(title)
        XCTAssertEqual(title.value as? String, "Classic Cuban Negative")
        // Inline editing is not active until the label is double-clicked.
        XCTAssertEqual(app.textFields.matching(identifier: "toolbar.recipeNameField").count, 0)

        title.doubleClick()
        let field = element("toolbar.recipeNameField")
        waitFor(field, "Double-clicking the topbar recipe name should open the rename field")
        pressCommand("a")
        field.typeText("Sunset Walk")
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(waitUntil(timeout: 3) {
            self.element("toolbar.recipeName").exists && (self.element("toolbar.recipeName").value as? String) == "Sunset Walk"
        }, "Return should commit the new recipe name")
        XCTAssertFalse(element("toolbar.recipeNameField").exists)
        XCTAssertTrue(element("toolbar.unsaved").exists, "Renaming marks the recipe as unsaved")

        // Save the new name so the dirty state is clear before testing cancel.
        element("toolbar.save").click()
        XCTAssertTrue(waitUntil { !self.element("toolbar.unsaved").exists })
        // Bundled default recipes include several embedded photos, so saving
        // them exceeds the 1 MB package target and shows the size notice.
        // Dismiss it before continuing.
        let noticeOK = app.sheets.buttons["OK"].firstMatch
        if noticeOK.waitForExistence(timeout: 1.5) {
            noticeOK.click()
            XCTAssertTrue(waitUntil(timeout: 4) { !noticeOK.exists }, "Package size notice should close after OK")
        }

        // Escape cancels a rename in progress.
        element("toolbar.recipeName").doubleClick()
        waitFor(field)
        pressCommand("a")
        field.typeText("Discarded Name")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil(timeout: 3) { !self.element("toolbar.recipeNameField").exists })
        XCTAssertEqual(element("toolbar.recipeName").value as? String, "Sunset Walk")
        XCTAssertFalse(element("toolbar.unsaved").exists, "Cancelling the rename must not dirty the recipe")

        // The renamed recipe is persisted and listed in the Library.
        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        waitFor(element("library.card.Sunset Walk"))
        XCTAssertTrue(waitUntil { !self.element("library.card.Classic Cuban Negative").exists })

        // Opening the renamed recipe from its Library card shows the new name.
        element("library.open.Sunset Walk").click()
        waitFor(element("toolbar.recipeName"))
        XCTAssertTrue(waitUntil(timeout: 3) { (self.element("toolbar.recipeName").value as? String) == "Sunset Walk" })
    }

    // MARK: - 18. Connection pill click and reading camera slots

    func testConnectionPillClickDisconnectsAndReconnects() {
        let pill = element("toolbar.connectionPill")
        waitFor(pill)
        XCTAssertTrue(
            waitUntil(timeout: 8) { self.text("toolbar.connectionPill").contains("X-T4 Connected") },
            "Connection pill should start connected in stub mode, got '\(text("toolbar.connectionPill"))'"
        )

        // Click the connected pill → safe disconnect.
        pill.click()
        XCTAssertTrue(
            waitUntil(timeout: 5) { self.text("toolbar.connectionPill").contains("Not connected") },
            "Clicking the connected pill should disconnect, got '\(text("toolbar.connectionPill"))'"
        )
        waitFor(element("sidebar.transfer"))
        element("sidebar.transfer").click()
        waitFor(element("transfer.readButton"))
        XCTAssertFalse(element("transfer.readButton").isEnabled, "Read from camera is disabled while disconnected")
        waitFor(element("transfer.backupButton"))
        XCTAssertFalse(element("transfer.backupButton").isEnabled, "Back up recipes is disabled while disconnected")

        // Click the disconnected pill → reconnect.
        element("toolbar.connectionPill").click()
        XCTAssertTrue(
            waitUntil(timeout: 8) { self.text("toolbar.connectionPill").contains("X-T4 Connected") },
            "Clicking the pill again should reconnect, got '\(text("toolbar.connectionPill"))'"
        )
        XCTAssertTrue(waitUntil(timeout: 5) { self.element("transfer.readButton").isEnabled })
        XCTAssertTrue(waitUntil(timeout: 5) { self.element("transfer.backupButton").isEnabled })
    }

    func testReadFromCameraUpdatesAllSlots() {
        element("sidebar.transfer").click()
        waitForText("toolbar.screenTitle", equals: "Camera Transfer")
        let readButton = element("transfer.readButton")
        waitFor(readButton)
        XCTAssertTrue(waitUntil(timeout: 8) { readButton.isEnabled }, "Read button enabled once connected")

        // Write one demo slot, then read all slots back from the demo camera.
        let writeButton = element("transfer.writeButton")
        waitFor(writeButton)
        writeButton.click()
        waitFor(element("transfer.status"))
        XCTAssertTrue(waitUntil(timeout: 4) { self.text("transfer.usedPill").contains("4 / 7 used") })

        readButton.click()
        XCTAssertTrue(
            waitUntil(timeout: 5) { self.text("transfer.status").contains("Read 7 camera slots from the camera.") },
            "Read status was '\(text("transfer.status"))'"
        )
        XCTAssertTrue(waitUntil(timeout: 4) { self.text("transfer.usedPill").contains("4 / 7 used") })
        XCTAssertTrue(text("transfer.slot.4").contains("Classic Cuban Negative"))
    }

    // MARK: - 17. Favorite recipes

    func testFavoriteStarPrecedesNameAndFavoritesAreListedFirst() {
        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        waitFor(element("library.card.Classic Cuban Negative"))
        waitFor(element("library.card.Summer Chrome"))

        func isBefore(_ left: XCUIElement, _ right: XCUIElement) -> Bool {
            let a = left.frame
            let b = right.frame
            return a.minY < b.minY - 1 || (abs(a.minY - b.minY) < 2 && a.minX < b.minX)
        }

        let summerStar = element("library.favorite.Summer Chrome")
        let summerName = element("library.name.Summer Chrome")
        waitFor(summerStar)
        waitFor(summerName)
        XCTAssertFalse(summerStar.isSelected, "Default recipes start unstarred")
        XCTAssertLessThan(summerStar.frame.maxX, summerName.frame.minX,
                          "The star button sits before the recipe name")

        // Starring "Summer Chrome" moves it ahead of the earlier unstarred cards.
        summerStar.click()
        XCTAssertTrue(waitUntil(timeout: 3) { self.element("library.favorite.Summer Chrome").isSelected })
        XCTAssertTrue(waitUntil(timeout: 3) {
            isBefore(self.element("library.card.Summer Chrome"), self.element("library.card.Classic Cuban Negative"))
        }, "Favorite recipes are listed first")

        // The favorite state and ordering survive a relaunch.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        waitFor(element("library.card.Summer Chrome"))
        XCTAssertTrue(waitUntil(timeout: 3) { self.element("library.favorite.Summer Chrome").isSelected })
        XCTAssertTrue(waitUntil(timeout: 3) {
            isBefore(self.element("library.card.Summer Chrome"), self.element("library.card.Classic Cuban Negative"))
        }, "Favorite ordering is restored after relaunch")

        // Removing the star returns the card to the original order.
        element("library.favorite.Summer Chrome").click()
        XCTAssertTrue(waitUntil(timeout: 3) { !self.element("library.favorite.Summer Chrome").isSelected })
        XCTAssertTrue(waitUntil(timeout: 3) {
            isBefore(self.element("library.card.Classic Cuban Negative"), self.element("library.card.Summer Chrome"))
        }, "Unstarred recipes return to their original order")
    }

    // MARK: - 16. Recipe Library large image carousel

    func testRecipeCarouselLargeImagesNavigationDotsAndPerCardState() {
        app.terminate()
        launchFreshApp(fixture: "carousel")

        element("sidebar.library").click()
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        waitForText("library.count", equals: "5 recipes")

        // 1. Recipe with no photos: 4:3 placeholder, no navigation or dots.
        let placeholder = element("library.thumbnail.Summer Chrome")
        waitFor(placeholder)
        XCTAssertEqual(placeholder.frame.width / placeholder.frame.height, 4.0 / 3.0, accuracy: 0.06)
        XCTAssertFalse(element("library.carousel.dot.1.Summer Chrome").exists, "No photos → no pagination dots")
        XCTAssertFalse(element("library.carousel.next.Summer Chrome").exists)
        XCTAssertFalse(element("library.carousel.previous.Summer Chrome").exists)

        // 2. Recipe with one photo: large 4:3 image, no dots and no arrows.
        let singlePhoto = element("library.thumbnail.Nostalgic Negative")
        waitFor(singlePhoto)
        XCTAssertEqual(singlePhoto.frame.width / singlePhoto.frame.height, 4.0 / 3.0, accuracy: 0.06)
        XCTAssertGreaterThan(singlePhoto.frame.height, 200, "The image is large and dominates the card")
        XCTAssertFalse(element("library.carousel.dot.1.Nostalgic Negative").exists, "A single photo hides the pagination dots")
        XCTAssertFalse(element("library.carousel.next.Nostalgic Negative").exists)
        XCTAssertFalse(element("library.carousel.previous.Nostalgic Negative").exists)

        // 3. Three-photo recipe: the selected cover photo (sample_02) is shown first.
        let coastalDot1 = element("library.carousel.dot.1.Classic Cuban Negative")
        let coastalDot2 = element("library.carousel.dot.2.Classic Cuban Negative")
        let coastalDot3 = element("library.carousel.dot.3.Classic Cuban Negative")
        waitFor(coastalDot1)
        XCTAssertTrue(coastalDot1.isSelected, "The cover photo is the initial image")
        XCTAssertFalse(coastalDot2.isSelected)
        XCTAssertFalse(coastalDot3.isSelected)

        // The image spans the card width and uses the 4:3 container.
        let coastalImage = element("library.thumbnail.Classic Cuban Negative")
        let coastalCard = element("library.card.Classic Cuban Negative")
        waitFor(coastalCard)
        XCTAssertEqual(coastalImage.frame.width / coastalImage.frame.height, 4.0 / 3.0, accuracy: 0.06)
        XCTAssertEqual(coastalImage.frame.width, coastalCard.frame.width - 20, accuracy: 5, "The image spans the card width (minus padding)")
        XCTAssertGreaterThan(coastalImage.frame.height, 200, "The large image dominates the card")
        XCTAssertLessThan(coastalImage.frame.maxY, coastalCard.frame.maxY - 40, "Image controls never overlap the title and metadata below")

        // 4. Right zone → next photo; wraps from the last photo back to the first.
        clickCenter(of: element("library.carousel.next.Classic Cuban Negative"))
        XCTAssertTrue(waitUntil(timeout: 2) { coastalDot2.isSelected }, "Next should move to the second photo")
        XCTAssertTrue(element("toolbar.screenTitle").exists, "Navigation zones must not open the editor or leave the Library")
        waitForText("toolbar.screenTitle", equals: "Recipe Library")
        clickCenter(of: element("library.carousel.next.Classic Cuban Negative"))
        XCTAssertTrue(waitUntil(timeout: 2) { coastalDot3.isSelected })
        clickCenter(of: element("library.carousel.next.Classic Cuban Negative"))
        XCTAssertTrue(waitUntil(timeout: 2) { coastalDot1.isSelected }, "Next from the last photo wraps to the first")

        // 5. Left zone → previous photo; wraps from the first photo to the last.
        clickCenter(of: element("library.carousel.previous.Classic Cuban Negative"))
        XCTAssertTrue(waitUntil(timeout: 2) { coastalDot3.isSelected }, "Previous from the first photo wraps to the last")
        clickCenter(of: element("library.carousel.previous.Classic Cuban Negative"))
        XCTAssertTrue(waitUntil(timeout: 2) { coastalDot2.isSelected })

        // 6. Clicking a dot jumps directly to that photo without opening the recipe.
        clickCenter(of: coastalDot1)
        XCTAssertTrue(waitUntil(timeout: 2) { coastalDot1.isSelected })
        clickCenter(of: coastalDot3)
        XCTAssertTrue(waitUntil(timeout: 2) { coastalDot3.isSelected })
        waitForText("toolbar.screenTitle", equals: "Recipe Library")

        // 6b. Horizontal swipe on the image (trackpad click-drag) moves one photo:
        // from the last photo (dot 3) swiping left wraps to the first photo.
        let swipeImage = element("library.thumbnail.Classic Cuban Negative")
        swipeImage.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.45))
            .press(forDuration: 0.05, thenDragTo: swipeImage.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.45)))
        XCTAssertTrue(waitUntil(timeout: 2) { coastalDot1.isSelected }, "Swiping left shows the next photo, wrapping from the last to the first")
        swipeImage.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.45))
            .press(forDuration: 0.05, thenDragTo: swipeImage.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.45)))
        XCTAssertTrue(waitUntil(timeout: 2) { coastalDot3.isSelected }, "Swiping right shows the previous photo, wrapping from the first to the last")
        clickCenter(of: coastalDot1)
        XCTAssertTrue(waitUntil(timeout: 2) { coastalDot1.isSelected })

        // 7. A two-photo card keeps its own current image, independent of Classic Cuban Negative.
        let everyDot1 = element("library.carousel.dot.1.CubanAce")
        let everyDot2 = element("library.carousel.dot.2.CubanAce")
        waitFor(everyDot1)
        XCTAssertTrue(everyDot1.isSelected, "Each card starts at its own cover photo")
        XCTAssertTrue(everyDot2.exists)
        XCTAssertFalse(element("library.carousel.dot.3.CubanAce").exists)
        clickCenter(of: element("library.carousel.next.CubanAce"))
        XCTAssertTrue(waitUntil(timeout: 2) { everyDot2.isSelected })
        XCTAssertTrue(coastalDot1.isSelected, "Other cards keep their own image index")
        XCTAssertFalse(coastalDot3.isSelected)
        clickCenter(of: coastalDot3)
        XCTAssertTrue(waitUntil(timeout: 2) { coastalDot3.isSelected })
        XCTAssertTrue(everyDot2.isSelected, "Changing Classic Cuban Negative does not affect CubanAce")

        // 8. Card actions still work: Open loads the recipe in the editor.
        element("library.open.Classic Cuban Negative").click()
        waitFor(element("toolbar.recipeName"))
        XCTAssertTrue(waitUntil(timeout: 3) { (self.element("toolbar.recipeName").value as? String) == "Classic Cuban Negative" })
    }
}
