import Foundation
import Observation
import CoreGraphics
import ImageIO

// MARK: - Screens

enum AppScreen: String, CaseIterable, Identifiable, Sendable {
    case editor, recipes, transfer, library, profiles, settings

    var id: String { rawValue }

    var titleKey: String { "screen.\(rawValue).title" }

    var symbolName: String {
        switch self {
        case .editor: return "paintpalette"
        case .recipes: return "square.stack"
        case .transfer: return "arrow.left.arrow.right"
        case .library: return "books.vertical"
        case .profiles: return "camera.aperture"
        case .settings: return "gearshape"
        }
    }

    static let workspace: [AppScreen] = [.editor, .recipes, .transfer, .library]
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
    var library: [LibraryItem] = []
    var settings: AppSettings = .default

    // Transfer
    var transferStatus: String?
    var transferStatusIsError: Bool = false

    // Connection (reported by the transport, never by the editor menu)
    var connectionState: CameraConnectionState = .notConnected

    // Shared UI state
    var windowSize: CGSize = CGSize(width: 1440, height: 900)
    var selectedRecipeID: UUID?
    var unsavedPrompt: UnsavedPrompt?
    var pendingDeletion: PendingDeletion?
    var pendingOverwrite: PendingOverwrite?
    var importErrorMessage: String?
    var isImportPickerPresented: Bool = false
    var tooltip: TooltipState?

    // Services & undo
    @ObservationIgnored let store: RecipeStore
    @ObservationIgnored let settingsStore: SettingsStore
    @ObservationIgnored let transport: any CameraTransport
    @ObservationIgnored let clock: @Sendable () -> TimeInterval
    @ObservationIgnored var undoManager: UndoManager?
    @ObservationIgnored private var coalescer = UndoCoalescer()
    @ObservationIgnored private var connectionTask: Task<Void, Never>?
    @ObservationIgnored private var saveTasks: [String: Task<Void, Never>] = [:]

    // MARK: Init

    init(
        store: RecipeStore = RecipeStore(),
        transport: (any CameraTransport)? = nil,
        autoConnect: Bool = true,
        clock: @escaping @Sendable () -> TimeInterval = { CFAbsoluteTimeGetCurrent() }
    ) {
        self.store = store
        self.settingsStore = SettingsStore(store: store)
        self.transport = transport ?? Self.defaultTransport()
        self.clock = clock

        let loadedSettings = self.settingsStore.load()
        self.settings = loadedSettings
        L10n.configure(language: loadedSettings.language)

        let generation = loadedSettings.defaultGeneration
        self.editorGeneration = generation
        self.cameraModel = generation.representativeModel

        let loadedRecipes = store.loadRecipes()
        self.recipes = loadedRecipes
        if let first = loadedRecipes.first {
            self.currentRecipe = first
            self.savedSnapshot = first
        } else {
            let fresh = Recipe(name: L("recipe.untitled"), cameraModel: generation.representativeModel)
            self.currentRecipe = fresh
            self.savedSnapshot = fresh
        }

        self.slots = CameraSlot.normalized(store.loadSlots())
        self.profiles = CameraProfile.normalized(store.loadProfiles())
        self.selectedProfileID = self.profiles.first(where: { $0.isDefault })?.id ?? self.profiles.first?.id
        self.library = store.loadLibrary()
        self.selectedSlotIndex = 3

        if autoConnect {
            startConnectionObservation()
        }
    }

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

