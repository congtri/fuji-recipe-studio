import AppKit
import XCTest
@testable import FujiRecipeStudio

/// Recipe Library thumbnail performance tests: caching, invalidation by
/// checksum, off-main-thread loading and independence from full-size photos
/// (section 12.6).
final class RecipeThumbnailCacheTests: XCTestCase {

    private var workspaces: [TestWorkspace] = []

    override func tearDown() {
        for workspace in workspaces { workspace.cleanup() }
        workspaces = []
        super.tearDown()
    }

    private func makeWorkspace() -> TestWorkspace {
        let workspace = TestWorkspace("ThumbnailCache")
        workspaces.append(workspace)
        return workspace
    }

    /// Non-autoclosure unwrap so `await` expressions can be passed directly.
    private func require<T>(_ value: T?, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) throws -> T {
        try XCTUnwrap(value, message, file: file, line: line)
    }

    // MARK: - RecipeThumbnailCache (actor)

    func testCacheServesMemoryThenDiskHitsWithoutCallingSourceAgain() async throws {
        let workspace = makeWorkspace()
        let cacheDirectory = workspace.root.appendingPathComponent("ThumbnailCache", isDirectory: true)
        let cache = RecipeThumbnailCache(directory: cacheDirectory)
        let recipeID = UUID()
        let bytes = try TestImageFactory.jpeg(width: 640, height: 427, seed: 2)
        let checksum = ChecksumService.checksum(bytes)
        let probe = CacheProbe()

        let first = await cache.data(recipeID: recipeID, checksum: checksum, source: {
            probe.record()
            return bytes
        })
        XCTAssertEqual(first, bytes)
        XCTAssertEqual(probe.calls, 1)

        // Memory hit: the source closure is not invoked again.
        let second = await cache.data(recipeID: recipeID, checksum: checksum, source: {
            probe.record()
            return bytes
        })
        XCTAssertEqual(second, bytes)
        XCTAssertEqual(probe.calls, 1)
        let inMemory = await cache.cachedData(recipeID: recipeID, checksum: checksum)
        XCTAssertEqual(inMemory, bytes)

        // Disk hit with a brand-new cache instance: still no source call.
        let freshCache = RecipeThumbnailCache(directory: cacheDirectory)
        let third = await freshCache.data(recipeID: recipeID, checksum: checksum, source: {
            probe.record()
            return bytes
        })
        XCTAssertEqual(third, bytes)
        XCTAssertEqual(probe.calls, 1, "Disk cache should satisfy the request without reading the working thumbnail again")

        let diskURL = try XCTUnwrap(freshCache.diskURL(recipeID: recipeID, checksum: checksum))
        XCTAssertTrue(FileManager.default.fileExists(atPath: diskURL.path))
        XCTAssertEqual(try Data(contentsOf: diskURL), bytes)
    }

