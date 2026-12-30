import AppKit
import XCTest
@testable import FujiRecipeStudio

/// Carousel rules for the Recipe Library cards: photo ordering (cover first),
/// wrap-around navigation and image loading from optimized embedded photos.
final class RecipeLibraryCarouselTests: XCTestCase {

    private func makeAssets(photoCount: Int) -> RecipeAssets {
        let recipeID = UUID()
        var assets = RecipeAssets(recipeID: recipeID)
        let dimensions = ImageDimensions(width: 1920, height: 1280)
        let compression = ImageCompressionInfo(isCompressed: true, algorithm: "jpeg", version: 1, quality: 0.85)
        for index in 1...max(1, photoCount) where photoCount > 0 {
            let id = String(format: "sample_%02d", index)
            let metadata = RecipePhotoMetadata(
                id: id,
                path: RecipePackageConstants.photoPath(for: id),
                format: "jpeg",
                compression: compression,
                original: ImageDimensions(width: 2400, height: 1600),
                stored: dimensions,
                checksum: ChecksumService.checksum(Data("\(id)-asset".utf8)),
                sourceChecksum: ChecksumService.checksum(Data("\(id)-source".utf8))
            )
            assets.photos.append(RecipePhotoAsset(
                id: id,
                metadata: metadata,
                originalURL: nil,
                originalExtension: nil,
                storedURL: URL(fileURLWithPath: "/tmp/recipe-carousel-tests/\(id).jpg")
            ))
        }
        return assets
    }

    // MARK: - Ordering

    func testSelectedCoverPhotoIsFirstAndRemainingPhotosFollowInStoredOrder() {
        let assets = makeAssets(photoCount: 4)
        XCTAssertEqual(assets.photoIDs, ["sample_01", "sample_02", "sample_03", "sample_04"])

        let coveredByThird = RecipeCarousel.orderedPhotos(in: assets, explicitCoverID: "sample_03")
        XCTAssertEqual(coveredByThird.map(\.id), ["sample_03", "sample_01", "sample_02", "sample_04"])

        let coveredByLast = RecipeCarousel.orderedPhotos(in: assets, explicitCoverID: "sample_04")
        XCTAssertEqual(coveredByLast.map(\.id), ["sample_04", "sample_01", "sample_02", "sample_03"])

        let coveredByFirst = RecipeCarousel.orderedPhotos(in: assets, explicitCoverID: "sample_01")
        XCTAssertEqual(coveredByFirst.map(\.id), ["sample_01", "sample_02", "sample_03", "sample_04"])
    }

    func testMissingOrInvalidCoverFallsBackToFirstPhoto() {
        let assets = makeAssets(photoCount: 3)
        XCTAssertEqual(RecipeCarousel.orderedPhotos(in: assets, explicitCoverID: nil).map(\.id), ["sample_01", "sample_02", "sample_03"])
        XCTAssertEqual(RecipeCarousel.orderedPhotos(in: assets, explicitCoverID: "sample_99").map(\.id), ["sample_01", "sample_02", "sample_03"])
        XCTAssertEqual(RecipeCarousel.orderedPhotos(in: assets, explicitCoverID: "").map(\.id), ["sample_01", "sample_02", "sample_03"])

        // A single photo stays first whichever way the cover is resolved.
        let single = makeAssets(photoCount: 1)
        XCTAssertEqual(RecipeCarousel.orderedPhotos(in: single, explicitCoverID: "sample_01").map(\.id), ["sample_01"])
    }

    func testRecipeWithoutPhotosHasAnEmptyCarousel() {
        let empty = RecipeAssets(recipeID: UUID())
        XCTAssertTrue(RecipeCarousel.orderedPhotos(in: empty, explicitCoverID: nil).isEmpty)
        XCTAssertTrue(RecipeCarousel.orderedPhotos(in: empty, explicitCoverID: "sample_01").isEmpty)
        XCTAssertEqual(RecipeCarousel.clampedIndex(0, count: 0), 0)
        XCTAssertEqual(RecipeCarousel.nextIndex(from: 0, count: 0), 0)
        XCTAssertEqual(RecipeCarousel.previousIndex(from: 0, count: 0), 0)
    }

    // MARK: - Recipe links

