import Foundation
import Observation
import CoreGraphics
import ImageIO

// MARK: - Screens

enum AppScreen: String, CaseIterable, Identifiable, Sendable {
    case editor, transfer, library, profiles, settings

    var id: String { rawValue }

    var titleKey: String { "screen.\(rawValue).title" }

    var symbolName: String {
        switch self {
        case .editor: return "paintpalette"
        case .transfer: return "arrow.left.arrow.right"
        case .library: return "books.vertical"
        case .profiles: return "camera.aperture"
        case .settings: return "gearshape"
        }
    }

    static let workspace: [AppScreen] = [.editor, .transfer, .library]
    static let preferences: [AppScreen] = [.profiles, .settings]
}

// MARK: - Transient UI state

struct TooltipState: Identifiable, Equatable, Sendable {
    let id: UUID
    let text: String
    let anchor: CGRect
}

struct UnsavedPrompt: Identifiable, Sendable {
    enum Action: Equatable, Sendable {
        case open(Recipe)
        case newRecipe
    }

    let id = UUID()
    let recipeName: String
    let action: Action
}

enum UnsavedChoice: Sendable {
    case save, discard, cancel
}

enum PendingDeletion: Identifiable, Sendable {
    case recipe(Recipe)
    case profile(CameraProfile)

    var id: String {
        switch self {
        case .recipe(let recipe): return "recipe-\(recipe.id.uuidString)"
        case .profile(let profile): return "profile-\(profile.id.uuidString)"
        }
    }

    var name: String {
        switch self {
        case .recipe(let recipe): return recipe.name
        case .profile(let profile): return profile.name
        }
    }

    var isProfile: Bool {
        if case .profile = self { return true }
        return false
    }
}

struct PendingOverwrite: Identifiable, Sendable {
    let id = UUID()
    let slotIndex: Int
    let existingName: String
}

/// A user-facing notice (for example a package size warning or a package that
/// loaded with skipped assets).
struct PackageNotice: Identifiable, Equatable, Sendable {
    let id = UUID()
    let title: String
    let message: String
}

/// Coalesces consecutive parameter edits to the same key within a time window
/// into one undo step.
struct UndoCoalescer: Equatable, Sendable {
    let window: TimeInterval
    private(set) var lastKey: ParameterKey?
    private(set) var lastTime: TimeInterval?

    init(window: TimeInterval = 0.5) {
        self.window = window
    }

    /// Returns true when this edit should reuse the previous undo step.
    mutating func shouldCoalesce(_ key: ParameterKey, at time: TimeInterval) -> Bool {
        defer {
            lastKey = key
            lastTime = time
        }
        guard let lastKey, let lastTime else { return false }
        return lastKey == key && time >= lastTime && (time - lastTime) < window
    }

    mutating func reset() {
        lastKey = nil
        lastTime = nil
    }
}

// MARK: - AppState

@Observable
@MainActor
final class AppState {

    // Navigation
    var screen: AppScreen = .editor

    // Editor
    var currentRecipe: Recipe
    private(set) var isDirty: Bool = false
    var editorGeneration: CameraGeneration
    /// The representative camera model for the editor's selected generation.
    var cameraModel: CameraModel
    private var savedSnapshot: Recipe
    private var modelChangedSinceSave = false

    // Collections
    var recipes: [Recipe] = []
    var slots: [CameraSlot] = CameraSlot.defaults
    var selectedSlotIndex: Int = 3
    var profiles: [CameraProfile] = []
    var selectedProfileID: UUID?
    var settings: AppSettings = .default

    // Camera profile backup
    var backingUpProfileID: UUID?
    var profileBackupStatus: String?
    var profileBackupStatusIsError: Bool = false

    // Transfer
    var transferStatus: String?
    var transferStatusIsError: Bool = false
    var isReadingCameraSlots: Bool = false
    var isLoadingCameraData: Bool = false
    var isBackingUpCameraRecipes: Bool = false
    var cameraInfo: CameraInformation?
    var cameraInfoError: String?
    var cameraColorTemperatureCapabilities: ColorTemperatureCapabilities?
    /// Live progress of an in-flight recipe write, shown by Camera Transfer.
    var transferProgress: CameraWriteProgress?

    // Connection (reported by the transport, never by the editor menu)
    var connectionState: CameraConnectionState = .notConnected

    // Shared UI state
    var windowSize: CGSize = CGSize(width: 1440, height: 900)
    var unsavedPrompt: UnsavedPrompt?
    var pendingDeletion: PendingDeletion?
    var pendingOverwrite: PendingOverwrite?
    var importErrorMessage: String?
    var isImportPickerPresented: Bool = false
    var tooltip: TooltipState?
    /// Error shown by the photo picker flows in the editor.
    var photoErrorMessage: String?
    /// Error shown when saving/loading a `.frecipe` package fails.
    var packageErrorMessage: String?
    /// Non-fatal package notice (size above target, skipped items on load).
    var packageNotice: PackageNotice?

    // Embedded sample photos and library thumbnails
    /// Working assets (sample photos, thumbnail, last manifest) per recipe.
    var recipeAssets: [UUID: RecipeAssets] = [:]

    // Services & undo
    @ObservationIgnored let store: RecipeStore
    @ObservationIgnored let settingsStore: SettingsStore
    @ObservationIgnored let transport: any CameraTransport
    @ObservationIgnored let clock: @Sendable () -> TimeInterval
    @ObservationIgnored let packageService: RecipePackageService
    @ObservationIgnored let thumbnailLoader: RecipeThumbnailLoader
    @ObservationIgnored var undoManager: UndoManager?
    @ObservationIgnored private var coalescer = UndoCoalescer()
    @ObservationIgnored private var connectionTask: Task<Void, Never>?
    @ObservationIgnored private var cameraLoadTask: Task<Void, Never>?
    @ObservationIgnored private var cameraLoadID: UUID?
    @ObservationIgnored private var saveTasks: [String: Task<Void, Never>] = [:]
    /// Assets matching `savedSnapshot`, restored by `revert()`.
    @ObservationIgnored private var savedAssetsSnapshot: RecipeAssets

    // MARK: Init

    init(
        store: RecipeStore = RecipeStore(),
        transport: (any CameraTransport)? = nil,
        autoConnect: Bool = true,
        clock: @escaping @Sendable () -> TimeInterval = { CFAbsoluteTimeGetCurrent() },
        packageService: RecipePackageService? = nil
    ) {
        self.store = store
        self.settingsStore = SettingsStore(store: store)
        self.transport = transport ?? Self.defaultTransport()
        self.clock = clock
        let service = packageService ?? RecipePackageService(rootDirectory: store.directory)
        self.packageService = service
        self.thumbnailLoader = RecipeThumbnailLoader(
            cache: RecipeThumbnailCache(directory: service.thumbnailCacheDirectory),
            service: service
        )

        let loadedSettings = self.settingsStore.load()
        self.settings = loadedSettings
        L10n.configure(language: loadedSettings.language)

        let generation = loadedSettings.defaultGeneration
        self.editorGeneration = generation
        self.cameraModel = generation.representativeModel

        // The editor always opens recipes in Reference preview mode, so any
        // stored mode is reset to the default when the app starts.
        var migratedRecipes = store.loadRecipes().map(Self.withDefaultPreviewMode)
        var migratedCatalog = service.loadAssetsCatalog()
        // Existing installs that only have the legacy placeholder demo recipes
        // are upgraded to the bundled default recipes once, preserving any
        // user-created recipes.
        let migratedLegacyContent = DefaultRecipeSeeder.migrateLegacyDemoContentIfNeeded(
            recipes: &migratedRecipes,
            recipeAssets: &migratedCatalog,
            packageService: service
        )
        if migratedLegacyContent {
            store.saveRecipesSync(migratedRecipes)
            var migratedSlots = CameraSlot.normalized(store.loadSlots())
            if DefaultRecipeSeeder.migrateLegacySlotsIfNeeded(&migratedSlots) {
                store.saveSlotsSync(migratedSlots)
            }
        }
        self.recipes = migratedRecipes
        self.recipeAssets = migratedCatalog
        if let first = migratedRecipes.first {
            self.currentRecipe = first
            self.savedSnapshot = first
            self.savedAssetsSnapshot = migratedCatalog[first.id] ?? RecipeAssets(recipeID: first.id)
        } else {
            let fresh = Recipe(name: L("recipe.untitled"), cameraModel: generation.representativeModel)
            self.currentRecipe = fresh
            self.savedSnapshot = fresh
            self.savedAssetsSnapshot = RecipeAssets(recipeID: fresh.id)
        }

        self.slots = CameraSlot.normalized(store.loadSlots())
        self.profiles = CameraProfile.normalized(store.loadProfiles())
        self.selectedProfileID = self.profiles.first(where: { $0.isDefault })?.id ?? self.profiles.first?.id
        self.selectedSlotIndex = 3

        // First launch: restore the embedded photos and thumbnails of the
        // bundled default recipes from their `.frecipe` packages.
        if DefaultRecipeSeeder.seedMissingDefaultAssets(
            recipes: &recipes,
            recipeAssets: &recipeAssets,
            packageService: service
        ), let updated = recipes.first(where: { $0.id == currentRecipe.id }) {
            currentRecipe = updated
            savedSnapshot = updated
            savedAssetsSnapshot = recipeAssets[updated.id] ?? RecipeAssets(recipeID: updated.id)
        }

        #if DEBUG
        seedUIFixtureIfNeeded()
        #endif

        if autoConnect {
            connectCamera()
        }
    }