    /// Local file URL of the current recipe's reference image, when set.
    var currentReferenceImageURL: URL? {
        currentRecipe.referenceImageID.flatMap { store.referenceImageURL(for: $0) }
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
            currentRecipe.filmSimulation = .classicChrome
        }
        if !SupportRules.isWhiteBalanceSupported(currentRecipe.parameters.whiteBalance, on: generation) {
            currentRecipe.parameters.whiteBalance = .daylight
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

    /// Returns the current recipe to the generated live sample preview.
    func clearReferenceImage() {
        guard currentRecipe.referenceImageID != nil || currentRecipe.previewMode != .live else { return }
        currentRecipe.referenceImageID = nil
        currentRecipe.previewMode = .live
        recomputeDirty()
    }

    private func cleanupReferenceImages() {
        var keep = Set(recipes.compactMap(\.referenceImageID))
        if let id = currentRecipe.referenceImageID { keep.insert(id) }
        if let id = savedSnapshot.referenceImageID { keep.insert(id) }
        store.deleteUnreferencedReferenceImages(keeping: keep)
    }

    // MARK: Recipe lifecycle

    func save() {
        var updated = currentRecipe
        updated.updatedAt = Date()
        updated.cameraModel = cameraModel
        currentRecipe = updated
        if let index = recipes.firstIndex(where: { $0.id == updated.id }) {
            recipes[index] = updated
        } else {
            recipes.append(updated)
        }
        savedSnapshot = updated
        modelChangedSinceSave = false
        isDirty = false
        coalescer.reset()
        cleanupReferenceImages()
        scheduleSaveRecipes()
    }

    /// Reset: restores the values from the last save.
    func revert() {
        currentRecipe = savedSnapshot
        editorGeneration = savedSnapshot.cameraModel.generation
        cameraModel = savedSnapshot.cameraModel
        modelChangedSinceSave = false
        isDirty = false
        coalescer.reset()
        cleanupReferenceImages()
    }

    func requestOpen(_ recipe: Recipe) {
        if recipe.id == currentRecipe.id, !isDirty {
            screen = .editor
            return
        }
        if isDirty && !settings.saveOnLeaveEditor {
            unsavedPrompt = UnsavedPrompt(recipeName: currentRecipe.name, action: .open(recipe))
        } else {
            if isDirty && settings.saveOnLeaveEditor { save() }
            performOpen(recipe)
        }
    }

    func requestNewRecipe() {
        if isDirty && !settings.saveOnLeaveEditor {
            unsavedPrompt = UnsavedPrompt(recipeName: currentRecipe.name, action: .newRecipe)
        } else {
            if isDirty && settings.saveOnLeaveEditor { save() }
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
            save()
            perform(prompt.action)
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
        let target = recipes.first(where: { $0.id == recipe.id }) ?? recipe
        currentRecipe = target
        savedSnapshot = target
        modelChangedSinceSave = false
        isDirty = false
        coalescer.reset()
        selectedRecipeID = target.id
        normalizeGenerationForCurrentRecipe()
        screen = .editor
        cleanupReferenceImages()
    }

    private func performNewRecipe() {
        let fresh = Recipe(name: L("recipe.untitled"), cameraModel: cameraModel)
        currentRecipe = fresh
        savedSnapshot = fresh
        modelChangedSinceSave = false
        isDirty = false
        coalescer.reset()
        selectedRecipeID = nil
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
        let copiedReferenceID: UUID? = base.referenceImageID.flatMap { oldID in
            let newID = UUID()
            return store.copyReferenceImage(from: oldID, to: newID) ? newID : nil
        }
        let copy = Recipe(
            id: UUID(),
            name: base.name + L("recipe.copySuffix"),
            filmSimulation: base.filmSimulation,
            parameters: base.parameters,
            createdAt: now,
            updatedAt: now,
            cameraModel: base.cameraModel,
            referenceImageID: copiedReferenceID,
            previewMode: base.previewMode
        )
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
        if currentRecipe.id == recipe.id {
            let fresh = Recipe(name: L("recipe.untitled"), cameraModel: cameraModel)
            currentRecipe = fresh
            savedSnapshot = fresh
            modelChangedSinceSave = false
            isDirty = false
            coalescer.reset()
        }
        if selectedRecipeID == recipe.id {
            selectedRecipeID = nil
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

    @discardableResult
    func addFromLibrary(_ item: LibraryItem) -> Bool {
        guard !hasRecipe(named: item.name) else { return false }
        let now = Date()
        let recipe = Recipe(
            name: item.name,
            filmSimulation: item.filmSimulation,
            parameters: item.parameters,
            createdAt: now,
            updatedAt: now,
            cameraModel: item.primaryModel
        )
        recipes.append(recipe)
        scheduleSaveRecipes()
        return true
    }

    // MARK: Import (convenience for the toolbar Import button)

    func importRecipe(from url: URL) {
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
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
            recipe.previewMode = .live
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
        do {
            let plan = try RecipeWriter.plan(for: currentRecipe, generation: editorGeneration)
            let snapshot = SlotRecipe(
                name: currentRecipe.name,
                filmSimulation: plan.writtenFilmSimulation,
                writtenAt: Date(),
                parameters: plan.sanitizedParameters
            )
            let result = try await transport.write(snapshot, to: index, model: cameraModel)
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
        selectedProfileID = id
    }

    @discardableResult
    func addProfile() -> CameraProfile {
        let profile = CameraProfile(name: L("profiles.newName"), model: .xt4, firmwareVersion: "", isDefault: profiles.isEmpty)
        profiles.append(profile)
        selectedProfileID = profile.id
        scheduleSaveProfiles()
        return profile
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
        if removed.isDefault, !profiles.isEmpty {
            profiles[0].isDefault = true
        }
        if selectedProfileID == id {
            selectedProfileID = profiles.first?.id
        }
        scheduleSaveProfiles()
        return true
    }

    // MARK: Settings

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
        let transport = self.transport
        connectionTask = Task { [weak self] in
            let stream = transport.connectionState
            let connectTask = Task {
                try? await transport.connect()
            }
            for await state in stream {
                guard let self else { break }
                self.handleConnectionState(state)
            }
            _ = connectTask
        }
    }

    /// Stops the camera connection and finalizes the SDK. Best-effort when the
    /// app quits.
    func shutdownTransport() async {
        connectionTask?.cancel()
        connectionTask = nil
        await transport.disconnect()
    }

    private func handleConnectionState(_ state: CameraConnectionState) {
        connectionState = state
        if case .connected(let model) = state, settings.autoSelectProfileOnConnect {
            if let match = profiles.first(where: { $0.model == model }) ?? profiles.first(where: { $0.isDefault }) ?? profiles.first {
                selectedProfileID = match.id
            }
        }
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
