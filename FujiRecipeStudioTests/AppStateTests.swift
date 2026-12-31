import XCTest
@testable import FujiRecipeStudio

private final class ClockBox: @unchecked Sendable {
    var now: TimeInterval
    init(_ now: TimeInterval) { self.now = now }
}

@MainActor
final class AppStateTests: XCTestCase {

    private func makeStore() -> (store: RecipeStore, directory: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FujiRecipeStudioAppStateTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return (RecipeStore(directory: directory), directory)
    }

    private func makeState(
        transport: (any CameraTransport)? = nil,
        autoConnect: Bool = false,
        clock: @escaping @Sendable () -> TimeInterval = { CFAbsoluteTimeGetCurrent() }
    ) -> (state: AppState, directory: URL) {
        let (store, directory) = makeStore()
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        let state = AppState(
            store: store,
            transport: transport ?? StubCameraTransport(connectionDelay: .zero),
            autoConnect: autoConnect,
            clock: clock
        )
        return (state, directory)
    }

    private func makeUndoManager() -> UndoManager {
        let undo = UndoManager()
        undo.groupsByEvent = false
        return undo
    }

    // MARK: - Undo

    func testUndoCoalescerWindow() {
        var coalescer = UndoCoalescer(window: 0.5)
        XCTAssertFalse(coalescer.shouldCoalesce(.color, at: 0))
        XCTAssertTrue(coalescer.shouldCoalesce(.color, at: 0.4))
        // Sliding window: 0.4s after the previous change is still the same step.
        XCTAssertTrue(coalescer.shouldCoalesce(.color, at: 0.8))
        // 0.6s after the previous change starts a new step.
        XCTAssertFalse(coalescer.shouldCoalesce(.color, at: 1.4))
        // A different key never coalesces.
        XCTAssertFalse(coalescer.shouldCoalesce(.sharpness, at: 1.5))
        XCTAssertTrue(coalescer.shouldCoalesce(.sharpness, at: 1.9))
        coalescer.reset()
        XCTAssertNil(coalescer.lastKey)
        XCTAssertFalse(coalescer.shouldCoalesce(.sharpness, at: 1.95))
    }

    func testUndoCoalescesConsecutiveChangesToSameKeyWithinHalfSecond() {
        let box = ClockBox(100)
        let (state, _) = makeState(clock: { box.now })
        let undo = makeUndoManager()
        state.attachUndoManager(undo)

        XCTAssertEqual(state.currentRecipe.name, "Classic Cuban Negative")
        XCTAssertEqual(state.currentRecipe.parameters.color, 4)
        XCTAssertFalse(state.isDirty)

        // First event: 4 -> 3 registers one undo step.
        box.now = 100.0
        undo.beginUndoGrouping()
        state.setParameter(.color, to: .color(3))
        undo.endUndoGrouping()
        XCTAssertEqual(state.currentRecipe.parameters.color, 3)
        XCTAssertTrue(state.isDirty)
        XCTAssertTrue(undo.canUndo)

        // Consecutive changes to the same key inside 0.5 s are coalesced.
        box.now = 100.2
        state.setParameter(.color, to: .color(2))
        box.now = 100.4
        state.setParameter(.color, to: .color(1))
        XCTAssertEqual(state.currentRecipe.parameters.color, 1)

        // A single undo restores the value from before the coalesced sequence.
        state.undo()
        XCTAssertEqual(state.currentRecipe.parameters.color, 4)
        XCTAssertFalse(state.isDirty)

        state.redo()
        XCTAssertEqual(state.currentRecipe.parameters.color, 1)
        XCTAssertTrue(state.isDirty)

        // After more than 0.5 s the same key starts a new undo step.
        box.now = 101.0
        undo.beginUndoGrouping()
        state.setParameter(.color, to: .color(3))
        undo.endUndoGrouping()
        state.undo()
        XCTAssertEqual(state.currentRecipe.parameters.color, 1)
        state.undo()
        XCTAssertEqual(state.currentRecipe.parameters.color, 4)
    }

    func testUndoDoesNotCoalesceDifferentKeys() {
        let box = ClockBox(200)
        let (state, _) = makeState(clock: { box.now })
        let undo = makeUndoManager()
        state.attachUndoManager(undo)

        undo.beginUndoGrouping()
        state.setParameter(.color, to: .color(0))
        undo.endUndoGrouping()
        box.now = 200.1
        undo.beginUndoGrouping()
        state.setParameter(.sharpness, to: .sharpness(2))
        undo.endUndoGrouping()
        // Same key quickly after a different key is a new step because the last key changed.
        box.now = 200.2
        undo.beginUndoGrouping()
        state.setParameter(.color, to: .color(3))
        undo.endUndoGrouping()

        XCTAssertEqual(state.currentRecipe.parameters.color, 3)
        XCTAssertEqual(state.currentRecipe.parameters.sharpness, 2)
        state.undo()
        XCTAssertEqual(state.currentRecipe.parameters.color, 0)
        state.undo()
        XCTAssertEqual(state.currentRecipe.parameters.sharpness, 0)
        state.undo()
        XCTAssertEqual(state.currentRecipe.parameters.color, 4)
    }