    #if DEBUG
    /// UI-test-only fixture selected with `FUJI_RECIPE_STUDIO_UI_FIXTURE=carousel`.
    /// Replaces the default recipe assets with small deterministic photo sets so
    /// the Recipe Library carousel can be exercised end to end (including the
    /// partial-photo edge cases):
    ///   - recipes[0] "Classic Cuban Negative": 3 photos, cover is sample_02
    ///   - recipes[1] "CubanAce": 2 photos, cover is sample_01
    ///   - recipes[2] "Nostalgic Negative": 1 photo
    ///   - remaining recipes: no photos (placeholder)
    private func seedUIFixtureIfNeeded() {
        guard ProcessInfo.processInfo.environment["FUJI_RECIPE_STUDIO_UI_FIXTURE"] == "carousel",
              recipes.count >= 5 else {
            return
        }
        func imageData(_ name: String) -> Data? {
            let url = Bundle.main.url(forResource: name, withExtension: "jpg")
                ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "SampleImages")
            return url.flatMap { try? Data(contentsOf: $0) }
        }
        let plan: [(index: Int, photos: [String], coverID: String?)] = [
            (0, ["sample_01", "sample_02", "sample_03"], "sample_02"),
            (1, ["sample_01", "sample_02"], "sample_01"),
            (2, ["sample_03"], "sample_03"),
            (3, [], nil),
            (4, [], nil)
        ]
        var changed = false
        for item in plan where recipes.indices.contains(item.index) {
            let recipeID = recipes[item.index].id
            var recipe = recipes[item.index]
            packageService.removeAssets(for: recipeID)
            recipeAssets[recipeID] = nil
            if item.photos.isEmpty {
                recipe.coverPhotoID = nil
                recipes[item.index] = recipe
                if currentRecipe.id == recipeID {
                    currentRecipe = recipe
                    savedSnapshot = recipe
                    savedAssetsSnapshot = RecipeAssets(recipeID: recipeID)
                }
                changed = true
                continue
            }
            var assets = RecipeAssets(recipeID: recipeID)
            for name in item.photos {
                guard let data = imageData(name),
                      let added = try? packageService.addPhoto(originalData: data, originalExtension: "jpg", to: assets) else {
                    continue
                }
                assets = added.assets
            }
            guard !assets.photos.isEmpty else { continue }
            recipe.coverPhotoID = item.coverID.flatMap { assets.photo(id: $0) != nil ? $0 : nil } ?? assets.photos.first?.id
            assets = (try? packageService.refreshAssetsAfterCoverChange(assets: assets, coverPhotoID: recipe.coverPhotoID)) ?? assets
            guard let saved = try? packageService.save(recipe: recipe, assets: assets) else { continue }
            recipes[item.index] = saved.recipe
            recipeAssets[recipeID] = saved.assets
            if currentRecipe.id == recipeID {
                currentRecipe = saved.recipe
                savedSnapshot = saved.recipe
                savedAssetsSnapshot = saved.assets
            }
            changed = true
        }
        if changed {
            store.saveRecipesSync(recipes)
        }
    }
    #endif

    /// Uses the Fujifilm SDK camera transport by default. Tests and demo runs
    /// can request the in-memory stub with `FUJI_RECIPE_STUDIO_TRANSPORT=stub`.
    static func defaultTransport() -> any CameraTransport {
        if ProcessInfo.processInfo.environment["FUJI_RECIPE_STUDIO_TRANSPORT"]?.lowercased() == "stub" {
            return StubCameraTransport()
        }
        return FujifilmCameraTransport()
    }

    // MARK: Derived values

    /// Shared area spacing token (`Spacing.area`) for the current window width.
    var areaSpacing: CGFloat {
        Spacing.area(forWindowWidth: windowSize.width)
    }

    var usesDemoTransport: Bool { transport.isDemo }

    var sidebarWidth: CGFloat { windowSize.width < 1100 ? 64 : 238 }
    var showsConnectionPill: Bool { windowSize.width >= 1100 }
    var isCompactHeight: Bool { windowSize.height <= 960 }

    var connectedModel: CameraModel? {
        if case .connected(let model) = connectionState { return model }
        return nil
    }

    var isConnected: Bool { connectedModel != nil }

    /// Kelvin capability used by the editor and write plan. A connected
    /// camera's reported capability wins; otherwise the selected model's
    /// documented fallback applies.
    var colorTemperatureCapabilities: ColorTemperatureCapabilities {
        if isConnected, let cameraColorTemperatureCapabilities {
            return cameraColorTemperatureCapabilities
        }
        return cameraModel.colorTemperatureCapabilities
    }

    var usedSlotCount: Int { slots.filter { !$0.isEmpty }.count }

    var selectedProfile: CameraProfile? {
        if let id = selectedProfileID, let profile = profiles.first(where: { $0.id == id }) {
            return profile
        }
        return profiles.first
    }

    var canUndo: Bool { undoManager?.canUndo ?? false }
    var canRedo: Bool { undoManager?.canRedo ?? false }

    /// Live plan of all values that will be written to the camera with the
    /// editor's current generation and recipe.
    var writePlan: WritePlan {
        (try? RecipeWriter.plan(for: currentRecipe, generation: editorGeneration))
            ?? WritePlan(
                entries: [],
                skipped: [],
                sanitizedParameters: currentRecipe.parameters,
                writtenFilmSimulation: currentRecipe.filmSimulation,
                isFilmSimulationSupported: false
            )
    }

    /// Whether the current recipe can be written without validation errors.
    var hasValidWritePlan: Bool {
        (try? RecipeWriter.plan(for: currentRecipe, generation: editorGeneration)) != nil
    }

    /// Recipe currently stored in the selected camera slot (C1–C7), or nil
    /// when the slot is empty.
    var selectedSlotRecipe: SlotRecipe? {
        guard slots.indices.contains(selectedSlotIndex) else { return nil }
        return slots[selectedSlotIndex].recipe
    }

    /// Display plan for the recipe currently stored in the selected slot.
    /// Uses the connected camera's generation when available so unsupported
    /// settings are omitted consistently with the camera.
    var selectedSlotPlan: WritePlan? {
        guard let recipe = selectedSlotRecipe else { return nil }
        let generation = connectedModel?.generation ?? editorGeneration
        return try? RecipeWriter.plan(
            parameters: recipe.parameters,
            filmSimulation: recipe.filmSimulation,
            generation: generation
        )
    }

    /// Local file URL of the current recipe's reference image, when set.
    var currentReferenceImageURL: URL? {
        currentRecipe.referenceImageID.flatMap { store.referenceImageURL(for: $0) }
    }

    // MARK: Embedded assets

    /// Working assets of a recipe (empty for recipes saved before sample
    /// photos existed).
    func assets(for recipeID: UUID) -> RecipeAssets {
        recipeAssets[recipeID] ?? RecipeAssets(recipeID: recipeID)
    }

    var currentRecipeAssets: RecipeAssets {
        assets(for: currentRecipe.id)
    }

    /// Checksum of a recipe's dedicated library thumbnail, if it has one.
    func thumbnailChecksum(for recipeID: UUID) -> String? {
        recipeAssets[recipeID]?.thumbnail?.metadata.checksum
    }

    // MARK: Helpers

    func value(for key: ParameterKey) -> ParameterValue {
        currentRecipe.value(for: key)
    }

    func isSupported(_ key: ParameterKey) -> Bool {
        SupportRules.isSupported(key, on: editorGeneration)
    }

    func isOptionSupported(_ key: ParameterKey, value: String) -> Bool {
        switch key {
        case .filmSimulation:
            return FilmSimulation(rawValue: value).map { SupportRules.isFilmSimulationSupported($0, on: editorGeneration) } ?? false
        case .whiteBalance:
            return WhiteBalance(rawValue: value).map { SupportRules.isWhiteBalanceSupported($0, on: editorGeneration) } ?? false
        default:
            return isSupported(key)
        }
    }

    func options(for key: ParameterKey) -> [String] {
        SupportRules.options(for: key, on: editorGeneration) ?? []
    }

    func tooltipKey(for key: ParameterKey) -> String {
        SupportRules.tooltipKey(for: key, on: editorGeneration)
    }

    func showsMonochromaticRow() -> Bool {
        SupportRules.showsMonochromaticRow(for: currentRecipe.filmSimulation, on: editorGeneration)
    }

    func hasRecipe(named name: String) -> Bool {
        recipes.contains { $0.name == name }
    }

    /// Stars or unstars a saved recipe. Favorite recipes are listed first in
    /// the Recipe Library. The change is persisted immediately and never marks
    /// an open recipe as having unsaved parameter edits.
    func toggleFavorite(_ recipeID: UUID) {
        guard let index = recipes.firstIndex(where: { $0.id == recipeID }) else { return }
        let isFavorite = !recipes[index].isFavorite
        recipes[index].isFavorite = isFavorite
        if currentRecipe.id == recipeID {
            currentRecipe.isFavorite = isFavorite
            savedSnapshot.isFavorite = isFavorite
            recomputeDirty()
        }
        // Persist the star immediately (rather than through the 500 ms
        // debounce) so a quick quit never loses the favorite state.
        saveTasks["recipes"]?.cancel()
        saveTasks["recipes"] = nil
        store.saveRecipesSync(recipes)
    }

    // MARK: Parameter editing

    func setParameter(_ key: ParameterKey, to value: ParameterValue) {
        let old = currentRecipe.value(for: key)
        guard old != value else { return }

        let now = clock()
        let coalesced = coalescer.shouldCoalesce(key, at: now)
        if !coalesced {
            registerUndo(restoring: old, for: key)
        }
        applyValue(value, for: key)
    }

    func setWBShift(r: Int, b: Int) {
        setParameter(.wbShift, to: .wbShift(r: min(max(r, -9), 9), b: min(max(b, -9), 9)))
    }

    /// Updates the recipe's optional source link. Empty text clears the link;
    /// non-empty text must be a valid absolute http/https URL.
    func setRecipeURL(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let newURL: URL?
        if trimmed.isEmpty {
            newURL = nil
        } else {
            guard let valid = Recipe.validExternalURL(trimmed) else { return }
            newURL = valid
        }
        applyRecipeURL(newURL)
    }

    private func applyRecipeURL(_ url: URL?) {
        let old = currentRecipe.recipeURL
        guard old != url else { return }
        if let undoManager {
            undoManager.registerUndo(withTarget: self) { target in
                MainActor.assumeIsolated {
                    target.applyRecipeURL(old)
                }
            }
            undoManager.setActionName(LF("undo.action.parameter", L("editor.additionalSettings.linkLabel")))
        }
        coalescer.reset()
        currentRecipe.recipeURL = url
        recomputeDirty()
    }

    /// Updates the informational ISO text shown in the Recipe Editor. This is
    /// manual camera guidance, not a parameter sent to the camera.
    func setAdditionalISOSetting(_ value: String) {
        var updated = currentRecipe.additionalSetting
        updated.isoSetting = value
        applyAdditionalSetting(updated, actionLabelKey: "editor.additionalSettings.iso")
    }

    /// Updates the informational exposure compensation text shown in the
    /// Recipe Editor. This is manual camera guidance, not a camera parameter.
    func setAdditionalExposureCompensation(_ value: String) {
        var updated = currentRecipe.additionalSetting
        updated.exposureCompensation = value
        applyAdditionalSetting(updated, actionLabelKey: "editor.additionalSettings.exposureCompensation")
    }

    private func applyAdditionalSetting(_ value: AdditionalSetting, actionLabelKey: String) {
        let old = currentRecipe.additionalSetting
        guard old != value else { return }
        if let undoManager {
            undoManager.registerUndo(withTarget: self) { target in
                MainActor.assumeIsolated {
                    target.applyAdditionalSetting(old, actionLabelKey: actionLabelKey)
                }
            }
            undoManager.setActionName(LF("undo.action.parameter", L(actionLabelKey)))
        }
        coalescer.reset()
        currentRecipe.additionalSetting = value
        recomputeDirty()
    }

    /// Sets manual Color Temperature WB. The value snaps to the closest
    /// settable Kelvin value for the effective camera capabilities.
    func setWhiteBalanceKelvin(_ kelvin: Int) {
        let capabilities = colorTemperatureCapabilities
        let value = capabilities.isSupported
            ? capabilities.nearest(to: kelvin)
            : min(
                max(kelvin, ColorTemperatureCapabilities.minimumKelvin),
                ColorTemperatureCapabilities.maximumKelvin
            )
        setParameter(.whiteBalanceKelvin, to: .whiteBalanceKelvin(value))
    }

    func nudgeWBShift(dr: Int, db: Int, step: Int = 1) {
        let params = currentRecipe.parameters
        setWBShift(r: params.wbShiftR + dr * step, b: params.wbShiftB + db * step)
    }

    func setRecipeName(_ name: String) {
        guard currentRecipe.name != name else { return }
        if let undoManager {
            let oldName = currentRecipe.name
            undoManager.registerUndo(withTarget: self) { target in
                MainActor.assumeIsolated { target.applyRecipeName(oldName, recordUndo: true) }
            }
            undoManager.setActionName(L("undo.action.rename"))
        }
        currentRecipe.name = name
        recomputeDirty()
    }

    private func applyRecipeName(_ name: String, recordUndo: Bool) {
        guard currentRecipe.name != name else { return }
        if recordUndo, let undoManager {
            let current = currentRecipe.name
            undoManager.registerUndo(withTarget: self) { target in
                MainActor.assumeIsolated { target.applyRecipeName(current, recordUndo: true) }
            }
            undoManager.setActionName(L("undo.action.rename"))
        }
        coalescer.reset()
        currentRecipe.name = name
        recomputeDirty()
    }

    private func applyValue(_ value: ParameterValue, for key: ParameterKey) {
        if key == .filmSimulation {
            if case .filmSimulation(let film) = value {
                currentRecipe.filmSimulation = film
            }
        } else {
            currentRecipe.parameters.set(value, for: key)
        }
        recomputeDirty()
    }

    private func registerUndo(restoring value: ParameterValue, for key: ParameterKey) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated {
                target.applyUndoValue(value, for: key)
            }
        }
        undoManager.setActionName(LF("undo.action.parameter", L(ParameterSpec.spec(for: key).labelKey)))
    }

    private func applyUndoValue(_ value: ParameterValue, for key: ParameterKey) {
        let current = currentRecipe.value(for: key)
        guard current != value else { return }
        registerUndo(restoring: current, for: key)
        coalescer.reset()
        applyValue(value, for: key)
    }

    func undo() {
        coalescer.reset()
        undoManager?.undo()
    }

    func redo() {
        coalescer.reset()
        undoManager?.redo()
    }

    func attachUndoManager(_ manager: UndoManager) {
        if undoManager !== manager {
            undoManager = manager
            coalescer.reset()
        }
    }

    private func recomputeDirty() {
        isDirty = modelChangedSinceSave || currentRecipe != savedSnapshot
    }

    // MARK: Camera generation

    func setEditorGeneration(_ generation: CameraGeneration) {
        guard generation != editorGeneration else { return }
        editorGeneration = generation
        cameraModel = generation.representativeModel

        // Picker values that become unsupported reset to the spec default.
        if !SupportRules.isFilmSimulationSupported(currentRecipe.filmSimulation, on: generation) {
            currentRecipe.filmSimulation = .provia
        }
        if !SupportRules.isWhiteBalanceSupported(currentRecipe.parameters.whiteBalance, on: generation) {
            currentRecipe.parameters.whiteBalance = .auto
        }

        modelChangedSinceSave = true
        coalescer.reset()
        recomputeDirty()
    }

    private func normalizeGenerationForCurrentRecipe() {
        let required = SupportRules.minimumGenerationRequired(
            filmSimulation: currentRecipe.filmSimulation,
            whiteBalance: currentRecipe.parameters.whiteBalance
        )
        if required > editorGeneration {
            editorGeneration = required
            cameraModel = required.representativeModel
        }
    }

    // MARK: Reference image

    /// Copies a user-selected image into the store and assigns it to the
    /// current recipe as its reference (final-result) image. The recipe is
    /// marked dirty so Save persists the new `referenceImageID`.
    @discardableResult
    func setReferenceImage(from url: URL) -> Bool {
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              CGImageSourceCreateImageAtIndex(source, 0, nil) != nil else {
            return false
        }

        let id = UUID()
        guard store.saveReferenceImage(data: data, id: id, fileExtension: url.pathExtension) else {
            return false
        }
        currentRecipe.referenceImageID = id
        recomputeDirty()
        return true
    }

    /// Switches the preview between live rendering and final reference image.
    func setPreviewMode(_ mode: PreviewMode) {
        guard currentRecipe.previewMode != mode else { return }
        currentRecipe.previewMode = mode
        recomputeDirty()
    }

    /// Clears the custom reference photo. The preview falls back to the
    /// recipe's sample image in the current mode (Reference by default).
    func clearReferenceImage() {
        guard currentRecipe.referenceImageID != nil else { return }
        currentRecipe.referenceImageID = nil
        recomputeDirty()
    }

    /// Reference is the default preview mode whenever a recipe is loaded into
    /// the editor, whatever mode was stored with the recipe.
    private static func withDefaultPreviewMode(_ recipe: Recipe) -> Recipe {
        var copy = recipe
        copy.previewMode = .reference
        return copy
    }

    private func cleanupReferenceImages() {
        var keep = Set(recipes.compactMap(\.referenceImageID))
        if let id = currentRecipe.referenceImageID { keep.insert(id) }
        if let id = savedSnapshot.referenceImageID { keep.insert(id) }
        store.deleteUnreferencedReferenceImages(keeping: keep)
    }

    // MARK: Sample photos (embedded in the .frecipe package)

    private struct PhotoImportPayload: Sendable {
        let data: Data
        let fileExtension: String
    }

    /// Reads the bytes of a user-selected image file. The original file is
    /// only read, never modified or moved.
    private nonisolated static func readPhotoPayload(from url: URL) -> PhotoImportPayload? {
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
        return PhotoImportPayload(data: data, fileExtension: url.pathExtension)
    }

    /// Imports a user-selected JPEG, HEIC or PNG as a new embedded sample
    /// photo. Compression and resizing run on a background task; only the new
    /// photo goes through the pipeline. The first photo automatically becomes
    /// the cover photo.
    @discardableResult
    func addSamplePhoto(from url: URL) async -> Bool {
        let currentAssets = currentRecipeAssets
        guard currentAssets.photos.count < RecipePackageConstants.maxPhotoCount else {
            photoErrorMessage = LF("editor.samplePhoto.maxReached", RecipePackageConstants.maxPhotoCount)
            return false
        }
        guard let payload = Self.readPhotoPayload(from: url) else {
            photoErrorMessage = L("preview.addPhotoFailed")
            return false
        }
        let recipeID = currentRecipe.id
        let service = packageService
        let outcome: Result<(assets: RecipeAssets, photo: RecipePhotoAsset), RecipePackageError> =
            await Task.detached(priority: .userInitiated) {
                do {
                    return .success(try service.addPhoto(
                        originalData: payload.data,
                        originalExtension: payload.fileExtension,
                        to: currentAssets
                    ))
                } catch let error as RecipePackageError {
                    return .failure(error)
                } catch {
                    return .failure(.imageProcessingFailed)
                }
            }.value
        guard recipeID == currentRecipe.id else { return false }
        switch outcome {
        case .success(let added):
            commitPhotoImport(added.assets, newPhotoID: added.photo.id)
            await refreshThumbnail(for: recipeID)
            return true
        case .failure(let error):
            photoErrorMessage = Self.message(for: error)
            return false
        }
    }

    /// Replaces the original of an existing sample photo. The photo keeps its
    /// id, position and cover status; only this photo is compressed again and
    /// the thumbnail is regenerated if it is the cover photo.
    @discardableResult
    func replaceSamplePhoto(id: String, from url: URL) async -> Bool {
        guard currentRecipeAssets.photo(id: id) != nil else { return false }
        guard let payload = Self.readPhotoPayload(from: url) else {
            photoErrorMessage = L("preview.addPhotoFailed")
            return false
        }
        let recipeID = currentRecipe.id
        let currentAssets = currentRecipeAssets
        let service = packageService
        let outcome: Result<(assets: RecipeAssets, photo: RecipePhotoAsset), RecipePackageError> =
            await Task.detached(priority: .userInitiated) {
                do {
                    return .success(try service.addPhoto(
                        originalData: payload.data,
                        originalExtension: payload.fileExtension,
                        to: currentAssets,
                        replacingPhotoID: id
                    ))
                } catch let error as RecipePackageError {
                    return .failure(error)
                } catch {
                    return .failure(.imageProcessingFailed)
                }
            }.value
        guard recipeID == currentRecipe.id else { return false }
        switch outcome {
        case .success(let replaced):
            commitPhotoImport(replaced.assets, newPhotoID: nil)
            await refreshThumbnail(for: recipeID)
            return true
        case .failure(let error):
            photoErrorMessage = Self.message(for: error)
            return false
        }
    }

    /// Selects an existing sample photo as the recipe's cover. The thumbnail
    /// is regenerated in the background; sample photos are not touched.
    func setCoverPhoto(id: String) async {
        guard currentRecipeAssets.photo(id: id) != nil, currentRecipe.coverPhotoID != id else { return }
        currentRecipe.coverPhotoID = id
        recomputeDirty()
        await refreshThumbnail(for: currentRecipe.id)
    }

    /// Removes a sample photo. If it was the cover, the first remaining photo
    /// becomes the cover (or none when the recipe has no photos left).
    func removeSamplePhoto(id: String) {
        let recipeID = currentRecipe.id
        guard var assets = recipeAssets[recipeID], assets.photos.contains(where: { $0.id == id }) else { return }
        assets.photos.removeAll { $0.id == id }
        if currentRecipe.coverPhotoID == id {
            currentRecipe.coverPhotoID = assets.photos.first?.id
        }
        recipeAssets[recipeID] = assets
        recomputeDirty()
        cleanupCurrentOriginals()
        Task { [weak self] in
            await self?.refreshThumbnail(for: recipeID)
        }
    }

    private func commitPhotoImport(_ updated: RecipeAssets, newPhotoID: String?) {
        let recipeID = currentRecipe.id
        recipeAssets[recipeID] = updated
        if let newPhotoID {
            let coverIsValid = currentRecipe.coverPhotoID.map { id in
                updated.photos.contains { $0.id == id }
            } ?? false
            if !coverIsValid {
                currentRecipe.coverPhotoID = newPhotoID
            }
        }
        // A legacy single reference photo and the embedded sample photos use
        // the same preview; importing a sample photo retires the legacy override
        // and keeps the current preview mode (Reference by default).
        if currentRecipe.referenceImageID != nil {
            currentRecipe.referenceImageID = nil
        }
        recomputeDirty()
    }

    /// Generates/refreshes the dedicated thumbnail off the main thread when it
    /// cannot be reused. Only the thumbnail asset changes.
    private func refreshThumbnail(for recipeID: UUID) async {
        guard recipeID == currentRecipe.id, let snapshot = recipeAssets[recipeID] else { return }
        let coverID = currentRecipe.coverPhotoID
        let service = packageService
        let updated: RecipeAssets? = await Task.detached(priority: .userInitiated) {
            try? service.refreshAssetsAfterCoverChange(assets: snapshot, coverPhotoID: coverID)
        }.value
        guard let updated,
              var current = recipeAssets[recipeID],
              current.photos == snapshot.photos else {
            return
        }
        current.thumbnail = updated.thumbnail
        recipeAssets[recipeID] = current
    }

    private func cleanupCurrentOriginals() {
        let recipeID = currentRecipe.id
        var keep: [RecipeAssets] = []
        if let current = recipeAssets[recipeID] { keep.append(current) }
        if savedAssetsSnapshot.recipeID == recipeID { keep.append(savedAssetsSnapshot) }
        packageService.cleanupUnreferencedOriginals(recipeID: recipeID, keeping: keep)
    }

    // MARK: Recipe lifecycle

    /// Saves the current recipe. Configuration goes to `recipes.json` as
    /// before, and the recipe's sample photos and dedicated thumbnail are
    /// packaged into `RecipePackages/<recipeID>.frecipe`.
    ///
    /// Unchanged photos/thumbnails are reused byte for byte; only new,
    /// replaced, missing or modified assets are processed. On failure the
    /// existing recipe and package are left untouched and `packageErrorMessage`
    /// describes the problem.
    @discardableResult
    func save(announce: Bool = true) -> Bool {
        let result: RecipePackageSaveResult
        do {
            result = try makeRecipePackage()
        } catch {
            packageErrorMessage = Self.message(for: error)
            return false
        }
        applySaveResult(result)
        announceIfNeeded(result, announce: announce)
        return true
    }

    private func makeRecipePackage() throws -> RecipePackageSaveResult {
        var updated = currentRecipe
        updated.updatedAt = Date()
        updated.cameraModel = cameraModel
        var assets = assets(for: updated.id)
        // Backward compatibility: a recipe that only has the legacy single
        // reference photo adopts it as its first embedded sample photo.
        if assets.photos.isEmpty,
           let referenceID = updated.referenceImageID,
           let referenceURL = store.referenceImageURL(for: referenceID),
           let payload = Self.readPhotoPayload(from: referenceURL),
           let adopted = try? packageService.addPhoto(
               originalData: payload.data,
               originalExtension: payload.fileExtension,
               to: assets
           ) {
            assets = adopted.assets
            updated.coverPhotoID = adopted.photo.id
        }
        return try packageService.save(recipe: updated, assets: assets)
    }

    private func applySaveResult(_ result: RecipePackageSaveResult, invalidateThumbnail: Bool = true) {
        let recipeID = result.recipe.id
        let previousThumbnail = recipeAssets[recipeID]?.thumbnail?.metadata.checksum
        currentRecipe = result.recipe
        if let index = recipes.firstIndex(where: { $0.id == recipeID }) {
            recipes[index] = result.recipe
        } else {
            recipes.append(result.recipe)
        }
        recipeAssets[recipeID] = result.assets
        if recipeID == currentRecipe.id {
            savedSnapshot = result.recipe
            savedAssetsSnapshot = result.assets
        }
        modelChangedSinceSave = false
        isDirty = false
        coalescer.reset()
        cleanupReferenceImages()
        cleanupCurrentOriginals()
        scheduleSaveRecipes()
        if invalidateThumbnail, previousThumbnail != result.assets.thumbnail?.metadata.checksum {
            thumbnailLoader.invalidate(recipeID: recipeID)
        }
    }

    private func announceIfNeeded(_ result: RecipePackageSaveResult, announce: Bool) {
        guard announce, result.exceedsTargetSize else { return }
        packageNotice = PackageNotice(
            title: L("package.notice.title"),
            message: LF(
                "package.notice.exceedsTarget",
                result.recipe.name,
                Self.formattedByteCount(result.packageSizeBytes)
            )
        )
    }

    private static func formattedByteCount(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    /// Saves the current recipe and writes a portable copy of its validated
    /// `.frecipe` package to a user-selected destination.
    @discardableResult
    func exportPackage(to url: URL) -> Bool {
        guard save(announce: false) else { return false }
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        do {
            let result = try packageService.export(recipe: currentRecipe, assets: currentRecipeAssets, to: url)
            applySaveResult(result, invalidateThumbnail: false)
            announceIfNeeded(result, announce: true)
            return true
        } catch {
            packageErrorMessage = Self.message(for: error)
            return false
        }
    }

    /// Shows the save panel and exports the current recipe as a portable
    /// `.frecipe` copy at the chosen destination.
    func requestPackageExport() {
        PackagePanels.chooseExportDestination(suggestedFileName: suggestedPackageFileName) { [weak self] url in
            guard let self, let url else { return }
            self.exportPackage(to: url)
        }
    }

    /// Shows the open panel and loads a `.frecipe` package or legacy JSON
    /// recipe (File > Open…, ⌘O).
    func requestOpenPackage() {
        guard let url = PackagePanels.chooseRecipeToOpen() else { return }
        importRecipe(from: url)
    }

    /// Default file name suggested by the export panel.
    var suggestedPackageFileName: String {
        let base = Self.packageFileBaseName(for: currentRecipe.name)
        return "\(base).\(RecipePackageConstants.fileExtension)"
    }

    /// Sanitizes a recipe name for use as a `.frecipe` file name.
    private static func packageFileBaseName(for name: String, fallback: String = "Recipe") -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let illegal = CharacterSet(charactersIn: "/\\:*?\"<>|\n\r\t")
        let cleaned = trimmed.components(separatedBy: illegal).joined(separator: "-")
        return cleaned.isEmpty ? fallback : cleaned
    }

    /// Appends a numeric suffix when two camera slots have the same recipe name.
    private static func uniquePackageBaseName(_ base: String, used: inout Set<String>) -> String {
        var candidate = base
        var suffix = 2
        while used.contains(candidate.lowercased()) {
            candidate = "\(base) \(suffix)"
            suffix += 1
        }
        used.insert(candidate.lowercased())
        return candidate
    }

    /// Reset: restores the values from the last save.
    func revert() {
        currentRecipe = savedSnapshot
        editorGeneration = savedSnapshot.cameraModel.generation
        cameraModel = savedSnapshot.cameraModel
        recipeAssets[currentRecipe.id] = savedAssetsSnapshot
        modelChangedSinceSave = false
        isDirty = false
        coalescer.reset()
        cleanupReferenceImages()
        cleanupCurrentOriginals()
    }

    func requestOpen(_ recipe: Recipe) {
        if recipe.id == currentRecipe.id, !isDirty {
            screen = .editor
            return
        }
        if isDirty && !settings.saveOnLeaveEditor {
            unsavedPrompt = UnsavedPrompt(recipeName: currentRecipe.name, action: .open(recipe))
        } else {
            if isDirty && settings.saveOnLeaveEditor, !save(announce: false) { return }
            performOpen(recipe)
        }
    }

    func requestNewRecipe() {
        if isDirty && !settings.saveOnLeaveEditor {
            unsavedPrompt = UnsavedPrompt(recipeName: currentRecipe.name, action: .newRecipe)
        } else {
            if isDirty && settings.saveOnLeaveEditor, !save(announce: false) { return }
            performNewRecipe()
        }
    }

    func resolveUnsavedPrompt(_ choice: UnsavedChoice) {
        guard let prompt = unsavedPrompt else { return }
        unsavedPrompt = nil
        switch choice {
        case .cancel:
            break
        case .save:
            if save(announce: false) {
                perform(prompt.action)
            } else {
                // Saving failed: keep the prompt so the user can retry or
                // explicitly discard instead of losing their edits.
                unsavedPrompt = prompt
            }
        case .discard:
            perform(prompt.action)
        }
    }

    private func perform(_ action: UnsavedPrompt.Action) {
        switch action {
        case .open(let recipe): performOpen(recipe)
        case .newRecipe: performNewRecipe()
        }
    }

    private func performOpen(_ recipe: Recipe) {
        var target = recipes.first(where: { $0.id == recipe.id }) ?? recipe
        target.previewMode = .reference
        if let index = recipes.firstIndex(where: { $0.id == target.id }) {
            recipes[index].previewMode = .reference
        }
        currentRecipe = target
        savedSnapshot = target
        savedAssetsSnapshot = assets(for: target.id)
        modelChangedSinceSave = false
        isDirty = false
        coalescer.reset()
        normalizeGenerationForCurrentRecipe()
        screen = .editor
        cleanupReferenceImages()
    }

    /// Creates an empty recipe with every parameter at its default and the
    /// camera generation reset to the configured default, independent of the
    /// recipe that was open before.
    private func makeFreshDefaultRecipe() -> Recipe {
        let generation = settings.defaultGeneration
        editorGeneration = generation
        cameraModel = generation.representativeModel
        undoManager?.removeAllActions()
        return Recipe(name: L("recipe.untitled"), cameraModel: cameraModel)
    }

    private func performNewRecipe() {
        let fresh = makeFreshDefaultRecipe()
        currentRecipe = fresh
        savedSnapshot = fresh
        savedAssetsSnapshot = RecipeAssets(recipeID: fresh.id)
        modelChangedSinceSave = false
        isDirty = false
        coalescer.reset()
        screen = .editor
        cleanupReferenceImages()
    }

    @discardableResult
    func duplicate(_ recipe: Recipe) -> Recipe {
        let base: Recipe
        if recipe.id == currentRecipe.id, isDirty {
            base = currentRecipe
        } else if let stored = recipes.first(where: { $0.id == recipe.id }) {
            base = stored
        } else {
            base = recipe
        }
        let now = Date()
        let newID = UUID()
        let copiedReferenceID: UUID? = base.referenceImageID.flatMap { oldID in
            let newID = UUID()
            return store.copyReferenceImage(from: oldID, to: newID) ? newID : nil
        }
        var copy = Recipe(
            id: newID,
            name: base.name + L("recipe.copySuffix"),
            filmSimulation: base.filmSimulation,
            parameters: base.parameters,
            createdAt: now,
            updatedAt: now,
            cameraModel: base.cameraModel,
            referenceImageID: copiedReferenceID,
            previewMode: base.previewMode,
            coverPhotoID: base.coverPhotoID,
            isFavorite: base.isFavorite,
            recipeURL: base.recipeURL,
            additionalSetting: base.additionalSetting
        )
        // Sample photos and thumbnail are copied as files, so no recompression
        // or thumbnail regeneration happens for the duplicate.
        if let copiedAssets = try? packageService.duplicateAssets(
            from: base.id,
            to: newID,
            sourceAssets: base.id == currentRecipe.id ? recipeAssets[base.id] : nil
        ) {
            if let saved = try? packageService.save(recipe: copy, assets: copiedAssets) {
                copy = saved.recipe
                recipeAssets[newID] = saved.assets
            } else {
                recipeAssets[newID] = copiedAssets
            }
        }
        if let index = recipes.firstIndex(where: { $0.id == recipe.id }) {
            recipes.insert(copy, at: index + 1)
        } else {
            recipes.append(copy)
        }
        scheduleSaveRecipes()
        return copy
    }

    func requestDeleteRecipe(_ recipe: Recipe) {
        pendingDeletion = .recipe(recipe)
    }

    func delete(_ recipe: Recipe) {
        recipes.removeAll { $0.id == recipe.id }
        recipeAssets[recipe.id] = nil
        packageService.removeAssets(for: recipe.id)
        thumbnailLoader.invalidate(recipeID: recipe.id)
        if currentRecipe.id == recipe.id {
            let fresh = makeFreshDefaultRecipe()
            currentRecipe = fresh
            savedSnapshot = fresh
            savedAssetsSnapshot = RecipeAssets(recipeID: fresh.id)
            modelChangedSinceSave = false
            isDirty = false
            coalescer.reset()
        }
        cleanupReferenceImages()
        scheduleSaveRecipes()
    }

    func confirmDeletion() {
        guard let deletion = pendingDeletion else { return }
        pendingDeletion = nil
        switch deletion {
        case .recipe(let recipe):
            delete(recipe)
        case .profile(let profile):
            _ = deleteProfile(profile.id)
        }
    }

    func cancelDeletion() {
        pendingDeletion = nil
    }

    // MARK: Import / Load (toolbar Import, File > Open)

    /// Imports a recipe from a `.frecipe` package or a legacy recipe JSON
    /// file. Packages restore configuration, embedded sample photos, the
    /// dedicated thumbnail and the selected cover photo; JSON files keep the
    /// original behavior (configuration only, no local image references).
    func importRecipe(from url: URL) {
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            if url.pathExtension.lowercased() == RecipePackageConstants.fileExtension
                || RecipePackageService.looksLikeArchive(data) {
                do {
                    let loaded = try packageService.load(data: data)
                    applyImportedPackage(loaded)
                } catch {
                    importErrorMessage = Self.message(for: error)
                }
                return
            }
            guard let candidate = Self.recipeCandidate(from: data) else {
                importErrorMessage = L("import.invalidFile")
                return
            }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let rawData = try JSONSerialization.data(withJSONObject: candidate, options: [.fragmentsAllowed])
            var recipe = try decoder.decode(Recipe.self, from: rawData)

            recipe.id = UUID()
            recipe.referenceImageID = nil
            recipe.previewMode = .reference
            let now = Date()
            recipe.createdAt = now
            recipe.updatedAt = now
            if hasRecipe(named: recipe.name) {
                recipe.name = recipe.name + L("recipe.importedSuffix")
            }
            recipes.append(recipe)
            scheduleSaveRecipes()
            requestOpen(recipe)
        } catch {
            importErrorMessage = error.localizedDescription
        }
    }

    /// Adds a loaded `.frecipe` package to the Recipe Library under a fresh
    /// recipe id, extracts its embedded assets into managed storage and opens it.
    private func applyImportedPackage(_ loaded: LoadedRecipePackage) {
        let newID = UUID()
        do {
            var assets = try packageService.installLoadedPackage(loaded, for: newID)
            var recipe = loaded.recipe
            recipe.id = newID
            recipe.referenceImageID = nil
            // Imported recipes open in the editor with the default Reference preview.
            recipe.previewMode = .reference
            let now = Date()
            recipe.createdAt = now
            recipe.updatedAt = now
            if hasRecipe(named: recipe.name) {
                recipe.name = recipe.name + L("recipe.importedSuffix")
            }
            // Materialize the canonical managed package for the imported
            // recipe. Nothing is recompressed: photos and a valid thumbnail are
            // reused byte for byte.
            if let saved = try? packageService.save(recipe: recipe, assets: assets) {
                recipe = saved.recipe
                assets = saved.assets
            }
            recipes.append(recipe)
            recipeAssets[newID] = assets
            scheduleSaveRecipes()
            requestOpen(recipe)
            if !loaded.warnings.isEmpty {
                packageNotice = PackageNotice(
                    title: L("package.notice.loadedWithWarningsTitle"),
                    message: loaded.warnings.map(\.message).joined(separator: "\n")
                )
            }
        } catch {
            importErrorMessage = Self.message(for: error)
        }
    }

    /// Accepts a single recipe JSON object, `{"recipe": {...}}` or the first
    /// entry of `{"recipes": [...]}`. Requires at least a name and a film
    /// simulation so arbitrary JSON objects are not treated as recipes.
    private static func recipeCandidate(from data: Data) -> [String: Any]? {
        guard let json = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            return nil
        }
        var candidate: [String: Any]?
        if let object = json as? [String: Any] {
            if let raw = object["recipe"] as? [String: Any] {
                candidate = raw
            } else if let list = object["recipes"] as? [[String: Any]] {
                candidate = list.first
            } else if object["name"] is String, object["filmSimulation"] is String {
                candidate = object
            }
        }
        guard let candidate,
              candidate["name"] is String,
              candidate["filmSimulation"] is String else {
            return nil
        }
        return candidate
    }

    // MARK: Camera transfer

    func selectSlot(_ index: Int) {
        guard slots.indices.contains(index) else { return }
        selectedSlotIndex = index
    }

    /// Reads all C1–C7 custom slots from the connected camera and replaces the
    /// transfer screen's slot list. Does not modify the recipe library or write
    /// any setting to the camera (only the camera mode is switched temporarily
    /// and restored by the transport).
    func readCameraSlots() {
        guard !isReadingCameraSlots, !isLoadingCameraData else { return }
        guard isConnected else {
            transferStatus = L("error.notConnected")
            transferStatusIsError = true
            return
        }
        isReadingCameraSlots = true
        transferStatus = L("transfer.reading")
        transferStatusIsError = false
        let transport = self.transport
        Task { [weak self] in
            do {
                let read = try await transport.readSlots()
                guard let self else { return }
                self.slots = CameraSlot.normalized(read)
                self.isReadingCameraSlots = false
                self.transferStatus = LF("transfer.readSuccess", self.slots.count)
                self.transferStatusIsError = false
                self.scheduleSaveSlots()
            } catch {
                guard let self else { return }
                self.isReadingCameraSlots = false
                self.transferStatus = Self.message(for: error)
                self.transferStatusIsError = true
            }
        }
    }

    /// Asks for a destination folder, then backs up every non-empty C1–C7
    /// recipe from the connected camera as a standalone `.frecipe` package.
    func requestCameraRecipeBackup() {
        guard !isBackingUpCameraRecipes, !isReadingCameraSlots, !isLoadingCameraData else { return }
        guard isConnected else {
            transferStatus = L("error.notConnected")
            transferStatusIsError = true
            return
        }
        PackagePanels.chooseBackupFolder { [weak self] folder in
            guard let self, let folder else { return }
            Task { @MainActor in
                await self.backupCameraRecipes(to: folder)
            }
        }
    }

    /// Reads the camera's custom slots and writes each non-empty recipe as a
    /// self-contained `.frecipe` package in `folder`. Does not add recipes to
    /// the library or write any setting to the camera.
    func backupCameraRecipes(to folder: URL) async {
        guard !isBackingUpCameraRecipes, !isReadingCameraSlots, !isLoadingCameraData else { return }
        guard isConnected, let model = connectedModel else {
            transferStatus = L("error.notConnected")
            transferStatusIsError = true
            return
        }
        isBackingUpCameraRecipes = true
        transferStatus = L("transfer.backupInProgress")
        transferStatusIsError = false
        defer { isBackingUpCameraRecipes = false }

        let didStart = folder.startAccessingSecurityScopedResource()
        defer { if didStart { folder.stopAccessingSecurityScopedResource() } }

        do {
            let read = try await transport.readSlots()
            slots = CameraSlot.normalized(read)
            scheduleSaveSlots()

            let occupied = slots.compactMap { slot -> (CameraSlot, SlotRecipe)? in
                guard let recipe = slot.recipe else { return nil }
                return (slot, recipe)
            }
            guard !occupied.isEmpty else {
                transferStatus = L("transfer.backupNoRecipes")
                transferStatusIsError = false
                return
            }

            var usedNames = Set<String>()
            for (slot, slotRecipe) in occupied {
                let recipeName = slotRecipe.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? slot.title
                    : slotRecipe.name
                let base = Self.uniquePackageBaseName(
                    Self.packageFileBaseName(for: recipeName, fallback: slot.title),
                    used: &usedNames
                )
                let destination = folder.appendingPathComponent(
                    "\(base).\(RecipePackageConstants.fileExtension)"
                )
                let now = Date()
                let recipe = Recipe(
                    name: recipeName,
                    filmSimulation: slotRecipe.filmSimulation,
                    parameters: slotRecipe.parameters,
                    createdAt: now,
                    updatedAt: now,
                    cameraModel: model
                )
                try packageService.writeStandalonePackage(recipe: recipe, to: destination)
            }
            transferStatus = LF("transfer.backupSuccess", occupied.count)
            transferStatusIsError = false
        } catch {
            transferStatus = Self.message(for: error)
            transferStatusIsError = true
        }
    }

    /// Section 11.2 / 6.4: asks for confirmation first when the target slot is
    /// filled and the "Confirm before overwriting" setting is on.
    func requestWriteToSlot(_ index: Int) {
        guard slots.indices.contains(index) else { return }
        if screen != .transfer { screen = .transfer }
        if settings.confirmOverwriteSlot, let existing = slots[index].recipe {
            pendingOverwrite = PendingOverwrite(slotIndex: index, existingName: existing.name)
        } else {
            startWrite(to: index)
        }
    }

    func requestWriteToSelectedSlot() {
        requestWriteToSlot(selectedSlotIndex)
    }

    func confirmOverwrite() {
        guard let pending = pendingOverwrite else { return }
        pendingOverwrite = nil
        startWrite(to: pending.slotIndex)
    }

    func cancelOverwrite() {
        pendingOverwrite = nil
    }

    private func startWrite(to index: Int) {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.writeToSlot(index)
            } catch {
                // transferStatus already holds the localized error message.
            }
        }
    }

    func writeToSlot(_ index: Int) async throws {
        guard slots.indices.contains(index) else {
            throw CameraTransportError.slotOutOfRange(index)
        }
        transferStatus = nil
        transferStatusIsError = false
        transferProgress = nil
        defer { transferProgress = nil }
        do {
            let plan = try RecipeWriter.plan(for: currentRecipe, generation: editorGeneration)
            let snapshot = SlotRecipe(
                name: currentRecipe.name,
                filmSimulation: plan.writtenFilmSimulation,
                writtenAt: Date(),
                parameters: plan.sanitizedParameters
            )
            let result = try await transport.write(snapshot, to: index, model: cameraModel) { [weak self] phase in
                await MainActor.run {
                    self?.transferProgress = phase
                }
            }
            slots[index] = CameraSlot(index: index, recipe: snapshot)
            var status = LF("transfer.wroteFormat", snapshot.name, result.writtenEntryKeys.count, index + 1)
            if !result.skippedEntryKeys.isEmpty {
                var seen = Set<WriteEntryKey>()
                let names = result.skippedEntryKeys
                    .filter { seen.insert($0).inserted }
                    .map { L($0.labelKey) }
                    .joined(separator: ", ")
                status += " " + LF("transfer.cameraSkippedFormat", names)
            }
            switch result.kelvinVerification {
            case .verified(let requested, _):
                status += " " + LF("transfer.kelvinVerifiedFormat", ParameterFormatter.kelvin(requested))
            case .appliedUnverified(let requested):
                status += " " + LF("transfer.kelvinAppliedUnverifiedFormat", ParameterFormatter.kelvin(requested))
            case nil:
                break
            }
            transferStatus = status
            transferStatusIsError = false
            scheduleSaveSlots()
        } catch {
            transferStatus = Self.message(for: error)
            transferStatusIsError = true
            throw error
        }
    }

    private static func message(for error: Error) -> String {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return error.localizedDescription
    }

    // MARK: Profiles

    func selectProfile(_ id: UUID) {
        guard profiles.contains(where: { $0.id == id }) else { return }
        if selectedProfileID != id {
            profileBackupStatus = nil
            profileBackupStatusIsError = false
        }
        selectedProfileID = id
    }

    @discardableResult
    func addProfile() -> CameraProfile {
        let profile = CameraProfile(name: L("profiles.newName"), model: .xt4, firmwareVersion: "", isDefault: profiles.isEmpty)
        profiles.append(profile)
        selectedProfileID = profile.id
        profileBackupStatus = nil
        profileBackupStatusIsError = false
        scheduleSaveProfiles()
        return profile
    }

    /// Whether the selected profile can receive a complete camera settings
    /// backup right now: a matching camera model must be connected and no
    /// other backup may be in progress.
    func canBackupProfile(_ profile: CameraProfile) -> Bool {
        guard backingUpProfileID == nil, let connected = connectedModel else { return false }
        return profile.model == connected
    }

    /// Downloads the complete camera settings backup and stores it with the
    /// given profile. Read-only for the camera: no setting is changed.
    func backupSettingsToProfile(_ profileID: UUID) {
        guard backingUpProfileID == nil else { return }
        guard let profile = profiles.first(where: { $0.id == profileID }) else { return }
        guard let connected = connectedModel else {
            profileBackupStatus = L("profiles.backup.notConnected")
            profileBackupStatusIsError = true
            return
        }
        guard profile.model == connected else {
            profileBackupStatus = LF("profiles.backup.modelMismatch", profile.model.displayName, connected.displayName)
            profileBackupStatusIsError = true
            return
        }

        backingUpProfileID = profileID
        profileBackupStatus = L("profiles.backup.inProgress")
        profileBackupStatusIsError = false
        let transport = self.transport
        let store = self.store
        Task { [weak self] in
            do {
                let data = try await transport.backupAllSettings()
                guard Self.isValidCameraBackup(data) else {
                    throw CameraTransportError.backupFailed(L("profiles.backup.invalid"))
                }
                guard store.saveProfileBackup(data: data, profileID: profileID) else {
                    throw CameraTransportError.backupFailed(L("profiles.backup.saveFailed"))
                }
                guard let self else { return }
                guard let index = self.profiles.firstIndex(where: { $0.id == profileID }) else {
                    store.deleteProfileBackup(profileID: profileID)
                    if self.backingUpProfileID == profileID {
                        self.backingUpProfileID = nil
                    }
                    return
                }
                // Whole seconds so the ISO-8601 persistence round-trip is exact.
                let createdAt = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
                let info = CameraBackupInfo(
                    createdAt: createdAt,
                    byteCount: data.count,
                    sha256: ChecksumService.hexDigest(data),
                    cameraModel: connected
                )
                self.profiles[index].backup = info
                self.backingUpProfileID = nil
                self.profileBackupStatus = info.summary
                self.profileBackupStatusIsError = false
                self.scheduleSaveProfiles()
            } catch {
                guard let self else { return }
                self.backingUpProfileID = nil
                self.profileBackupStatus = Self.message(for: error)
                self.profileBackupStatusIsError = true
            }
        }
    }

    static func isValidCameraBackup(_ data: Data) -> Bool {
        data.count >= 24 && data.starts(with: Data("FUJIFILMX-BACKUP".utf8))
    }

    @discardableResult
    func renameProfile(_ id: UUID, to newName: String) -> Bool {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = profiles.firstIndex(where: { $0.id == id }) else {
            return false
        }
        guard profiles[index].name != trimmed else { return true }
        profiles[index].name = trimmed
        scheduleSaveProfiles()
        return true
    }

    func setProfileModel(_ id: UUID, to model: CameraModel) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        guard profiles[index].model != model else { return }
        profiles[index].model = model
        scheduleSaveProfiles()
    }

    func setProfileFirmware(_ id: UUID, to firmware: String) {
        let trimmed = firmware.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        guard profiles[index].firmwareVersion != trimmed else { return }
        profiles[index].firmwareVersion = trimmed
        scheduleSaveProfiles()
    }

    func setDefaultProfile(_ id: UUID) {
        guard let target = profiles.firstIndex(where: { $0.id == id }) else { return }
        for index in profiles.indices {
            profiles[index].isDefault = (index == target)
        }
        scheduleSaveProfiles()
    }

    func requestDeleteProfile(_ profile: CameraProfile) {
        guard profiles.count > 1 else { return }
        pendingDeletion = .profile(profile)
    }

    @discardableResult
    func deleteProfile(_ id: UUID) -> Bool {
        guard profiles.count > 1, let index = profiles.firstIndex(where: { $0.id == id }) else {
            return false
        }
        let removed = profiles.remove(at: index)
        store.deleteProfileBackup(profileID: id)
        if removed.isDefault, !profiles.isEmpty {
            profiles[0].isDefault = true
        }
        if selectedProfileID == id {
            selectedProfileID = profiles.first?.id
            profileBackupStatus = nil
            profileBackupStatusIsError = false
        }
        scheduleSaveProfiles()
        return true
    }

    // MARK: Settings

    func setAppearance(_ appearance: AppAppearance) {
        settings.appearance = appearance
        scheduleSaveSettings()
    }

    func setLanguage(_ language: AppLanguage) {
        settings.language = language
        scheduleSaveSettings()
    }

    func setShowTooltips(_ value: Bool) {
        settings.showTooltips = value
        if !value { tooltip = nil }
        scheduleSaveSettings()
    }

    func setSaveOnLeaveEditor(_ value: Bool) {
        settings.saveOnLeaveEditor = value
        scheduleSaveSettings()
    }

    func setDefaultGeneration(_ generation: CameraGeneration) {
        settings.defaultGeneration = generation
        scheduleSaveSettings()
    }

    func setConfirmOverwriteSlot(_ value: Bool) {
        settings.confirmOverwriteSlot = value
        scheduleSaveSettings()
    }

    func setAutoSelectProfileOnConnect(_ value: Bool) {
        settings.autoSelectProfileOnConnect = value
        scheduleSaveSettings()
    }

    func setPreviewQuality(_ quality: PreviewQuality) {
        settings.previewQuality = quality
        scheduleSaveSettings()
    }

    func setShowGrainInPreview(_ value: Bool) {
        settings.showGrainInPreview = value
        scheduleSaveSettings()
    }

    // MARK: Tooltips & window

    func showTooltip(_ id: UUID, text: String, anchor: CGRect) {
        guard settings.showTooltips else { return }
        let next = TooltipState(id: id, text: text, anchor: anchor)
        if tooltip != next {
            tooltip = next
        }
    }

    func hideTooltip(_ id: UUID) {
        if tooltip?.id == id {
            tooltip = nil
        }
    }

    func hideAllTooltips() {
        tooltip = nil
    }

    func updateWindowSize(_ size: CGSize) {
        guard size.width > 0, size.height > 0, windowSize != size else { return }
        windowSize = size
    }

    // MARK: Camera connection observation

    private func startConnectionObservation() {
        guard connectionTask == nil else { return }
        let transport = self.transport
        connectionTask = Task { [weak self] in
            for await state in transport.connectionState {
                guard let self else { break }
                self.handleConnectionState(state)
            }
        }
    }

    /// Clicking the connection pill: connects when disconnected/failed and
    /// safely disconnects when connected. Busy states ignore clicks.
    func toggleConnection() {
        switch connectionState {
        case .connected:
            disconnectCamera()
        case .notConnected, .failed:
            connectCamera()
        case .connecting, .disconnecting:
            break
        }
    }

    /// Starts a connection attempt if none is running. The transport reports
    /// `.connecting`, `.connected`, `.notConnected` or `.failed` on its stream.
    func connectCamera() {
        switch connectionState {
        case .connected, .connecting, .disconnecting:
            return
        case .notConnected, .failed:
            break
        }
        startConnectionObservation()
        connectionState = .connecting
        let transport = self.transport
        Task {
            try? await transport.connect()
        }
    }

    /// Safely disconnects the camera: the transport restores camera priority
    /// mode (when it was switched), closes the session and lets the SDK exit
    /// before reporting `.notConnected`.
    func disconnectCamera() {
        switch connectionState {
        case .notConnected, .disconnecting:
            return
        case .connected, .connecting, .failed:
            break
        }
        startConnectionObservation()
        connectionState = .disconnecting
        let transport = self.transport
        Task {
            await transport.disconnect()
        }
    }

    /// Stops the camera connection and finalizes the SDK. Best-effort when the
    /// app quits.
    func shutdownTransport() async {
        cancelCameraDataLoad()
        cameraInfo = nil
        cameraInfoError = nil
        cameraColorTemperatureCapabilities = nil
        transferProgress = nil
        connectionTask?.cancel()
        connectionTask = nil
        await transport.disconnect()
    }

    private func handleConnectionState(_ state: CameraConnectionState) {
        if connectionState != state {
            profileBackupStatus = nil
            profileBackupStatusIsError = false
        }
        connectionState = state
        switch state {
        case .connected(let model):
            if settings.autoSelectProfileOnConnect {
                if let match = profiles.first(where: { $0.model == model }) ?? profiles.first(where: { $0.isDefault }) ?? profiles.first,
                   selectedProfileID != match.id {
                    selectedProfileID = match.id
                    profileBackupStatus = nil
                    profileBackupStatusIsError = false
                }
            }
            startCameraDataLoad()
        case .notConnected, .failed, .connecting, .disconnecting:
            cancelCameraDataLoad()
            cameraInfo = nil
            cameraInfoError = nil
            cameraColorTemperatureCapabilities = nil
        }
    }

    /// Retry loading camera information and slots after an error.
    func retryCameraDataLoad() {
        guard isConnected, !isLoadingCameraData else { return }
        startCameraDataLoad()
    }

    /// Profile matching the connected camera model (used to store backups).
    var connectedCameraProfile: CameraProfile? {
        guard let model = connectedModel else { return nil }
        if let selected = selectedProfile, selected.model == model { return selected }
        return profiles.first(where: { $0.model == model })
    }

    /// Loads camera information and all C1–C7 slots as soon as a camera is
    /// connected. Read-only; updates the UI as each piece becomes available.
    private func startCameraDataLoad() {
        cameraLoadTask?.cancel()
        cameraLoadTask = nil
        cameraInfo = nil
        cameraInfoError = nil
        cameraColorTemperatureCapabilities = nil
        let transport = self.transport
        let loadID = UUID()
        cameraLoadID = loadID
        isLoadingCameraData = true
        cameraLoadTask = Task { [weak self] in
            // Camera information is quick; show it as soon as it arrives.
            do {
                let info = try await transport.readCameraInformation()
                try Task.checkCancellation()
                guard let self, self.cameraLoadID == loadID, self.isConnected else { return }
                self.cameraInfo = info
                self.cameraInfoError = nil
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.cameraLoadID == loadID, self.isConnected else { return }
                self.cameraInfoError = Self.message(for: error)
            }

            // Query Kelvin capabilities separately so a capability error does
            // not hide camera information or block slot loading.
            do {
                let capabilities = try await transport.readColorTemperatureCapabilities()
                try Task.checkCancellation()
                guard let self, self.cameraLoadID == loadID, self.isConnected else { return }
                self.cameraColorTemperatureCapabilities = capabilities
            } catch is CancellationError {
                return
            } catch {
                // Fall back to the selected model's documented capability.
            }

            do {
                let read = try await transport.readSlots()
                try Task.checkCancellation()
                guard let self, self.cameraLoadID == loadID, self.isConnected else { return }
                self.slots = CameraSlot.normalized(read)
                self.scheduleSaveSlots()
            } catch is CancellationError {
                return
            } catch {
                // Keep locally stored slots; the manual Read button reports errors.
            }

            guard let self, self.cameraLoadID == loadID else { return }
            self.isLoadingCameraData = false
            self.cameraLoadTask = nil
        }
    }

    private func cancelCameraDataLoad() {
        cameraLoadTask?.cancel()
        cameraLoadTask = nil
        cameraLoadID = nil
        isLoadingCameraData = false
        cameraInfoError = nil
        cameraColorTemperatureCapabilities = nil
    }

    // MARK: Persistence (debounced 500 ms)

    private func scheduleSaveRecipes() {
        let snapshot = recipes
        let store = self.store
        saveTasks["recipes"]?.cancel()
        saveTasks["recipes"] = Task {
            do {
                try await Task.sleep(for: .milliseconds(500))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            store.saveRecipes(snapshot)
        }
    }

    private func scheduleSaveSlots() {
        let snapshot = slots
        let store = self.store
        saveTasks["slots"]?.cancel()
        saveTasks["slots"] = Task {
            do {
                try await Task.sleep(for: .milliseconds(500))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            store.saveSlots(snapshot)
        }
    }

    private func scheduleSaveProfiles() {
        let snapshot = profiles
        let store = self.store
        saveTasks["profiles"]?.cancel()
        saveTasks["profiles"] = Task {
            do {
                try await Task.sleep(for: .milliseconds(500))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            store.saveProfiles(snapshot)
        }
    }

    private func scheduleSaveSettings() {
        let snapshot = settings
        let settingsStore = self.settingsStore
        saveTasks["settings"]?.cancel()
        saveTasks["settings"] = Task {
            do {
                try await Task.sleep(for: .milliseconds(500))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            settingsStore.save(snapshot)
        }
    }

    /// Cancels pending debounce work and writes everything immediately. Used
    /// when the app quits and by tests.
    func flushPendingSaves() {
        for task in saveTasks.values { task.cancel() }
        saveTasks.removeAll()
        store.saveRecipesSync(recipes)
        store.saveSlotsSync(slots)
        store.saveProfilesSync(profiles)
        settingsStore.saveSync(settings)
        store.flush()
    }
}