    func testLibraryLinkIsAvailableOnlyForHTTPURLs() {
        var recipe = Recipe(name: "Linked")
        XCTAssertNil(RecipeLibraryLink.url(for: recipe), "Recipes without recipe_url are not links")

        let sourceURL = URL(string: "https://fujixweekly.com/2024/03/27/pro-negative-160c-fujifilm-x100vi-film-simulation-recipe/")!
        recipe.recipeURL = sourceURL
        XCTAssertEqual(RecipeLibraryLink.url(for: recipe), sourceURL)

        recipe.recipeURL = URL(string: "ftp://example.com/recipe")
        XCTAssertNil(RecipeLibraryLink.url(for: recipe), "Non-web schemes are not opened")

        recipe.recipeURL = URL(string: "file:///tmp/recipe.html")
        XCTAssertNil(RecipeLibraryLink.url(for: recipe))
    }

    // MARK: - Navigation

    func testNavigationWrapsAroundInBothDirections() {
        // Next: 0 → 1 → 2 → 0
        XCTAssertEqual(RecipeCarousel.nextIndex(from: 0, count: 3), 1)
        XCTAssertEqual(RecipeCarousel.nextIndex(from: 1, count: 3), 2)
        XCTAssertEqual(RecipeCarousel.nextIndex(from: 2, count: 3), 0, "Next from the last image wraps to the first")

        // Previous: 0 → 2 → 1 → 0
        XCTAssertEqual(RecipeCarousel.previousIndex(from: 0, count: 3), 2, "Previous from the first image wraps to the last")
        XCTAssertEqual(RecipeCarousel.previousIndex(from: 2, count: 3), 1)
        XCTAssertEqual(RecipeCarousel.previousIndex(from: 1, count: 3), 0)

        // Two photos alternate.
        XCTAssertEqual(RecipeCarousel.nextIndex(from: 0, count: 2), 1)
        XCTAssertEqual(RecipeCarousel.nextIndex(from: 1, count: 2), 0)
        XCTAssertEqual(RecipeCarousel.previousIndex(from: 0, count: 2), 1)
        XCTAssertEqual(RecipeCarousel.previousIndex(from: 1, count: 2), 0)

        // A single photo never moves.
        XCTAssertEqual(RecipeCarousel.nextIndex(from: 0, count: 1), 0)
        XCTAssertEqual(RecipeCarousel.previousIndex(from: 0, count: 1), 0)
    }

    func testIndexIsClampedToAvailablePhotos() {
        XCTAssertEqual(RecipeCarousel.clampedIndex(-3, count: 3), 0)
        XCTAssertEqual(RecipeCarousel.clampedIndex(0, count: 3), 0)
        XCTAssertEqual(RecipeCarousel.clampedIndex(2, count: 3), 2)
        XCTAssertEqual(RecipeCarousel.clampedIndex(10, count: 3), 2)
        // Out-of-range input is clamped before moving.
        XCTAssertEqual(RecipeCarousel.nextIndex(from: 10, count: 3), 0)
        XCTAssertEqual(RecipeCarousel.previousIndex(from: -5, count: 3), 2)
    }

    func testNavigationControlsOnlyAppearForTwoOrMorePhotos() {
        XCTAssertFalse(RecipeCarousel.showsNavigation(photoCount: 0), "Placeholder: no arrows, no dots")
        XCTAssertFalse(RecipeCarousel.showsNavigation(photoCount: 1), "Single photo: no arrows, no dots")
        XCTAssertTrue(RecipeCarousel.showsNavigation(photoCount: 2))
        XCTAssertTrue(RecipeCarousel.showsNavigation(photoCount: 8))
    }

    func testNavigationFromTheCoverFirstOrderVisitsEveryPhotoAndReturnsToCover() {
        let photos = RecipeCarousel.orderedPhotos(in: makeAssets(photoCount: 3), explicitCoverID: "sample_02")
        var index = 0
        var visited = [photos[index].id]
        for _ in 0..<(photos.count * 2) {
            index = RecipeCarousel.nextIndex(from: index, count: photos.count)
            visited.append(photos[index].id)
        }
        XCTAssertEqual(visited, ["sample_02", "sample_01", "sample_03", "sample_02", "sample_01", "sample_03", "sample_02"])
        index = 0
        XCTAssertEqual(photos[RecipeCarousel.previousIndex(from: index, count: photos.count)].id, "sample_03")
        XCTAssertEqual(photos[RecipeCarousel.nextIndex(from: index, count: photos.count)].id, "sample_01")
    }