    func testCacheIsKeyedByChecksumSoChangedThumbnailsMissAndOldFilesArePruned() async throws {
        let workspace = makeWorkspace()
        let cacheDirectory = workspace.root.appendingPathComponent("ThumbnailCache", isDirectory: true)
        let cache = RecipeThumbnailCache(directory: cacheDirectory)
        let recipeID = UUID()
        let oldBytes = try TestImageFactory.jpeg(width: 640, height: 427, seed: 3)
        let newBytes = try TestImageFactory.jpeg(width: 320, height: 480, seed: 4)
        let oldChecksum = ChecksumService.checksum(oldBytes)
        let newChecksum = ChecksumService.checksum(newBytes)
        let probe = CacheProbe()

        let old = await cache.data(recipeID: recipeID, checksum: oldChecksum) { probe.record(); return oldBytes }
        XCTAssertEqual(old, oldBytes)
        let new = await cache.data(recipeID: recipeID, checksum: newChecksum) { probe.record(); return newBytes }
        XCTAssertEqual(new, newBytes)
        XCTAssertEqual(probe.calls, 2, "A new checksum is a cache miss (invalidation)")

        // Only the current checksum remains on disk for the recipe.
        let recipeDirectory = cacheDirectory.appendingPathComponent(recipeID.uuidString.lowercased(), isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(atPath: recipeDirectory.path)
        let newHex = try XCTUnwrap(ChecksumService.hexPart(newChecksum))
        XCTAssertEqual(files, ["\(newHex).jpg"])

        // The old checksum still resolves to its own (verified) bytes from memory.
        let oldAgain = await cache.data(recipeID: recipeID, checksum: oldChecksum) { probe.record(); return oldBytes }
        XCTAssertEqual(oldAgain, oldBytes)
        XCTAssertEqual(probe.calls, 2)

        // Explicit invalidation clears memory and disk entries of the recipe.
        await cache.invalidate(recipeID: recipeID)
        let invalidatedMemory = await cache.cachedData(recipeID: recipeID, checksum: newChecksum)
        XCTAssertNil(invalidatedMemory)
        let invalidatedOld = await cache.cachedData(recipeID: recipeID, checksum: oldChecksum)
        XCTAssertNil(invalidatedOld)
        XCTAssertFalse(FileManager.default.fileExists(atPath: recipeDirectory.path))
        _ = await cache.data(recipeID: recipeID, checksum: newChecksum) { probe.record(); return newBytes }
        XCTAssertEqual(probe.calls, 3, "After invalidation the next request goes back to the source")
    }

    func testCacheRejectsUnverifiedBytesAndRepairsStaleDiskEntries() async throws {
        let workspace = makeWorkspace()
        let cacheDirectory = workspace.root.appendingPathComponent("ThumbnailCache", isDirectory: true)
        let cache = RecipeThumbnailCache(directory: cacheDirectory)
        let recipeID = UUID()
        let goodBytes = try TestImageFactory.jpeg(width: 640, height: 427, seed: 5)
        let goodChecksum = ChecksumService.checksum(goodBytes)
        var tampered = goodBytes
        tampered[tampered.count - 1] ^= 0xFF
        let probe = CacheProbe()
        let mismatched = tampered

        // Source returns bytes that do not match the expected checksum: rejected, not cached.
        let rejected = await cache.data(recipeID: recipeID, checksum: goodChecksum) {
            probe.record()
            return mismatched
        }
        XCTAssertNil(rejected)
        let notCached = await cache.cachedData(recipeID: recipeID, checksum: goodChecksum)
        XCTAssertNil(notCached)

        // Explicit store also refuses mismatched bytes.
        await cache.store(tampered, recipeID: recipeID, checksum: goodChecksum)
        let notStored = await cache.cachedData(recipeID: recipeID, checksum: goodChecksum)
        XCTAssertNil(notStored)

        // Valid bytes populate memory + disk.
        let loaded = await cache.data(recipeID: recipeID, checksum: goodChecksum) {
            probe.record()
            return goodBytes
        }
        XCTAssertEqual(loaded, goodBytes)
        XCTAssertEqual(probe.calls, 2)

        // Corrupt the disk cache; a fresh cache instance must detect it, drop it and reload.
        let diskURL = try XCTUnwrap(cache.diskURL(recipeID: recipeID, checksum: goodChecksum))
        try Data("stale cache".utf8).write(to: diskURL)
        let freshCache = RecipeThumbnailCache(directory: cacheDirectory)
        let repaired = await freshCache.data(recipeID: recipeID, checksum: goodChecksum) {
            probe.record()
            return goodBytes
        }
        XCTAssertEqual(repaired, goodBytes)
        XCTAssertEqual(probe.calls, 3)
        XCTAssertEqual(try Data(contentsOf: diskURL), goodBytes, "The stale cache entry is replaced with verified bytes")

        // Invalid checksum format never reaches the source.
        let invalid = await freshCache.data(recipeID: recipeID, checksum: "sha256:nope") {
            probe.record()
            return goodBytes
        }
        XCTAssertNil(invalid)
        XCTAssertEqual(probe.calls, 3)
    }

    func testCacheSourceAndHashingRunOffTheMainThread() async throws {
        let workspace = makeWorkspace()
        let cache = RecipeThumbnailCache(directory: workspace.root.appendingPathComponent("ThumbnailCache", isDirectory: true))
        let bytes = try TestImageFactory.jpeg(width: 640, height: 480, seed: 6)
        let probe = CacheProbe()
        let recipeID = UUID()
        let result = await cache.data(recipeID: recipeID, checksum: ChecksumService.checksum(bytes)) {
            probe.record()
            return bytes
        }
        XCTAssertEqual(result, bytes)
        XCTAssertEqual(probe.calls, 1)
        XCTAssertEqual(probe.callsOnMainThread, 0, "Thumbnail reads, hashing and cache I/O must not run on the main thread")
        XCTAssertFalse(Thread.isMainThread)
    }

    // MARK: - RecipeThumbnailLoader (@MainActor)

    @MainActor
    private func makeSavedRecipe(
        service: RecipePackageService,
        name: String,
        width: Int,
        height: Int,
        seed: UInt8
    ) throws -> (recipe: Recipe, checksum: String) {
        let recipe = TestPackageToolbox.makeRecipe(name: name)
        let photo = try TestImageFactory.jpeg(width: width, height: height, seed: seed)
        var assets = try TestPackageToolbox.addPhoto(photo, to: RecipeAssets(recipeID: recipe.id), service: service).assets
        assets = try service.refreshAssetsAfterCoverChange(assets: assets, coverPhotoID: nil)
        let saved = try service.save(recipe: recipe, assets: assets)
        return (saved.recipe, try XCTUnwrap(saved.manifest.thumbnail?.checksum))
    }

    @MainActor
    func testLoaderDecodesThumbnailsAsynchronouslyAndIndependentlyFromSamplePhotos() async throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let (recipe, checksum) = try makeSavedRecipe(service: service, name: "Cache Test", width: 3000, height: 2000, seed: 7)
        let cacheDirectory = service.thumbnailCacheDirectory
        let loader = RecipeThumbnailLoader(cache: RecipeThumbnailCache(directory: cacheDirectory), service: service)

        XCTAssertNil(loader.cachedImage(recipeID: recipe.id, checksum: checksum))

        // Loading suspends instead of blocking the main actor.
        let task = Task { await loader.image(for: recipe.id, checksum: checksum) }
        var mainActorTicks = 0
        for _ in 0..<25 {
            await Task.yield()
            mainActorTicks += 1
        }
        XCTAssertEqual(mainActorTicks, 25)
        let image = try require(await task.value)
        // The decoded image is the 640×427 thumbnail, not the 1920×1280 stored
        // photo and certainly not the 3000×2000 original.
        XCTAssertEqual(image.size.width, 640)
        XCTAssertEqual(image.size.height, 427)

        let cached = try XCTUnwrap(loader.cachedImage(recipeID: recipe.id, checksum: checksum))
        XCTAssertTrue(cached === image, "Repeated lookups are served from the decoded memory cache")
        let again = await loader.image(for: recipe.id, checksum: checksum)
        XCTAssertTrue(again === image)

        // Unknown checksum / missing checksum → no image (placeholder).
        let missing = await loader.image(for: recipe.id, checksum: nil)
        XCTAssertNil(missing)
        let wrong = await loader.image(for: recipe.id, checksum: ChecksumService.checksum(Data("other".utf8)))
        XCTAssertNil(wrong)

        // Remove the full-size working photos AND the working thumbnail.jpg:
        // a new loader still gets the image from the disk cache, proving the
        // Library never depends on sample photo files.
        try FileManager.default.removeItem(at: service.storedPhotosDirectory(for: recipe.id))
        try FileManager.default.removeItem(at: service.workingThumbnailURL(for: recipe.id))
        let loaderFromDisk = RecipeThumbnailLoader(cache: RecipeThumbnailCache(directory: cacheDirectory), service: service)
        let diskImage = await loaderFromDisk.image(for: recipe.id, checksum: checksum)
        let fromDisk = try XCTUnwrap(diskImage)
        XCTAssertEqual(fromDisk.size, image.size)

        // With neither disk cache nor working thumbnail, the placeholder state
        // is returned (nil) rather than falling back to a full-resolution photo.
        let emptyCacheLoader = RecipeThumbnailLoader(
            cache: RecipeThumbnailCache(directory: workspace.root.appendingPathComponent("EmptyCache", isDirectory: true)),
            service: service
        )
        let unavailable = await emptyCacheLoader.image(for: recipe.id, checksum: checksum)
        XCTAssertNil(unavailable)

        // Invalidation drops decoded entries for the recipe.
        loader.invalidate(recipeID: recipe.id)
        XCTAssertNil(loader.cachedImage(recipeID: recipe.id, checksum: checksum))
    }

