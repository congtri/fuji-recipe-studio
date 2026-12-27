import Foundation
import os

/// JSON file persistence in `~/Library/Application Support/FujiRecipeStudio/`
/// (inside the sandbox container when the app is sandboxed).
///
/// Every file is an envelope with a top-level `schemaVersion` and `demo` flag.
/// Loads are defensive: unknown enum values fall back to defaults, and a
/// malformed file is moved aside as `<name>.corrupt-<timestamp>.json`.
final class RecipeStore: @unchecked Sendable {

    static let schemaVersion = 1

    let directory: URL
    private let queue = DispatchQueue(label: "com.example.FujiRecipeStudio.persistence", qos: .utility)
    private let logger = Logger(subsystem: "com.example.FujiRecipeStudio", category: "Persistence")

    init(directory: URL = RecipeStore.defaultDirectory()) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    static func defaultDirectory() -> URL {
        if let override = ProcessInfo.processInfo.environment["FUJI_RECIPE_STUDIO_DATA_DIR"], !override.isEmpty {
            // Relative overrides are resolved inside the app's writable
            // temporary directory (handy for UI tests under App Sandbox).
            if override.hasPrefix("/") {
                return URL(fileURLWithPath: override, isDirectory: true)
            }
            return FileManager.default.temporaryDirectory.appendingPathComponent(override, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("FujiRecipeStudio", isDirectory: true)
    }

    // MARK: - Recipe reference images

    /// Per-recipe reference photos live beside the JSON files, named
    /// `<referenceImageID>.<original extension>`.
    var referenceImagesDirectory: URL {
        directory.appendingPathComponent("ReferenceImages", isDirectory: true)
    }

    @discardableResult
    func saveReferenceImage(data: Data, id: UUID, fileExtension: String) -> Bool {
        let fileManager = FileManager.default
        let dir = referenceImagesDirectory
        do {
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            deleteReferenceImage(id: id)
            let ext = Self.sanitizedExtension(fileExtension)
            let url = dir.appendingPathComponent("\(id.uuidString).\(ext)")
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            logger.error("Could not save reference image \(id.uuidString, privacy: .public): \(String(describing: error), privacy: .public)")
            return false
        }
    }

    func referenceImageURL(for id: UUID) -> URL? {
        let dir = referenceImagesDirectory
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        let target = id.uuidString.lowercased()
        return items.first {
            $0.deletingPathExtension().lastPathComponent.lowercased() == target
        }
    }

    @discardableResult
    func copyReferenceImage(from sourceID: UUID, to destinationID: UUID) -> Bool {
        guard sourceID != destinationID,
              let sourceURL = referenceImageURL(for: sourceID),
              let data = try? Data(contentsOf: sourceURL) else {
            return false
        }
        return saveReferenceImage(data: data, id: destinationID, fileExtension: sourceURL.pathExtension)
    }

    func deleteReferenceImage(id: UUID) {
        let fileManager = FileManager.default
        let dir = referenceImagesDirectory
        let target = id.uuidString.lowercased()
        guard let items = try? fileManager.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        for item in items where item.deletingPathExtension().lastPathComponent.lowercased() == target {
            try? fileManager.removeItem(at: item)
        }
    }

    /// Removes reference image files that no current recipe points at.
    func deleteUnreferencedReferenceImages(keeping ids: Set<UUID>) {
        let fileManager = FileManager.default
        let dir = referenceImagesDirectory
        guard let items = try? fileManager.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        let kept = Set(ids.map { $0.uuidString.lowercased() })
        for item in items {
            let base = item.deletingPathExtension().lastPathComponent.lowercased()
            guard UUID(uuidString: base) != nil, !kept.contains(base) else { continue }
            try? fileManager.removeItem(at: item)
        }
    }

    private static func sanitizedExtension(_ raw: String) -> String {
        let cleaned = raw.lowercased().filter { $0.isLetter || $0.isNumber }
        if cleaned.isEmpty { return "img" }
        return String(cleaned.prefix(8))
    }

    // MARK: - Profile backups

    var profileBackupsDirectory: URL {
        directory.appendingPathComponent("ProfileBackups", isDirectory: true)
    }

    func profileBackupURL(for profileID: UUID) -> URL {
        profileBackupsDirectory.appendingPathComponent("\(profileID.uuidString).bin")
    }

    /// Writes the raw camera backup for a profile atomically, replacing any
    /// previous backup for the same profile.
    @discardableResult
    func saveProfileBackup(data: Data, profileID: UUID) -> Bool {
        do {
            try FileManager.default.createDirectory(at: profileBackupsDirectory, withIntermediateDirectories: true)
            try data.write(to: profileBackupURL(for: profileID), options: .atomic)
            return true
        } catch {
            logger.error("Could not save profile backup \(profileID.uuidString, privacy: .public): \(String(describing: error), privacy: .public)")
            return false
        }
    }

    func loadProfileBackup(profileID: UUID) -> Data? {
        try? Data(contentsOf: profileBackupURL(for: profileID))
    }

    func deleteProfileBackup(profileID: UUID) {
        let url = profileBackupURL(for: profileID)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            logger.error("Could not delete profile backup \(profileID.uuidString, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: - Loads

    func loadRecipes() -> [Recipe] {
        load([Recipe].self, fileName: "recipes", payloadKey: "recipes") {
            SeedData.recipes()
        }
    }

    func loadSlots() -> [CameraSlot] {
        load([CameraSlot].self, fileName: "slots", payloadKey: "slots") {
            CameraSlot.normalized(SeedData.slots())
        }
    }

    func loadProfiles() -> [CameraProfile] {
        load([CameraProfile].self, fileName: "profiles", payloadKey: "profiles") {
            SeedData.profiles()
        }
    }

    func loadSettings() -> AppSettings {
        let loaded: AppSettings = load(AppSettings.self, fileName: "settings", payloadKey: "settings") {
            AppSettings.default
        }
        return loaded
    }

    // MARK: - Saves

    func saveRecipes(_ recipes: [Recipe]) {
        queue.async { [weak self] in self?.write(recipes, fileName: "recipes", payloadKey: "recipes", demo: false) }
    }

    func saveSlots(_ slots: [CameraSlot]) {
        queue.async { [weak self] in self?.write(CameraSlot.normalized(slots), fileName: "slots", payloadKey: "slots", demo: false) }
    }

    func saveProfiles(_ profiles: [CameraProfile]) {
        queue.async { [weak self] in self?.write(profiles, fileName: "profiles", payloadKey: "profiles", demo: false) }
    }

    func saveSettings(_ settings: AppSettings) {
        queue.async { [weak self] in self?.write(settings, fileName: "settings", payloadKey: "settings", demo: false) }
    }

    // Synchronous variants used when quitting or in tests.
    func saveRecipesSync(_ recipes: [Recipe]) {
        queue.sync { write(recipes, fileName: "recipes", payloadKey: "recipes", demo: false) }
    }

    func saveSlotsSync(_ slots: [CameraSlot]) {
        queue.sync { write(CameraSlot.normalized(slots), fileName: "slots", payloadKey: "slots", demo: false) }
    }

    func saveProfilesSync(_ profiles: [CameraProfile]) {
        queue.sync { write(profiles, fileName: "profiles", payloadKey: "profiles", demo: false) }
    }

    func saveSettingsSync(_ settings: AppSettings) {
        queue.sync { write(settings, fileName: "settings", payloadKey: "settings", demo: false) }
    }

    /// Waits for all queued asynchronous writes to finish.
    func flush() {
        queue.sync {}
    }

    // MARK: - Core

    private func ensureDirectory() {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func fileURL(_ name: String) -> URL {
        directory.appendingPathComponent("\(name).json")
    }

    private func load<T: Codable>(_ type: T.Type, fileName: String, payloadKey: String, seed: () -> T) -> T {
        ensureDirectory()
        let url = fileURL(fileName)
        let fileManager = FileManager.default

        guard fileManager.fileExists(atPath: url.path) else {
            let seeded = seed()
            write(seeded, fileName: fileName, payloadKey: payloadKey, demo: true)
            return seeded
        }

        do {
            let data = try Data(contentsOf: url)
            let payload = try Self.payloadData(from: data, payloadKey: payloadKey)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(T.self, from: payload)
        } catch {
            logger.warning("Could not decode \(fileName, privacy: .public).json: \(String(describing: error), privacy: .public). Moving it aside.")
            moveCorruptFile(named: fileName)
            let seeded = seed()
            write(seeded, fileName: fileName, payloadKey: payloadKey, demo: true)
            return seeded
        }
    }

    private func write<T: Encodable>(_ payload: T, fileName: String, payloadKey: String, demo: Bool) {
        ensureDirectory()
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            let encodedPayload = try encoder.encode(payload)

            let payloadObject = try JSONSerialization.jsonObject(with: encodedPayload, options: [.fragmentsAllowed])
            let envelope: [String: Any] = [
                "schemaVersion": Self.schemaVersion,
                "demo": demo,
                payloadKey: payloadObject
            ]
            let data = try JSONSerialization.data(withJSONObject: envelope, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            try data.write(to: fileURL(fileName), options: .atomic)
        } catch {
            logger.error("Could not write \(fileName, privacy: .public).json: \(String(describing: error), privacy: .public)")
        }
    }

    private static func payloadData(from data: Data, payloadKey: String) throws -> Data {
        guard let top = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw StoreError.invalidEnvelope
        }
        guard let payload = top[payloadKey] else {
            throw StoreError.missingPayload(payloadKey)
        }
        return try JSONSerialization.data(withJSONObject: payload, options: [.fragmentsAllowed])
    }

    private func moveCorruptFile(named fileName: String) {
        let source = fileURL(fileName)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let timestamp = formatter.string(from: Date())
        var destination = directory.appendingPathComponent("\(fileName).corrupt-\(timestamp).json")
        var suffix = 1
        while FileManager.default.fileExists(atPath: destination.path) {
            destination = directory.appendingPathComponent("\(fileName).corrupt-\(timestamp)-\(suffix).json")
            suffix += 1
        }
        do {
            try FileManager.default.moveItem(at: source, to: destination)
        } catch {
            logger.error("Could not move corrupt file \(fileName, privacy: .public).json: \(String(describing: error), privacy: .public)")
            try? FileManager.default.removeItem(at: source)
        }
    }

    enum StoreError: Error {
        case invalidEnvelope
        case missingPayload(String)
    }
}
