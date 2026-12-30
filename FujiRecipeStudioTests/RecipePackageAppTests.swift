import XCTest
@testable import FujiRecipeStudio

/// End-to-end AppState integration tests: sample photo import → save → load →
/// save cycles, cover changes, export, import, delete/duplicate and notices.
@MainActor
final class RecipePackageAppTests: XCTestCase {

    private var directories: [URL] = []

    override func tearDown() {
        for directory in directories {
            try? FileManager.default.removeItem(at: directory)
        }
        directories = []
        super.tearDown()
    }

    private func makeDirectory(_ label: String = "AppPackage") -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("FujiRecipeStudio\(label)Tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        directories.append(url)
        return url
    }

    private func makeState(
        directory: URL,
        compression: ImageCompressionConfiguration = .standard
    ) -> AppState {
        let service = RecipePackageService(
            rootDirectory: directory,
            compressionConfiguration: compression,
            applicationVersion: "1.0.0"
        )
        return AppState(
            store: RecipeStore(directory: directory),
            transport: StubCameraTransport(connectionDelay: .zero),
            autoConnect: false,
            packageService: service
        )
    }

    private func sourceFile(_ data: Data, name: String, in directory: URL) -> URL {
        let url = directory.appendingPathComponent(name)
        try? data.write(to: url)
        return url
    }

    private func waitUntil(timeout: TimeInterval = 4, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return condition()
    }

    // MARK: - Import → Save

    func testAddSamplePhotoCompressesUpdatesCoverAndSavesSelfContainedPackage() async throws {
        let directory = makeDirectory()
        let state = makeState(directory: directory)
        state.requestNewRecipe()
        let photoData = try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 3)
        let source = sourceFile(photoData, name: "source.jpg", in: directory)