    @MainActor
    func testLoaderPicksUpNewThumbnailWhenCoverChangesAndCacheInvalidates() async throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe(name: "Cover Change")
        var assets = RecipeAssets(recipeID: recipe.id)
        assets = try TestPackageToolbox.addPhoto(try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 8), to: assets, service: service).assets
        assets = try TestPackageToolbox.addPhoto(try TestImageFactory.jpeg(width: 1200, height: 2000, seed: 9), to: assets, service: service).assets
        assets = try service.refreshAssetsAfterCoverChange(assets: assets, coverPhotoID: "sample_01")
        let save1 = try service.save(recipe: recipe, assets: assets)
        let checksum1 = try XCTUnwrap(save1.manifest.thumbnail?.checksum)

        let cache = RecipeThumbnailCache(directory: service.thumbnailCacheDirectory)
        let loader = RecipeThumbnailLoader(cache: cache, service: service)
        let firstImage = await loader.image(for: recipe.id, checksum: checksum1)
        let image1 = try XCTUnwrap(firstImage)
        XCTAssertEqual(image1.size, NSSize(width: 640, height: 427))

        // Change the cover to the portrait photo → new thumbnail checksum.
        var recipe2 = recipe
        recipe2.coverPhotoID = "sample_02"
        let refreshed = try service.refreshAssetsAfterCoverChange(assets: save1.assets, coverPhotoID: "sample_02")
        let save2 = try service.save(recipe: recipe2, assets: refreshed)
        let checksum2 = try XCTUnwrap(save2.manifest.thumbnail?.checksum)
        XCTAssertNotEqual(checksum2, checksum1)

        loader.invalidate(recipeID: recipe.id)
        let secondImage = await loader.image(for: recipe.id, checksum: checksum2)
        let image2 = try XCTUnwrap(secondImage)
        XCTAssertEqual(image2.size, NSSize(width: 288, height: 480), "The 1200×2000 portrait cover produces a 288×480 thumbnail asset; the 4:3 Library container displays it with aspectFill")
        XCTAssertNil(loader.cachedImage(recipeID: recipe.id, checksum: checksum1), "Decoded cache of the old checksum is invalidated")

        // Old checksum was pruned from disk when the new thumbnail was cached;
        // a fresh loader now resolves the new checksum from the disk cache.
        let loader2 = RecipeThumbnailLoader(cache: RecipeThumbnailCache(directory: service.thumbnailCacheDirectory), service: service)
        let secondDiskImage = await loader2.image(for: recipe.id, checksum: checksum2)
        let image2FromDisk = try XCTUnwrap(secondDiskImage)
        XCTAssertEqual(image2FromDisk.size, NSSize(width: 288, height: 480))
    }

    @MainActor
    func testLibraryLoadsManyThumbnailsConcurrentlyAndReusesCache() async throws {
        let workspace = makeWorkspace()
        let service = TestPackageToolbox.makeService(root: workspace.root)
        var items: [(recipe: Recipe, checksum: String)] = []
        for index in 0..<12 {
            items.append(try makeSavedRecipe(
                service: service,
                name: "Library Recipe \(index)",
                width: 1600,
                height: 1200,
                seed: UInt8(index + 20)
            ))
        }
        // Each recipe has a different thumbnail checksum (different image content).
        XCTAssertEqual(Set(items.map(\.checksum)).count, items.count)

        let cacheDirectory = service.thumbnailCacheDirectory
        let loader = RecipeThumbnailLoader(cache: RecipeThumbnailCache(directory: cacheDirectory), service: service)

        let start = ContinuousClock.now
        let tasks = items.map { item in
            Task { await loader.image(for: item.recipe.id, checksum: item.checksum) }
        }
        var loadedSizes: [NSSize] = []
        for (item, task) in zip(items, tasks) {
            let image = try require(await task.value, "Thumbnail for \(item.recipe.name) should load")
            XCTAssertEqual(image.size, NSSize(width: 640, height: 480))
            loadedSizes.append(image.size)
            let cached = loader.cachedImage(recipeID: item.recipe.id, checksum: item.checksum)
            XCTAssertNotNil(cached, "Every displayed thumbnail is cached in memory")
        }
        let elapsed = ContinuousClock.now - start
        XCTAssertLessThan(elapsed, .seconds(10), "Loading 12 small thumbnails should be quick; took \(elapsed)")

        // Disk cache holds one file per recipe.
        var diskFiles = 0
        for item in items {
            let url = cacheDirectory
                .appendingPathComponent(item.recipe.id.uuidString.lowercased(), isDirectory: true)
                .appendingPathComponent("\(ChecksumService.hexPart(item.checksum) ?? "x").jpg")
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "Missing disk cache for \(item.recipe.name)")
            diskFiles += 1
        }
        XCTAssertEqual(diskFiles, 12)

        // Second pass (simulating scrolling back) is served synchronously from memory.
        let secondPassStart = ContinuousClock.now
        for item in items {
            XCTAssertNotNil(loader.cachedImage(recipeID: item.recipe.id, checksum: item.checksum))
        }
        XCTAssertLessThan(ContinuousClock.now - secondPassStart, .milliseconds(250))

        // Thumbnails remain available from the disk cache even after all
        // sample photo files and working thumbnails are gone.
        for item in items {
            try FileManager.default.removeItem(at: service.storedPhotosDirectory(for: item.recipe.id))
            try FileManager.default.removeItem(at: service.workingThumbnailURL(for: item.recipe.id))
        }
        let reloadedLoader = RecipeThumbnailLoader(cache: RecipeThumbnailCache(directory: cacheDirectory), service: service)
        for item in items {
            let reloadedImage = await reloadedLoader.image(for: item.recipe.id, checksum: item.checksum)
            let image = try XCTUnwrap(reloadedImage)
            XCTAssertEqual(image.size, NSSize(width: 640, height: 480))
        }
    }

    @MainActor
    func testThumbnailDisplayUsesConsistentFourByThreeContainer() {
        XCTAssertEqual(RecipeThumbnailView.aspectRatio, 4.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(RecipeThumbnailService.displayAspectRatio, 4.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(CGFloat(RecipeThumbnailView.aspectRatio), 4.0 / 3.0, accuracy: 0.0001)
    }

    @MainActor
    func testSamplePhotoStripThumbnailsAreCachedPerVersion() async throws {
        let workspace = makeWorkspace()
        let first = try TestImageFactory.jpeg(width: 3000, height: 2000, seed: 11)
        let second = try TestImageFactory.jpeg(width: 3000, height: 2000, seed: 12)
        let url = workspace.write(first, to: "photo.jpg")
        let version1 = ChecksumService.checksum(first)
        let version2 = ChecksumService.checksum(second)

        let firstStripImage = await SamplePhotoThumbnailCache.shared.image(for: url, version: version1, maxPixelSize: 128)
        let imageA = try XCTUnwrap(firstStripImage)
        XCTAssertLessThanOrEqual(max(imageA.size.width, imageA.size.height), 128, "Strip thumbnails are downsampled, never full resolution")
        let secondStripImage = await SamplePhotoThumbnailCache.shared.image(for: url, version: version1, maxPixelSize: 128)
        let imageB = try XCTUnwrap(secondStripImage)
        XCTAssertTrue(imageA === imageB, "Repeated strip renders reuse the cached downsample")

        // Same URL, new image version → different cache entry (not stale).
        try second.write(to: url)
        let thirdStripImage = await SamplePhotoThumbnailCache.shared.image(for: url, version: version2, maxPixelSize: 128)
        let imageC = try XCTUnwrap(thirdStripImage)
        XCTAssertFalse(imageA === imageC)
    }
}