    // MARK: - Embedded image loading (optimized copies, cache, no side effects)

    @MainActor
    func testCarouselUsesOptimizedEmbeddedPhotosAtIndexDisplaySizeAndCachesDecodedImages() async throws {
        let workspace = TestWorkspace("Carousel")
        defer { workspace.cleanup() }
        let service = TestPackageToolbox.makeService(root: workspace.root)
        let recipe = TestPackageToolbox.makeRecipe(name: "Carousel Test")

        var assets = RecipeAssets(recipeID: recipe.id)
        assets = try TestPackageToolbox.addPhoto(try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 5), to: assets, service: service).assets
        assets = try TestPackageToolbox.addPhoto(try TestImageFactory.jpeg(width: 1600, height: 1200, seed: 6), to: assets, service: service).assets
        assets = try service.refreshAssetsAfterCoverChange(assets: assets, coverPhotoID: "sample_02")
        var covered = recipe
        covered.coverPhotoID = "sample_02"
        let saved = try service.save(recipe: covered, assets: assets)

        let ordered = RecipeCarousel.orderedPhotos(in: saved.assets, explicitCoverID: saved.recipe.coverPhotoID)
        XCTAssertEqual(ordered.map(\.id), ["sample_02", "sample_01"])
        let packageBefore = try Data(contentsOf: saved.packageURL)
        let manifestBefore = try Data(contentsOf: service.workingManifestURL(for: recipe.id))
        let storedBefore = try ordered.map { try Data(contentsOf: $0.storedURL) }

        let cache = SamplePhotoThumbnailCache.shared
        let maxPixelSize = RecipeLibraryCardLayout.imageDecodePixelSize
        var decoded: [NSImage] = []
        for photo in ordered {
            // The carousel loads the optimized embedded copy (photos/<id>.jpg),
            // never the full-resolution original.
            let url = try XCTUnwrap(photo.embeddedImageURL)
            XCTAssertEqual(url, photo.storedURL)
            XCTAssertNotEqual(url, photo.originalURL)
            XCTAssertTrue(url.path.contains("/photos/"))

            let loaded = await cache.image(for: url, version: photo.metadata.checksum, maxPixelSize: maxPixelSize)
            let image = try XCTUnwrap(loaded)
            decoded.append(image)
            // Decoded at display resolution, downsampled from the 1920/1600 px copy.
            XCTAssertLessThanOrEqual(max(image.size.width, image.size.height), CGFloat(maxPixelSize))
            XCTAssertEqual(max(image.size.width, image.size.height), CGFloat(maxPixelSize), accuracy: 1)
            XCTAssertLessThan(image.size.width, photo.metadata.stored.width > maxPixelSize ? CGFloat(photo.metadata.stored.width) : .greatestFiniteMagnitude)

            // Second request (navigating back to this photo) is a memory-cache hit:
            // same object, no extra decode entry.
            let cached = try XCTUnwrap(cache.cachedImage(for: url, version: photo.metadata.checksum, maxPixelSize: maxPixelSize))
            XCTAssertTrue(cached === image)
            let againLoaded = await cache.image(for: url, version: photo.metadata.checksum, maxPixelSize: maxPixelSize)
            let again = try XCTUnwrap(againLoaded)
            XCTAssertTrue(again === image)
        }
        XCTAssertFalse(decoded[0] === decoded[1], "Different photos have separate cache entries")
        XCTAssertEqual(decoded[0].size, NSSize(width: 1024, height: 768), "1600×1200 → 1024×768")
        XCTAssertEqual(decoded[1].size, NSSize(width: 1024, height: 683), "1920×1280 → 1024×683")