        let asyncOK1 = await state.addSamplePhoto(from: source)
        XCTAssertTrue(asyncOK1)
        XCTAssertTrue(state.isDirty)
        XCTAssertNil(state.photoErrorMessage)
        XCTAssertEqual(state.currentRecipe.coverPhotoID, "sample_01")
        let assets = state.currentRecipeAssets
        XCTAssertEqual(assets.photos.map(\.id), ["sample_01"])
        let photo = try XCTUnwrap(assets.photos.first)
        XCTAssertEqual(photo.metadata.original, ImageDimensions(width: 2400, height: 1600))
        XCTAssertEqual(photo.metadata.stored, ImageDimensions(width: 1920, height: 1280))
        XCTAssertEqual(photo.metadata.compression.quality, 0.85, accuracy: 0.0001)
        XCTAssertEqual(photo.metadata.compression.algorithm, "jpeg")
        XCTAssertEqual(photo.metadata.compression.version, 1)
        XCTAssertEqual(photo.metadata.checksum, ChecksumService.checksum(try Data(contentsOf: photo.storedURL)))
        XCTAssertEqual(photo.metadata.sourceChecksum, ChecksumService.checksum(photoData))
        XCTAssertEqual(try Data(contentsOf: source), photoData, "The user's source file is never modified")
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(photo.originalURL)), photoData, "An untouched copy of the original is kept")
        XCTAssertTrue(photo.storedURL.path.contains("RecipeAssets"), "Optimized copies live in managed storage")

        // Thumbnail generated automatically for the first (cover) photo.
        let thumbnail = try XCTUnwrap(assets.thumbnail)
        XCTAssertEqual(thumbnail.metadata.sourcePhotoID, "sample_01")
        XCTAssertEqual(thumbnail.metadata.stored, ImageDimensions(width: 640, height: 427))
        XCTAssertEqual(try Data(contentsOf: thumbnail.url), state.packageService.thumbnailData(
            for: state.currentRecipe.id,
            expectedChecksum: thumbnail.metadata.checksum
        ))

        // Save → one .frecipe file in managed storage.
        XCTAssertTrue(state.save())
        XCTAssertFalse(state.isDirty)
        XCTAssertNil(state.packageErrorMessage)
        XCTAssertNil(state.packageNotice)
        let packageURL = state.packageService.managedPackageURL(for: state.currentRecipe.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: packageURL.path))
        let packageData = try Data(contentsOf: packageURL)
        let entryPaths = try TestPackageToolbox.entries(in: packageData).map(\.path)
        XCTAssertEqual(Set(entryPaths), ["manifest.json", "recipe.json", "thumbnail.jpg", "photos/sample_01.jpg"])

        let loaded = try state.packageService.load(from: packageURL)
        XCTAssertEqual(loaded.photos.map(\.data), [try Data(contentsOf: photo.storedURL)])
        XCTAssertEqual(loaded.thumbnail?.data, try Data(contentsOf: thumbnail.url))
        XCTAssertEqual(loaded.recipe.coverPhotoID, "sample_01")
        XCTAssertEqual(loaded.recipe.name, state.currentRecipe.name)
        XCTAssertEqual(loaded.recipe.parameters, state.currentRecipe.parameters)
        XCTAssertTrue(loaded.warnings.isEmpty)

        // recipes.json persists cover_photo_id.
        state.flushPendingSaves()
        let envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: directory.appendingPathComponent("recipes.json"))) as? [String: Any])
        let storedRecipes = try XCTUnwrap(envelope["recipes"] as? [[String: Any]])
        let savedRecipe = try XCTUnwrap(storedRecipes.first { ($0["id"] as? String) == state.currentRecipe.id.uuidString })
        XCTAssertEqual(savedRecipe["cover_photo_id"] as? String, "sample_01")
    }

    func testMultiplePhotosCoverChangeReplaceRemoveRevertAndLimit() async throws {
        let directory = makeDirectory()
        let state = makeState(directory: directory)
        state.requestNewRecipe()
        let firstData = try TestImageFactory.jpeg(width: 2000, height: 1500, seed: 4)
        let secondData = try TestImageFactory.png(width: 1600, height: 1200, seed: 5)
        let firstURL = sourceFile(firstData, name: "first.jpg", in: directory)
        let secondURL = sourceFile(secondData, name: "second.png", in: directory)

        let asyncOK2 = await state.addSamplePhoto(from: firstURL)
        XCTAssertTrue(asyncOK2)
        let asyncOK3 = await state.addSamplePhoto(from: secondURL)
        XCTAssertTrue(asyncOK3)
        XCTAssertEqual(state.currentRecipe.coverPhotoID, "sample_01", "Adding another photo keeps the existing cover")
        XCTAssertEqual(state.currentRecipeAssets.photoIDs, ["sample_01", "sample_02"])
        XCTAssertEqual(state.currentRecipeAssets.thumbnail?.metadata.sourcePhotoID, "sample_01")
        let thumbnail1 = try XCTUnwrap(state.currentRecipeAssets.thumbnail?.metadata.checksum)
        let photo1MetadataBeforeCoverChange = state.currentRecipeAssets.photo(id: "sample_01")?.metadata
        let photo2MetadataBeforeCoverChange = state.currentRecipeAssets.photo(id: "sample_02")?.metadata

        // Changing the cover regenerates only the thumbnail.
        await state.setCoverPhoto(id: "sample_02")
        XCTAssertTrue(state.isDirty)
        XCTAssertEqual(state.currentRecipe.coverPhotoID, "sample_02")
        XCTAssertEqual(state.currentRecipeAssets.thumbnail?.metadata.sourcePhotoID, "sample_02")
        XCTAssertEqual(state.currentRecipeAssets.thumbnail?.metadata.stored, ImageDimensions(width: 640, height: 480))
        XCTAssertNotEqual(state.currentRecipeAssets.thumbnail?.metadata.checksum, thumbnail1)
        XCTAssertEqual(state.currentRecipeAssets.photo(id: "sample_01")?.metadata, photo1MetadataBeforeCoverChange, "Photos are untouched by cover changes")
        XCTAssertEqual(state.currentRecipeAssets.photo(id: "sample_02")?.metadata, photo2MetadataBeforeCoverChange, "Photos are untouched by cover changes")
        XCTAssertTrue(state.save())
        let savedAssetsAfterCoverChange = state.currentRecipeAssets

        // Replacing the selected photo keeps its id/cover and only recompresses it.
        let replacementData = try TestImageFactory.jpeg(width: 1800, height: 1200, seed: 6)
        let replacementURL = sourceFile(replacementData, name: "replacement.jpg", in: directory)
        let asyncOK4 = await state.replaceSamplePhoto(id: "sample_02", from: replacementURL)
        XCTAssertTrue(asyncOK4)
        let replaced = try XCTUnwrap(state.currentRecipeAssets.photo(id: "sample_02"))
        XCTAssertEqual(state.currentRecipeAssets.photoIDs, ["sample_01", "sample_02"])
        XCTAssertEqual(state.currentRecipe.coverPhotoID, "sample_02")
        XCTAssertEqual(replaced.metadata.stored, ImageDimensions(width: 1800, height: 1200))
        XCTAssertNotEqual(replaced.metadata.checksum, savedAssetsAfterCoverChange.photo(id: "sample_02")?.metadata.checksum)
        XCTAssertEqual(state.currentRecipeAssets.photo(id: "sample_01")?.metadata, savedAssetsAfterCoverChange.photo(id: "sample_01")?.metadata)
        XCTAssertEqual(state.currentRecipeAssets.thumbnail?.metadata.sourcePhotoID, "sample_02")
        XCTAssertEqual(state.currentRecipeAssets.thumbnail?.metadata.stored, ImageDimensions(width: 640, height: 427), "1800×1200 replacement cover → 640×427 thumbnail")

        // Revert restores the saved photo set, cover and thumbnail.
        state.revert()
        XCTAssertFalse(state.isDirty)
        XCTAssertEqual(state.currentRecipe.coverPhotoID, "sample_02")
        XCTAssertEqual(state.currentRecipeAssets.photo(id: "sample_02")?.metadata, savedAssetsAfterCoverChange.photo(id: "sample_02")?.metadata)
        XCTAssertEqual(state.currentRecipeAssets.thumbnail?.metadata.checksum, savedAssetsAfterCoverChange.thumbnail?.metadata.checksum)
        let originalsDirectory = state.packageService.originalsDirectory(for: state.currentRecipe.id)
        let originalFiles = try FileManager.default.contentsOfDirectory(atPath: originalsDirectory.path)
        XCTAssertEqual(originalFiles.count, 2, "The unsaved replacement original is cleaned up after revert: \(originalFiles)")

        // Removing the cover photo falls back to the remaining photo.
        state.removeSamplePhoto(id: "sample_02")
        XCTAssertEqual(state.currentRecipe.coverPhotoID, "sample_01")
        XCTAssertEqual(state.currentRecipeAssets.photoIDs, ["sample_01"])
        let refreshed = await waitUntil { state.currentRecipeAssets.thumbnail?.metadata.sourcePhotoID == "sample_01" }
        XCTAssertTrue(refreshed, "Thumbnail falls back to the new cover photo")
        XCTAssertEqual(state.currentRecipeAssets.thumbnail?.metadata.checksum, thumbnail1, "Thumbnail for sample_01 is regenerated identically")

        // Error handling for invalid files.
        let invalidURL = sourceFile(Data("not an image".utf8), name: "bad.jpg", in: directory)
        let before = state.currentRecipeAssets
        let asyncOK5 = await state.addSamplePhoto(from: invalidURL)
        XCTAssertFalse(asyncOK5)
        XCTAssertNotNil(state.photoErrorMessage)
        XCTAssertEqual(state.currentRecipeAssets, before)
        state.photoErrorMessage = nil

        // Photo limit (8) is enforced with a meaningful message.
        let photo = try XCTUnwrap(state.currentRecipeAssets.photos.first)
        var eight = RecipeAssets(recipeID: state.currentRecipe.id)
        for index in 1...RecipePackageConstants.maxPhotoCount {
            var copy = photo
            let id = String(format: "sample_%02d", index)
            copy.id = id
            copy.metadata.id = id
            copy.metadata.path = RecipePackageConstants.photoPath(for: id)
            eight.photos.append(copy)
        }
        state.recipeAssets[state.currentRecipe.id] = eight
        let asyncOK6 = await state.addSamplePhoto(from: firstURL)
        XCTAssertFalse(asyncOK6)
        XCTAssertEqual(state.photoErrorMessage, LF("editor.samplePhoto.maxReached", RecipePackageConstants.maxPhotoCount))
    }

    // MARK: - Save → export → load → save cycle

    func testSaveExportLoadSaveCyclePreservesConfigurationPhotosAndThumbnailChecksums() async throws {
        let directoryA = makeDirectory("CycleA")
        let stateA = makeState(directory: directoryA)
        stateA.requestNewRecipe()
        stateA.setRecipeName("Package Test Recipe")
        stateA.setParameter(.filmSimulation, to: .filmSimulation(.velvia))
        stateA.setParameter(.color, to: .color(4))
        stateA.setParameter(.highlight, to: .highlight(-2))
        let firstURL = sourceFile(try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 14), name: "a.jpg", in: directoryA)
        let secondURL = sourceFile(try TestImageFactory.png(width: 1600, height: 1200, seed: 15), name: "b.png", in: directoryA)
        let asyncOK7 = await stateA.addSamplePhoto(from: firstURL)
        XCTAssertTrue(asyncOK7)
        let asyncOK8 = await stateA.addSamplePhoto(from: secondURL)
        XCTAssertTrue(asyncOK8)
        await stateA.setCoverPhoto(id: "sample_02")
        XCTAssertTrue(stateA.save())

        let recipeA = stateA.currentRecipe
        let manifestA = try TestPackageToolbox.manifest(in: Data(contentsOf: stateA.packageService.managedPackageURL(for: recipeA.id)))
        let assetsA = stateA.currentRecipeAssets
        let thumbnailDataA = try Data(contentsOf: try XCTUnwrap(assetsA.thumbnail?.url))

        // Export a portable copy.
        let exportURL = directoryA.appendingPathComponent("Package Test Recipe.frecipe")
        XCTAssertTrue(stateA.exportPackage(to: exportURL))
        XCTAssertNil(stateA.packageErrorMessage)
        XCTAssertNil(stateA.packageNotice, "A normal package is under the size target")
        XCTAssertTrue(FileManager.default.fileExists(atPath: exportURL.path))
        XCTAssertEqual(try Data(contentsOf: exportURL), try Data(contentsOf: stateA.packageService.managedPackageURL(for: recipeA.id)))

        // "Another Mac": a fresh data directory with only the exported file.
        let directoryB = makeDirectory("CycleB")
        let stateB = makeState(directory: directoryB)
        let recipeCountBefore = stateB.recipes.count
        stateB.importRecipe(from: exportURL)
        XCTAssertNil(stateB.importErrorMessage)
        XCTAssertNil(stateB.packageNotice)
        XCTAssertEqual(stateB.recipes.count, recipeCountBefore + 1)
        XCTAssertEqual(stateB.screen, .editor)
        XCTAssertFalse(stateB.isDirty)

        let imported = stateB.currentRecipe
        XCTAssertNotEqual(imported.id, recipeA.id, "Imports get a fresh local recipe id")
        XCTAssertEqual(imported.name, "Package Test Recipe")
        XCTAssertEqual(imported.filmSimulation, .velvia)
        XCTAssertEqual(imported.parameters, recipeA.parameters)
        XCTAssertEqual(imported.cameraModel, recipeA.cameraModel)
        XCTAssertEqual(imported.coverPhotoID, "sample_02")
        XCTAssertNil(imported.referenceImageID)

        let assetsB = stateB.currentRecipeAssets
        XCTAssertEqual(assetsB.photoIDs, ["sample_01", "sample_02"])
        XCTAssertEqual(assetsB.thumbnail?.metadata.checksum, manifestA.thumbnail?.checksum)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(assetsB.thumbnail?.url)), thumbnailDataA)
        for (photoA, photoB) in zip(assetsA.photos, assetsB.photos) {
            XCTAssertEqual(photoB.metadata, photoA.metadata)
            XCTAssertEqual(try Data(contentsOf: photoB.storedURL), try Data(contentsOf: photoA.storedURL), "Embedded bytes are restored unchanged")
            XCTAssertNil(photoB.originalURL, "The package carries no dependency on the other Mac's original files")
            XCTAssertNotNil(photoB.previewURL, "The restored sample photo is previewable from managed storage")
        }
        let manifestB = try TestPackageToolbox.manifest(in: Data(contentsOf: stateB.packageService.managedPackageURL(for: imported.id)))
        XCTAssertEqual(manifestB.recipeID, imported.id.uuidString)
        XCTAssertEqual(manifestB.photos, manifestA.photos)
        XCTAssertEqual(manifestB.thumbnail, manifestA.thumbnail)
        XCTAssertNil(stateB.thumbnailChecksum(for: recipeA.id))

        // Save again on the second Mac: checksums and bytes stay identical.
        XCTAssertTrue(stateB.save())
        let manifestB2 = try TestPackageToolbox.manifest(in: Data(contentsOf: stateB.packageService.managedPackageURL(for: imported.id)))
        XCTAssertEqual(manifestB2.photos, manifestA.photos, "No recompression after load")
        XCTAssertEqual(manifestB2.thumbnail, manifestA.thumbnail, "No thumbnail regeneration after load")
        let reloadedB = try stateB.packageService.load(from: stateB.packageService.managedPackageURL(for: imported.id))
        XCTAssertEqual(reloadedB.photos.map(\.data), try assetsA.photos.map { try Data(contentsOf: $0.storedURL) })
        XCTAssertEqual(reloadedB.thumbnail?.data, thumbnailDataA)
        let storedB = stateB.packageService.managedPackageURL(for: imported.id)
        let storedBData = try Data(contentsOf: storedB)

        // Save → Load → Save: reload the app data directory and save again.
        stateB.flushPendingSaves()
        let stateB2 = makeState(directory: directoryB)
        let reopened = try XCTUnwrap(stateB2.recipes.first { $0.id == imported.id })
        stateB2.requestOpen(reopened)
        XCTAssertEqual(stateB2.currentRecipe.id, imported.id)
        XCTAssertEqual(stateB2.currentRecipeAssets.photoIDs, ["sample_01", "sample_02"], "Assets are restored from managed storage at launch")
        XCTAssertEqual(stateB2.currentRecipeAssets.thumbnail?.metadata.checksum, manifestA.thumbnail?.checksum)
        XCTAssertTrue(stateB2.save())
        let storedBAfter = try Data(contentsOf: storedB)
        let manifestB3 = try TestPackageToolbox.manifest(in: storedBAfter)
        XCTAssertEqual(manifestB3.photos, manifestA.photos, "Reloading and saving does not recompress photos")
        XCTAssertEqual(manifestB3.thumbnail, manifestA.thumbnail, "Reloading and saving does not regenerate the thumbnail")
        let payloadsBefore = try TestPackageToolbox.payloads(in: storedBData)
        let payloadsAfter = try TestPackageToolbox.payloads(in: storedBAfter)
        for path in ["thumbnail.jpg", "photos/sample_01.jpg", "photos/sample_02.jpg"] {
            XCTAssertEqual(payloadsAfter[path], payloadsBefore[path], "\(path) bytes stay identical across Save → Load → Save")
        }
        XCTAssertEqual(try TestPackageToolbox.recipeJSON(in: storedBAfter)["cover_photo_id"] as? String, "sample_02")
    }

    // MARK: - Recipe links

    func testImportedPackageAndDuplicatePreserveRecipeURL() throws {
        let sourceDir = makeDirectory("LinkSource")
        let targetDir = makeDirectory("LinkTarget")
        let service = TestPackageToolbox.makeService(root: sourceDir)
        var recipe = TestPackageToolbox.makeRecipe(name: "Linked Package Recipe")
        let sourceURL = URL(string: "https://fujixweekly.com/2020/05/27/my-fujifilm-x100v-kodachrome-64-film-simulation-recipe/")!
        recipe.recipeURL = sourceURL
        let saved = try service.save(recipe: recipe, assets: RecipeAssets(recipeID: recipe.id))

        let state = makeState(directory: targetDir)
        state.importRecipe(from: saved.packageURL)
        XCTAssertNil(state.importErrorMessage)
        XCTAssertEqual(state.currentRecipe.recipeURL, sourceURL)

        let copy = state.duplicate(state.currentRecipe)
        XCTAssertEqual(copy.recipeURL, sourceURL, "Duplicating a recipe keeps its source link")
        XCTAssertEqual(state.recipes.first(where: { $0.id == copy.id })?.recipeURL, sourceURL)
    }

    func testLegacyJSONImportPreservesRecipeURLAndAllowsMissingURL() throws {
        let directory = makeDirectory()
        let state = makeState(directory: directory)
        let sourceURL = "https://fujixweekly.com/2020/05/27/my-fujifilm-x100v-kodachrome-64-film-simulation-recipe/"

        let linkedJSON = """
        {
          "name": "Legacy Linked Recipe",
          "filmSimulation": "Classic Chrome",
          "recipe_url": "\(sourceURL)"
        }
        """
        let linkedFile = sourceFile(Data(linkedJSON.utf8), name: "linked.json", in: directory)
        state.importRecipe(from: linkedFile)
        XCTAssertNil(state.importErrorMessage)
        XCTAssertEqual(state.currentRecipe.name, "Legacy Linked Recipe")
        XCTAssertEqual(state.currentRecipe.recipeURL?.absoluteString, sourceURL)
        XCTAssertEqual(state.recipes.first(where: { $0.name == "Legacy Linked Recipe" })?.recipeURL?.absoluteString, sourceURL)

        let plainJSON = """
        {
          "name": "Legacy Plain Recipe",
          "filmSimulation": "Velvia / Vivid"
        }
        """
        let plainFile = sourceFile(Data(plainJSON.utf8), name: "plain.json", in: directory)
        state.importRecipe(from: plainFile)
        XCTAssertNil(state.importErrorMessage)
        XCTAssertEqual(state.currentRecipe.name, "Legacy Plain Recipe")
        XCTAssertNil(state.currentRecipe.recipeURL)
        XCTAssertEqual(state.recipes.first(where: { $0.name == "Legacy Plain Recipe" })?.recipeURL, nil)
    }

    // MARK: - Legacy reference image adoption

    func testLegacyReferenceImageIsAdoptedAsFirstSamplePhotoOnSave() throws {
        let directory = makeDirectory()
        let state = makeState(directory: directory)
        state.requestNewRecipe()
        let photoData = try TestImageFactory.jpeg(width: 1600, height: 1200, seed: 21)
        let source = sourceFile(photoData, name: "legacy.png", in: directory)

        XCTAssertTrue(state.setReferenceImage(from: source))
        let legacyID = try XCTUnwrap(state.currentRecipe.referenceImageID)
        XCTAssertNotNil(state.currentReferenceImageURL)

        XCTAssertTrue(state.save())
        let recipe = state.currentRecipe
        XCTAssertEqual(recipe.referenceImageID, legacyID, "The legacy reference field is preserved")
        XCTAssertEqual(recipe.coverPhotoID, "sample_01")
        let assets = state.currentRecipeAssets
        XCTAssertEqual(assets.photos.map(\.id), ["sample_01"])
        XCTAssertEqual(assets.photos.first?.metadata.sourceChecksum, ChecksumService.checksum(photoData))
        XCTAssertNotNil(assets.thumbnail)

        let packageURL = state.packageService.managedPackageURL(for: recipe.id)
        let entryPaths = Set(try TestPackageToolbox.entries(in: Data(contentsOf: packageURL)).map(\.path))
        XCTAssertEqual(entryPaths, ["manifest.json", "recipe.json", "thumbnail.jpg", "photos/sample_01.jpg"])
        let loaded = try state.packageService.load(from: packageURL)
        XCTAssertEqual(loaded.recipe.coverPhotoID, "sample_01")
        XCTAssertEqual(loaded.photos.count, 1)
        XCTAssertNotNil(loaded.thumbnail)

        // A later save reuses the adopted photo without recompressing.
        let manifestBefore = try TestPackageToolbox.manifest(in: Data(contentsOf: packageURL))
        XCTAssertTrue(state.save())
        let manifestAfter = try TestPackageToolbox.manifest(in: Data(contentsOf: packageURL))
        XCTAssertEqual(manifestAfter.photos, manifestBefore.photos)
        XCTAssertEqual(manifestAfter.thumbnail, manifestBefore.thumbnail)
    }

    // MARK: - Duplicate / delete

    func testDuplicateAndDeleteMaintainManagedPackagesWithoutRecompression() async throws {
        let directory = makeDirectory()
        let state = makeState(directory: directory)
        state.requestNewRecipe()
        state.setRecipeName("Original Look")
        let photoURL = sourceFile(try TestImageFactory.jpeg(width: 2000, height: 1500, seed: 22), name: "p.jpg", in: directory)
        let asyncOK9 = await state.addSamplePhoto(from: photoURL)
        XCTAssertTrue(asyncOK9)
        XCTAssertTrue(state.save())

        let original = state.currentRecipe
        let originalManifest = try TestPackageToolbox.manifest(in: Data(contentsOf: state.packageService.managedPackageURL(for: original.id)))
        let copy = state.duplicate(original)
        XCTAssertEqual(copy.name, "Original Look (copy)")
        XCTAssertEqual(copy.coverPhotoID, "sample_01")
        let copyAssets = try XCTUnwrap(state.recipeAssets[copy.id])
        XCTAssertEqual(copyAssets.photoIDs, ["sample_01"])
        XCTAssertEqual(copyAssets.thumbnail?.metadata.checksum, originalManifest.thumbnail?.checksum, "Duplicating reuses thumbnail bytes")
        XCTAssertEqual(copyAssets.photos.first?.metadata.checksum, originalManifest.photos.first?.checksum, "Duplicating reuses optimized photo bytes")
        XCTAssertNotEqual(copyAssets.photo(id: "sample_01")?.storedURL, state.recipeAssets[original.id]?.photo(id: "sample_01")?.storedURL)
        let copyPackage = state.packageService.managedPackageURL(for: copy.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copyPackage.path))
        let copyLoaded = try state.packageService.load(from: copyPackage)
        XCTAssertEqual(copyLoaded.recipe.id, copy.id)
        XCTAssertEqual(copyLoaded.manifest.photos, originalManifest.photos)
        XCTAssertEqual(copyLoaded.manifest.thumbnail, originalManifest.thumbnail)
        let originalPackageAfterDuplicate = try state.packageService.load(from: state.packageService.managedPackageURL(for: original.id))
        XCTAssertEqual(originalPackageAfterDuplicate.manifest.photos, originalManifest.photos)
        XCTAssertEqual(originalPackageAfterDuplicate.manifest.thumbnail, originalManifest.thumbnail)
        XCTAssertEqual(state.recipeAssets[original.id]?.photos.first?.metadata, originalManifest.photos.first)

        // Deleting the copy removes its managed assets and package only.
        state.delete(copy)
        XCTAssertNil(state.recipeAssets[copy.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: copyPackage.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: state.packageService.assetsDirectory(for: copy.id).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: state.packageService.managedPackageURL(for: original.id).path))
        XCTAssertNotNil(state.recipeAssets[original.id])

        // Deleting the current recipe removes its package and resets the editor.
        state.delete(original)
        XCTAssertNil(state.recipeAssets[original.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: state.packageService.managedPackageURL(for: original.id).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: state.packageService.assetsDirectory(for: original.id).path))
        XCTAssertNotEqual(state.currentRecipe.id, original.id)
        XCTAssertNil(state.currentRecipe.coverPhotoID)
    }

    // MARK: - Notices and errors

    func testPackageSizeNoticeAndFailureMessagesAreSurfacedToTheUI() async throws {
        let directory = makeDirectory()
        var tinyCompression = ImageCompressionConfiguration.standard
        tinyCompression.targetPackageBytes = 25_000
        let state = makeState(directory: directory, compression: tinyCompression)
        state.requestNewRecipe()
        let noisy = try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 31, noisy: true)
        let noisyURL = sourceFile(noisy, name: "noisy.jpg", in: directory)
        let asyncOK10 = await state.addSamplePhoto(from: noisyURL)
        XCTAssertTrue(asyncOK10)
        let importedQuality = try XCTUnwrap(state.currentRecipeAssets.photos.first?.metadata.compression.quality)
        XCTAssertEqual(importedQuality, 0.85, accuracy: 0.0001, "Quality is not silently degraded below the initial setting")

        XCTAssertTrue(state.save())
        let notice = try XCTUnwrap(state.packageNotice, "A package above the size target informs the user")
        XCTAssertEqual(notice.title, L("package.notice.title"))
        XCTAssertTrue(notice.message.contains("1 MB"))
        XCTAssertTrue(notice.message.contains(state.currentRecipe.name), "The notice names the recipe: \(notice.message)")
        state.packageNotice = nil

        // Failed export surfaces a save error and leaves no partial file.
        let directoryDestination = directory.appendingPathComponent("not-a-file.frecipe", isDirectory: true)
        try FileManager.default.createDirectory(at: directoryDestination, withIntermediateDirectories: true)
        XCTAssertFalse(state.exportPackage(to: directoryDestination))
        XCTAssertNotNil(state.packageErrorMessage)
        state.packageErrorMessage = nil

        // Importing invalid or unsupported packages reports meaningful errors.
        let countBefore = state.recipes.count
        let garbageURL = sourceFile(Data("garbage bytes".utf8), name: "Broken.frecipe", in: directory)
        state.importRecipe(from: garbageURL)
        XCTAssertNotNil(state.importErrorMessage)
        XCTAssertEqual(state.recipes.count, countBefore)
        state.importErrorMessage = nil

        let service = state.packageService
        let goodPackageURL = service.managedPackageURL(for: state.currentRecipe.id)
        let goodPackage = try Data(contentsOf: goodPackageURL)
        let futurePackage = try TestPackageToolbox.rebuild(goodPackage) { payloads in
            var manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(payloads["manifest.json"])) as? [String: Any])
            manifest["schema_version"] = 99
            payloads["manifest.json"] = try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])
        }
        let futureURL = directory.appendingPathComponent("Future.frecipe")
        try futurePackage.write(to: futureURL)
        state.importRecipe(from: futureURL)
        XCTAssertTrue(state.importErrorMessage?.contains("99") ?? false, "Message should name the unsupported version: \(state.importErrorMessage ?? "nil")")
        XCTAssertEqual(state.recipes.count, countBefore)
        state.importErrorMessage = nil

        // A package with a missing photo loads with a warning notice and the
        // remaining assets intact.
        let degraded = try TestPackageToolbox.rebuild(goodPackage) { payloads in
            payloads.removeValue(forKey: "photos/sample_01.jpg")
        }
        let degradedURL = directory.appendingPathComponent("Degraded.frecipe")
        try degraded.write(to: degradedURL)
        state.importRecipe(from: degradedURL)
        XCTAssertNil(state.importErrorMessage)
        XCTAssertEqual(state.recipes.count, countBefore + 1)
        XCTAssertEqual(state.currentRecipe.name, "Untitled (imported)", "Name collision with an existing recipe gets a suffix")
        XCTAssertEqual(state.currentRecipeAssets.photos.count, 0)
        XCTAssertNil(state.currentRecipe.coverPhotoID)
        let loadedNotice = try XCTUnwrap(state.packageNotice, "Skipped assets are reported")
        XCTAssertEqual(loadedNotice.title, L("package.notice.loadedWithWarningsTitle"))
        XCTAssertTrue(loadedNotice.message.contains("sample_01"))
    }

    // MARK: - Export

    func testExportNewRecipeWithNoPhotosSucceeds() throws {
        let directory = makeDirectory("ExportNew")
        let state = makeState(directory: directory)
        state.requestNewRecipe()
        let destination = directory.appendingPathComponent("Untitled.frecipe")
        XCTAssertTrue(state.exportPackage(to: destination), "Export error: \(state.packageErrorMessage ?? "nil")")
        XCTAssertNil(state.packageErrorMessage)
        XCTAssertTrue(FileManager.default.fileExists(atPath: destination.path))
        let loaded = try state.packageService.load(from: destination)
        XCTAssertEqual(loaded.recipe.name, "Untitled")
        XCTAssertEqual(loaded.recipe.filmSimulation, .provia)
        XCTAssertEqual(loaded.recipe.parameters, RecipeParameters())
    }

    func testExportExistingDefaultRecipeSucceeds() throws {
        let directory = makeDirectory("ExportDefault")
        let state = makeState(directory: directory)
        let destination = directory.appendingPathComponent("Classic Cuban Negative.frecipe")
        XCTAssertTrue(state.exportPackage(to: destination), "Export error: \(state.packageErrorMessage ?? "nil")")
        XCTAssertNil(state.packageErrorMessage)
        XCTAssertTrue(FileManager.default.fileExists(atPath: destination.path))
    }
}
