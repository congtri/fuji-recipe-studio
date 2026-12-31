import Foundation

/// Explicit package schema migration hook. Only schema version 1 exists today;
/// future versions migrate step by step here before the manifest is used.
enum RecipePackageMigrator {
    static let supportedVersions = RecipePackageConstants.minimumSupportedSchemaVersion...RecipePackageConstants.currentSchemaVersion

    static func migrate(_ manifest: RecipePackageManifest) throws -> RecipePackageManifest {
        guard manifest.format == RecipePackageConstants.formatIdentifier else {
            throw RecipePackageError.notAPackage
        }
        guard manifest.schemaVersion >= RecipePackageConstants.minimumSupportedSchemaVersion else {
            throw RecipePackageError.invalidManifest
        }
        guard supportedVersions.contains(manifest.schemaVersion) else {
            throw RecipePackageError.unsupportedSchemaVersion(found: manifest.schemaVersion)
        }
        var migrated = manifest
        // Version 1 is the first published format. Future migrations
        // (1 -> 2, 2 -> 3, ...) are applied here in order.
        migrated.schemaVersion = RecipePackageConstants.currentSchemaVersion
        return migrated
    }
}

/// Coordinates `.frecipe` package creation, validation, loading and the
/// managed working storage that keeps optimized assets reusable across saves.
///
/// Layout under `rootDirectory` (the app's `RecipeStore` directory):
///
///     RecipePackages/<recipeID>.frecipe     canonical saved package
///     RecipeAssets/<recipeID>/
///         manifest.json                     last saved manifest
///         thumbnail.jpg                     exact thumbnail bytes in the package
///         photos/<photoID>.jpg              exact optimized photo bytes
///         originals/<photoID>-<hash>.<ext>  original imported files (optional)
///
/// The service has no UI or SwiftUI dependency and performs no work on the
/// main actor by itself; callers invoke it from a background task when
/// importing or refreshing thumbnails.
struct RecipePackageService: Sendable {
    let rootDirectory: URL
    let compressionService: ImageCompressionService
    let thumbnailService: RecipeThumbnailService
    let zipService: ZIPArchiveService
    let applicationVersion: String

    init(
        rootDirectory: URL,
        compressionConfiguration: ImageCompressionConfiguration = .standard,
        thumbnailConfiguration: ThumbnailConfiguration = .standard,
        zipLimits: ZIPArchiveLimits = .default,
        applicationVersion: String = RecipePackageConstants.applicationVersion
    ) {
        self.rootDirectory = rootDirectory
        self.compressionService = ImageCompressionService(configuration: compressionConfiguration)
        self.thumbnailService = RecipeThumbnailService(configuration: thumbnailConfiguration)
        self.zipService = ZIPArchiveService(limits: zipLimits)
        self.applicationVersion = applicationVersion
    }

    // MARK: - Managed locations

    var packagesDirectory: URL {
        rootDirectory.appendingPathComponent("RecipePackages", isDirectory: true)
    }

    var assetsRootDirectory: URL {
        rootDirectory.appendingPathComponent("RecipeAssets", isDirectory: true)
    }

    var thumbnailCacheDirectory: URL {
        rootDirectory.appendingPathComponent("ThumbnailCache", isDirectory: true)
    }

    func managedPackageURL(for recipeID: UUID) -> URL {
        packagesDirectory.appendingPathComponent("\(recipeID.uuidString).\(RecipePackageConstants.fileExtension)")
    }

    func assetsDirectory(for recipeID: UUID) -> URL {
        assetsRootDirectory.appendingPathComponent(recipeID.uuidString, isDirectory: true)
    }

    func originalsDirectory(for recipeID: UUID) -> URL {
        assetsDirectory(for: recipeID).appendingPathComponent("originals", isDirectory: true)
    }

    func storedPhotosDirectory(for recipeID: UUID) -> URL {
        assetsDirectory(for: recipeID).appendingPathComponent(RecipePackageConstants.photosDirectory, isDirectory: true)
    }

    func storedPhotoURL(for recipeID: UUID, photoID: String) -> URL {
        storedPhotosDirectory(for: recipeID).appendingPathComponent("\(photoID).jpg")
    }

    func workingThumbnailURL(for recipeID: UUID) -> URL {
        assetsDirectory(for: recipeID).appendingPathComponent(RecipePackageConstants.thumbnailPath)
    }

    func workingManifestURL(for recipeID: UUID) -> URL {
        assetsDirectory(for: recipeID).appendingPathComponent(RecipePackageConstants.manifestPath)
    }

    var packageSizeTargetBytes: Int {
        compressionService.configuration.targetPackageBytes
    }

    // MARK: - Working catalog

    /// Reads the manifest of the last successful save for `recipeID`.
    func loadWorkingManifest(_ recipeID: UUID) -> RecipePackageManifest? {
        guard let data = try? Data(contentsOf: workingManifestURL(for: recipeID)) else { return nil }
        return try? JSONDecoder().decode(RecipePackageManifest.self, from: data)
    }

    /// Loads the working assets of one recipe from managed storage.
    func loadAssets(for recipeID: UUID) -> RecipeAssets? {
        guard let manifest = loadWorkingManifest(recipeID),
              let manifestID = UUID(uuidString: manifest.recipeID),
              manifestID == recipeID else {
            return nil
        }
        return makeAssets(recipeID: recipeID, manifest: manifest)
    }

    /// Loads every recipe's working assets. Called once when the app starts.
    func loadAssetsCatalog() -> [UUID: RecipeAssets] {
        let fileManager = FileManager.default
        guard let directories = try? fileManager.contentsOfDirectory(
            at: assetsRootDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return [:]
        }
        var catalog: [UUID: RecipeAssets] = [:]
        for directory in directories {
            guard let recipeID = UUID(uuidString: directory.lastPathComponent),
                  let assets = loadAssets(for: recipeID) else {
                continue
            }
            catalog[recipeID] = assets
        }
        return catalog
    }

