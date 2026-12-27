import XCTest
@testable import FujiRecipeStudio

/// Reliability, security and backward-compatibility tests for `.frecipe`
/// packages (sections 9, 10 and 12.7).
final class RecipePackageSecurityTests: XCTestCase {

    private var workspaces: [TestWorkspace] = []

    override func tearDown() {
        for workspace in workspaces { workspace.cleanup() }
        workspaces = []
        super.tearDown()
    }

    private func makeWorkspace() -> TestWorkspace {
        let workspace = TestWorkspace("PackageSecurity")
        workspaces.append(workspace)
        return workspace
    }

    /// Saves a 3-photo recipe with cover `sample_02` and returns the package bytes.
    @discardableResult
    private func makeSavedPackage(
        service: RecipePackageService,
        workspace: TestWorkspace,
        recipe: Recipe
    ) throws -> (data: Data, recipe: Recipe, service: RecipePackageService) {
        var assets = RecipeAssets(recipeID: recipe.id)
        assets = try TestPackageToolbox.addPhoto(
            try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 31),
            to: assets,
            service: service
        ).assets
        assets = try TestPackageToolbox.addPhoto(
            try TestImageFactory.png(width: 1600, height: 1200, seed: 32),
            fileExtension: "png",
            to: assets,
            service: service
        ).assets
        assets = try TestPackageToolbox.addPhoto(
            try TestImageFactory.jpeg(width: 1200, height: 2000, seed: 33),
            to: assets,
            service: service
        ).assets
        assets = try service.refreshAssetsAfterCoverChange(assets: assets, coverPhotoID: "sample_02")
        var withCover = recipe
        withCover.coverPhotoID = "sample_02"
        let saved = try service.save(recipe: withCover, assets: assets)
        return (try Data(contentsOf: saved.packageURL), saved.recipe, service)
    }

    // MARK: - Corrupted archives

    func testCorruptedArchiveBytesAreRejectedWithStructuredError() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let (package, _, _) = try makeSavedPackage(service: service, workspace: workspace, recipe: TestPackageToolbox.makeRecipe())

        let random = Data("this is definitely not a zip archive".utf8)
        XCTAssertThrowsError(try service.load(data: random)) { error in
            XCTAssertEqual(error as? RecipePackageError, .invalidArchive)
            XCTAssertFalse((error as? LocalizedError)?.errorDescription?.isEmpty ?? true)
        }

        let truncated = package.prefix(package.count / 2)
        XCTAssertThrowsError(try service.load(data: Data(truncated))) { error in
            XCTAssertEqual(error as? RecipePackageError, .invalidArchive)
        }

        // Flipping a byte inside the compressed photo payload fails the ZIP CRC.
        var corrupted = package
        corrupted[corrupted.count / 2] ^= 0xFF
        XCTAssertThrowsError(try service.load(data: corrupted)) { error in
            XCTAssertEqual(error as? RecipePackageError, .invalidArchive)
        }

        // An empty ZIP without manifest.json is not a recipe package.
        let emptyZip = try ZIPArchiveService().createArchive(entries: [.init(path: "readme.txt", data: Data("hi".utf8))])
        XCTAssertThrowsError(try service.load(data: emptyZip)) { error in
            XCTAssertEqual(error as? RecipePackageError, .notAPackage)
        }
    }

    func testUnsafeEntryPathsInsidePackagesAreRejectedBeforeExtraction() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let (package, _, _) = try makeSavedPackage(service: service, workspace: workspace, recipe: TestPackageToolbox.makeRecipe())
        let payloads = try TestPackageToolbox.payloads(in: package)
        var entries: [(name: String, data: Data, flags: UInt16, method: UInt16)] = payloads
            .map { (name: $0.key, data: $0.value, flags: UInt16(0), method: UInt16(0)) }
        entries.append((name: "../escape.txt", data: Data("evil".utf8), flags: 0, method: 0))
        let malicious = TestPackageToolbox.rawZip(entries: entries)

        XCTAssertThrowsError(try service.load(data: malicious)) { error in
            XCTAssertEqual(error as? RecipePackageError, .unsafeEntryPath)
        }
        // Loading never writes anything outside managed storage: no file was created.
        XCTAssertFalse(FileManager.default.fileExists(atPath: workspace.root.appendingPathComponent("../escape.txt").path))
    }

    // MARK: - Missing / corrupted assets

    func testMissingAndCorruptedPhotosAreSkippedGracefully() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let (package, recipe, _) = try makeSavedPackage(service: service, workspace: workspace, recipe: TestPackageToolbox.makeRecipe())
        let originalThumbnail = try XCTUnwrap(try TestPackageToolbox.payloads(in: package)["thumbnail.jpg"])
        let originalThumbnailMeta = try XCTUnwrap(try TestPackageToolbox.manifest(in: package).thumbnail)

        // Missing sample_03 entry.
        let missingPhoto = try TestPackageToolbox.rebuild(package) { payloads in
            payloads.removeValue(forKey: "photos/sample_03.jpg")
        }
        let loadedMissing = try service.load(data: missingPhoto)
        XCTAssertEqual(loadedMissing.photos.map(\.metadata.id), ["sample_01", "sample_02"])
        XCTAssertEqual(loadedMissing.warnings, [.missingPhoto("sample_03")])
        XCTAssertEqual(loadedMissing.recipe.coverPhotoID, "sample_02", "The valid explicit cover is kept")
        XCTAssertNotNil(loadedMissing.photos.first { $0.metadata.id == loadedMissing.recipe.coverPhotoID })
        XCTAssertEqual(loadedMissing.thumbnail?.wasRegenerated, false, "A valid thumbnail is preserved when only another photo is missing")
        XCTAssertEqual(loadedMissing.thumbnail?.data, originalThumbnail)
        XCTAssertEqual(loadedMissing.recipe.parameters, recipe.parameters)

        // Corrupted cover photo (sample_02): skipped, cover falls back to the
        // first valid photo and the thumbnail is regenerated from it.
        let corruptedCover = try TestPackageToolbox.rebuild(package) { payloads in
            var data = try XCTUnwrap(payloads["photos/sample_02.jpg"])
            data[data.count - 5] ^= 0xFF
            payloads["photos/sample_02.jpg"] = data
        }
        let loadedCorrupt = try service.load(data: corruptedCover)
        XCTAssertEqual(loadedCorrupt.photos.map(\.metadata.id), ["sample_01", "sample_03"])
        XCTAssertEqual(loadedCorrupt.recipe.coverPhotoID, "sample_01")
        XCTAssertEqual(loadedCorrupt.warnings, [.corruptedPhoto("sample_02"), .thumbnailRegenerated(.sourceChanged)])
        XCTAssertEqual(loadedCorrupt.thumbnail?.wasRegenerated, true)
        XCTAssertEqual(loadedCorrupt.thumbnail?.metadata.sourcePhotoID, "sample_01")
        XCTAssertEqual(loadedCorrupt.thumbnail?.metadata.checksum, loadedCorrupt.thumbnail.map { ChecksumService.checksum($0.data) })
        XCTAssertNotEqual(loadedCorrupt.thumbnail?.data, originalThumbnail)
        XCTAssertEqual(loadedCorrupt.manifest.thumbnail, originalThumbnailMeta, "The loaded manifest keeps the package metadata; the regenerated thumbnail metadata is reported on the loaded thumbnail")

        // Corrupted non-cover photo with a valid thumbnail: thumbnail is preserved.
        let corruptedOther = try TestPackageToolbox.rebuild(package) { payloads in
            var data = try XCTUnwrap(payloads["photos/sample_01.jpg"])
            data[10] ^= 0xFF
            payloads["photos/sample_01.jpg"] = data
        }
        let loadedOther = try service.load(data: corruptedOther)
        XCTAssertEqual(loadedOther.photos.map(\.metadata.id), ["sample_02", "sample_03"])
        XCTAssertEqual(loadedOther.warnings, [.corruptedPhoto("sample_01")])
        XCTAssertEqual(loadedOther.thumbnail?.data, originalThumbnail)
        XCTAssertEqual(loadedOther.thumbnail?.wasRegenerated, false)

        // All photos corrupted, thumbnail missing → no valid source: placeholder.
        let nothingLeft = try TestPackageToolbox.rebuild(package) { payloads in
            for path in ["photos/sample_01.jpg", "photos/sample_02.jpg", "photos/sample_03.jpg", "thumbnail.jpg"] {
                payloads.removeValue(forKey: path)
            }
        }
        let loadedNothing = try service.load(data: nothingLeft)
        XCTAssertTrue(loadedNothing.photos.isEmpty)
        XCTAssertNil(loadedNothing.recipe.coverPhotoID)
        XCTAssertNil(loadedNothing.thumbnail)
        XCTAssertTrue(loadedNothing.warnings.contains(.missingPhoto("sample_01")))
        XCTAssertTrue(loadedNothing.warnings.contains(.missingThumbnail))
        XCTAssertFalse(loadedNothing.warnings.contains { if case .thumbnailRegenerated = $0 { return true } else { return false } })
        XCTAssertEqual(loadedNothing.recipe.parameters, recipe.parameters, "Recipe settings still load")
        XCTAssertEqual(loadedNothing.recipe.name, recipe.name)
    }

    func testMissingOrCorruptedThumbnailIsRegeneratedOnlyWhenSourceExists() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let (package, _, _) = try makeSavedPackage(service: service, workspace: workspace, recipe: TestPackageToolbox.makeRecipe())
        let originalThumbnail = try XCTUnwrap(try TestPackageToolbox.payloads(in: package)["thumbnail.jpg"])

        // Missing thumbnail entry but photos available → regenerated from cover.
        let missingThumb = try TestPackageToolbox.rebuild(package) { payloads in
            payloads.removeValue(forKey: "thumbnail.jpg")
        }
        let loadedMissing = try service.load(data: missingThumb)
        let regenerated = try XCTUnwrap(loadedMissing.thumbnail)
        XCTAssertTrue(regenerated.wasRegenerated)
        XCTAssertEqual(regenerated.metadata.sourcePhotoID, "sample_02")
        XCTAssertEqual(regenerated.metadata.checksum, ChecksumService.checksum(regenerated.data))
        XCTAssertEqual(loadedMissing.photos.map(\.metadata.id), ["sample_01", "sample_02", "sample_03"])
        XCTAssertEqual(loadedMissing.warnings, [.missingThumbnail, .thumbnailRegenerated(.missing)])
        XCTAssertNotEqual(regenerated.data, originalThumbnail)

        // Corrupted thumbnail bytes (ZIP CRC still valid) → regenerated.
        let corruptedThumb = try TestPackageToolbox.rebuild(package) { payloads in
            var data = try XCTUnwrap(payloads["thumbnail.jpg"])
            data[data.count - 12] ^= 0xFF
            payloads["thumbnail.jpg"] = data
        }
        let loadedCorrupt = try service.load(data: corruptedThumb)
        XCTAssertEqual(loadedCorrupt.thumbnail?.wasRegenerated, true)
        XCTAssertEqual(loadedCorrupt.warnings, [.corruptedThumbnail, .thumbnailRegenerated(.corrupted)])
        XCTAssertEqual(loadedCorrupt.thumbnail?.metadata.sourcePhotoID, "sample_02")
        XCTAssertEqual(loadedCorrupt.thumbnail?.metadata.checksum, loadedCorrupt.thumbnail.map { ChecksumService.checksum($0.data) })

        // Saving the loaded package preserves regenerated bytes and reuses them.
        let installed = try service.installLoadedPackage(loadedCorrupt, for: UUID())
        let savedAgain = try service.save(recipe: loadedCorrupt.recipe, assets: installed)
        XCTAssertTrue(savedAgain.compressedPhotoIDs.isEmpty)
        XCTAssertTrue(savedAgain.thumbnailOutcome.wasReused)
        XCTAssertEqual(savedAgain.manifest.thumbnail?.checksum, loadedCorrupt.thumbnail?.metadata.checksum)
    }

    // MARK: - Schema / manifest errors

    func testUnsupportedSchemaAndMalformedPackagesThrowMeaningfulErrors() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let (package, recipe, _) = try makeSavedPackage(service: service, workspace: workspace, recipe: TestPackageToolbox.makeRecipe())

        func manifestObject() throws -> [String: Any] {
            let data = try XCTUnwrap(try TestPackageToolbox.payloads(in: package)["manifest.json"])
            return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        func rebuildManifest(_ object: [String: Any], extra: (inout [String: Data]) -> Void = { _ in }) throws -> Data {
            let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
            return try TestPackageToolbox.rebuild(package) { payloads in
                payloads["manifest.json"] = data
                extra(&payloads)
            }
        }

        // Unsupported future schema version.
        var future = try manifestObject()
        future["schema_version"] = 99
        let futurePackage = try rebuildManifest(future)
        XCTAssertThrowsError(try service.load(data: futurePackage)) { error in
            guard case .unsupportedSchemaVersion(let found)? = error as? RecipePackageError else {
                return XCTFail("Expected unsupportedSchemaVersion, got \(error)")
            }
            XCTAssertEqual(found, 99)
            let message = (error as? LocalizedError)?.errorDescription ?? ""
            XCTAssertTrue(message.contains("99"), "Error message should mention the version: \(message)")
        }

        // Older / zero schema version is invalid rather than silently accepted.
        var zero = try manifestObject()
        zero["schema_version"] = 0
        XCTAssertThrowsError(try service.load(data: try rebuildManifest(zero))) { error in
            XCTAssertEqual(error as? RecipePackageError, .invalidManifest)
        }

        // Wrong format identifier.
        var wrongFormat = try manifestObject()
        wrongFormat["format"] = "zip"
        XCTAssertThrowsError(try service.load(data: try rebuildManifest(wrongFormat))) { error in
            XCTAssertEqual(error as? RecipePackageError, .notAPackage)
        }

        // Missing required manifest fields.
        for key in ["format", "schema_version", "recipe_id"] {
            var object = try manifestObject()
            object.removeValue(forKey: key)
            XCTAssertThrowsError(try service.load(data: try rebuildManifest(object)), "Missing \(key) should be rejected") { error in
                XCTAssertEqual(error as? RecipePackageError, .invalidManifest)
            }
        }

        // Invalid manifest JSON.
        let brokenManifest = try TestPackageToolbox.rebuild(package) { $0["manifest.json"] = Data("{ not json".utf8) }
        XCTAssertThrowsError(try service.load(data: brokenManifest)) { error in
            XCTAssertEqual(error as? RecipePackageError, .invalidManifest)
        }

        // Malformed photo metadata: invalid checksum, unsafe path, duplicate id.
        var badChecksum = try manifestObject()
        var photos = try XCTUnwrap(badChecksum["photos"] as? [[String: Any]])
        photos[0]["checksum"] = "sha256:not-a-real-checksum"
        badChecksum["photos"] = photos
        XCTAssertThrowsError(try service.load(data: try rebuildManifest(badChecksum))) { error in
            XCTAssertEqual(error as? RecipePackageError, .invalidManifest)
        }

        var badPath = try manifestObject()
        photos = try XCTUnwrap(badPath["photos"] as? [[String: Any]])
        photos[0]["path"] = "../photos/sample_01.jpg"
        badPath["photos"] = photos
        XCTAssertThrowsError(try service.load(data: try rebuildManifest(badPath))) { error in
            XCTAssertEqual(error as? RecipePackageError, .invalidManifest)
        }

        var duplicateID = try manifestObject()
        photos = try XCTUnwrap(duplicateID["photos"] as? [[String: Any]])
        photos[1]["id"] = photos[0]["id"]
        duplicateID["photos"] = photos
        XCTAssertThrowsError(try service.load(data: try rebuildManifest(duplicateID))) { error in
            XCTAssertEqual(error as? RecipePackageError, .invalidManifest)
        }

        // Manifest recipe_id that is not a UUID, and one that mismatches recipe.json.
        var badID = try manifestObject()
        badID["recipe_id"] = "recipe-001"
        XCTAssertThrowsError(try service.load(data: try rebuildManifest(badID))) { error in
            XCTAssertEqual(error as? RecipePackageError, .invalidManifest)
        }
        var mismatched = try manifestObject()
        mismatched["recipe_id"] = UUID().uuidString
        XCTAssertThrowsError(try service.load(data: try rebuildManifest(mismatched))) { error in
            XCTAssertEqual(error as? RecipePackageError, .recipeMismatch)
        }

        // Missing / broken recipe.json.
        let missingRecipe = try TestPackageToolbox.rebuild(package) { $0.removeValue(forKey: "recipe.json") }
        XCTAssertThrowsError(try service.load(data: missingRecipe)) { error in
            XCTAssertEqual(error as? RecipePackageError, .invalidRecipeData)
        }
        let brokenRecipe = try TestPackageToolbox.rebuild(package) { $0["recipe.json"] = Data("{ broken".utf8) }
        XCTAssertThrowsError(try service.load(data: brokenRecipe)) { error in
            XCTAssertEqual(error as? RecipePackageError, .invalidRecipeData)
        }

        // Every structured error has a non-empty, user-facing description.
        let errors: [RecipePackageError] = [
            .notAPackage, .invalidArchive, .archiveTooLarge, .tooManyEntries, .unsafeEntryPath,
            .unsupportedCompressionMethod, .unsupportedSchemaVersion(found: 2), .invalidManifest,
            .invalidRecipeData, .recipeMismatch, .unsupportedImageFormat, .unsuitedImage,
            .imageProcessingFailed, .thumbnailGenerationFailed, .photoLimitReached,
            .invalidPhotoIdentifier, .photoNotFound, .missingAsset, .saveFailed, .validationFailed
        ]
        for error in errors {
            let description = error.errorDescription ?? ""
            XCTAssertFalse(description.isEmpty, "Missing error description for \(error)")
            XCTAssertFalse(description.contains("Error Domain"), "Should not expose internal details: \(description)")
        }
        XCTAssertEqual(try TestPackageToolbox.manifest(in: package).recipeID, recipe.id.uuidString)
    }

    // MARK: - Atomic failure behaviour

    func testFailedManagedSaveLeavesExistingPackageAndManifestUntouched() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let (package, recipe, _) = try makeSavedPackage(service: service, workspace: workspace, recipe: TestPackageToolbox.makeRecipe())
        let packageURL = service.managedPackageURL(for: recipe.id)
        let manifestBefore = try Data(contentsOf: service.workingManifestURL(for: recipe.id))

        // Make the package directory read-only so the atomic write fails.
        let packagesDirectory = service.packagesDirectory
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: packagesDirectory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: packagesDirectory.path) }

        var changed = recipe
        changed.name = "Changed Name"
        var assets = try service.loadAssets(for: recipe.id) ?? RecipeAssets(recipeID: recipe.id)
        assets = try service.refreshAssetsAfterCoverChange(assets: assets, coverPhotoID: "sample_03")

        XCTAssertThrowsError(try service.save(recipe: changed, assets: assets)) { error in
            XCTAssertEqual(error as? RecipePackageError, .saveFailed)
        }
        XCTAssertEqual(try Data(contentsOf: packageURL), package, "Existing package must not be corrupted by a failed save")
        XCTAssertEqual(try Data(contentsOf: service.workingManifestURL(for: recipe.id)), manifestBefore, "Working manifest is untouched when the package write fails")
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: packagesDirectory.path).filter { $0.hasSuffix(".tmp") }
        XCTAssertTrue(leftovers.isEmpty, "Temporary files must be cleaned up: \(leftovers)")
        let reloaded = try service.load(from: packageURL)
        XCTAssertEqual(reloaded.recipe.name, recipe.name)
    }

    func testFailedExportLeavesDestinationAndManagedPackageIntactAndCleansUp() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let (package, recipe, _) = try makeSavedPackage(service: service, workspace: workspace, recipe: TestPackageToolbox.makeRecipe())
        let assets = try XCTUnwrap(service.loadAssets(for: recipe.id))

        // Destination is a directory.
        let directoryDestination = workspace.root.appendingPathComponent("exported.frecipe", isDirectory: true)
        try FileManager.default.createDirectory(at: directoryDestination, withIntermediateDirectories: true)
        XCTAssertThrowsError(try service.export(recipe: recipe, assets: assets, to: directoryDestination)) { error in
            XCTAssertEqual(error as? RecipePackageError, .saveFailed)
        }
        XCTAssertEqual(try Data(contentsOf: service.managedPackageURL(for: recipe.id)), package)

        // Destination lives in a read-only directory with an existing file.
        let readOnlyDirectory = workspace.root.appendingPathComponent("readonly", isDirectory: true)
        try FileManager.default.createDirectory(at: readOnlyDirectory, withIntermediateDirectories: true)
        let existingFile = readOnlyDirectory.appendingPathComponent("Existing.frecipe")
        try Data("OLD-CONTENT".utf8).write(to: existingFile)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: readOnlyDirectory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: readOnlyDirectory.path) }

        let changed = { () -> Recipe in
            var copy = recipe
            copy.name = "New Name"
            return copy
        }()
        XCTAssertThrowsError(try service.export(recipe: changed, assets: assets, to: existingFile)) { error in
            XCTAssertEqual(error as? RecipePackageError, .saveFailed)
        }
        XCTAssertEqual(try Data(contentsOf: existingFile), Data("OLD-CONTENT".utf8), "A failed export must not corrupt the existing destination file")
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: readOnlyDirectory.path).filter { $0.hasSuffix(".tmp") }
        XCTAssertTrue(leftovers.isEmpty, "Temporary files must be cleaned up: \(leftovers)")
        let managed = try service.load(from: service.managedPackageURL(for: recipe.id))
        XCTAssertEqual(managed.recipe.name, "New Name", "The managed package itself was saved successfully")
        XCTAssertEqual(try Data(contentsOf: existingFile), Data("OLD-CONTENT".utf8))
    }

    func testExportReplacesExistingFileAtomicallyWithValidatedPackage() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe()
        var assets = RecipeAssets(recipeID: recipe.id)
        assets = try TestPackageToolbox.addPhoto(try TestImageFactory.jpeg(width: 1200, height: 900, seed: 71), to: assets, service: service).assets
        assets = try service.refreshAssetsAfterCoverChange(assets: assets, coverPhotoID: nil)

        let destination = workspace.root.appendingPathComponent("Exports/My Recipe.frecipe")
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("PREVIOUS".utf8).write(to: destination)

        let first = try service.export(recipe: recipe, assets: assets, to: destination)
        XCTAssertEqual(first.exportedURL, destination)
        XCTAssertEqual(try Data(contentsOf: destination), try Data(contentsOf: service.managedPackageURL(for: recipe.id)))
        XCTAssertEqual(try service.load(from: destination).recipe, first.recipe)

        // Exporting a modified recipe replaces the destination with the new package.
        var renamed = recipe
        renamed.name = "Renamed Look"
        let second = try service.export(recipe: renamed, assets: first.assets, to: destination)
        XCTAssertEqual(second.recipe.name, "Renamed Look")
        XCTAssertEqual(try service.load(from: destination).recipe.name, "Renamed Look")
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: destination.deletingLastPathComponent().path).filter { $0.hasSuffix(".tmp") }
        XCTAssertTrue(leftovers.isEmpty)
        XCTAssertEqual(second.compressedPhotoIDs, [])
        XCTAssertTrue(second.thumbnailOutcome.wasReused)
    }

    // MARK: - Archive limits at the package level

    func testPackageArchiveLimitsRejectOversizedOrDeepArchives() throws {
        let workspace = makeWorkspace()
        let recipe = TestPackageToolbox.makeRecipe()
        let photo = try TestImageFactory.jpeg(width: 1600, height: 1200, seed: 81)

        var tinyArchiveLimits = ZIPArchiveLimits.default
        tinyArchiveLimits.maxArchiveBytes = 20_000
        let tinyArchiveService = TestPackageToolbox.makeService(root: workspace.root, zipLimits: tinyArchiveLimits)
        var assets = RecipeAssets(recipeID: recipe.id)
        assets = try TestPackageToolbox.addPhoto(photo, to: assets, service: tinyArchiveService).assets
        XCTAssertThrowsError(try tinyArchiveService.save(recipe: recipe, assets: assets)) { error in
            XCTAssertEqual(error as? RecipePackageError, .archiveTooLarge)
        }
        // Loading something larger than the configured archive limit is rejected up front.
        let normalService = TestPackageToolbox.makeService(root: workspace.root)
        let saved = try normalService.save(recipe: recipe, assets: assets)
        let packageData = try Data(contentsOf: saved.packageURL)
        XCTAssertThrowsError(try tinyArchiveService.load(data: packageData)) { error in
            XCTAssertEqual(error as? RecipePackageError, .archiveTooLarge)
        }
        let packageFile = workspace.write(packageData, to: "big.frecipe")
        XCTAssertThrowsError(try tinyArchiveService.load(from: packageFile)) { error in
            XCTAssertEqual(error as? RecipePackageError, .archiveTooLarge)
        }

        // Too many entries: a recipe package needs manifest, recipe, thumbnail and photo entries.
        let workspace2 = makeWorkspace()
        var fewEntries = ZIPArchiveLimits.default
        fewEntries.maxEntryCount = 3
        let fewEntriesService = TestPackageToolbox.makeService(root: workspace2.root, zipLimits: fewEntries)
        var assets2 = RecipeAssets(recipeID: recipe.id)
        assets2 = try TestPackageToolbox.addPhoto(photo, to: assets2, service: fewEntriesService).assets
        XCTAssertThrowsError(try fewEntriesService.save(recipe: recipe, assets: assets2)) { error in
            XCTAssertEqual(error as? RecipePackageError, .tooManyEntries)
        }

        // Decompression limit: a single entry larger than the allowed uncompressed size.
        let workspace3 = makeWorkspace()
        var smallEntries = ZIPArchiveLimits.default
        smallEntries.maxEntryUncompressedBytes = 1_000
        let smallEntriesService = TestPackageToolbox.makeService(root: workspace3.root, zipLimits: smallEntries)
        XCTAssertThrowsError(try smallEntriesService.load(data: packageData)) { error in
            XCTAssertEqual(error as? RecipePackageError, .archiveTooLarge)
        }
        // Nothing was written into the managed storage by the failed loads.
        XCTAssertTrue((try? FileManager.default.contentsOfDirectory(atPath: smallEntriesService.assetsRootDirectory.path))?.isEmpty ?? true)
    }

    // MARK: - Backward compatibility and optional manifest fields

    func testLegacyManifestWithoutOptionalFieldsStillLoadsAndReusesAssets() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let (package, recipe, _) = try makeSavedPackage(service: service, workspace: workspace, recipe: TestPackageToolbox.makeRecipe())
        let originalThumbnail = try XCTUnwrap(try TestPackageToolbox.payloads(in: package)["thumbnail.jpg"])
        let originalManifest = try TestPackageToolbox.manifest(in: package)

        // Strip optional fields an older writer might not have produced.
        let legacy = try TestPackageToolbox.rebuild(package) { payloads in
            var manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(payloads["manifest.json"])) as? [String: Any])
            manifest.removeValue(forKey: "application_version")
            var photos = try XCTUnwrap(manifest["photos"] as? [[String: Any]])
            for index in photos.indices {
                photos[index].removeValue(forKey: "source_checksum")
                photos[index].removeValue(forKey: "format")
                var compression = try XCTUnwrap(photos[index]["compression"] as? [String: Any])
                compression.removeValue(forKey: "is_compressed")
                photos[index]["compression"] = compression
            }
            manifest["photos"] = photos
            var thumbnail = try XCTUnwrap(manifest["thumbnail"] as? [String: Any])
            thumbnail.removeValue(forKey: "source_photo_id")
            thumbnail.removeValue(forKey: "source_checksum")
            manifest["thumbnail"] = thumbnail
            payloads["manifest.json"] = try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])

            // Legacy recipe.json without cover_photo_id.
            var recipeObject = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(payloads["recipe.json"])) as? [String: Any])
            recipeObject.removeValue(forKey: "cover_photo_id")
            payloads["recipe.json"] = try JSONSerialization.data(withJSONObject: recipeObject, options: [.sortedKeys])
        }

        let loaded = try service.load(data: legacy)
        XCTAssertTrue(loaded.warnings.isEmpty, "Optional legacy fields must not cause warnings: \(loaded.warnings)")
        XCTAssertEqual(loaded.photos.map(\.metadata.id), ["sample_01", "sample_02", "sample_03"])
        XCTAssertEqual(loaded.photos.map(\.data), try originalManifest.photos.map { try XCTUnwrap(try TestPackageToolbox.payloads(in: package)[$0.path]) })
        XCTAssertEqual(loaded.recipe.coverPhotoID, "sample_01", "Missing cover_photo_id falls back to the first sample photo")
        XCTAssertEqual(loaded.thumbnail?.wasRegenerated, false, "A valid legacy thumbnail is preserved, not regenerated")
        XCTAssertEqual(loaded.thumbnail?.data, originalThumbnail)
        XCTAssertEqual(loaded.manifest.applicationVersion, "0.0.0", "A missing application_version falls back to a safe default")
        XCTAssertEqual(loaded.recipe.parameters, recipe.parameters)
        XCTAssertEqual(loaded.recipe.filmSimulation, recipe.filmSimulation)

        // Re-saving a legacy package reuses the verified photo bytes and the
        // valid thumbnail instead of recompressing.
        let newID = UUID()
        let installed = try service.installLoadedPackage(loaded, for: newID)
        var recipeB = loaded.recipe
        recipeB.id = newID
        let saved = try service.save(recipe: recipeB, assets: installed)
        XCTAssertTrue(saved.compressedPhotoIDs.isEmpty)
        XCTAssertEqual(saved.reusedPhotoIDs, ["sample_01", "sample_02", "sample_03"])
        XCTAssertTrue(saved.thumbnailOutcome.wasReused)
        XCTAssertEqual(saved.manifest.thumbnail?.checksum, originalManifest.thumbnail?.checksum)
        XCTAssertEqual(saved.manifest.photos.map(\.checksum), originalManifest.photos.map(\.checksum))
        let reloaded = try service.load(from: saved.packageURL)
        XCTAssertEqual(reloaded.thumbnail?.data, originalThumbnail)
        XCTAssertEqual(reloaded.photos.map(\.data), loaded.photos.map(\.data))
        XCTAssertTrue(reloaded.warnings.isEmpty)
    }

    func testLegacyPackageWithoutThumbnailMetadataUsesFallbackBehaviour() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let (package, _, _) = try makeSavedPackage(service: service, workspace: workspace, recipe: TestPackageToolbox.makeRecipe())

        // Thumbnail metadata missing but thumbnail.jpg entry present: the
        // verified entry is ignored and a thumbnail is regenerated from the cover.
        let noMetadata = try TestPackageToolbox.rebuild(package) { payloads in
            var manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(payloads["manifest.json"])) as? [String: Any])
            manifest.removeValue(forKey: "thumbnail")
            payloads["manifest.json"] = try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])
        }
        let loaded = try service.load(data: noMetadata)
        XCTAssertEqual(loaded.photos.count, 3)
        XCTAssertEqual(loaded.recipe.coverPhotoID, "sample_02")
        XCTAssertEqual(loaded.thumbnail?.wasRegenerated, true)
        XCTAssertEqual(loaded.thumbnail?.metadata.sourcePhotoID, "sample_02")
        XCTAssertEqual(loaded.warnings, [.missingThumbnail, .thumbnailRegenerated(.missing)])

        // No metadata and no thumbnail entry → regenerated from the cover too.
        let noThumbnail = try TestPackageToolbox.rebuild(package) { payloads in
            var manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(payloads["manifest.json"])) as? [String: Any])
            manifest.removeValue(forKey: "thumbnail")
            payloads["manifest.json"] = try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])
            payloads.removeValue(forKey: "thumbnail.jpg")
        }
        let loadedNoThumb = try service.load(data: noThumbnail)
        XCTAssertEqual(loadedNoThumb.thumbnail?.wasRegenerated, true)
        XCTAssertEqual(loadedNoThumb.thumbnail?.metadata.sourcePhotoID, "sample_02")

        // Invalid thumbnail metadata (missing checksum) is treated as absent.
        let invalidMetadata = try TestPackageToolbox.rebuild(package) { payloads in
            var manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(payloads["manifest.json"])) as? [String: Any])
            var thumbnail = try XCTUnwrap(manifest["thumbnail"] as? [String: Any])
            thumbnail.removeValue(forKey: "checksum")
            manifest["thumbnail"] = thumbnail
            payloads["manifest.json"] = try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])
        }
        let loadedInvalid = try service.load(data: invalidMetadata)
        XCTAssertEqual(loadedInvalid.photos.count, 3)
        XCTAssertEqual(loadedInvalid.thumbnail?.wasRegenerated, true)
    }

    func testRecipePackagesWithNoPhotosLoadAsPlaceholder() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe()
        let saved = try service.save(recipe: recipe, assets: RecipeAssets(recipeID: recipe.id))
        let loaded = try service.load(from: saved.packageURL)
        XCTAssertNil(loaded.thumbnail)
        XCTAssertTrue(loaded.photos.isEmpty)
        XCTAssertNil(loaded.recipe.coverPhotoID)
        XCTAssertTrue(loaded.warnings.isEmpty)
    }
}
