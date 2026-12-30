import XCTest
@testable import FujiRecipeStudio

/// RecipePackageService save/load, portability, thumbnail and compression
/// lifecycle tests (sections 12.1, 12.3, 12.4 and 12.5).
final class RecipePackageServiceTests: XCTestCase {

    private var workspaces: [TestWorkspace] = []

    override func tearDown() {
        for workspace in workspaces { workspace.cleanup() }
        workspaces = []
        super.tearDown()
    }

    private func makeWorkspace() -> TestWorkspace {
        let workspace = TestWorkspace("PackageService")
        workspaces.append(workspace)
        return workspace
    }

    /// Adds `count` photos (landscape JPEG, PNG, portrait JPEG, small JPEG)
    /// to a fresh asset set.
    private func makeAssets(
        recipe: Recipe,
        count: Int,
        service: RecipePackageService
    ) throws -> (assets: RecipeAssets, images: [Data]) {
        let images: [Data] = try {
            var list: [Data] = []
            if count > 0 { list.append(try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 11)) }
            if count > 1 { list.append(try TestImageFactory.png(width: 1600, height: 1200, seed: 12)) }
            if count > 2 { list.append(try TestImageFactory.jpeg(width: 1200, height: 2000, seed: 13)) }
            if count > 3 { list.append(try TestImageFactory.jpeg(width: 800, height: 600, seed: 14)) }
            return list
        }()
        var assets = RecipeAssets(recipeID: recipe.id)
        for (index, image) in images.enumerated() {
            let ext = index == 1 ? "png" : "jpg"
            assets = try TestPackageToolbox.addPhoto(image, fileExtension: ext, to: assets, service: service).assets
        }
        return (assets, images)
    }

    private func bytes(of url: URL) throws -> Data {
        try Data(contentsOf: url)
    }

    // MARK: - 12.1 Package functionality

    func testSaveAndLoadRecipeWithNoPhotosUsesPlaceholderThumbnail() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe()

        let result = try service.save(recipe: recipe, assets: RecipeAssets(recipeID: recipe.id))

        XCTAssertEqual(result.thumbnailOutcome, .placeholder)
        XCTAssertTrue(result.compressedPhotoIDs.isEmpty)
        XCTAssertTrue(result.reusedPhotoIDs.isEmpty)
        XCTAssertFalse(result.exceedsTargetSize)
        XCTAssertEqual(result.manifest.photos, [])
        XCTAssertNil(result.manifest.thumbnail)
        XCTAssertNil(result.recipe.coverPhotoID)
        XCTAssertEqual(result.packageURL, service.managedPackageURL(for: recipe.id))
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.packageURL.path))

        let packageData = try bytes(of: result.packageURL)
        let entries = try TestPackageToolbox.entries(in: packageData)
        XCTAssertEqual(entries.map(\.path), ["manifest.json", "recipe.json"])
        XCTAssertEqual(result.packageSizeBytes, packageData.count)

        let manifest = try TestPackageToolbox.manifest(in: packageData)
        XCTAssertEqual(manifest.format, "frecipe")
        XCTAssertEqual(manifest.schemaVersion, 1)
        XCTAssertEqual(manifest.applicationVersion, "1.0.0")
        XCTAssertEqual(manifest.recipeID, recipe.id.uuidString)

        let recipeObject = try TestPackageToolbox.recipeJSON(in: packageData)
        XCTAssertTrue(recipeObject["cover_photo_id"] is NSNull, "No photos means cover_photo_id is null")
        XCTAssertEqual(recipeObject["name"] as? String, recipe.name)

        let loaded = try service.load(from: result.packageURL)
        XCTAssertEqual(loaded.recipe, result.recipe)
        XCTAssertNil(loaded.recipe.coverPhotoID)
        XCTAssertNil(loaded.coverPhotoID)
        XCTAssertTrue(loaded.photos.isEmpty)
        XCTAssertNil(loaded.thumbnail)
        XCTAssertTrue(loaded.warnings.isEmpty)
        XCTAssertEqual(loaded.schemaVersion, 1)
    }

    func testSaveAndLoadRecipePreservesOptionalRecipeURL() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        var recipe = TestPackageToolbox.makeRecipe(name: "Linked Recipe")
        let sourceURL = URL(string: "https://fujixweekly.com/2024/10/31/fujifilm-negative-fujifilm-x-t5-x-trans-v-film-simulation-recipe/")!
        recipe.recipeURL = sourceURL

        let result = try service.save(recipe: recipe, assets: RecipeAssets(recipeID: recipe.id))
        let packageData = try bytes(of: result.packageURL)
        let recipeObject = try TestPackageToolbox.recipeJSON(in: packageData)
        XCTAssertEqual(recipeObject["recipe_url"] as? String, sourceURL.absoluteString)

        let loaded = try service.load(from: result.packageURL)
        XCTAssertEqual(loaded.recipe.recipeURL, sourceURL)
        XCTAssertEqual(loaded.recipe, result.recipe)

        // A recipe without a link omits recipe_url and still loads cleanly.
        let plain = TestPackageToolbox.makeRecipe(name: "Plain Recipe")
        let plainResult = try service.save(recipe: plain, assets: RecipeAssets(recipeID: plain.id))
        let plainObject = try TestPackageToolbox.recipeJSON(in: try bytes(of: plainResult.packageURL))
        XCTAssertNil(plainObject["recipe_url"])
        XCTAssertNil(try service.load(from: plainResult.packageURL).recipe.recipeURL)
    }

    func testSaveAndLoadRecipePreservesColorTemperatureKelvin() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        var recipe = TestPackageToolbox.makeRecipe()
        recipe.parameters.whiteBalance = .colorTemperature
        recipe.parameters.whiteBalanceKelvin = 5600

        let result = try service.save(recipe: recipe, assets: RecipeAssets(recipeID: recipe.id))
        let packageData = try bytes(of: result.packageURL)
        let recipeObject = try TestPackageToolbox.recipeJSON(in: packageData)
        let parameters = try XCTUnwrap(recipeObject["parameters"] as? [String: Any])
        XCTAssertEqual(parameters["whiteBalance"] as? String, "Color Temperature")
        XCTAssertEqual(parameters["whiteBalanceKelvin"] as? Int, 5600)

        let loaded = try service.load(from: result.packageURL)
        XCTAssertEqual(loaded.recipe.parameters.whiteBalance, .colorTemperature)
        XCTAssertEqual(loaded.recipe.parameters.whiteBalanceKelvin, 5600)
        XCTAssertEqual(loaded.recipe.parameters, recipe.parameters)
    }

    func testSaveAndLoadRecipeWithOnePhotoRestoresConfigurationPhotoAndThumbnail() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe()
        let photoData = try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 21)

        let added = try TestPackageToolbox.addPhoto(photoData, to: RecipeAssets(recipeID: recipe.id), service: service)
        let photo = added.photo
        XCTAssertEqual(photo.id, "sample_01")
        XCTAssertEqual(photo.metadata.original, ImageDimensions(width: 2400, height: 1600))
        XCTAssertEqual(photo.metadata.stored, ImageDimensions(width: 1920, height: 1280))
        XCTAssertEqual(photo.metadata.compression.quality, 0.85, accuracy: 0.0001)
        XCTAssertEqual(photo.metadata.compression.algorithm, "jpeg")
        XCTAssertEqual(photo.metadata.compression.version, 1)
        XCTAssertEqual(photo.metadata.checksum, ChecksumService.checksum(try bytes(of: photo.storedURL)))
        XCTAssertEqual(photo.metadata.sourceChecksum, ChecksumService.checksum(photoData))
        XCTAssertEqual(try bytes(of: photo.originalURL!), photoData, "The original copy is untouched source bytes")

        // Generating the thumbnail when the first photo arrives stores it in
        // managed storage without touching the photo assets.
        var assets = try service.refreshAssetsAfterCoverChange(assets: added.assets, coverPhotoID: nil)
        XCTAssertNotNil(assets.thumbnail)
        XCTAssertEqual(assets.thumbnail?.metadata.sourcePhotoID, "sample_01")

        var recipeWithPhoto = recipe
        recipeWithPhoto.coverPhotoID = "sample_01"
        let result = try service.save(recipe: recipeWithPhoto, assets: assets)
        XCTAssertEqual(result.recipe.coverPhotoID, "sample_01")
        XCTAssertTrue(result.compressedPhotoIDs.isEmpty)
        XCTAssertEqual(result.reusedPhotoIDs, ["sample_01"])
        XCTAssertEqual(result.thumbnailOutcome, .reused(checksum: try XCTUnwrap(assets.thumbnail?.metadata.checksum)))
        XCTAssertFalse(result.exceedsTargetSize)
        XCTAssertTrue(result.droppedPhotoIDs.isEmpty)

        let packageData = try bytes(of: result.packageURL)
        let entries = try TestPackageToolbox.entries(in: packageData)
        XCTAssertEqual(Set(entries.map(\.path)), ["manifest.json", "recipe.json", "thumbnail.jpg", "photos/sample_01.jpg"])
        XCTAssertTrue(entries.first(where: { $0.path == "photos/sample_01.jpg" })?.data == (try bytes(of: photo.storedURL)))

        let manifest = try TestPackageToolbox.manifest(in: packageData)
        XCTAssertEqual(manifest.photos.count, 1)
        let photoMeta = manifest.photos[0]
        XCTAssertEqual(photoMeta.id, "sample_01")
        XCTAssertEqual(photoMeta.path, "photos/sample_01.jpg")
        XCTAssertEqual(photoMeta.format, "jpeg")
        XCTAssertEqual(photoMeta.original, ImageDimensions(width: 2400, height: 1600))
        XCTAssertEqual(photoMeta.stored, ImageDimensions(width: 1920, height: 1280))
        XCTAssertEqual(photoMeta.checksum, photo.metadata.checksum)
        XCTAssertEqual(photoMeta.sourceChecksum, photo.metadata.sourceChecksum)
        XCTAssertEqual(photoMeta.compression.isCompressed, true)

        let thumbnailMeta = try XCTUnwrap(manifest.thumbnail)
        XCTAssertEqual(thumbnailMeta.path, "thumbnail.jpg")
        XCTAssertEqual(thumbnailMeta.format, "jpeg")
        XCTAssertEqual(thumbnailMeta.compression.algorithm, "jpeg")
        XCTAssertEqual(thumbnailMeta.compression.version, 1)
        XCTAssertEqual(thumbnailMeta.compression.quality, 0.80, accuracy: 0.0001)
        XCTAssertEqual(thumbnailMeta.original, ImageDimensions(width: 2400, height: 1600))
        XCTAssertEqual(thumbnailMeta.stored, ImageDimensions(width: 640, height: 427))
        XCTAssertEqual(thumbnailMeta.sourcePhotoID, "sample_01")
        XCTAssertEqual(thumbnailMeta.sourceChecksum, photoMeta.checksum)
        let thumbnailData = try XCTUnwrap(entries.first(where: { $0.path == "thumbnail.jpg" })?.data)
        XCTAssertEqual(thumbnailMeta.checksum, ChecksumService.checksum(thumbnailData))
        XCTAssertEqual(thumbnailData, try bytes(of: service.workingThumbnailURL(for: recipe.id)))

        let recipeObject = try TestPackageToolbox.recipeJSON(in: packageData)
        XCTAssertEqual(recipeObject["cover_photo_id"] as? String, "sample_01")

        // The package does not reference any machine-specific path.
        let payloads = try TestPackageToolbox.payloads(in: packageData)
        let manifestText = String(decoding: try XCTUnwrap(payloads["manifest.json"]), as: UTF8.self)
        let recipeText = String(decoding: try XCTUnwrap(payloads["recipe.json"]), as: UTF8.self)
        for text in [manifestText, recipeText] {
            XCTAssertFalse(text.contains(workspace.root.path))
            XCTAssertFalse(text.contains("originals"))
            XCTAssertFalse(text.contains("RecipeAssets"))
        }

        // Loading restores configuration, the photo bytes and the thumbnail.
        let loaded = try service.load(from: result.packageURL)
        XCTAssertEqual(loaded.recipe, recipeWithPhoto)
        XCTAssertEqual(loaded.recipe.filmSimulation, .classicChrome)
        XCTAssertEqual(loaded.recipe.parameters.highlight, -1.5)
        XCTAssertEqual(loaded.recipe.parameters.grainRoughness, .strong)
        XCTAssertEqual(loaded.recipe.cameraModel, .xt5)
        XCTAssertEqual(loaded.photos.count, 1)
        XCTAssertEqual(loaded.photos[0].data, try bytes(of: photo.storedURL))
        XCTAssertEqual(loaded.thumbnail?.data, thumbnailData)
        XCTAssertEqual(loaded.thumbnail?.wasRegenerated, false)
        XCTAssertEqual(loaded.coverPhotoID, "sample_01")
        XCTAssertTrue(loaded.warnings.isEmpty)
        XCTAssertEqual(loaded.manifest, result.manifest)
    }

    func testSaveAndLoadRecipeWithMultiplePhotosResolvesCoverByPriority() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe()
        let (baseAssets, _) = try makeAssets(recipe: recipe, count: 3, service: service)
        XCTAssertEqual(baseAssets.photoIDs, ["sample_01", "sample_02", "sample_03"])
        XCTAssertEqual(baseAssets.photo(id: "sample_01")?.metadata.stored, ImageDimensions(width: 1920, height: 1280))
        XCTAssertEqual(baseAssets.photo(id: "sample_02")?.metadata.stored, ImageDimensions(width: 1600, height: 1200))
        XCTAssertEqual(baseAssets.photo(id: "sample_03")?.metadata.stored, ImageDimensions(width: 1152, height: 1920))

        // No explicit cover → first sample photo is used.
        let assets = try service.refreshAssetsAfterCoverChange(assets: baseAssets, coverPhotoID: nil)
        XCTAssertEqual(assets.thumbnail?.metadata.sourcePhotoID, "sample_01")
        let first = try service.save(recipe: recipe, assets: assets)
        XCTAssertEqual(first.recipe.coverPhotoID, "sample_01")
        XCTAssertEqual(first.manifest.photos.map(\.id), ["sample_01", "sample_02", "sample_03"])
        XCTAssertEqual(first.thumbnailOutcome, .reused(checksum: try XCTUnwrap(assets.thumbnail?.metadata.checksum)))

        let loadedFirst = try service.load(from: first.packageURL)
        XCTAssertEqual(loadedFirst.photos.map(\.metadata.id), ["sample_01", "sample_02", "sample_03"])
        XCTAssertEqual(loadedFirst.recipe.coverPhotoID, "sample_01")
        XCTAssertEqual(loadedFirst.recipe, first.recipe)
        XCTAssertEqual(loadedFirst.thumbnail?.metadata.sourcePhotoID, "sample_01")
        XCTAssertEqual(loadedFirst.thumbnail?.metadata.stored, ImageDimensions(width: 640, height: 427))

        // Explicit cover takes priority over the first photo.
        var explicit = recipe
        explicit.coverPhotoID = "sample_03"
        let refreshed = try service.refreshAssetsAfterCoverChange(assets: first.assets, coverPhotoID: "sample_03")
        XCTAssertEqual(refreshed.thumbnail?.metadata.sourcePhotoID, "sample_03")
        XCTAssertEqual(refreshed.thumbnail?.metadata.stored, ImageDimensions(width: 288, height: 480), "1200×2000 source fits into 640×480 as 288×480")
        XCTAssertNotEqual(refreshed.thumbnail?.metadata.checksum, first.manifest.thumbnail?.checksum)
        let second = try service.save(recipe: explicit, assets: refreshed)
        XCTAssertEqual(second.recipe.coverPhotoID, "sample_03")
        XCTAssertEqual(second.manifest.photos, first.manifest.photos, "Photos are untouched when only the cover changes")
        XCTAssertEqual(second.manifest.thumbnail?.sourcePhotoID, "sample_03")
        XCTAssertTrue(second.compressedPhotoIDs.isEmpty)
        XCTAssertEqual(Set(second.reusedPhotoIDs), ["sample_01", "sample_02", "sample_03"])

        let loadedExplicit = try service.load(from: second.packageURL)
        XCTAssertEqual(loadedExplicit.recipe.coverPhotoID, "sample_03")
        XCTAssertEqual(loadedExplicit.thumbnail?.metadata.sourcePhotoID, "sample_03")
        XCTAssertEqual(loadedExplicit.thumbnail?.data, refreshed.thumbnail.map { try? bytes(of: $0.url) } ?? nil)
        XCTAssertEqual(loadedExplicit.thumbnail?.wasRegenerated, false)
        XCTAssertEqual(loadedExplicit.photos.map(\.data), try baseAssets.photos.map { try bytes(of: $0.storedURL) })

        // A cover id that references no photo falls back to the first photo.
        var dangling = recipe
        dangling.coverPhotoID = "sample_99"
        let fallback = try service.save(recipe: dangling, assets: refreshed)
        XCTAssertEqual(fallback.recipe.coverPhotoID, "sample_01")
        XCTAssertEqual(fallback.manifest.thumbnail?.sourcePhotoID, "sample_01")
    }

    func testPackageTransfersToAnotherMacWithoutOriginalPathsOrFiles() throws {
        let workspaceA = makeWorkspace()
        let serviceA = TestPackageToolbox.makeService(root: workspaceA.root)
        let recipe = TestPackageToolbox.makeRecipe()
        let (baseAssets, imageData) = try makeAssets(recipe: recipe, count: 2, service: serviceA)
        // Stand-in "source files on the first machine".
        let sourceA = workspaceA.write(imageData[0], to: "source-a.jpg")
        let sourceB = workspaceA.write(imageData[1], to: "source-b.png")

        var withCover = recipe
        withCover.coverPhotoID = "sample_02"
        let refreshed = try serviceA.refreshAssetsAfterCoverChange(assets: baseAssets, coverPhotoID: "sample_02")
        let savedA = try serviceA.save(recipe: withCover, assets: refreshed)
        let packageDataA = try bytes(of: savedA.packageURL)
        let loadedA = try serviceA.load(from: savedA.packageURL)

        // Simulate the file being copied to a different Mac: delete the whole
        // first workspace and its source files, keep only the .frecipe bytes.
        workspaceA.cleanup()
        XCTAssertFalse(FileManager.default.fileExists(atPath: sourceA.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: sourceB.path))

        let workspaceB = makeWorkspace()
        let serviceB = TestPackageToolbox.makeService(root: workspaceB.root)
        let transferred = workspaceB.write(packageDataA, to: "Transferred.frecipe")
        let loadedB = try serviceB.load(from: transferred)
        XCTAssertEqual(loadedB.recipe, loadedA.recipe)
        XCTAssertEqual(loadedB.manifest, loadedA.manifest)
        XCTAssertEqual(loadedB.photos, loadedA.photos)
        XCTAssertEqual(loadedB.thumbnail, loadedA.thumbnail)
        XCTAssertEqual(loadedB.coverPhotoID, "sample_02")
        XCTAssertTrue(loadedB.warnings.isEmpty)

        // Install the loaded package under a new recipe id and save again on
        // the "other Mac": nothing is recompressed, the thumbnail is reused.
        let newID = UUID()
        let installed = try serviceB.installLoadedPackage(loadedB, for: newID)
        XCTAssertEqual(installed.recipeID, newID)
        XCTAssertEqual(installed.photos.count, 2)
        XCTAssertTrue(installed.photos.allSatisfy { $0.originalURL == nil })
        for photo in installed.photos {
            XCTAssertTrue(FileManager.default.fileExists(atPath: photo.storedURL.path))
        }
        XCTAssertNotNil(installed.thumbnail)
        XCTAssertTrue(FileManager.default.fileExists(atPath: serviceB.workingManifestURL(for: newID).path))

        var recipeB = loadedB.recipe
        recipeB.id = newID
        let savedB = try serviceB.save(recipe: recipeB, assets: installed)
        XCTAssertTrue(savedB.compressedPhotoIDs.isEmpty, "Embedded photos must never be recompressed after loading")
        XCTAssertEqual(savedB.reusedPhotoIDs, ["sample_01", "sample_02"])
        XCTAssertEqual(savedB.thumbnailOutcome, .reused(checksum: try XCTUnwrap(savedA.manifest.thumbnail?.checksum)))
        XCTAssertEqual(savedB.manifest.recipeID, newID.uuidString)
        XCTAssertEqual(savedB.manifest.photos, savedA.manifest.photos)
        XCTAssertEqual(savedB.manifest.thumbnail, savedA.manifest.thumbnail)

        let reloadedB = try serviceB.load(from: savedB.packageURL)
        XCTAssertEqual(reloadedB.photos.map(\.data), loadedA.photos.map(\.data))
        XCTAssertEqual(reloadedB.thumbnail?.data, loadedA.thumbnail?.data)
        XCTAssertEqual(reloadedB.recipe.coverPhotoID, "sample_02")
        XCTAssertEqual(reloadedB.recipe.parameters, recipe.parameters)
        XCTAssertEqual(reloadedB.recipe.name, recipe.name)
    }

    // MARK: - 12.4 Compression lifecycle

    func testRepeatedSaveLoadSaveDoesNotRecompressOrRegenerate() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe()
        let (baseAssets, _) = try makeAssets(recipe: recipe, count: 2, service: service)
        let refreshed = try service.refreshAssetsAfterCoverChange(assets: baseAssets, coverPhotoID: "sample_01")

        // First save: photos were optimized at import; the thumbnail was
        // generated when the cover photo was selected.
        let save1 = try service.save(recipe: recipe, assets: refreshed)
        XCTAssertTrue(save1.compressedPhotoIDs.isEmpty)
        XCTAssertEqual(save1.reusedPhotoIDs, ["sample_01", "sample_02"])
        XCTAssertEqual(save1.thumbnailOutcome, .reused(checksum: try XCTUnwrap(refreshed.thumbnail?.metadata.checksum)))
        let package1 = try bytes(of: save1.packageURL)
        let manifest1 = save1.manifest
        let thumbnailData1 = try bytes(of: service.workingThumbnailURL(for: recipe.id))

        // Save again: byte-identical package, no processing at all.
        let save2 = try service.save(recipe: recipe, assets: save1.assets)
        XCTAssertTrue(save2.compressedPhotoIDs.isEmpty)
        XCTAssertEqual(save2.reusedPhotoIDs, ["sample_01", "sample_02"])
        XCTAssertTrue(save2.thumbnailOutcome.wasReused)
        XCTAssertEqual(try bytes(of: save2.packageURL), package1, "Repeated saves of an unchanged recipe are byte identical")

        // Load the package in a brand-new workspace (no originals) and save.
        let workspaceB = makeWorkspace()
        let serviceB = TestPackageToolbox.makeService(root: workspaceB.root)
        let loaded = try serviceB.load(data: package1)
        XCTAssertEqual(loaded.manifest.photos, manifest1.photos)
        XCTAssertEqual(loaded.thumbnail?.data, thumbnailData1)
        XCTAssertEqual(loaded.thumbnail?.wasRegenerated, false)
        let newID = UUID()
        let installed = try serviceB.installLoadedPackage(loaded, for: newID)
        var recipeB = loaded.recipe
        recipeB.id = newID
        let saveB1 = try serviceB.save(recipe: recipeB, assets: installed)
        XCTAssertTrue(saveB1.compressedPhotoIDs.isEmpty)
        XCTAssertEqual(saveB1.reusedPhotoIDs, ["sample_01", "sample_02"])
        XCTAssertEqual(saveB1.thumbnailOutcome, .reused(checksum: try XCTUnwrap(manifest1.thumbnail?.checksum)))
        XCTAssertEqual(saveB1.manifest.photos, manifest1.photos, "Photo metadata and checksums are unchanged")
        XCTAssertEqual(saveB1.manifest.thumbnail, manifest1.thumbnail, "Thumbnail metadata and checksum are unchanged")
        let loadedB1 = try serviceB.load(from: saveB1.packageURL)
        XCTAssertEqual(loadedB1.photos.map(\.data), loaded.photos.map(\.data), "Optimized photo bytes are preserved exactly")
        XCTAssertEqual(loadedB1.thumbnail?.data, loaded.thumbnail?.data, "Thumbnail bytes are preserved exactly")

        // Save → Load → Save once more in workspace B.
        let packageB1 = try bytes(of: saveB1.packageURL)
        let saveB2 = try serviceB.save(recipe: recipeB, assets: saveB1.assets)
        XCTAssertTrue(saveB2.compressedPhotoIDs.isEmpty)
        XCTAssertTrue(saveB2.thumbnailOutcome.wasReused)
        XCTAssertEqual(try bytes(of: saveB2.packageURL), packageB1)
        let loadedB2 = try serviceB.load(from: saveB2.packageURL)
        XCTAssertEqual(loadedB2.manifest.photos, manifest1.photos)
        XCTAssertEqual(loadedB2.manifest.thumbnail, manifest1.thumbnail)
        XCTAssertEqual(loadedB2.photos.map(\.data), loaded.photos.map(\.data))
        XCTAssertEqual(loadedB2.recipe, recipeB)
    }

    func testReplacingOnePhotoCompressesOnlyThatPhotoAndKeepsThumbnailBytes() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe()
        let (baseAssets, _) = try makeAssets(recipe: recipe, count: 2, service: service)
        let refreshed = try service.refreshAssetsAfterCoverChange(assets: baseAssets, coverPhotoID: "sample_01")
        let save1 = try service.save(recipe: recipe, assets: refreshed)
        let thumbnailBytes1 = try bytes(of: service.workingThumbnailURL(for: recipe.id))
        let stored1Before = try bytes(of: try XCTUnwrap(refreshed.photo(id: "sample_01")?.storedURL))
        let stored2Before = try bytes(of: try XCTUnwrap(refreshed.photo(id: "sample_02")?.storedURL))

        let replacement = try TestImageFactory.jpeg(width: 1800, height: 1200, seed: 77)
        let replaced = try TestPackageToolbox.addPhoto(
            replacement,
            to: save1.assets,
            replacing: "sample_02",
            service: service
        )
        XCTAssertEqual(replaced.assets.photoIDs, ["sample_01", "sample_02"], "Replacing keeps id and order")
        XCTAssertEqual(replaced.photo.id, "sample_02")
        XCTAssertEqual(replaced.photo.metadata.stored, ImageDimensions(width: 1800, height: 1200))
        XCTAssertEqual(replaced.photo.metadata.sourceChecksum, ChecksumService.checksum(replacement))
        XCTAssertNotEqual(replaced.photo.metadata.checksum, save1.manifest.photos[1].checksum)

        // The replacement was compressed by `addPhoto`; the save step itself
        // only reuses verified assets and compresses nothing.
        let save2 = try service.save(recipe: recipe, assets: replaced.assets)
        XCTAssertTrue(save2.compressedPhotoIDs.isEmpty, "The replacement was already optimized during import; save does not recompress")
        XCTAssertEqual(save2.reusedPhotoIDs, ["sample_01", "sample_02"])
        XCTAssertTrue(save2.thumbnailOutcome.wasReused, "Cover photo is unchanged so the thumbnail is reused")
        XCTAssertEqual(save2.manifest.photos[0], save1.manifest.photos[0])
        XCTAssertEqual(save2.manifest.photos[1].checksum, replaced.photo.metadata.checksum)
        XCTAssertEqual(save2.manifest.thumbnail, save1.manifest.thumbnail)
        XCTAssertEqual(try bytes(of: service.workingThumbnailURL(for: recipe.id)), thumbnailBytes1)
        XCTAssertEqual(try bytes(of: try XCTUnwrap(save2.assets.photo(id: "sample_01")?.storedURL)), stored1Before)
        XCTAssertNotEqual(try bytes(of: try XCTUnwrap(save2.assets.photo(id: "sample_02")?.storedURL)), stored2Before)

        let loaded = try service.load(from: save2.packageURL)
        XCTAssertEqual(loaded.photos[0].data, stored1Before)
        XCTAssertEqual(loaded.photos[1].data, try bytes(of: try XCTUnwrap(save2.assets.photo(id: "sample_02")?.storedURL)))
        XCTAssertEqual(loaded.thumbnail?.data, thumbnailBytes1)

        // A third save reuses everything.
        let save3 = try service.save(recipe: recipe, assets: save2.assets)
        XCTAssertTrue(save3.compressedPhotoIDs.isEmpty)
        XCTAssertTrue(save3.thumbnailOutcome.wasReused)
        XCTAssertEqual(save3.manifest, save2.manifest)
    }

    // MARK: - 12.5 Thumbnail lifecycle

    func testChangingCoverRegeneratesOnlyThumbnailAndReturnsIdenticalBytesWhenChangedBack() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe()
        let (baseAssets, _) = try makeAssets(recipe: recipe, count: 2, service: service)
        let firstAssets = try service.refreshAssetsAfterCoverChange(assets: baseAssets, coverPhotoID: "sample_01")
        let save1 = try service.save(recipe: recipe, assets: firstAssets)
        let thumbnail1 = try XCTUnwrap(firstAssets.thumbnail)
        let thumbnailBytes1 = try bytes(of: thumbnail1.url)
        let storedBefore = try baseAssets.photos.map { try bytes(of: $0.storedURL) }

        // Cover changes to sample_02 → the save workflow detects the change,
        // regenerates only the thumbnail and reuses every sample photo.
        var recipe2 = recipe
        recipe2.coverPhotoID = "sample_02"
        let save2 = try service.save(recipe: recipe2, assets: save1.assets)
        let thumbnail2 = try XCTUnwrap(save2.assets.thumbnail)
        XCTAssertEqual(thumbnail2.metadata.sourcePhotoID, "sample_02")
        XCTAssertEqual(thumbnail2.metadata.sourceChecksum, save2.manifest.photos[1].checksum)
        XCTAssertEqual(thumbnail2.metadata.stored, ImageDimensions(width: 640, height: 480), "1600×1200 cover fits exactly into 640×480")
        XCTAssertNotEqual(thumbnail2.metadata.checksum, thumbnail1.metadata.checksum)
        let thumbnailBytes2 = try bytes(of: thumbnail2.url)
        XCTAssertNotEqual(thumbnailBytes2, thumbnailBytes1)

        XCTAssertTrue(save2.compressedPhotoIDs.isEmpty, "Changing the cover must not recompress sample photos")
        XCTAssertEqual(save2.reusedPhotoIDs, ["sample_01", "sample_02"])
        XCTAssertEqual(save2.thumbnailOutcome, .regenerated(reason: .sourceChanged, checksum: thumbnail2.metadata.checksum))
        XCTAssertEqual(save2.manifest.photos, save1.manifest.photos)
        XCTAssertEqual(save2.manifest.thumbnail?.sourcePhotoID, "sample_02")
        XCTAssertEqual(save2.manifest.thumbnail?.checksum, ChecksumService.checksum(thumbnailBytes2))
        XCTAssertEqual(try baseAssets.photos.map { try bytes(of: $0.storedURL) }, storedBefore, "Unrelated sample photo bytes are untouched")

        let loaded2 = try service.load(from: save2.packageURL)
        XCTAssertEqual(loaded2.recipe.coverPhotoID, "sample_02")
        XCTAssertEqual(loaded2.thumbnail?.data, thumbnailBytes2)
        XCTAssertEqual(loaded2.thumbnail?.metadata.sourcePhotoID, "sample_02")
        XCTAssertEqual(loaded2.thumbnail?.wasRegenerated, false)
        XCTAssertTrue(loaded2.warnings.isEmpty)

        // The eager refresh used by the editor produces the same thumbnail
        // bytes, and refreshing again with that result reuses the asset.
        let eager = try service.refreshAssetsAfterCoverChange(assets: save1.assets, coverPhotoID: "sample_02")
        let eagerThumbnail = try XCTUnwrap(eager.thumbnail)
        XCTAssertEqual(eagerThumbnail.metadata, thumbnail2.metadata)
        XCTAssertEqual(try bytes(of: eagerThumbnail.url), thumbnailBytes2)
        let same = try service.refreshAssetsAfterCoverChange(assets: save2.assets, coverPhotoID: "sample_02")
        XCTAssertEqual(same.thumbnail, save2.assets.thumbnail)

        // Changing the cover back regenerates the original thumbnail bytes.
        let save3 = try service.save(recipe: recipe, assets: save2.assets)
        XCTAssertTrue(save3.compressedPhotoIDs.isEmpty)
        XCTAssertEqual(save3.thumbnailOutcome, .regenerated(reason: .sourceChanged, checksum: thumbnail1.metadata.checksum))
        XCTAssertEqual(save3.manifest.photos, save1.manifest.photos)
        XCTAssertEqual(save3.manifest.thumbnail?.checksum, thumbnail1.metadata.checksum)
        XCTAssertEqual(try bytes(of: service.workingThumbnailURL(for: recipe.id)), thumbnailBytes1)
        let backAssets = try service.refreshAssetsAfterCoverChange(assets: save3.assets, coverPhotoID: "sample_01")
        XCTAssertEqual(backAssets.thumbnail?.metadata.checksum, thumbnail1.metadata.checksum)
        XCTAssertEqual(backAssets.thumbnail, save3.assets.thumbnail)
    }

    func testModifyingSourceCoverPhotoRecompressesCoverAndRegeneratesThumbnail() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe()
        let (baseAssets, _) = try makeAssets(recipe: recipe, count: 2, service: service)
        let refreshed = try service.refreshAssetsAfterCoverChange(assets: baseAssets, coverPhotoID: "sample_01")
        let save1 = try service.save(recipe: recipe, assets: refreshed)
        let thumbnailBytes1 = try bytes(of: service.workingThumbnailURL(for: recipe.id))

        // Simulate the source file behind the cover photo being replaced on disk.
        let cover = try XCTUnwrap(save1.assets.photo(id: "sample_01"))
        let newSource = try TestImageFactory.jpeg(width: 2000, height: 1500, seed: 99)
        try newSource.write(to: try XCTUnwrap(cover.originalURL))

        // Saving detects the changed source checksum, recompresses only the
        // cover photo and regenerates the thumbnail from it.
        let save2 = try service.save(recipe: recipe, assets: save1.assets)
        XCTAssertEqual(save2.compressedPhotoIDs, ["sample_01"])
        XCTAssertEqual(save2.reusedPhotoIDs, ["sample_02"])
        XCTAssertEqual(save2.thumbnailOutcome, .regenerated(reason: .sourceChanged, checksum: try XCTUnwrap(save2.manifest.thumbnail?.checksum)))
        XCTAssertNotEqual(save2.manifest.thumbnail?.checksum, save1.manifest.thumbnail?.checksum)
        XCTAssertEqual(save2.manifest.photos[0].sourceChecksum, ChecksumService.checksum(newSource))
        XCTAssertNotEqual(save2.manifest.photos[0].checksum, save1.manifest.photos[0].checksum)
        XCTAssertEqual(save2.manifest.photos[0].stored, ImageDimensions(width: 1920, height: 1440))
        XCTAssertEqual(save2.manifest.photos[0].original, ImageDimensions(width: 2000, height: 1500))
        XCTAssertEqual(save2.manifest.photos[1], save1.manifest.photos[1], "Unrelated photos are not recompressed")
        XCTAssertEqual(save2.manifest.thumbnail?.sourcePhotoID, "sample_01")
        XCTAssertEqual(save2.manifest.thumbnail?.sourceChecksum, save2.manifest.photos[0].checksum)
        XCTAssertEqual(save2.manifest.thumbnail?.original, ImageDimensions(width: 2000, height: 1500))
        XCTAssertEqual(save2.manifest.thumbnail?.stored, ImageDimensions(width: 640, height: 480))
        let thumbnailBytes2 = try bytes(of: service.workingThumbnailURL(for: recipe.id))
        XCTAssertNotEqual(thumbnailBytes2, thumbnailBytes1)

        let loaded = try service.load(from: save2.packageURL)
        XCTAssertEqual(loaded.manifest.photos, save2.manifest.photos)
        XCTAssertEqual(loaded.thumbnail?.data, thumbnailBytes2)
        XCTAssertTrue(loaded.warnings.isEmpty)

        // Next save is a pure reuse again.
        let save3 = try service.save(recipe: recipe, assets: save2.assets)
        XCTAssertTrue(save3.compressedPhotoIDs.isEmpty)
        XCTAssertTrue(save3.thumbnailOutcome.wasReused)
        XCTAssertEqual(save3.manifest, save2.manifest)
    }

    func testDeletingOrCorruptingStoredAssetRebuildsOnlyThatPhoto() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe()
        let (baseAssets, _) = try makeAssets(recipe: recipe, count: 2, service: service)
        let refreshed = try service.refreshAssetsAfterCoverChange(assets: baseAssets, coverPhotoID: "sample_01")
        let save1 = try service.save(recipe: recipe, assets: refreshed)

        // Delete the stored optimized copy of sample_02: rebuilt from original.
        let stored2 = try XCTUnwrap(save1.assets.photo(id: "sample_02")?.storedURL)
        try FileManager.default.removeItem(at: stored2)
        let save2 = try service.save(recipe: recipe, assets: save1.assets)
        XCTAssertEqual(save2.compressedPhotoIDs, ["sample_02"])
        XCTAssertEqual(save2.reusedPhotoIDs, ["sample_01"])
        XCTAssertTrue(save2.thumbnailOutcome.wasReused)
        XCTAssertEqual(save2.manifest.photos, save1.manifest.photos, "Recompressing the same original is deterministic")
        XCTAssertEqual(try service.load(from: save2.packageURL).manifest, save1.manifest)

        // Corrupt the stored cover asset: it is rebuilt and its checksum still
        // matches the existing thumbnail, so the thumbnail is reused.
        let stored1 = try XCTUnwrap(save2.assets.photo(id: "sample_01")?.storedURL)
        try Data("corrupted".utf8).write(to: stored1)
        let save3 = try service.save(recipe: recipe, assets: save2.assets)
        XCTAssertEqual(save3.compressedPhotoIDs, ["sample_01"])
        XCTAssertEqual(save3.reusedPhotoIDs, ["sample_02"])
        XCTAssertTrue(save3.thumbnailOutcome.wasReused)
        XCTAssertEqual(save3.manifest, save1.manifest)
    }

    // MARK: - Small sources and thumbnail no-upscaling in the package

    func testThumbnailIsNeverUpscaledAndSourcePhotoBytesStayUnchanged() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe()
        let small = try TestImageFactory.jpeg(width: 300, height: 200, seed: 31)
        let sourceURL = workspace.write(small, to: "small-source.jpg")
        let added = try TestPackageToolbox.addPhoto(small, to: RecipeAssets(recipeID: recipe.id), service: service)
        let assets = try service.refreshAssetsAfterCoverChange(assets: added.assets, coverPhotoID: nil)
        XCTAssertEqual(assets.thumbnail?.metadata.original, ImageDimensions(width: 300, height: 200))
        XCTAssertEqual(assets.thumbnail?.metadata.stored, ImageDimensions(width: 300, height: 200), "Small sources are never upscaled")
        let saved = try service.save(recipe: recipe, assets: assets)
        XCTAssertEqual(saved.manifest.thumbnail?.stored, ImageDimensions(width: 300, height: 200))
        XCTAssertEqual(saved.manifest.photos[0].stored, ImageDimensions(width: 300, height: 200))
        XCTAssertEqual(try bytes(of: sourceURL), small, "Original import file is never overwritten")
        XCTAssertEqual(try bytes(of: try XCTUnwrap(added.photo.originalURL)), small)
    }

    // MARK: - Size target feedback

    func testPackageExceedingTargetKeepsQualityAndReportsWarning() throws {
        let workspace = makeWorkspace()
        // Tiny target so even a modest photo exceeds it.
        var compression = ImageCompressionConfiguration.standard
        compression.targetPackageBytes = 30_000
        let service = TestPackageToolbox.makeService(root: workspace.root, compression: compression)
        let recipe = TestPackageToolbox.makeRecipe()
        let photo = try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 41, noisy: true)
        let added = try TestPackageToolbox.addPhoto(photo, to: RecipeAssets(recipeID: recipe.id), service: service)
        // Budget is below zero → encoded at the initial quality without silent degradation.
        XCTAssertEqual(added.photo.metadata.compression.quality, 0.85, accuracy: 0.0001)
        let assets = try service.refreshAssetsAfterCoverChange(assets: added.assets, coverPhotoID: nil)
        let saved = try service.save(recipe: recipe, assets: assets)
        XCTAssertTrue(saved.exceedsTargetSize)
        XCTAssertGreaterThan(saved.packageSizeBytes, 30_000)
        XCTAssertEqual(saved.manifest.photos[0].compression.quality, 0.85, accuracy: 0.0001)
        XCTAssertTrue(saved.warnings.contains(.packageExceedsTarget(bytes: saved.packageSizeBytes)))
        let loaded = try service.load(from: saved.packageURL)
        XCTAssertTrue(loaded.warnings.isEmpty, "An oversized but valid package loads without warnings")
    }

    func testCombinedPhotoBudgetOptimizesLaterPhotosAgainstRemainingTarget() throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe()
        // One large noisy photo plus several more: the combined target pushes
        // later photos' quality down, but never below the 0.65 floor.
        let large = try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 51, noisy: true)
        let second = try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 52, noisy: true)
        let third = try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 53, noisy: true)
        var assets = RecipeAssets(recipeID: recipe.id)
        assets = try TestPackageToolbox.addPhoto(large, to: assets, service: service).assets
        assets = try TestPackageToolbox.addPhoto(second, to: assets, service: service).assets
        assets = try TestPackageToolbox.addPhoto(third, to: assets, service: service).assets
        let qualities = assets.photos.map(\.metadata.compression.quality)
        XCTAssertTrue(qualities.allSatisfy { $0 >= 0.65 - 0.0001 && $0 <= 0.85 + 0.0001 }, "Quality never leaves the configured range: \(qualities)")
        XCTAssertTrue(qualities.contains(where: { $0 < 0.85 }), "Photos are optimized against the combined 1 MB package target: \(qualities)")

        let refreshed = try service.refreshAssetsAfterCoverChange(assets: assets, coverPhotoID: nil)
        let saved = try service.save(recipe: recipe, assets: refreshed)
        XCTAssertEqual(saved.manifest.photos.map(\.compression.quality), qualities)
        if !saved.exceedsTargetSize {
            XCTAssertLessThanOrEqual(saved.packageSizeBytes, 1_000_000)
        }
        XCTAssertTrue(saved.compressedPhotoIDs.isEmpty)
        // Saved quality metadata is preserved by a load.
        let loaded = try service.load(from: saved.packageURL)
        XCTAssertEqual(loaded.manifest.photos.map(\.compression.quality), qualities)
    }
}