    private func makeAssets(recipeID: UUID, manifest: RecipePackageManifest) -> RecipeAssets {
        let photos: [RecipePhotoAsset] = manifest.photos.compactMap { metadata in
            guard RecipePackageConstants.isValidPhotoID(metadata.id) else { return nil }
            let originalURL = findOriginalURL(recipeID: recipeID, photoID: metadata.id)
            return RecipePhotoAsset(
                id: metadata.id,
                metadata: metadata,
                originalURL: originalURL,
                originalExtension: originalURL?.pathExtension,
                storedURL: storedPhotoURL(for: recipeID, photoID: metadata.id)
            )
        }
        let thumbnail = manifest.thumbnail.map {
            RecipeThumbnailAsset(metadata: $0, url: workingThumbnailURL(for: recipeID))
        }
        return RecipeAssets(recipeID: recipeID, photos: photos, thumbnail: thumbnail, manifest: manifest)
    }

    /// Original copies are named `<photoID>-<first 16 hex of source checksum>.<ext>`
    /// so they never depend on a path from another machine, and a replaced
    /// photo gets a new file without overwriting the previous original.
    private func findOriginalURL(recipeID: UUID, photoID: String) -> URL? {
        let directory = originalsDirectory(for: recipeID)
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        let prefix = "\(photoID)-"
        return files.first { $0.lastPathComponent.hasPrefix(prefix) }
    }

    // MARK: - Importing and replacing sample photos

    /// Copies the original bytes into managed storage under a new file and
    /// optimizes the photo for packaging. Runs synchronously; call from a
    /// background task.
    ///
    /// - Parameters:
    ///   - originalData: Bytes of the user's file. Never modified.
    ///   - originalExtension: File extension of the source file.
    ///   - assets: Current working assets of the recipe.
    ///   - replacingPhotoID: When set, the existing photo keeps its id and
    ///     position and only its original/optimized assets are replaced.
    func addPhoto(
        originalData: Data,
        originalExtension: String,
        to assets: RecipeAssets,
        replacingPhotoID: String? = nil
    ) throws -> (assets: RecipeAssets, photo: RecipePhotoAsset) {
        let metadata: ImageMetadata
        do {
            metadata = try ImageMetadataService.metadata(of: originalData)
        } catch {
            throw RecipePackageError.unsuitedImage
        }
        guard metadata.isSupportedInput else { throw RecipePackageError.unsupportedImageFormat }

        var updated = assets
        let photoID: String
        if let replacingPhotoID {
            guard updated.photos.contains(where: { $0.id == replacingPhotoID }) else {
                throw RecipePackageError.photoNotFound
            }
            photoID = replacingPhotoID
        } else {
            guard updated.photos.count < RecipePackageConstants.maxPhotoCount else {
                throw RecipePackageError.photoLimitReached
            }
            photoID = RecipePackageConstants.nextPhotoID(existing: updated.photoIDs)
        }

        // Combined size budget: this photo gets what remains of the package
        // target after the other photos, the thumbnail reserve and JSON files.
        let otherBytes = updated.photos
            .filter { $0.id != photoID }
            .reduce(0) { $0 + storedByteCount(for: $1) }
        let reserve = thumbnailService.configuration.targetMaxBytes + RecipePackageConstants.jsonOverheadEstimateBytes
        let budget = compressionService.configuration.targetPackageBytes - otherBytes - reserve
        let optimized = try compressionService.optimize(data: originalData, id: photoID, byteBudget: budget)

        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: originalsDirectory(for: updated.recipeID), withIntermediateDirectories: true)
            try fileManager.createDirectory(at: storedPhotosDirectory(for: updated.recipeID), withIntermediateDirectories: true)
            let ext = sanitizedExtension(originalExtension, format: metadata.format)
            let hex = ChecksumService.hexPart(optimized.sourceChecksum) ?? ChecksumService.hexPart(optimized.checksum) ?? "source"
            let originalURL = originalsDirectory(for: updated.recipeID)
                .appendingPathComponent("\(photoID)-\(hex.prefix(16)).\(ext)")
            let storedURL = storedPhotoURL(for: updated.recipeID, photoID: photoID)
            try originalData.write(to: originalURL, options: .atomic)
            try optimized.data.write(to: storedURL, options: .atomic)