    func testUndoHandlesWBShiftAndFilmSimulation() {
        let (state, _) = makeState()
        let undo = makeUndoManager()
        state.attachUndoManager(undo)

        undo.beginUndoGrouping()
        state.setWBShift(r: 7, b: 8)
        undo.endUndoGrouping()
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftR, 7)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftB, 8)

        undo.beginUndoGrouping()
        state.setParameter(.filmSimulation, to: .filmSimulation(.acros))
        undo.endUndoGrouping()
        XCTAssertEqual(state.currentRecipe.filmSimulation, .acros)
        state.undo()
        XCTAssertEqual(state.currentRecipe.filmSimulation, .classicNeg)
        state.redo()
        XCTAssertEqual(state.currentRecipe.filmSimulation, .acros)
        state.revert()
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftR, 4)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftB, -5)
        XCTAssertEqual(state.currentRecipe.filmSimulation, .classicNeg)
        XCTAssertFalse(state.isDirty)
    }

    // MARK: - Canvas of controls / model switching

    func testMissingParameterAccessorsReturnTypedValues() {
        let (state, _) = makeState()
        XCTAssertEqual(state.value(for: .color), .color(4))
        XCTAssertEqual(state.value(for: .highlight), .highlight(-2))
        XCTAssertEqual(state.value(for: .wbShift), .wbShift(r: 4, b: -5))
        XCTAssertEqual(state.value(for: .filmSimulation), .filmSimulation(.classicNeg))
        XCTAssertTrue(state.isSupported(.clarity))
        XCTAssertFalse(state.isSupported(.areaOptimalDRange))
    }

    func testModelChangeKeepsStoredValuesButResetsUnsupportedPickers() {
        let (state, _) = makeState()
        // Start on the 3rd UI generation (raw 3) so smooth skin and auto WB are supported.
        state.setEditorGeneration(.gen5)
        XCTAssertEqual(state.editorGeneration, .gen5)
        XCTAssertEqual(state.cameraModel, .xt5)
        XCTAssertTrue(state.isSupported(.smoothSkin))

        state.setParameter(.filmSimulation, to: .filmSimulation(.eternaCinema))
        state.setParameter(.whiteBalance, to: .whiteBalance(.autoWhitePriority))
        // Unsupported-after-change values stay stored.
        state.setParameter(.clarity, to: .clarity(5))

        // Switching to raw 2: clarity is supported, so its value stays.
        state.setEditorGeneration(.gen4)
        XCTAssertEqual(state.currentRecipe.filmSimulation, .eternaCinema)
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalance, .auto) // unsupported option reset
        XCTAssertEqual(state.currentRecipe.parameters.clarity, 5)
        XCTAssertTrue(state.isDirty)

        // Switching to raw 1: ETERNA is unsupported and resets to the default PROVIA.
        state.setEditorGeneration(.gen3)
        XCTAssertEqual(state.currentRecipe.filmSimulation, .provia)
        XCTAssertFalse(state.isSupported(.clarity))
        // Stored value is kept in memory even though the control is unsupported.
        XCTAssertEqual(state.currentRecipe.parameters.clarity, 5)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftR, 4)
        XCTAssertEqual(state.cameraModel, .xt3)
    }

    func testConnectionPillModelComesFromTransportNotEditorMenu() {
        let (state, _) = makeState()
        XCTAssertEqual(state.connectionState, .notConnected)
        let connected = CameraConnectionState.connected(model: .xt4)
        XCTAssertEqual(connected, .connected(model: .xt4))

        state.setEditorGeneration(.gen5)
        XCTAssertEqual(state.connectionState, .notConnected, "Editor generation must not change transport state")
    }

    func testRevertRestoresSavedValuesAndGeneration() {
        let (state, _) = makeState()
        state.setParameter(.color, to: .color(1))
        state.setEditorGeneration(.gen3)
        XCTAssertTrue(state.isDirty)
        state.revert()
        XCTAssertEqual(state.currentRecipe.parameters.color, 4)
        XCTAssertEqual(state.editorGeneration, .gen4)
        XCTAssertEqual(state.cameraModel, .xt4)
        XCTAssertFalse(state.isDirty)
    }

    // MARK: - Save / open / new / delete / duplicate

    func testNewRecipeSaveAndDeleteOpenRecipe() {
        let (state, _) = makeState()
        let originalCount = state.recipes.count
        XCTAssertEqual(originalCount, 5)

        state.requestNewRecipe()
        XCTAssertEqual(state.screen, .editor)
        XCTAssertEqual(state.currentRecipe.name, "Untitled")
        XCTAssertFalse(state.isDirty)
        XCTAssertEqual(state.recipes.count, originalCount, "An unsaved new recipe is not in the recipe list yet")

        state.setParameter(.color, to: .color(1))
        XCTAssertTrue(state.isDirty)
        state.save()
        XCTAssertFalse(state.isDirty)
        XCTAssertEqual(state.recipes.count, originalCount + 1)
        let saved = state.recipes.last
        XCTAssertEqual(saved?.name, "Untitled")
        XCTAssertEqual(saved?.parameters.color, 1)
        XCTAssertEqual(saved?.id, state.currentRecipe.id)
        XCTAssertGreaterThanOrEqual(saved?.updatedAt ?? .distantPast, saved?.createdAt ?? .distantFuture)

        state.delete(state.currentRecipe)
        XCTAssertEqual(state.recipes.count, originalCount)
        XCTAssertEqual(state.currentRecipe.name, "Untitled")
        XCTAssertNotEqual(state.currentRecipe.id, saved?.id)
        XCTAssertEqual(state.currentRecipe.filmSimulation, .provia)
        XCTAssertEqual(state.currentRecipe.parameters, RecipeParameters())
        XCTAssertFalse(state.isDirty)
        XCTAssertFalse(state.recipes.contains { $0.id == saved?.id })
    }

    func testNewRecipeResetsEveryParameterAndGenerationToDefaults() {
        let (state, _) = makeState()
        let undo = makeUndoManager()
        state.attachUndoManager(undo)
        state.setDefaultGeneration(.gen5)
        state.setEditorGeneration(.gen6)

        undo.beginUndoGrouping()
        state.setParameter(.filmSimulation, to: .filmSimulation(.acros))
        state.setParameter(.whiteBalance, to: .whiteBalance(.colorTemperature))
        state.setWhiteBalanceKelvin(3200)
        state.setWBShift(r: 9, b: 9)
        state.setParameter(.dynamicRange, to: .dynamicRange(.dr400))
        state.setParameter(.dRangePriority, to: .dRangePriority(.strong))
        state.setParameter(.areaOptimalDRange, to: .areaOptimalDRange(.on))
        state.setParameter(.highlight, to: .highlight(-2))
        state.setParameter(.shadow, to: .shadow(4))
        state.setParameter(.color, to: .color(-4))
        state.setParameter(.sharpness, to: .sharpness(4))
        state.setParameter(.clarity, to: .clarity(5))
        state.setParameter(.highISONR, to: .highISONR(4))
        state.setParameter(.monochromaticWC, to: .monochromaticWC(9))
        state.setParameter(.monochromaticMG, to: .monochromaticMG(-9))
        state.setParameter(.colorChromeEffect, to: .colorChromeEffect(.strong))
        state.setParameter(.colorChromeFXBlue, to: .colorChromeFXBlue(.strong))
        state.setParameter(.grainRoughness, to: .grainRoughness(.strong))
        state.setParameter(.grainSize, to: .grainSize(.large))
        state.setParameter(.smoothSkin, to: .smoothSkin(.strong))
        undo.endUndoGrouping()
        XCTAssertNotEqual(state.currentRecipe.parameters, RecipeParameters())
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalanceKelvin, 3200)
        XCTAssertTrue(undo.canUndo)

        state.requestNewRecipe()
        XCTAssertNotNil(state.unsavedPrompt, "A dirty recipe prompts before creating a new one")
        state.resolveUnsavedPrompt(.discard)

        XCTAssertEqual(state.currentRecipe.name, "Untitled")
        XCTAssertEqual(state.currentRecipe.filmSimulation, .provia)
        XCTAssertEqual(state.currentRecipe.parameters, RecipeParameters())
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalance, .auto)
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalanceKelvin, 5600)
        XCTAssertEqual(state.currentRecipe.parameters.dynamicRange, .auto)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftR, 0)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftB, 0)
        XCTAssertEqual(state.currentRecipe.parameters.highlight, 0)
        XCTAssertEqual(state.currentRecipe.parameters.color, 0)
        XCTAssertEqual(state.currentRecipe.parameters.colorChromeEffect, .off)
        XCTAssertEqual(state.currentRecipe.parameters.grainRoughness, .off)
        // The camera generation also returns to the configured default.
        XCTAssertEqual(state.editorGeneration, .gen5)
        XCTAssertEqual(state.cameraModel, .xt5)
        XCTAssertEqual(state.currentRecipe.cameraModel, .xt5)
        XCTAssertFalse(state.isDirty)
        XCTAssertFalse(undo.canUndo, "Undo history from the previous recipe must not leak into a new one")
    }

    func testUnsavedChangesPromptSaveDiscardCancel() {
        let (state, _) = makeState()
        state.setParameter(.color, to: .color(0))
        XCTAssertTrue(state.isDirty)

        // Cancel keeps editing the dirty recipe.
        state.requestOpen(state.recipes[1])
        XCTAssertNotNil(state.unsavedPrompt)
        XCTAssertEqual(state.unsavedPrompt?.action, .open(state.recipes[1]))
        XCTAssertEqual(state.currentRecipe.name, "Classic Cuban Negative")
        state.resolveUnsavedPrompt(.cancel)
        XCTAssertNil(state.unsavedPrompt)
        XCTAssertEqual(state.currentRecipe.name, "Classic Cuban Negative")
        XCTAssertTrue(state.isDirty)

        // Discard opens the target without saving the edit.
        state.requestOpen(state.recipes[1])
        state.resolveUnsavedPrompt(.discard)
        XCTAssertEqual(state.currentRecipe.name, "CubanAce")
        XCTAssertFalse(state.isDirty)
        XCTAssertEqual(state.recipes[0].parameters.color, 4)

        // Save saves the open recipe first, then performs the pending action.
        state.setParameter(.color, to: .color(-3))
        state.requestNewRecipe()
        XCTAssertNotNil(state.unsavedPrompt)
        state.resolveUnsavedPrompt(.save)
        XCTAssertEqual(state.recipes[1].parameters.color, -3)
        XCTAssertEqual(state.currentRecipe.name, "Untitled")
        XCTAssertFalse(state.isDirty)
        XCTAssertEqual(state.screen, .editor)
    }

    func testSaveOnLeaveEditorSavesSilently() {
        let (state, _) = makeState()
        state.setSaveOnLeaveEditor(true)
        state.setParameter(.color, to: .color(0))
        state.requestOpen(state.recipes[2])
        XCTAssertNil(state.unsavedPrompt)
        XCTAssertEqual(state.currentRecipe.name, "Nostalgic Negative")
        XCTAssertEqual(state.recipes[0].parameters.color, 0)
        XCTAssertFalse(state.isDirty)
    }

    func testOpeningRecipeUpgradesGenerationWhenItsFilmNeedsNewerModel() {
        let (state, _) = makeState()
        // Add a recipe with Nostalgic Neg. (needs raw 3) and open it via the prompt flow.
        var future = Recipe(name: "Future Look", filmSimulation: .nostalgicNeg)
        future.parameters.whiteBalance = .autoWhitePriority
        state.recipes.append(future)
        state.requestOpen(future)
        XCTAssertEqual(state.currentRecipe.name, "Future Look")
        XCTAssertEqual(state.editorGeneration, .gen5)
        XCTAssertEqual(state.cameraModel, .xt5)
        XCTAssertFalse(state.isDirty)
    }

    func testDuplicateRecipeCreatesFreshCopy() {
        let (state, _) = makeState()
        let original = state.recipes[0]
        let copy = state.duplicate(original)
        XCTAssertNotEqual(copy.id, original.id)
        XCTAssertEqual(copy.name, "Classic Cuban Negative (copy)")
        XCTAssertEqual(copy.filmSimulation, original.filmSimulation)
        XCTAssertEqual(copy.parameters, original.parameters)
        XCTAssertEqual(copy.cameraModel, original.cameraModel)
        XCTAssertEqual(state.recipes.count, 6)
        XCTAssertEqual(state.recipes[1].id, copy.id)
        XCTAssertEqual(state.recipes[1].name, "Classic Cuban Negative (copy)")

        // Duplicating the open dirty recipe copies the edited values.
        state.setParameter(.color, to: .color(-1))
        let dirtyCopy = state.duplicate(state.currentRecipe)
        XCTAssertEqual(dirtyCopy.parameters.color, -1)
        XCTAssertEqual(dirtyCopy.name, "Classic Cuban Negative (copy)")
        XCTAssertEqual(state.currentRecipe.parameters.color, -1)
    }

    // MARK: - Favorites

    @MainActor
    func testToggleFavoritePersistsAndDoesNotDirtyOpenRecipe() throws {
        let (state, directory) = makeState()
        let first = state.recipes[0]
        let second = state.recipes[1]
        XCTAssertFalse(state.recipes[0].isFavorite)

        state.toggleFavorite(first.id)
        XCTAssertTrue(state.recipes[0].isFavorite)
        XCTAssertTrue(state.currentRecipe.isFavorite)
        XCTAssertFalse(state.isDirty, "Starring is library metadata, not an unsaved edit")
        state.flushPendingSaves()

        let reloaded = RecipeStore(directory: directory).loadRecipes()
        XCTAssertEqual(reloaded.first(where: { $0.id == first.id })?.isFavorite, true)
        XCTAssertEqual(reloaded.map(\.id), state.recipes.map(\.id))

        // Favoriting a recipe that is not open does not change the editor recipe.
        state.requestOpen(second)
        XCTAssertEqual(state.currentRecipe.id, second.id)
        state.toggleFavorite(first.id)
        XCTAssertEqual(state.recipes.first(where: { $0.id == first.id })?.isFavorite, false)
        XCTAssertEqual(state.currentRecipe.id, second.id)
        XCTAssertFalse(state.currentRecipe.isFavorite)
        XCTAssertFalse(state.isDirty)

        // Toggling the open recipe while it has unsaved edits keeps the edits
        // dirty, and reverting the edits keeps the favorite flag.
        state.setParameter(.color, to: .color(0))
        XCTAssertTrue(state.isDirty)
        state.toggleFavorite(second.id)
        XCTAssertTrue(state.currentRecipe.isFavorite)
        XCTAssertEqual(state.recipes.first(where: { $0.id == second.id })?.isFavorite, true)
        XCTAssertTrue(state.isDirty)
        state.revert()
        XCTAssertTrue(state.currentRecipe.isFavorite)
        XCTAssertFalse(state.isDirty)
    }

    @MainActor
    func testDuplicateRecipeCopiesFavoriteFlag() {
        let (state, _) = makeState()
        let original = state.recipes[0]
        state.toggleFavorite(original.id)
        let copy = state.duplicate(state.recipes[0])
        XCTAssertTrue(copy.isFavorite)
        XCTAssertEqual(state.recipes.filter(\.isFavorite).map(\.id), [original.id, copy.id])
    }

    @MainActor
    func testDuplicateRecipeCopiesAdditionalSetting() {
        let (state, _) = makeState()
        var original = state.recipes[0]
        original.additionalSetting = AdditionalSetting(
            isoSetting: "Auto up to ISO 6400",
            exposureCompensation: "0 to +2/3 (typically)"
        )
        state.recipes[0] = original
        let copy = state.duplicate(original)
        XCTAssertEqual(copy.additionalSetting, original.additionalSetting)
        XCTAssertEqual(
            state.recipes.first(where: { $0.id == copy.id })?.additionalSetting.isoSetting,
            "Auto up to ISO 6400"
        )
    }

    @MainActor
    func testEditingAdditionalSettingMarksDirtyAndIsUndoable() {
        let (state, _) = makeState()
        let undo = makeUndoManager()
        state.attachUndoManager(undo)
        XCTAssertFalse(state.isDirty)

        undo.beginUndoGrouping()
        state.setAdditionalISOSetting("Auto up to ISO 6400")
        state.setAdditionalExposureCompensation("0 to +2/3 (typically)")
        undo.endUndoGrouping()

        XCTAssertEqual(state.currentRecipe.additionalSetting.isoSetting, "Auto up to ISO 6400")
        XCTAssertEqual(state.currentRecipe.additionalSetting.exposureCompensation, "0 to +2/3 (typically)")
        XCTAssertTrue(state.isDirty)
        XCTAssertTrue(undo.canUndo)

        undo.undo()
        XCTAssertTrue(state.currentRecipe.additionalSetting.isEmpty)
        XCTAssertFalse(state.isDirty)
        undo.redo()
        XCTAssertEqual(state.currentRecipe.additionalSetting.isoSetting, "Auto up to ISO 6400")
        XCTAssertTrue(state.isDirty)
    }

    @MainActor
    func testEditingRecipeLinkMarksDirtyValidatesAndIsUndoable() {
        let (state, _) = makeState()
        let undo = makeUndoManager()
        state.attachUndoManager(undo)
        XCTAssertNil(state.currentRecipe.recipeURL)
        XCTAssertFalse(state.isDirty)

        undo.beginUndoGrouping()
        state.setRecipeURL("https://fujixweekly.com/recipe/")
        undo.endUndoGrouping()
        XCTAssertEqual(state.currentRecipe.recipeURL?.absoluteString, "https://fujixweekly.com/recipe/")
        XCTAssertTrue(state.isDirty)

        // Invalid links are ignored and keep the previous value.
        state.setRecipeURL("file:///tmp/recipe.html")
        XCTAssertEqual(state.currentRecipe.recipeURL?.absoluteString, "https://fujixweekly.com/recipe/")

        undo.undo()
        XCTAssertNil(state.currentRecipe.recipeURL)
        XCTAssertFalse(state.isDirty)
        undo.redo()
        XCTAssertEqual(state.currentRecipe.recipeURL?.absoluteString, "https://fujixweekly.com/recipe/")

        undo.beginUndoGrouping()
        state.setRecipeURL("   ")
        undo.endUndoGrouping()
        XCTAssertNil(state.currentRecipe.recipeURL)
        XCTAssertFalse(state.isDirty)
    }

    // MARK: - Profiles

    func testSettingDefaultProfileClearsAllOthers() {
        let (state, _) = makeState()
        XCTAssertEqual(state.profiles.count, 3)
        XCTAssertEqual(state.profiles.filter(\.isDefault).map(\.name), ["X-T4 · Default"])

        let second = state.profiles[1]
        state.setDefaultProfile(second.id)
        XCTAssertEqual(state.profiles.filter(\.isDefault).map(\.name), ["X-T5 · Studio"])
        XCTAssertFalse(state.profiles[0].isDefault)
        XCTAssertFalse(state.profiles[2].isDefault)

        let third = state.profiles[2]
        state.setDefaultProfile(third.id)
        XCTAssertEqual(state.profiles.filter(\.isDefault).map(\.name), ["X-T3 · Travel"])
        XCTAssertEqual(state.profiles.filter(\.isDefault).count, 1)
    }

    func testProfileEditingAndValidation() {
        let (state, _) = makeState()
        let first = state.profiles[0]
        XCTAssertFalse(state.renameProfile(first.id, to: "   "), "Empty names are rejected")
        XCTAssertEqual(state.profiles[0].name, "X-T4 · Default")
        XCTAssertTrue(state.renameProfile(first.id, to: "  Studio Body  "))
        XCTAssertEqual(state.profiles[0].name, "Studio Body")

        state.setProfileModel(first.id, to: .x100vi)
        XCTAssertEqual(state.profiles[0].model, .x100vi)
        XCTAssertEqual(SupportRules.featureRows(for: state.profiles[0].model.generation).unsupported, [.areaOptimalDRange])

        state.setProfileFirmware(first.id, to: " 2.00 ")
        XCTAssertEqual(state.profiles[0].firmwareVersion, "2.00")

        let new = state.addProfile()
        XCTAssertEqual(new.name, "New profile")
        XCTAssertEqual(new.model, .xt4)
        XCTAssertFalse(new.isDefault)
        XCTAssertEqual(state.selectedProfileID, new.id)
        XCTAssertEqual(state.profiles.count, 4)
    }

    func testDeletingLastProfileIsRefused() {
        let (state, _) = makeState()
        XCTAssertEqual(state.profiles.count, 3)

        let first = state.profiles[0]
        XCTAssertTrue(state.deleteProfile(first.id))
        XCTAssertEqual(state.profiles.count, 2)
        // Deleting the default promotes the first remaining profile.
        XCTAssertTrue(state.profiles[0].isDefault)
        XCTAssertEqual(state.profiles.filter(\.isDefault).count, 1)

        let second = state.profiles[1]
        XCTAssertTrue(state.deleteProfile(second.id))
        XCTAssertEqual(state.profiles.count, 1)
        XCTAssertTrue(state.profiles[0].isDefault)

        let last = state.profiles[0]
        state.requestDeleteProfile(last)
        XCTAssertNil(state.pendingDeletion, "The last profile cannot even be queued for deletion")
        XCTAssertFalse(state.deleteProfile(last.id))
        XCTAssertEqual(state.profiles.count, 1)
        XCTAssertTrue(state.profiles[0].isDefault)
    }

    func testProfileDeletionConfirmationFlow() {
        let (state, _) = makeState()
        let target = state.profiles[1]
        state.requestDeleteProfile(target)
        XCTAssertEqual(state.pendingDeletion?.name, target.name)
        state.confirmDeletion()
        XCTAssertNil(state.pendingDeletion)
        XCTAssertEqual(state.profiles.count, 2)
        XCTAssertFalse(state.profiles.contains { $0.id == target.id })

        let another = state.profiles[0]
        state.requestDeleteProfile(another)
        state.cancelDeletion()
        XCTAssertEqual(state.profiles.count, 2)
    }

    // MARK: - Camera profile backup

    func testBackupSettingsSavesPayloadAndMetadataToProfile() async throws {
        let payload = StubCameraTransport.defaultBackupPayload
        let transport = StubCameraTransport(connectionDelay: .zero, backupPayload: payload)
        let (state, directory) = makeState(transport: transport)
        let profile = state.profiles[0]
        XCTAssertEqual(profile.model, .xt4)

        // Disconnected: reports an error and does not create a backup.
        XCTAssertFalse(state.canBackupProfile(profile))
        state.backupSettingsToProfile(profile.id)
        XCTAssertTrue(state.profileBackupStatusIsError)
        XCTAssertEqual(state.profileBackupStatus, L("profiles.backup.notConnected"))
        XCTAssertNil(state.profiles[0].backup)

        state.toggleConnection()
        for _ in 0..<200 where state.connectionState != .connected(model: .xt4) {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(state.canBackupProfile(profile))

        state.backupSettingsToProfile(profile.id)
        for _ in 0..<200 where state.backingUpProfileID != nil {
            try? await Task.sleep(for: .milliseconds(10))
        }

        let updated = try XCTUnwrap(state.profiles.first(where: { $0.id == profile.id }))
        let backup = try XCTUnwrap(updated.backup)
        XCTAssertEqual(backup.byteCount, payload.count)
        XCTAssertEqual(backup.sha256, ChecksumService.hexDigest(payload))
        XCTAssertEqual(backup.cameraModel, .xt4)
        XCTAssertFalse(state.profileBackupStatusIsError)
        XCTAssertEqual(state.profileBackupStatus, backup.summary)
        XCTAssertTrue(state.profileBackupStatus?.contains("Last backup:") == true)

        let store = RecipeStore(directory: directory)
        XCTAssertEqual(store.loadProfileBackup(profileID: profile.id), payload)
        state.flushPendingSaves()
        let reloaded = RecipeStore(directory: directory).loadProfiles()
        XCTAssertEqual(reloaded.first(where: { $0.id == profile.id })?.backup, backup)
    }

    func testBackupSettingsRejectsModelMismatchAndInvalidPayload() async throws {
        let transport = StubCameraTransport(connectionDelay: .zero, backupPayload: Data("not-a-backup".utf8))
        let (state, directory) = makeState(transport: transport)
        state.toggleConnection()
        for _ in 0..<200 where state.connectionState != .connected(model: .xt4) {
            try? await Task.sleep(for: .milliseconds(10))
        }

        let xt5Profile = state.profiles[1]
        state.selectProfile(xt5Profile.id)
        XCTAssertFalse(state.canBackupProfile(xt5Profile))
        state.backupSettingsToProfile(xt5Profile.id)
        XCTAssertTrue(state.profileBackupStatusIsError)
        XCTAssertEqual(state.profileBackupStatus, LF("profiles.backup.modelMismatch", "X-T5", "X-T4"))
        XCTAssertNil(state.profiles[1].backup)

        let xt4Profile = state.profiles[0]
        state.selectProfile(xt4Profile.id)
        state.backupSettingsToProfile(xt4Profile.id)
        for _ in 0..<200 where state.backingUpProfileID != nil {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(state.profileBackupStatusIsError)
        XCTAssertEqual(state.profileBackupStatus, L("profiles.backup.invalid"))
        XCTAssertNil(state.profiles[0].backup)
        XCTAssertNil(RecipeStore(directory: directory).loadProfileBackup(profileID: xt4Profile.id))
    }

    func testBackupSettingsTransportFailureIsReported() async throws {
        let transport = StubCameraTransport(
            connectionDelay: .zero,
            backupError: .backupFailed("Camera refused the backup.")
        )
        let (state, _) = makeState(transport: transport)
        state.toggleConnection()
        for _ in 0..<200 where state.connectionState != .connected(model: .xt4) {
            try? await Task.sleep(for: .milliseconds(10))
        }
        let profile = state.profiles[0]
        state.backupSettingsToProfile(profile.id)
        for _ in 0..<200 where state.backingUpProfileID != nil {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(state.profileBackupStatusIsError)
        XCTAssertEqual(state.profileBackupStatus, "Camera refused the backup.")
        XCTAssertNil(state.profiles[0].backup)
    }

    func testDeletingProfileRemovesItsCameraBackup() async throws {
        let payload = StubCameraTransport.defaultBackupPayload
        let transport = StubCameraTransport(connectionDelay: .zero, backupPayload: payload)
        let (state, directory) = makeState(transport: transport)
        state.toggleConnection()
        for _ in 0..<200 where state.connectionState != .connected(model: .xt4) {
            try? await Task.sleep(for: .milliseconds(10))
        }
        let profile = state.profiles[0]
        state.backupSettingsToProfile(profile.id)
        for _ in 0..<200 where state.backingUpProfileID != nil {
            try? await Task.sleep(for: .milliseconds(10))
        }
        let store = RecipeStore(directory: directory)
        XCTAssertNotNil(store.loadProfileBackup(profileID: profile.id))

        XCTAssertTrue(state.deleteProfile(profile.id))
        XCTAssertNil(store.loadProfileBackup(profileID: profile.id))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.profileBackupURL(for: profile.id).path))
    }

    // MARK: - Settings

    func testSettingsSettersPersistToStore() {
        let (state, directory) = makeState()
        state.setAppearance(.dark)
        state.setLanguage(.vietnamese)
        state.setShowTooltips(false)
        state.setSaveOnLeaveEditor(true)
        state.setDefaultGeneration(.gen5)
        state.setConfirmOverwriteSlot(false)
        state.setAutoSelectProfileOnConnect(false)
        state.setPreviewQuality(.accurate)
        state.setShowGrainInPreview(false)

        XCTAssertEqual(state.settings.appearance, .dark)
        XCTAssertEqual(state.settings.language, .vietnamese)
        XCTAssertEqual(state.settings.defaultGeneration, .gen5)
        XCTAssertEqual(state.settings.previewQuality, .accurate)
        XCTAssertFalse(state.settings.showGrainInPreview)

        state.flushPendingSaves()
        let reloaded = SettingsStore(store: RecipeStore(directory: directory)).load()
        XCTAssertEqual(reloaded, state.settings)
        XCTAssertFalse(state.tooltip != nil)
    }

    // MARK: - Shared spacing token

    func testAreaSpacingFollowsWindowWidthOnlyNotCurrentScreen() {
        let (state, _) = makeState()

        state.updateWindowSize(CGSize(width: 1280, height: 800))
        for screen in AppScreen.allCases {
            state.screen = screen
            XCTAssertEqual(state.areaSpacing, 8, "\(screen)")
        }

        state.updateWindowSize(CGSize(width: 1440, height: 900))
        for screen in AppScreen.allCases {
            state.screen = screen
            XCTAssertEqual(state.areaSpacing, 10, "\(screen)")
        }

        state.updateWindowSize(CGSize(width: 1439, height: 1080))
        XCTAssertEqual(state.areaSpacing, 8)
        state.updateWindowSize(CGSize(width: 1920, height: 1080))
        XCTAssertEqual(state.areaSpacing, 10)
    }

    // MARK: - WB Shift nudging

    func testWBShiftNudgeStepsAndClampsToGridEdges() {
        let (state, _) = makeState()
        state.setWBShift(r: 0, b: 0)

        // Arrow keys: 1 step.
        state.nudgeWBShift(dr: 1, db: 0, step: 1)
        state.nudgeWBShift(dr: 0, db: -1, step: 1)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftR, 1)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftB, -1)

        // Shift + arrow: 3 steps.
        state.nudgeWBShift(dr: 1, db: 0, step: 3)
        state.nudgeWBShift(dr: 0, db: 1, step: 3)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftR, 4)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftB, 2)

        // Values stop at +9 and -9.
        for _ in 0..<10 {
            state.nudgeWBShift(dr: 1, db: 1, step: 3)
        }
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftR, 9)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftB, 9)
        for _ in 0..<10 {
            state.nudgeWBShift(dr: -1, db: -1, step: 3)
        }
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftR, -9)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftB, -9)

        // Setting values directly also clamps to -9...9.
        state.setWBShift(r: 42, b: -42)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftR, 9)
        XCTAssertEqual(state.currentRecipe.parameters.wbShiftB, -9)
    }

    // MARK: - Camera connection toggle

    @MainActor
    func testToggleConnectionConnectsAndDisconnectsSafely() async throws {
        let transport = StubCameraTransport(connectionDelay: .milliseconds(5))
        let (state, _) = makeState(transport: transport, autoConnect: false)
        XCTAssertEqual(state.connectionState, .notConnected)

        state.toggleConnection()
        XCTAssertEqual(state.connectionState, .connecting)
        for _ in 0..<200 where state.connectionState != .connected(model: .xt4) {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(state.connectionState, .connected(model: .xt4))

        state.toggleConnection()
        XCTAssertEqual(state.connectionState, .disconnecting)
        // Ignored while the disconnect is in progress.
        state.toggleConnection()
        XCTAssertEqual(state.connectionState, .disconnecting)
        for _ in 0..<200 where state.connectionState != .notConnected {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(state.connectionState, .notConnected)

        // A manual reconnect works after disconnecting.
        state.toggleConnection()
        for _ in 0..<200 where state.connectionState != .connected(model: .xt4) {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(state.connectionState, .connected(model: .xt4))
    }

    // MARK: - Camera transfer

    @MainActor
    func testConnectingLoadsCameraInfoAndSlotsInBackground() async throws {
        let transport = StubCameraTransport(connectionDelay: .zero)
        let (state, _) = makeState(transport: transport, autoConnect: false)
        XCTAssertNil(state.cameraInfo)
        XCTAssertEqual(state.usedSlotCount, 3)

        state.toggleConnection()
        for _ in 0..<200 where state.cameraInfo == nil || state.isLoadingCameraData {
            try? await Task.sleep(for: .milliseconds(10))
        }

        let info = try XCTUnwrap(state.cameraInfo)
        XCTAssertEqual(info.name, "X-T4")
        XCTAssertEqual(info.model, .xt4)
        XCTAssertEqual(info.series, "X Series")
        XCTAssertEqual(info.firmwareVersion, "1.42")
        XCTAssertEqual(info.serialNumber, "STUB-XT4")
        XCTAssertEqual(info.interfaceType, "Demo")
        XCTAssertEqual(state.usedSlotCount, 3)
        XCTAssertEqual(state.slots[0].recipe?.name, "Classic Cuban Negative")
        XCTAssertFalse(state.isLoadingCameraData)

        state.toggleConnection()
        for _ in 0..<200 where state.connectionState != .notConnected {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNil(state.cameraInfo)
    }

    @MainActor
    func testCameraInfoFailureIsReportedAndRetryRecovers() async throws {
        let transport = StubCameraTransport(
            connectionDelay: .zero,
            infoError: .backupFailed("Camera information unavailable.")
        )
        let (state, _) = makeState(transport: transport, autoConnect: false)

        state.toggleConnection()
        for _ in 0..<200 where state.connectionState != .connected(model: .xt4) || state.isLoadingCameraData {
            try? await Task.sleep(for: .milliseconds(10))
        }

        XCTAssertEqual(state.connectionState, .connected(model: .xt4))
        XCTAssertNil(state.cameraInfo)
        XCTAssertEqual(state.cameraInfoError, "Camera information unavailable.")
        XCTAssertFalse(state.isLoadingCameraData)

        await transport.setInfoError(nil)
        state.retryCameraDataLoad()
        for _ in 0..<200 where state.cameraInfo == nil || state.isLoadingCameraData {
            try? await Task.sleep(for: .milliseconds(10))
        }

        XCTAssertEqual(state.cameraInfo, StubCameraTransport.defaultInformation)
        XCTAssertNil(state.cameraInfoError)
        XCTAssertFalse(state.isLoadingCameraData)
    }

    // MARK: - White Balance Color Temperature (Kelvin)

    func testColorTemperatureEditingPreservesKelvinAcrossModesAndUndo() {
        let (state, _) = makeState()

        state.setParameter(.whiteBalance, to: .whiteBalance(.colorTemperature))
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalance, .colorTemperature)
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalanceKelvin, 5600)

        state.setWhiteBalanceKelvin(6300)
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalanceKelvin, 6300)
        XCTAssertEqual(state.value(for: .whiteBalanceKelvin), .whiteBalanceKelvin(6300))

        // Switching away hides the slider state but keeps the stored Kelvin value.
        state.setParameter(.whiteBalance, to: .whiteBalance(.daylight))
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalance, .daylight)
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalanceKelvin, 6300)

        state.setParameter(.whiteBalance, to: .whiteBalance(.colorTemperature))
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalanceKelvin, 6300)

        // Kelvin edits participate in undo/redo like other parameters.
        let undo = makeUndoManager()
        state.attachUndoManager(undo)
        undo.beginUndoGrouping()
        state.setWhiteBalanceKelvin(5600)
        undo.endUndoGrouping()
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalanceKelvin, 5600)
        state.undo()
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalanceKelvin, 6300)
        state.redo()
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalanceKelvin, 5600)
    }

    func testColorTemperatureSaveReloadDuplicateAndImportPreserveKelvin() throws {
        let (state, directory) = makeState()
        state.setParameter(.whiteBalance, to: .whiteBalance(.colorTemperature))
        state.setWhiteBalanceKelvin(5600)
        state.save()
        XCTAssertFalse(state.isDirty)
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalanceKelvin, 5600)

        let duplicate = state.duplicate(state.currentRecipe)
        XCTAssertEqual(duplicate.parameters.whiteBalance, .colorTemperature)
        XCTAssertEqual(duplicate.parameters.whiteBalanceKelvin, 5600)

        state.flushPendingSaves()
        let reloaded = AppState(
            store: RecipeStore(directory: directory),
            transport: StubCameraTransport(connectionDelay: .zero),
            autoConnect: false
        )
        XCTAssertEqual(reloaded.currentRecipe.parameters.whiteBalance, .colorTemperature)
        XCTAssertEqual(reloaded.currentRecipe.parameters.whiteBalanceKelvin, 5600)

        // Imported JSON with an explicit Kelvin value keeps it.
        let importURL = directory.appendingPathComponent("kelvin.json")
        let json = #"{"name":"Kelvin Import","filmSimulation":"Classic Chrome","parameters":{"whiteBalance":"Color Temperature","whiteBalanceKelvin":6300}}"#
        try Data(json.utf8).write(to: importURL)
        reloaded.importRecipe(from: importURL)
        XCTAssertNil(reloaded.importErrorMessage)
        XCTAssertEqual(reloaded.currentRecipe.parameters.whiteBalance, .colorTemperature)
        XCTAssertEqual(reloaded.currentRecipe.parameters.whiteBalanceKelvin, 6300)
    }

    @MainActor
    func testConnectedCameraKelvinCapabilitiesDriveEditorSnapping() async throws {
        let capabilities = ColorTemperatureCapabilities(isSupported: true, supportedValues: [3200, 5600])
        let transport = StubCameraTransport(
            connectionDelay: .zero,
            colorTemperatureCapabilities: capabilities
        )
        let (state, _) = makeState(transport: transport, autoConnect: false)
        // Disconnected fallback uses the selected model's documented values.
        XCTAssertEqual(state.colorTemperatureCapabilities, .fallback(for: .xt4))

        state.toggleConnection()
        for _ in 0..<200 where state.connectionState != .connected(model: .xt4) || state.isLoadingCameraData {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(state.cameraColorTemperatureCapabilities, capabilities)
        XCTAssertEqual(state.colorTemperatureCapabilities, capabilities)

        state.setWhiteBalanceKelvin(5000)
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalanceKelvin, 5600)
        state.setWhiteBalanceKelvin(3200)
        XCTAssertEqual(state.currentRecipe.parameters.whiteBalanceKelvin, 3200)

        state.toggleConnection()
        for _ in 0..<200 where state.connectionState != .notConnected {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNil(state.cameraColorTemperatureCapabilities)
        XCTAssertEqual(state.colorTemperatureCapabilities, .fallback(for: .xt4))
    }

    @MainActor
    func testWriteColorTemperatureReportsVerifiedStatus() async throws {
        let transport = StubCameraTransport(connectionDelay: .zero)
        let (state, _) = makeState(transport: transport)
        state.setParameter(.whiteBalance, to: .whiteBalance(.colorTemperature))
        state.setWhiteBalanceKelvin(5600)

        // The transfer summary contains both WB mode and Kelvin line.
        XCTAssertEqual(
            state.writePlan.entries.first { $0.key == .parameter(.whiteBalance) }?.valueText,
            "Color Temperature"
        )
        XCTAssertEqual(
            state.writePlan.entries.first { $0.key == .parameter(.whiteBalanceKelvin) }?.valueText,
            "5600 K"
        )

        try await state.writeToSlot(3)
        XCTAssertEqual(
            state.transferStatus,
            "Wrote \"Classic Cuban Negative\" (17 settings) to C4. Verified: Color Temperature 5600 K."
        )
        XCTAssertFalse(state.transferStatusIsError)
        XCTAssertNil(state.transferProgress)
        XCTAssertEqual(state.slots[3].recipe?.parameters.whiteBalance, .colorTemperature)
        XCTAssertEqual(state.slots[3].recipe?.parameters.whiteBalanceKelvin, 5600)
    }

    @MainActor
    func testWriteColorTemperatureReportsAppliedUnverifiedStatus() async throws {
        let transport = StubCameraTransport(
            connectionDelay: .zero,
            kelvinVerificationOverride: .appliedUnverified(requested: 5600)
        )
        let (state, _) = makeState(transport: transport)
        state.setParameter(.whiteBalance, to: .whiteBalance(.colorTemperature))

        try await state.writeToSlot(3)
        XCTAssertEqual(
            state.transferStatus,
            "Wrote \"Classic Cuban Negative\" (17 settings) to C4. Applied (unverified): Color Temperature 5600 K."
        )
        XCTAssertFalse(state.transferStatusIsError)
    }

    @MainActor
    func testWriteColorTemperatureUnsupportedAndOutOfRangeFailWithoutUpdatingSlot() async throws {
        let unsupportedTransport = StubCameraTransport(
            connectionDelay: .zero,
            colorTemperatureCapabilities: .unsupported
        )
        let (unsupportedState, _) = makeState(transport: unsupportedTransport)
        unsupportedState.setParameter(.whiteBalance, to: .whiteBalance(.colorTemperature))
        do {
            try await unsupportedState.writeToSlot(3)
            XCTFail("Expected unsupported Kelvin transfer to fail")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .unsupportedParameter(.whiteBalanceKelvin))
        }
        XCTAssertTrue(unsupportedState.transferStatusIsError)
        XCTAssertEqual(
            unsupportedState.transferStatus,
            "Color Temperature is not supported by this camera model."
        )
        XCTAssertNil(unsupportedState.slots[3].recipe)

        let limitedTransport = StubCameraTransport(
            connectionDelay: .zero,
            colorTemperatureCapabilities: ColorTemperatureCapabilities(
                isSupported: true,
                supportedValues: [3200, 5600]
            )
        )
        let (limitedState, _) = makeState(transport: limitedTransport)
        limitedState.setParameter(.whiteBalance, to: .whiteBalance(.colorTemperature))
        limitedState.setParameter(.whiteBalanceKelvin, to: .whiteBalanceKelvin(6500))
        do {
            try await limitedState.writeToSlot(3)
            XCTFail("Expected out-of-range Kelvin transfer to fail")
        } catch {
            guard case CameraTransportError.writeFailed(let message) = error else {
                return XCTFail("Expected writeFailed, got \(error)")
            }
            XCTAssertTrue(message.contains("6500"))
            XCTAssertTrue(message.contains("3200"))
            XCTAssertTrue(message.contains("5600"))
        }
        XCTAssertTrue(limitedState.transferStatusIsError)
        XCTAssertNil(limitedState.slots[3].recipe)
    }

    func testSelectedSlotPlanShowsStoredSlotRecipeInsteadOfEditorRecipe() {
        let (state, _) = makeState()
        XCTAssertEqual(state.currentRecipe.name, "Classic Cuban Negative")
        XCTAssertEqual(state.selectedSlotIndex, 3) // C4 is empty by default
        XCTAssertNil(state.selectedSlotRecipe)
        XCTAssertNil(state.selectedSlotPlan)

        state.selectSlot(2) // C3 holds "Nostalgic Negative" (Classic Chrome)
        XCTAssertEqual(state.selectedSlotRecipe?.name, "Nostalgic Negative")
        XCTAssertEqual(
            state.selectedSlotPlan?.entries.first(where: { $0.key == .parameter(.filmSimulation) })?.valueText,
            "Classic Chrome"
        )
        XCTAssertEqual(
            state.writePlan.entries.first(where: { $0.key == .parameter(.filmSimulation) })?.valueText,
            "Classic Neg.",
            "The Recipe Editor's write plan must not change with the selected slot"
        )

        state.selectSlot(0) // C1 holds "Classic Cuban Negative" (Classic Neg.)
        XCTAssertEqual(state.selectedSlotRecipe?.name, "Classic Cuban Negative")
        XCTAssertEqual(
            state.selectedSlotPlan?.entries.first(where: { $0.key == .parameter(.filmSimulation) })?.valueText,
            "Classic Neg."
        )

        state.selectSlot(4) // C5 is empty
        XCTAssertNil(state.selectedSlotRecipe)
        XCTAssertNil(state.selectedSlotPlan)
    }

    @MainActor
    func testReadCameraSlotsUpdatesSlotsStatusAndPersists() async throws {
        let transport = StubCameraTransport(connectionDelay: .zero, initialSlots: [])
        let onCamera = SlotRecipe(
            name: "On Camera",
            filmSimulation: .classicNeg,
            parameters: RecipeParameters()
        )
        _ = try await transport.write(onCamera, to: 2, model: .xt4)
        let (state, directory) = makeState(transport: transport, autoConnect: false)

        // Not connected: reading reports an error and keeps the current slots.
        state.readCameraSlots()
        XCTAssertEqual(state.transferStatus, L("error.notConnected"))
        XCTAssertTrue(state.transferStatusIsError)
        XCTAssertEqual(state.slots.map(\.recipe?.name), SeedData.slots().map(\.recipe?.name))

        state.toggleConnection()
        for _ in 0..<200 where state.connectionState != .connected(model: .xt4) {
            try? await Task.sleep(for: .milliseconds(10))
        }
        // Wait for the automatic background load triggered by connecting.
        for _ in 0..<200 where state.isLoadingCameraData {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(state.connectionState, .connected(model: .xt4))

        state.readCameraSlots()
        for _ in 0..<200 where state.isReadingCameraSlots {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(state.isReadingCameraSlots)
        XCTAssertFalse(state.transferStatusIsError)
        XCTAssertEqual(state.transferStatus, LF("transfer.readSuccess", 7))
        XCTAssertEqual(state.slots.count, 7)
        XCTAssertEqual(state.slots[2].recipe?.name, "On Camera")
        XCTAssertEqual(state.slots[2].recipe?.filmSimulation, .classicNeg)
        XCTAssertTrue(state.slots.enumerated().allSatisfy { index, slot in
            index == 2 || slot.recipe == nil
        })
        XCTAssertEqual(state.usedSlotCount, 1)

        state.flushPendingSaves()
        let reloaded = RecipeStore(directory: directory).loadSlots()
        XCTAssertEqual(reloaded.map { $0.recipe?.name }, state.slots.map { $0.recipe?.name })
    }

    @MainActor
    func testBackupCameraRecipesWritesNonEmptySlotsAsPackages() async throws {
        var firstParameters = RecipeParameters()
        firstParameters.color = 3
        let first = SlotRecipe(name: "Same Name", filmSimulation: .classicNeg, parameters: firstParameters)
        let second = SlotRecipe(name: "Same Name", filmSimulation: .acros, parameters: RecipeParameters())
        let third = SlotRecipe(name: "Bad/Name: Test", filmSimulation: .velvia, parameters: RecipeParameters())
        let transport = StubCameraTransport(
            connectionDelay: .zero,
            initialSlots: [
                CameraSlot(index: 0, recipe: first),
                CameraSlot(index: 2, recipe: second),
                CameraSlot(index: 6, recipe: third)
            ]
        )
        let (state, directory) = makeState(transport: transport, autoConnect: false)
        let backupFolder = directory.appendingPathComponent("Camera Backup", isDirectory: true)
        try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)

        state.toggleConnection()
        for _ in 0..<200 where state.connectionState != .connected(model: .xt4) || state.isLoadingCameraData {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(state.connectionState, .connected(model: .xt4))

        let recipesBefore = state.recipes
        let currentBefore = state.currentRecipe
        let dirtyBefore = state.isDirty

        await state.backupCameraRecipes(to: backupFolder)

        XCTAssertFalse(state.isBackingUpCameraRecipes)
        XCTAssertFalse(state.transferStatusIsError)
        XCTAssertEqual(state.transferStatus, LF("transfer.backupSuccess", 3))
        XCTAssertEqual(state.recipes, recipesBefore)
        XCTAssertEqual(state.currentRecipe, currentBefore)
        XCTAssertEqual(state.isDirty, dirtyBefore)
        XCTAssertEqual(state.slots[0].recipe?.name, "Same Name")
        XCTAssertEqual(state.slots[2].recipe?.filmSimulation, .acros)
        XCTAssertEqual(state.slots[6].recipe?.name, "Bad/Name: Test")

        let packageFiles = try FileManager.default
            .contentsOfDirectory(at: backupFolder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == RecipePackageConstants.fileExtension }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        XCTAssertEqual(
            packageFiles.map(\.lastPathComponent),
            ["Bad-Name- Test.frecipe", "Same Name 2.frecipe", "Same Name.frecipe"]
        )

        let loaded = try packageFiles.map { try state.packageService.load(from: $0) }
        XCTAssertEqual(loaded.map(\.recipe.name).sorted(), ["Bad/Name: Test", "Same Name", "Same Name"])
        XCTAssertEqual(Set(loaded.map(\.recipe.id)).count, 3)
        let restoredFirst = try XCTUnwrap(loaded.first(where: { $0.recipe.filmSimulation == .classicNeg }))
        XCTAssertEqual(restoredFirst.recipe.parameters.color, 3)
        XCTAssertEqual(restoredFirst.recipe.cameraModel, .xt4)
        XCTAssertTrue(loaded.allSatisfy { $0.photos.isEmpty })

        state.flushPendingSaves()
        let reloaded = RecipeStore(directory: directory).loadSlots()
        XCTAssertEqual(reloaded[0].recipe?.name, "Same Name")
        XCTAssertEqual(reloaded[2].recipe?.filmSimulation, .acros)
        XCTAssertEqual(reloaded[6].recipe?.name, "Bad/Name: Test")
    }

    @MainActor
    func testBackupCameraRecipesHandlesDisconnectedAndEmptyCamera() async throws {
        let transport = StubCameraTransport(connectionDelay: .zero, initialSlots: [])
        let (state, directory) = makeState(transport: transport, autoConnect: false)
        let backupFolder = directory.appendingPathComponent("Empty Backup", isDirectory: true)
        try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)

        await state.backupCameraRecipes(to: backupFolder)
        XCTAssertEqual(state.transferStatus, L("error.notConnected"))
        XCTAssertTrue(state.transferStatusIsError)
        XCTAssertFalse(state.isBackingUpCameraRecipes)

        state.toggleConnection()
        for _ in 0..<200 where state.connectionState != .connected(model: .xt4) || state.isLoadingCameraData {
            try? await Task.sleep(for: .milliseconds(10))
        }
        await state.backupCameraRecipes(to: backupFolder)

        XCTAssertFalse(state.isBackingUpCameraRecipes)
        XCTAssertEqual(state.transferStatus, L("transfer.backupNoRecipes"))
        XCTAssertFalse(state.transferStatusIsError)
        let contents = try FileManager.default.contentsOfDirectory(atPath: backupFolder.path)
        XCTAssertTrue(contents.isEmpty)
    }

    func testWriteToSlotUpdatesSlotAndStatusWithoutChangingDirtyFlag() async throws {
        let transport = StubCameraTransport(connectionDelay: .zero)
        let (state, _) = makeState(transport: transport)
        XCTAssertEqual(state.editorGeneration.rawValue, 2)

        try await state.writeToSlot(3)
        XCTAssertEqual(state.slots[3].recipe?.name, "Classic Cuban Negative")
        XCTAssertEqual(state.slots[3].recipe?.filmSimulation, .classicNeg)
        XCTAssertEqual(state.transferStatus, "Wrote \"Classic Cuban Negative\" (16 settings) to C4.")
        XCTAssertFalse(state.transferStatusIsError)
        XCTAssertFalse(state.isDirty)
        XCTAssertEqual(state.usedSlotCount, 4)

        // The stub transport received the sanitized snapshot.
        let stubSlots = try await transport.readSlots()
        XCTAssertEqual(stubSlots[3].recipe?.name, "Classic Cuban Negative")
        XCTAssertEqual(stubSlots[3].recipe?.parameters, state.slots[3].recipe?.parameters)

        // Writing does not change isDirty.
        state.setParameter(.color, to: .color(1))
        XCTAssertTrue(state.isDirty)
        try await state.writeToSlot(4)
        XCTAssertTrue(state.isDirty)
        XCTAssertEqual(state.transferStatus, "Wrote \"Classic Cuban Negative\" (16 settings) to C5.")
        XCTAssertEqual(state.usedSlotCount, 5)
    }

    func testWriteToSlotWithACROSIncludesMonochromaticKeys() async throws {
        let transport = StubCameraTransport(connectionDelay: .zero)
        let (state, _) = makeState(transport: transport)
        state.setParameter(.filmSimulation, to: .filmSimulation(.acros))
        try await state.writeToSlot(3)
        XCTAssertEqual(state.transferStatus, "Wrote \"Classic Cuban Negative\" (18 settings) to C4.")
        XCTAssertEqual(state.slots[3].recipe?.filmSimulation, .acros)
    }

    func testWriteToSlotOutOfRangeThrows() async {
        let (state, _) = makeState()
        do {
            try await state.writeToSlot(7)
            XCTFail("Expected slotOutOfRange")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .slotOutOfRange(7))
        }
    }

    func testOverwriteConfirmationFlow() async throws {
        let transport = StubCameraTransport(connectionDelay: .zero)
        let (state, _) = makeState(transport: transport)

        // C1 is filled, so requesting a write queues the confirmation.
        state.requestWriteToSlot(0)
        XCTAssertEqual(state.screen, .transfer)
        XCTAssertEqual(state.pendingOverwrite?.slotIndex, 0)
        XCTAssertEqual(state.pendingOverwrite?.existingName, "Classic Cuban Negative")
        XCTAssertEqual(state.slots[0].recipe?.filmSimulation, .classicNeg, "Slot is unchanged until confirmed")

        state.cancelOverwrite()
        XCTAssertNil(state.pendingOverwrite)
        XCTAssertEqual(state.slots[0].recipe?.filmSimulation, .classicNeg)

        // Change the film to ACROS, request again, and confirm.
        state.setEditorGeneration(.gen4)
        state.setParameter(.filmSimulation, to: .filmSimulation(.acros))
        state.requestWriteToSlot(0)
        XCTAssertNotNil(state.pendingOverwrite)
        state.confirmOverwrite()
        XCTAssertNil(state.pendingOverwrite)
        // The write runs in a task; wait for it to finish.
        for _ in 0..<50 where state.slots[0].recipe?.filmSimulation != .acros {
            try? await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(state.slots[0].recipe?.filmSimulation, .acros)
        XCTAssertEqual(state.transferStatus, "Wrote \"Classic Cuban Negative\" (18 settings) to C1.")
    }

    func testConfirmOverwriteSettingOffWritesWithoutSheet() async throws {
        let (state, _) = makeState()
        state.setConfirmOverwriteSlot(false)
        state.selectSlot(3)
        state.requestWriteToSlot(3)
        XCTAssertNil(state.pendingOverwrite)
        for _ in 0..<50 where state.slots[3].recipe == nil {
            try? await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(state.slots[3].recipe?.name, "Classic Cuban Negative")
        XCTAssertEqual(state.transferStatusIsError, false)
    }

    func testStubTransportConnectAndReadSlots() async throws {
        let transport = StubCameraTransport(connectionDelay: .milliseconds(5))
        var iterator = transport.connectionState.makeAsyncIterator()
        let connectTask = Task { try await transport.connect() }
        let first = await iterator.next()
        let second = await iterator.next()
        try await connectTask.value
        XCTAssertEqual(first, .connecting)
        XCTAssertEqual(second, .connected(model: .xt4))

        let slots = try await transport.readSlots()
        XCTAssertEqual(slots.count, 7)
        let snapshot = SlotRecipe(name: "Test", filmSimulation: .acros, parameters: RecipeParameters())
        try await transport.write(snapshot, to: 2, model: .xt4)
        let updated = try await transport.readSlots()
        XCTAssertEqual(updated[2].recipe?.name, "Test")

        do {
            try await transport.write(snapshot, to: 9, model: .xt4)
            XCTFail("Expected slotOutOfRange")
        } catch {
            XCTAssertEqual(error as? CameraTransportError, .slotOutOfRange(9))
        }
    }

    // MARK: - Connection observation

    func testStubTransportConnectsAutomaticallyAndSelectsProfile() async throws {
        let transport = StubCameraTransport(connectionDelay: .milliseconds(10))
        let (state, _) = makeState(transport: transport, autoConnect: true)
        for _ in 0..<60 where !state.isConnected {
            try? await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(state.connectionState, .connected(model: .xt4))
        XCTAssertEqual(state.connectedModel, .xt4)
        // Auto-select picks the X-T4 profile when connecting.
        XCTAssertEqual(state.profiles.first(where: { $0.id == state.selectedProfileID })?.model, .xt4)

        // Changing the editor generation does not change the transport/pill model.
        state.setEditorGeneration(.gen6)
        XCTAssertEqual(state.connectionState, .connected(model: .xt4))
        XCTAssertEqual(state.connectedModel, .xt4)
    }

    // MARK: - Reference image

    func testReferenceImageSetSaveRevertClearAndCleanup() throws {
        let (state, directory) = makeState()
        let imageData = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAGCAIAAABxZ0isAAAAFElEQVR4nGM8Fm3HgA0wYRWlkwQAz44Ba/qjNpoAAAAASUVORK5CYII=")!
        let sourceA = directory.appendingPathComponent("a.png")
        let sourceB = directory.appendingPathComponent("b.png")
        try imageData.write(to: sourceA)
        try imageData.write(to: sourceB)

        XCTAssertNil(state.currentRecipe.referenceImageID)
        XCTAssertNil(state.currentReferenceImageURL)

        // Setting copies the source into the store and marks the recipe dirty.
        XCTAssertTrue(state.setReferenceImage(from: sourceA))
        let firstID = try XCTUnwrap(state.currentRecipe.referenceImageID)
        let firstURL = try XCTUnwrap(state.currentReferenceImageURL)
        XCTAssertTrue(state.isDirty)
        XCTAssertEqual(try Data(contentsOf: firstURL), imageData)

        // Saving persists the reference ID in recipes.json.
        state.save()
        XCTAssertFalse(state.isDirty)
        XCTAssertEqual(state.recipes[0].referenceImageID, firstID)
        state.flushPendingSaves()
        let reloaded = RecipeStore(directory: directory).loadRecipes()
        XCTAssertEqual(reloaded[0].referenceImageID, firstID)

        // Replacing then reverting restores the saved image and removes the
        // unsaved replacement file.
        XCTAssertTrue(state.setReferenceImage(from: sourceB))
        let secondID = try XCTUnwrap(state.currentRecipe.referenceImageID)
        XCTAssertNotEqual(secondID, firstID)
        XCTAssertTrue(state.isDirty)
        state.revert()
        XCTAssertEqual(state.currentRecipe.referenceImageID, firstID)
        XCTAssertEqual(state.currentReferenceImageURL, firstURL)
        XCTAssertFalse(state.isDirty)
        XCTAssertNil(state.store.referenceImageURL(for: secondID))

        // Clearing returns to the recipe's sample image and keeps the current
        // preview mode (Reference by default); reverting restores the photo.
        XCTAssertEqual(state.currentRecipe.previewMode, .reference)
        state.clearReferenceImage()
        XCTAssertNil(state.currentRecipe.referenceImageID)
        XCTAssertNil(state.currentReferenceImageURL)
        XCTAssertEqual(state.currentRecipe.previewMode, .reference)
        XCTAssertTrue(state.isDirty)
        state.revert()
        XCTAssertEqual(state.currentRecipe.referenceImageID, firstID)

        // Saving without a reference removes the now-unreferenced file.
        state.clearReferenceImage()
        state.save()
        XCTAssertNil(state.currentRecipe.referenceImageID)
        XCTAssertNil(state.store.referenceImageURL(for: firstID))
    }

    func testPreviewModeSwitchMarksDirtyAndPersistsWithRecipe() throws {
        let (state, directory) = makeState()
        XCTAssertEqual(state.currentRecipe.previewMode, .reference, "Reference is the default preview mode")
        XCTAssertFalse(state.isDirty)

        // Switching to Live marks the recipe dirty.
        state.setPreviewMode(.live)
        XCTAssertEqual(state.currentRecipe.previewMode, .live)
        XCTAssertTrue(state.isDirty)

        state.save()
        XCTAssertFalse(state.isDirty)
        state.flushPendingSaves()
        let reloaded = RecipeStore(directory: directory).loadRecipes()
        XCTAssertEqual(reloaded[0].previewMode, .live, "An explicit mode choice is saved with the recipe")

        // Reset restores the last saved snapshot (Live here).
        state.setPreviewMode(.reference)
        XCTAssertTrue(state.isDirty)
        state.revert()
        XCTAssertEqual(state.currentRecipe.previewMode, .live)
        XCTAssertFalse(state.isDirty)
    }

    func testEditorAlwaysOpensRecipesWithReferenceAsDefaultPreviewMode() throws {
        let (state, directory) = makeState()
        XCTAssertEqual(state.currentRecipe.previewMode, .reference)

        // Store a recipe with Live saved, and the next recipe with Reference.
        state.setPreviewMode(.live)
        state.save()
        let second = state.recipes[1]
        state.requestOpen(second)
        XCTAssertEqual(state.currentRecipe.id, second.id)
        XCTAssertEqual(state.currentRecipe.previewMode, .reference, "Opening a recipe starts in Reference mode")
        state.setPreviewMode(.live)
        state.save()
        state.flushPendingSaves()

        let stored = RecipeStore(directory: directory).loadRecipes()
        XCTAssertEqual(stored[0].previewMode, .live)
        XCTAssertEqual(stored[1].previewMode, .live)

        // A fresh session (app relaunch) opens the first recipe in Reference mode,
        // without marking it dirty or touching the stored data.
        let relaunched = AppState(
            store: RecipeStore(directory: directory),
            transport: StubCameraTransport(connectionDelay: .zero),
            autoConnect: false
        )
        XCTAssertEqual(relaunched.currentRecipe.id, stored[0].id)
        XCTAssertEqual(relaunched.currentRecipe.previewMode, .reference, "The editor always opens with Reference as the default")
        XCTAssertFalse(relaunched.isDirty)

        // Reopening the other recipe (saved as Live) also starts at Reference,
        // and Reset restores that same Reference snapshot rather than Live.
        relaunched.requestOpen(stored[1])
        XCTAssertEqual(relaunched.currentRecipe.id, stored[1].id)
        XCTAssertEqual(relaunched.currentRecipe.previewMode, .reference, "Reopening a stored Live recipe still defaults to Reference")
        XCTAssertFalse(relaunched.isDirty)
        relaunched.setPreviewMode(.live)
        XCTAssertTrue(relaunched.isDirty)
        relaunched.revert()
        XCTAssertEqual(relaunched.currentRecipe.previewMode, .reference)
        XCTAssertFalse(relaunched.isDirty)

        // New recipes also start in Reference mode.
        relaunched.requestNewRecipe()
        XCTAssertEqual(relaunched.currentRecipe.previewMode, .reference)
        XCTAssertEqual(Recipe(name: "Fresh").previewMode, .reference)
    }

    func testInvalidReferenceImageIsRejected() throws {
        let (state, directory) = makeState()
        let badURL = directory.appendingPathComponent("not-an-image.png")
        try Data("not an image".utf8).write(to: badURL)

        XCTAssertFalse(state.setReferenceImage(from: badURL))
        XCTAssertNil(state.currentRecipe.referenceImageID)
        XCTAssertFalse(state.isDirty)
    }

    func testDuplicateRecipeCopiesReferenceImageWithNewID() throws {
        let (state, directory) = makeState()
        let imageData = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAGCAIAAABxZ0isAAAAFElEQVR4nGM8Fm3HgA0wYRWlkwQAz44Ba/qjNpoAAAAASUVORK5CYII=")!
        let source = directory.appendingPathComponent("ref.png")
        try imageData.write(to: source)

        XCTAssertTrue(state.setReferenceImage(from: source))
        state.setPreviewMode(.reference)
        state.save()
        let original = state.recipes[0]
        let originalID = try XCTUnwrap(original.referenceImageID)

        let copy = state.duplicate(original)
        let copyID = try XCTUnwrap(copy.referenceImageID)
        XCTAssertNotEqual(copyID, originalID)
        XCTAssertEqual(copy.previewMode, .reference)
        let copyURL = try XCTUnwrap(state.store.referenceImageURL(for: copyID))
        XCTAssertEqual(try Data(contentsOf: copyURL), imageData)
        XCTAssertNotNil(state.store.referenceImageURL(for: originalID))
    }

    func testImportRecipeDropsReferenceImageID() throws {
        let (state, directory) = makeState()
        let imported = Recipe(
            name: "Shared Look",
            filmSimulation: .velvia,
            referenceImageID: UUID(),
            previewMode: .reference
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let url = directory.appendingPathComponent("shared.json")
        try encoder.encode(imported).write(to: url)

        state.importRecipe(from: url)
        XCTAssertNil(state.importErrorMessage)
        XCTAssertEqual(state.currentRecipe.name, "Shared Look")
        XCTAssertNil(state.currentRecipe.referenceImageID, "A shared recipe JSON cannot carry another machine's local image file")
        XCTAssertEqual(state.currentRecipe.previewMode, .reference, "Imported recipes open with the default Reference preview")
    }

    // MARK: - Import & persistence

    func testImportRecipeFromJSONFile() throws {
        let (state, directory) = makeState()
        let recipe = Recipe(name: "Imported Look", filmSimulation: .astia)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let url = directory.appendingPathComponent("import.json")
        try encoder.encode(recipe).write(to: url)

        state.importRecipe(from: url)
        XCTAssertNil(state.importErrorMessage)
        XCTAssertEqual(state.recipes.count, 6)
        XCTAssertEqual(state.currentRecipe.name, "Imported Look")
        XCTAssertEqual(state.currentRecipe.filmSimulation, .astia)
        XCTAssertNotEqual(state.currentRecipe.id, recipe.id)
        XCTAssertEqual(state.currentRecipe.cameraModel, .xt4)

        // Invalid files surface an error instead of crashing.
        let badURL = directory.appendingPathComponent("bad.json")
        try Data("{\"not\": \"a recipe\"}".utf8).write(to: badURL)
        state.importRecipe(from: badURL)
        XCTAssertNotNil(state.importErrorMessage)
    }

    func testFlushPersistsCurrentState() {
        let (state, directory) = makeState()
        state.setDefaultProfile(state.profiles[1].id)
        state.setLanguage(.vietnamese)
        state.flushPendingSaves()

        let store = RecipeStore(directory: directory)
        XCTAssertEqual(store.loadRecipes().count, 5)
        XCTAssertEqual(store.loadProfiles().first(where: { $0.isDefault })?.name, "X-T5 · Studio")
        XCTAssertEqual(store.loadSettings().language, .vietnamese)
        XCTAssertEqual(store.loadSlots().count, 7)
    }
}