        // Navigating/decoding never writes files, recompresses photos or
        // regenerates thumbnails: package, manifest and stored assets are untouched.
        XCTAssertEqual(try Data(contentsOf: saved.packageURL), packageBefore)
        XCTAssertEqual(try Data(contentsOf: service.workingManifestURL(for: recipe.id)), manifestBefore)
        XCTAssertEqual(try ordered.map { try Data(contentsOf: $0.storedURL) }, storedBefore)
        XCTAssertEqual(try Data(contentsOf: service.workingThumbnailURL(for: recipe.id)).count, saved.assets.thumbnail.map { try? Data(contentsOf: $0.url).count } ?? nil)
    }

    // MARK: - Card metrics

    func testImageContainerIsFourByThreeAndDominatesTheCard() {
        for cardWidth in [CGFloat(300), 376, 400, 460] {
            let imageHeight = RecipeLibraryCardLayout.imageHeight(forCardWidth: cardWidth)
            let imageWidth = cardWidth - RecipeLibraryCardLayout.cardPadding * 2
            XCTAssertEqual(imageWidth / imageHeight, 4.0 / 3.0, accuracy: 0.0001, "Image container stays 4:3 at card width \(cardWidth)")

            let cardHeight = RecipeLibraryCardLayout.cardHeight(forCardWidth: cardWidth)
            XCTAssertGreaterThan(imageHeight / cardHeight, 0.75, "The image should occupy most of the card height")
            XCTAssertEqual(cardHeight - imageHeight, RecipeLibraryCardLayout.cardPadding * 2 + RecipeLibraryCardLayout.imageToInfoSpacing + RecipeLibraryCardLayout.infoHeight, accuracy: 0.0001)
        }
        XCTAssertEqual(RecipeLibraryCardLayout.imageDecodePixelSize, 1024)
    }

    func testGridAutoFitsBothRowsWithinAvailableHeightWhileKeepingFourByThreeImages() {
        let containerWidth: CGFloat = 1026
        let gap: CGFloat = 8
        let padding = RecipeLibraryCardLayout.gridVerticalPadding * 2

        // With plenty of height, cards use the full width-derived layout.
        let natural = RecipeLibraryCardLayout.metrics(
            containerWidth: containerWidth,
            containerHeight: 900,
            itemCount: 5,
            gap: gap
        )
        let expectedCardWidth = RecipeLibraryCardLayout.cardWidth(
            containerWidth: containerWidth,
            horizontalPadding: RecipeLibraryCardLayout.gridHorizontalPadding,
            gap: gap
        )
        XCTAssertEqual(natural.rowCount, 2)
        XCTAssertEqual(natural.cardWidth, expectedCardWidth, accuracy: 0.0001)
        XCTAssertEqual(
            natural.imageHeight,
            RecipeLibraryCardLayout.imageHeight(forCardWidth: expectedCardWidth),
            accuracy: 0.0001
        )

        // A shorter window shrinks cards proportionally instead of clipping
        // or scrolling the second row.
        let naturalTotal = natural.cardHeight * 2 + gap + padding
        let shortHeight = naturalTotal - 60
        let fitted = RecipeLibraryCardLayout.metrics(
            containerWidth: containerWidth,
            containerHeight: shortHeight,
            itemCount: 5,
            gap: gap
        )
        XCTAssertEqual(fitted.rowCount, 2)
        XCTAssertLessThan(fitted.cardWidth, natural.cardWidth)
        XCTAssertLessThan(fitted.imageHeight, natural.imageHeight)
        XCTAssertEqual(
            fitted.cardHeight * 2 + gap + padding,
            shortHeight,
            accuracy: 0.001,
            "The two rows should fill the available height exactly"
        )
        let imageWidth = fitted.cardWidth - RecipeLibraryCardLayout.cardPadding * 2
        XCTAssertEqual(imageWidth / fitted.imageHeight, 4.0 / 3.0, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(fitted.cardWidth, expectedCardWidth)

        // One row only reserves one row of height.
        let singleRow = RecipeLibraryCardLayout.metrics(
            containerWidth: containerWidth,
            containerHeight: 900,
            itemCount: 3,
            gap: gap
        )
        XCTAssertEqual(singleRow.rowCount, 1)
        XCTAssertEqual(singleRow.cardWidth, expectedCardWidth, accuracy: 0.0001)

        // Degenerate heights never produce negative sizes.
        let tiny = RecipeLibraryCardLayout.metrics(
            containerWidth: containerWidth,
            containerHeight: 10,
            itemCount: 6,
            gap: gap
        )
        XCTAssertEqual(tiny.rowCount, 2)
        XCTAssertEqual(tiny.imageHeight, 0)
        XCTAssertGreaterThanOrEqual(tiny.cardWidth, 0)
    }
}