            let record = RecipePhotoAsset(
                id: photoID,
                metadata: optimized.metadata(),
                originalURL: originalURL,
                originalExtension: ext,
                storedURL: storedURL
            )
            if let index = updated.photos.firstIndex(where: { $0.id == photoID }) {
                updated.photos[index] = record
            } else {
                updated.photos.append(record)
            }
            return (updated, record)
        } catch {
            throw RecipePackageError.missingAsset
        }
    }

    // MARK: - Thumbnail refresh

    /// Re-evaluates the dedicated thumbnail for the given cover photo and
    /// regenerates it only when the existing bytes cannot be reused. Only the
    /// thumbnail is touched; sample photos are never recompressed here.
    func refreshAssetsAfterCoverChange(assets: RecipeAssets, coverPhotoID: String?) throws -> RecipeAssets {
        var updated = assets
        guard let coverID = assets.resolvedCoverPhotoID(explicit: coverPhotoID),
              let cover = assets.photo(id: coverID) else {
            updated.thumbnail = nil
            return updated
        }
        let existingData = assets.thumbnail.flatMap { try? Data(contentsOf: $0.url) }
        let reason = thumbnailService.regenerationReason(
            existing: assets.thumbnail?.metadata,
            existingData: existingData,
            coverPhotoID: coverID,
            coverPhotoChecksum: cover.metadata.checksum
        )
        if reason == nil {
            return updated
        }
        guard let sourceData = thumbnailSourceData(for: cover) else {
            updated.thumbnail = nil
            return updated
        }
        do {
            let generated = try thumbnailService.generate(
                from: sourceData,
                coverPhotoID: coverID,
                coverPhotoChecksum: cover.metadata.checksum
            )
            let url = workingThumbnailURL(for: assets.recipeID)
            try FileManager.default.createDirectory(at: assetsDirectory(for: assets.recipeID), withIntermediateDirectories: true)
            try generated.data.write(to: url, options: .atomic)
            updated.thumbnail = RecipeThumbnailAsset(metadata: generated.metadata, url: url)
            return updated
        } catch {
            if let existing = assets.thumbnail, let existingData,
               ChecksumService.verify(existingData, matches: existing.metadata.checksum) {
                return updated
            }
            updated.thumbnail = nil
            return updated
        }
    }

    /// Source used to generate a thumbnail: the original when it still matches
    /// the recorded source checksum, otherwise the verified optimized asset.
    private func thumbnailSourceData(for photo: RecipePhotoAsset) -> Data? {
        if let originalURL = photo.originalURL, let data = try? Data(contentsOf: originalURL) {
            if let expected = photo.metadata.sourceChecksum {
                if ChecksumService.verify(data, matches: expected) { return data }
            } else {
                return data
            }
        }
        if let stored = try? Data(contentsOf: photo.storedURL),
           ChecksumService.verify(stored, matches: photo.metadata.checksum) {
            return stored
        }
        return nil
    }

    // MARK: - Save

    /// Saves a recipe as a self-contained `.frecipe` package.
    ///
    /// Unchanged photos and thumbnails are reused byte for byte based on their
    /// checksums; only new, replaced, missing or modified assets are processed.
    /// The package is built and validated in memory, written to a temporary
    /// file next to the destination, and only then atomically swapped in.
    func save(recipe: Recipe, assets: RecipeAssets) throws -> RecipePackageSaveResult {
        let prepared = try preparePackage(recipe: recipe, assets: assets)
        let recipeID = prepared.recipe.id
        let fileManager = FileManager.default

        // 1. The package was built and validated in memory during preparation.
        // Replace the managed package atomically first: if writing fails, no
        // working asset or manifest has been touched and the existing package
        // stays intact.
        let managedURL = managedPackageURL(for: recipeID)
        do {
            try writeAtomically(prepared.packageData, to: managedURL)
        } catch {
            throw RecipePackageError.saveFailed
        }

        // 2. Persist working assets that back the package (identical bytes).
        do {
            try fileManager.createDirectory(at: storedPhotosDirectory(for: recipeID), withIntermediateDirectories: true)
            for (photoID, data) in prepared.storedPhotoWrites {
                try data.write(to: storedPhotoURL(for: recipeID, photoID: photoID), options: .atomic)
            }
            let thumbnailURL = workingThumbnailURL(for: recipeID)
            if prepared.thumbnail != nil, let thumbnailData = prepared.thumbnailBytes {
                // Reused bytes are identical, so rewriting keeps the working
                // copy on disk in sync with the manifest either way.
                try thumbnailData.write(to: thumbnailURL, options: .atomic)
            } else if fileManager.fileExists(atPath: thumbnailURL.path) {
                try? fileManager.removeItem(at: thumbnailURL)
            }
            // Remove optimized copies of photos that are no longer part of the recipe.
            let keepIDs = Set(prepared.manifest.photos.map(\.id))
            if let existing = try? fileManager.contentsOfDirectory(at: storedPhotosDirectory(for: recipeID), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                for file in existing where !keepIDs.contains(file.deletingPathExtension().lastPathComponent) {
                    try? fileManager.removeItem(at: file)
                }
            }
            try prepared.manifestData.write(to: workingManifestURL(for: recipeID), options: .atomic)
        } catch {
            throw RecipePackageError.saveFailed
        }

        return RecipePackageSaveResult(
            recipe: prepared.recipe,
            assets: prepared.assets,
            manifest: prepared.manifest,
            packageURL: managedURL,
            exportedURL: nil,
            packageSizeBytes: prepared.packageData.count,
            exceedsTargetSize: prepared.exceedsTargetSize,
            compressedPhotoIDs: prepared.compressedPhotoIDs,
            reusedPhotoIDs: prepared.reusedPhotoIDs,
            droppedPhotoIDs: prepared.droppedPhotoIDs,
            thumbnailOutcome: prepared.thumbnailOutcome,
            warnings: prepared.warnings
        )
    }

    /// Builds and validates a self-contained package and writes it to
    /// `destination` without touching the managed package or asset store.
    /// Used for backups of camera slots that are not recipes in the library.
    @discardableResult
    func writeStandalonePackage(recipe: Recipe, to destination: URL) throws -> Int {
        let prepared = try preparePackage(recipe: recipe, assets: RecipeAssets(recipeID: recipe.id))
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: destination.path, isDirectory: &isDirectory), isDirectory.boolValue {
            throw RecipePackageError.saveFailed
        }
        do {
            try writeExportData(prepared.packageData, to: destination)
        } catch {
            throw RecipePackageError.saveFailed
        }
        return prepared.packageData.count
    }

    /// Saves the recipe and also writes a copy of the validated package to a
    /// user-selected destination. The package is validated in memory before
    /// anything is written. Existing destinations are replaced atomically via
    /// Foundation's item-replacement directory, which works inside the App
    /// Sandbox where creating a sibling temp file in the picked file's folder
    /// is not permitted.
    func export(recipe: Recipe, assets: RecipeAssets, to destination: URL) throws -> RecipePackageSaveResult {
        let saved = try save(recipe: recipe, assets: assets)
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: destination.path, isDirectory: &isDirectory), isDirectory.boolValue {
            throw RecipePackageError.saveFailed
        }
        do {
            let packageData = try Data(contentsOf: saved.packageURL)
            try writeExportData(packageData, to: destination)
        } catch {
            throw RecipePackageError.saveFailed
        }
        return RecipePackageSaveResult(
            recipe: saved.recipe,
            assets: saved.assets,
            manifest: saved.manifest,
            packageURL: saved.packageURL,
            exportedURL: destination,
            packageSizeBytes: saved.packageSizeBytes,
            exceedsTargetSize: saved.exceedsTargetSize,
            compressedPhotoIDs: saved.compressedPhotoIDs,
            reusedPhotoIDs: saved.reusedPhotoIDs,
            droppedPhotoIDs: saved.droppedPhotoIDs,
            thumbnailOutcome: saved.thumbnailOutcome,
            warnings: saved.warnings
        )
    }

    /// Writes an exported package to a user-selected destination. An existing
    /// file is swapped atomically from a temporary file in Foundation's
    /// item-replacement directory; a new file is written directly to the
    /// path granted by the save panel and removed again if the write fails.
    private func writeExportData(_ data: Data, to destination: URL) throws {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: destination.path) {
            let replacementDirectory = try fileManager.url(
                for: .itemReplacementDirectory,
                in: .userDomainMask,
                appropriateFor: destination,
                create: true
            )
            defer { try? fileManager.removeItem(at: replacementDirectory) }
            let temporaryURL = replacementDirectory.appendingPathComponent(destination.lastPathComponent)
            try data.write(to: temporaryURL, options: [])
            _ = try fileManager.replaceItemAt(destination, withItemAt: temporaryURL, backupItemName: nil, options: [])
        } else {
            do {
                try data.write(to: destination, options: [])
            } catch {
                try? fileManager.removeItem(at: destination)
                throw error
            }
        }
    }

    /// Writes `data` to a temporary file in the destination directory and
    /// replaces `destination` only after the temporary file is complete.
    private func writeAtomically(_ data: Data, to destination: URL) throws {
        let fileManager = FileManager.default
        let directory = destination.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporaryURL = directory.appendingPathComponent(
            ".\(destination.lastPathComponent).\(UUID().uuidString).tmp"
        )
        do {
            try data.write(to: temporaryURL, options: [])
            if fileManager.fileExists(atPath: destination.path) {
                _ = try fileManager.replaceItemAt(destination, withItemAt: temporaryURL, backupItemName: nil, options: [])
            } else {
                try fileManager.moveItem(at: temporaryURL, to: destination)
            }
        } catch {
            try? fileManager.removeItem(at: temporaryURL)
            throw error
        }
        if fileManager.fileExists(atPath: temporaryURL.path) {
            try? fileManager.removeItem(at: temporaryURL)
        }
    }

    // MARK: - Package preparation

    private struct PreparedPackage {
        let recipe: Recipe
        let assets: RecipeAssets
        let manifest: RecipePackageManifest
        let manifestData: Data
        let packageData: Data
        let thumbnail: RecipeThumbnailAsset?
        let thumbnailBytes: Data?
        let storedPhotoWrites: [String: Data]
        let compressedPhotoIDs: [String]
        let reusedPhotoIDs: [String]
        let droppedPhotoIDs: [String]
        let thumbnailOutcome: ThumbnailOutcome
        let exceedsTargetSize: Bool
        let warnings: [RecipePackageWarning]
    }

    private func preparePackage(recipe: Recipe, assets: RecipeAssets) throws -> PreparedPackage {
        var workingRecipe = recipe
        var warnings: [RecipePackageWarning] = []
        var droppedPhotoIDs: [String] = []
        var compressedPhotoIDs: [String] = []
        var reusedPhotoIDs: [String] = []

        // Drop invalid or duplicate identifiers before doing any work.
        var candidates: [RecipePhotoAsset] = []
        for photo in assets.photos {
            guard RecipePackageConstants.isValidPhotoID(photo.id) else {
                droppedPhotoIDs.append(photo.id)
                warnings.append(.unsupportedPhoto(photo.id))
                continue
            }
            guard !candidates.contains(where: { $0.id == photo.id }) else { continue }
            candidates.append(photo)
        }

        var finalPhotos: [RecipePhotoMetadata] = []
        var finalPhotoBytes: [String: Data] = [:]
        var storedPhotoWrites: [String: Data] = [:]
        var keptPhotos: [RecipePhotoAsset] = []

        for photo in candidates {
            // Case A: the managed original copy is available. Reuse the stored
            // optimized bytes only when both the source checksum and the stored
            // asset checksum still match what the metadata recorded.
            if let originalURL = photo.originalURL, let originalData = try? Data(contentsOf: originalURL) {
                let sourceChecksum = ChecksumService.checksum(originalData)
                let storedData = try? Data(contentsOf: photo.storedURL)
                let storedIsValid = storedData.map { ChecksumService.verify($0, matches: photo.metadata.checksum) } ?? false
                let sourceIsUnchanged = photo.metadata.sourceChecksum
                    .flatMap { ChecksumService.normalized($0) } == sourceChecksum

                if storedIsValid, let storedData, sourceIsUnchanged {
                    reusedPhotoIDs.append(photo.id)
                    finalPhotos.append(photo.metadata)
                    finalPhotoBytes[photo.id] = storedData
                    keptPhotos.append(photo)
                    continue
                }

                // New, replaced or modified source (or missing/corrupted stored
                // asset): run only this photo through the compression pipeline.
                let otherBytes = candidates
                    .filter { $0.id != photo.id }
                    .reduce(0) { $0 + storedByteCount(for: $1) }
                let reserve = thumbnailService.configuration.targetMaxBytes + RecipePackageConstants.jsonOverheadEstimateBytes
                let budget = compressionService.configuration.targetPackageBytes - otherBytes - reserve
                do {
                    let optimized = try compressionService.optimize(data: originalData, id: photo.id, byteBudget: budget)
                    storedPhotoWrites[photo.id] = optimized.data
                    finalPhotoBytes[photo.id] = optimized.data
                    let metadata = optimized.metadata()
                    finalPhotos.append(metadata)
                    compressedPhotoIDs.append(photo.id)
                    keptPhotos.append(RecipePhotoAsset(
                        id: photo.id,
                        metadata: metadata,
                        originalURL: originalURL,
                        originalExtension: photo.originalExtension ?? originalURL.pathExtension,
                        storedURL: photo.storedURL
                    ))
                } catch {
                    droppedPhotoIDs.append(photo.id)
                    warnings.append(.corruptedPhoto(photo.id))
                }
                continue
            }

            // Case B: no original (for example a package loaded on another
            // Mac). Preserve the optimized bytes when they verify.
            if let storedData = try? Data(contentsOf: photo.storedURL),
               ChecksumService.verify(storedData, matches: photo.metadata.checksum) {
                reusedPhotoIDs.append(photo.id)
                finalPhotos.append(photo.metadata)
                finalPhotoBytes[photo.id] = storedData
                keptPhotos.append(photo)
            } else {
                droppedPhotoIDs.append(photo.id)
                warnings.append(.missingPhoto(photo.id))
            }
        }

        // Cover photo: explicit valid id, else first surviving photo, else nil.
        let resolvedCoverID: String? = {
            if let explicit = recipe.coverPhotoID, keptPhotos.contains(where: { $0.id == explicit }) {
                return explicit
            }
            return keptPhotos.first?.id
        }()
        workingRecipe.coverPhotoID = resolvedCoverID

        // Thumbnail: reuse verified bytes when cover, checksum and config match.
        var finalThumbnail: RecipeThumbnailAsset?
        var finalThumbnailBytes: Data?
        let thumbnailOutcome: ThumbnailOutcome
        let existingThumbnail = assets.thumbnail
        let existingThumbnailData = existingThumbnail.flatMap { try? Data(contentsOf: $0.url) }

        if let coverID = resolvedCoverID, let cover = keptPhotos.first(where: { $0.id == coverID }) {
            let reason = thumbnailService.regenerationReason(
                existing: existingThumbnail?.metadata,
                existingData: existingThumbnailData,
                coverPhotoID: coverID,
                coverPhotoChecksum: cover.metadata.checksum
            )
            if reason == nil, let existingThumbnail, let existingThumbnailData {
                finalThumbnail = existingThumbnail
                finalThumbnailBytes = existingThumbnailData
                thumbnailOutcome = .reused(checksum: existingThumbnail.metadata.checksum)
            } else if let generated = generateThumbnail(coverID: coverID, photos: keptPhotos) {
                let asset = RecipeThumbnailAsset(metadata: generated.metadata, url: workingThumbnailURL(for: recipe.id))
                finalThumbnail = asset
                finalThumbnailBytes = generated.data
                thumbnailOutcome = .regenerated(reason: reason ?? .sourceChanged, checksum: generated.metadata.checksum)
            } else {
                // Generation failed: keep a verified existing thumbnail if possible.
                finalThumbnail = nil
                finalThumbnailBytes = nil
                thumbnailOutcome = .placeholder
                warnings.append(.thumbnailUnavailable)
            }
        } else {
            thumbnailOutcome = .placeholder
        }

        // Manifest + recipe JSON.
        let manifest = RecipePackageManifest(
            format: RecipePackageConstants.formatIdentifier,
            schemaVersion: RecipePackageConstants.currentSchemaVersion,
            applicationVersion: applicationVersion,
            recipeID: recipe.id.uuidString,
            thumbnail: finalThumbnail?.metadata,
            photos: finalPhotos
        )
        let manifestData = try Self.encodeManifest(manifest)
        let recipeData = try Self.encodeRecipe(workingRecipe)

        // Archive entries: manifest, recipe, thumbnail, then photos in order.
        do {
            var entries: [ZIPArchiveEntryInput] = [
                ZIPArchiveEntryInput(path: RecipePackageConstants.manifestPath, data: manifestData),
                ZIPArchiveEntryInput(path: RecipePackageConstants.recipePath, data: recipeData)
            ]
            if finalThumbnail != nil, let finalThumbnailBytes {
                entries.append(ZIPArchiveEntryInput(path: RecipePackageConstants.thumbnailPath, data: finalThumbnailBytes))
            }
            for metadata in finalPhotos {
                guard let data = finalPhotoBytes[metadata.id] else { continue }
                entries.append(ZIPArchiveEntryInput(path: metadata.path, data: data))
            }
            let packageData = try zipService.createArchive(entries: entries)

            // Validate the generated archive before anything is replaced.
            let loaded = try parseEntries(try zipService.readArchive(packageData), allowThumbnailRegeneration: false)
            guard loaded.warnings.isEmpty,
                  loaded.photos.count == finalPhotos.count,
                  (loaded.thumbnailData != nil) == (finalThumbnail != nil),
                  loaded.recipe.id == workingRecipe.id,
                  loaded.recipe.coverPhotoID == resolvedCoverID else {
                throw RecipePackageError.validationFailed
            }

            let exceedsTarget = packageData.count > compressionService.configuration.targetPackageBytes
            if exceedsTarget {
                warnings.append(.packageExceedsTarget(bytes: packageData.count))
            }

            let thumbnailURL = workingThumbnailURL(for: recipe.id)
            let updatedThumbnail = finalThumbnail.map {
                RecipeThumbnailAsset(metadata: $0.metadata, url: thumbnailURL)
            }
            let updatedAssets = RecipeAssets(
                recipeID: recipe.id,
                photos: keptPhotos,
                thumbnail: updatedThumbnail,
                manifest: manifest
            )
            return PreparedPackage(
                recipe: workingRecipe,
                assets: updatedAssets,
                manifest: manifest,
                manifestData: manifestData,
                packageData: packageData,
                thumbnail: updatedThumbnail,
                thumbnailBytes: finalThumbnailBytes,
                storedPhotoWrites: storedPhotoWrites,
                compressedPhotoIDs: compressedPhotoIDs,
                reusedPhotoIDs: reusedPhotoIDs,
                droppedPhotoIDs: droppedPhotoIDs,
                thumbnailOutcome: thumbnailOutcome,
                exceedsTargetSize: exceedsTarget,
                warnings: warnings
            )
        } catch let error as RecipePackageError {
            throw error
        } catch let error as ZIPArchiveError {
            throw RecipePackageError(archiveError: error)
        } catch {
            throw RecipePackageError.saveFailed
        }
    }

    /// Generates a thumbnail from the cover photo, falling back to another
    /// valid sample photo when the cover source is unreadable.
    private func generateThumbnail(coverID: String, photos: [RecipePhotoAsset]) -> GeneratedThumbnail? {
        let ordered = photos.filter { $0.id == coverID } + photos.filter { $0.id != coverID }
        for photo in ordered {
            guard let sourceData = thumbnailSourceData(for: photo) else { continue }
            if let generated = try? thumbnailService.generate(
                from: sourceData,
                coverPhotoID: photo.id,
                coverPhotoChecksum: photo.metadata.checksum
            ) {
                return generated
            }
        }
        return nil
    }

    // MARK: - Load

    /// Loads and validates a package file. The file is checked against the
    /// archive limits before it is read into memory.
    func load(from url: URL) throws -> LoadedRecipePackage {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else { throw RecipePackageError.notAPackage }
        if let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
           let size = values.fileSize, size > zipService.limits.maxArchiveBytes {
            throw RecipePackageError.archiveTooLarge
        }
        let data: Data
        do {
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } catch {
            throw RecipePackageError.notAPackage
        }
        return try load(data: data)
    }

    /// Loads and validates a package from memory. Embedded photos are never
    /// recompressed and valid thumbnails are never regenerated.
    func load(data: Data) throws -> LoadedRecipePackage {
        guard data.count <= zipService.limits.maxArchiveBytes else {
            throw RecipePackageError.archiveTooLarge
        }
        let entries: [ZIPArchiveEntry]
        do {
            entries = try zipService.readArchive(data)
        } catch let error as ZIPArchiveError {
            throw RecipePackageError(archiveError: error)
        }
        return try parseEntries(entries, allowThumbnailRegeneration: true)
    }

    /// True when the bytes start with a ZIP local-file or empty-archive header.
    static func looksLikeArchive(_ data: Data) -> Bool {
        guard data.count >= 4 else { return false }
        let prefix = [UInt8](data.prefix(4))
        return prefix == [0x50, 0x4B, 0x03, 0x04] || prefix == [0x50, 0x4B, 0x05, 0x06]
    }

    private func parseEntries(_ entries: [ZIPArchiveEntry], allowThumbnailRegeneration: Bool) throws -> LoadedRecipePackage {
        var payloads: [String: Data] = [:]
        for entry in entries {
            payloads[entry.path] = entry.data
        }

        guard let manifestData = payloads[RecipePackageConstants.manifestPath] else {
            throw RecipePackageError.notAPackage
        }
        let rawManifest: RecipePackageManifest
        do {
            rawManifest = try JSONDecoder().decode(RecipePackageManifest.self, from: manifestData)
        } catch {
            throw RecipePackageError.invalidManifest
        }
        let manifest = try RecipePackageMigrator.migrate(rawManifest)
        try validateManifest(manifest)

        guard let recipeData = payloads[RecipePackageConstants.recipePath] else {
            throw RecipePackageError.invalidRecipeData
        }
        let recipe: Recipe
        do {
            recipe = try Self.decodeRecipe(recipeData)
        } catch {
            throw RecipePackageError.invalidRecipeData
        }
        guard let manifestRecipeID = UUID(uuidString: manifest.recipeID), manifestRecipeID == recipe.id else {
            throw RecipePackageError.recipeMismatch
        }

        var warnings: [RecipePackageWarning] = []
        var photos: [LoadedPackagePhoto] = []

        for metadata in manifest.photos {
            guard let data = payloads[metadata.path] else {
                warnings.append(.missingPhoto(metadata.id))
                continue
            }
            guard Self.isJPEGFormat(metadata.format) else {
                warnings.append(.unsupportedPhoto(metadata.id))
                continue
            }
            guard ChecksumService.verify(data, matches: metadata.checksum) else {
                warnings.append(.corruptedPhoto(metadata.id))
                continue
            }
            photos.append(LoadedPackagePhoto(metadata: metadata, data: data))
        }

        // Cover resolution: explicit valid id, else first valid photo, else nil.
        var loadedRecipe = recipe
        let validByID = Dictionary(uniqueKeysWithValues: photos.map { ($0.metadata.id, $0) })
        let resolvedCoverID: String? = {
            if let explicit = recipe.coverPhotoID, validByID[explicit] != nil { return explicit }
            return photos.first?.metadata.id
        }()
        loadedRecipe.coverPhotoID = resolvedCoverID

        // Thumbnail handling.
        var thumbnail: LoadedPackageThumbnail?
        let coverPhoto = resolvedCoverID.flatMap { validByID[$0] }
        if let metadata = manifest.thumbnail {
            let data = payloads[metadata.path]
            let verified = data.map { ChecksumService.verify($0, matches: metadata.checksum) } ?? false
            if let data, verified, Self.isJPEGFormat(metadata.format) {
                let reason = thumbnailService.regenerationReason(
                    existing: metadata,
                    existingData: data,
                    coverPhotoID: resolvedCoverID,
                    coverPhotoChecksum: coverPhoto?.metadata.checksum
                )
                if let reason, allowThumbnailRegeneration,
                   let regenerated = regenerateThumbnail(from: photos, coverID: resolvedCoverID) {
                    thumbnail = LoadedPackageThumbnail(metadata: regenerated.metadata, data: regenerated.data, wasRegenerated: true)
                    warnings.append(.thumbnailRegenerated(reason))
                } else {
                    // Valid bytes: preserve them exactly.
                    thumbnail = LoadedPackageThumbnail(metadata: metadata, data: data, wasRegenerated: false)
                }
            } else {
                let missingEntry = data == nil
                warnings.append(missingEntry ? .missingThumbnail : .corruptedThumbnail)
                if allowThumbnailRegeneration, let regenerated = regenerateThumbnail(from: photos, coverID: resolvedCoverID) {
                    thumbnail = LoadedPackageThumbnail(metadata: regenerated.metadata, data: regenerated.data, wasRegenerated: true)
                    warnings.append(.thumbnailRegenerated(missingEntry ? .missing : .corrupted))
                }
            }
        } else if coverPhoto != nil || !photos.isEmpty {
            warnings.append(.missingThumbnail)
            if allowThumbnailRegeneration, let regenerated = regenerateThumbnail(from: photos, coverID: resolvedCoverID) {
                thumbnail = LoadedPackageThumbnail(metadata: regenerated.metadata, data: regenerated.data, wasRegenerated: true)
                warnings.append(.thumbnailRegenerated(.missing))
            }
        }

        return LoadedRecipePackage(
            schemaVersion: manifest.schemaVersion,
            recipe: loadedRecipe,
            manifest: manifest,
            photos: photos,
            thumbnail: thumbnail,
            warnings: warnings
        )
    }

    private func validateManifest(_ manifest: RecipePackageManifest) throws {
        guard UUID(uuidString: manifest.recipeID) != nil else { throw RecipePackageError.invalidManifest }
        var seenIDs = Set<String>()
        var seenPaths = Set<String>()
        for photo in manifest.photos {
            guard RecipePackageConstants.isValidPhotoID(photo.id), seenIDs.insert(photo.id).inserted else {
                throw RecipePackageError.invalidManifest
            }
            guard Self.isSafeEntryPath(photo.path), photo.path != RecipePackageConstants.manifestPath,
                  photo.path != RecipePackageConstants.recipePath, seenPaths.insert(photo.path).inserted else {
                throw RecipePackageError.invalidManifest
            }
            guard ChecksumService.isValid(photo.checksum) else { throw RecipePackageError.invalidManifest }
        }
        if let thumbnail = manifest.thumbnail {
            guard Self.isSafeEntryPath(thumbnail.path), ChecksumService.isValid(thumbnail.checksum) else {
                throw RecipePackageError.invalidManifest
            }
        }
    }

    /// Generates a thumbnail from the first valid embedded photo, preferring
    /// the cover photo. Used while loading when a thumbnail is missing or corrupt.
    private func regenerateThumbnail(from photos: [LoadedPackagePhoto], coverID: String?) -> GeneratedThumbnail? {
        let ordered = photos.filter { $0.metadata.id == coverID } + photos.filter { $0.metadata.id != coverID }
        for photo in ordered {
            if let generated = try? thumbnailService.generate(
                from: photo.data,
                coverPhotoID: photo.metadata.id,
                coverPhotoChecksum: photo.metadata.checksum
            ) {
                return generated
            }
        }
        return nil
    }

    // MARK: - Installing loaded packages / managed cleanup

    /// Extracts a loaded package into managed working storage under
    /// `recipeID` and returns the working assets. Embedded photo and thumbnail
    /// bytes are written unchanged (only `manifest.recipe_id` is rebound to
    /// the new recipe id).
    func installLoadedPackage(_ loaded: LoadedRecipePackage, for recipeID: UUID) throws -> RecipeAssets {
        let fileManager = FileManager.default
        let photosDirectory = storedPhotosDirectory(for: recipeID)
        let directory = assetsDirectory(for: recipeID)
        do {
            if fileManager.fileExists(atPath: directory.path) {
                try fileManager.removeItem(at: directory)
            }
            try fileManager.createDirectory(at: photosDirectory, withIntermediateDirectories: true)

            var photoAssets: [RecipePhotoAsset] = []
            for photo in loaded.photos {
                let storedURL = storedPhotoURL(for: recipeID, photoID: photo.metadata.id)
                try photo.data.write(to: storedURL, options: .atomic)
                photoAssets.append(RecipePhotoAsset(
                    id: photo.metadata.id,
                    metadata: photo.metadata,
                    originalURL: nil,
                    originalExtension: nil,
                    storedURL: storedURL
                ))
            }

            var thumbnailAsset: RecipeThumbnailAsset?
            if let thumbnail = loaded.thumbnail {
                let url = workingThumbnailURL(for: recipeID)
                try thumbnail.data.write(to: url, options: .atomic)
                thumbnailAsset = RecipeThumbnailAsset(metadata: thumbnail.metadata, url: url)
            }

            var manifest = loaded.manifest
            manifest.recipeID = recipeID.uuidString
            manifest.photos = loaded.photos.map(\.metadata)
            manifest.thumbnail = loaded.thumbnail?.metadata
            let manifestData = try Self.encodeManifest(manifest)
            try manifestData.write(to: workingManifestURL(for: recipeID), options: .atomic)

            return RecipeAssets(
                recipeID: recipeID,
                photos: photoAssets,
                thumbnail: thumbnailAsset,
                manifest: manifest
            )
        } catch {
            throw RecipePackageError.saveFailed
        }
    }

    /// Copies the working assets of `sourceID` for a duplicated recipe.
    /// Original copies are duplicated as files, so no recompression is needed.
    func duplicateAssets(
        from sourceID: UUID,
        to destinationID: UUID,
        sourceAssets: RecipeAssets? = nil
    ) throws -> RecipeAssets? {
        guard sourceID != destinationID else { return nil }
        let loaded = sourceAssets ?? loadAssets(for: sourceID)
        guard let source = loaded, source.recipeID == sourceID else { return nil }
        let fileManager = FileManager.default
        let destinationDirectory = assetsDirectory(for: destinationID)
        do {
            if fileManager.fileExists(atPath: destinationDirectory.path) {
                try fileManager.removeItem(at: destinationDirectory)
            }
            try fileManager.createDirectory(at: storedPhotosDirectory(for: destinationID), withIntermediateDirectories: true)

            var newPhotos: [RecipePhotoAsset] = []
            for photo in source.photos {
                let storedURL = storedPhotoURL(for: destinationID, photoID: photo.id)
                if fileManager.fileExists(atPath: photo.storedURL.path) {
                    try fileManager.copyItem(at: photo.storedURL, to: storedURL)
                }
                var newOriginalURL: URL?
                var newExtension: String?
                if let originalURL = photo.originalURL, fileManager.fileExists(atPath: originalURL.path) {
                    let originals = originalsDirectory(for: destinationID)
                    try fileManager.createDirectory(at: originals, withIntermediateDirectories: true)
                    let destination = originals.appendingPathComponent(originalURL.lastPathComponent)
                    try fileManager.copyItem(at: originalURL, to: destination)
                    newOriginalURL = destination
                    newExtension = originalURL.pathExtension
                }
                newPhotos.append(RecipePhotoAsset(
                    id: photo.id,
                    metadata: photo.metadata,
                    originalURL: newOriginalURL,
                    originalExtension: newExtension,
                    storedURL: storedURL
                ))
            }

            var newThumbnail: RecipeThumbnailAsset?
            if let thumbnail = source.thumbnail, fileManager.fileExists(atPath: thumbnail.url.path) {
                let url = workingThumbnailURL(for: destinationID)
                try fileManager.copyItem(at: thumbnail.url, to: url)
                newThumbnail = RecipeThumbnailAsset(metadata: thumbnail.metadata, url: url)
            }

            var manifest = source.manifest ?? RecipePackageManifest(
                recipeID: sourceID.uuidString,
                thumbnail: source.thumbnail?.metadata,
                photos: source.photos.map(\.metadata)
            )
            manifest.recipeID = destinationID.uuidString
            manifest.photos = newPhotos.map(\.metadata)
            manifest.thumbnail = newThumbnail?.metadata
            try Self.encodeManifest(manifest).write(to: workingManifestURL(for: destinationID), options: .atomic)

            return RecipeAssets(recipeID: destinationID, photos: newPhotos, thumbnail: newThumbnail, manifest: manifest)
        } catch {
            throw RecipePackageError.saveFailed
        }
    }

    /// Removes all managed assets and the managed package of a deleted recipe.
    func removeAssets(for recipeID: UUID) {
        let fileManager = FileManager.default
        try? fileManager.removeItem(at: assetsDirectory(for: recipeID))
        try? fileManager.removeItem(at: managedPackageURL(for: recipeID))
    }

    /// Deletes managed original copies that are no longer referenced by any of
    /// the given asset snapshots (for example after a revert or a save).
    func cleanupUnreferencedOriginals(recipeID: UUID, keeping assetSets: [RecipeAssets]) {
        let fileManager = FileManager.default
        let directory = originalsDirectory(for: recipeID)
        guard let files = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        let keep = Set(assetSets.flatMap { $0.photos.compactMap { $0.originalURL?.lastPathComponent } })
        for file in files where !keep.contains(file.lastPathComponent) {
            try? fileManager.removeItem(at: file)
        }
    }

    /// Thumbnail bytes from managed working storage, only when they still
    /// match the expected checksum. Used as the source for the thumbnail cache.
    func thumbnailData(for recipeID: UUID, expectedChecksum: String) -> Data? {
        guard let data = try? Data(contentsOf: workingThumbnailURL(for: recipeID)),
              ChecksumService.verify(data, matches: expectedChecksum) else {
            return nil
        }
        return data
    }

    // MARK: - Encoding helpers

    static func encodeManifest(_ manifest: RecipePackageManifest) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(manifest)
    }

    static func encodeRecipe(_ recipe: Recipe) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(recipe)
    }

    static func decodeRecipe(_ data: Data) throws -> Recipe {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Recipe.self, from: data)
    }

    private static func isJPEGFormat(_ format: String) -> Bool {
        let lower = format.lowercased()
        return lower == "jpeg" || lower == "jpg"
    }

    private static func isSafeEntryPath(_ path: String) -> Bool {
        (try? ZIPArchiveService.validateEntryPath(path)) != nil
    }

    private func storedByteCount(for photo: RecipePhotoAsset) -> Int {
        if let values = try? photo.storedURL.resourceValues(forKeys: [.fileSizeKey]),
           let size = values.fileSize {
            return size
        }
        return 0
    }

    private func sanitizedExtension(_ raw: String, format: ImageFormat) -> String {
        let cleaned = raw.lowercased().filter { $0.isLetter || $0.isNumber }
        if !cleaned.isEmpty, cleaned.count <= 5, cleaned != "img" { return cleaned }
        return format.fileExtension
    }
}
