import XCTest
@testable import FujiRecipeStudio

/// Checksum, metadata, compression and thumbnail generation tests (sections
/// 12.2 and 12.3 of the feature specification).
final class RecipePackageImageTests: XCTestCase {

    // MARK: - ChecksumService

    func testChecksumUsesSHA256WithPrefixAndVerifies() {
        // Known SHA-256 test vector for "abc".
        XCTAssertEqual(
            ChecksumService.checksum(Data("abc".utf8)),
            "sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
        XCTAssertEqual(ChecksumService.algorithm, "sha256")
        XCTAssertTrue(ChecksumService.verify(Data("abc".utf8), matches: "sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))
        XCTAssertTrue(
            ChecksumService.verify(
                Data("abc".utf8),
                matches: "SHA256:BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD"
            ),
            "Verification normalizes case and an optional prefix"
        )
        XCTAssertFalse(ChecksumService.verify(Data("abd".utf8), matches: "sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))
        XCTAssertFalse(ChecksumService.isValid("md5:1234"))
        XCTAssertFalse(ChecksumService.isValid("sha256:xyz"))
        XCTAssertNil(ChecksumService.normalized("sha256:1234"))
        XCTAssertNotEqual(ChecksumService.checksum(Data("abc".utf8)), ChecksumService.checksum(Data("abd".utf8)))
    }

    // MARK: - ImageMetadataService

    func testMetadataReadsDimensionsFormatAndEXIFOrientation() throws {
        let landscape = try TestImageFactory.jpeg(width: 2400, height: 1600)
        let jpegMeta = try ImageMetadataService.metadata(of: landscape)
        XCTAssertEqual(jpegMeta.format, .jpeg)
        XCTAssertEqual(jpegMeta.pixelWidth, 2400)
        XCTAssertEqual(jpegMeta.pixelHeight, 1600)
        XCTAssertEqual(jpegMeta.orientation, 1)
        XCTAssertEqual(jpegMeta.orientedDimensions, ImageDimensions(width: 2400, height: 1600))
        XCTAssertTrue(jpegMeta.isSupportedInput)

        let png = try TestImageFactory.png(width: 800, height: 600)
        let pngMeta = try ImageMetadataService.metadata(of: png)
        XCTAssertEqual(pngMeta.format, .png)
        XCTAssertEqual(pngMeta.orientedDimensions, ImageDimensions(width: 800, height: 600))

        if let heic = TestImageFactory.heic(width: 1200, height: 900) {
            let heicMeta = try ImageMetadataService.metadata(of: heic)
            XCTAssertEqual(heicMeta.format, .heic)
            XCTAssertEqual(heicMeta.orientedDimensions, ImageDimensions(width: 1200, height: 900))
        } else {
            print("HEIC encoding not available on this system; skipping HEIC metadata assertions")
        }

        // Orientation 6 = 90° clockwise: stored pixels are 2400×1600 but the
        // oriented image is portrait 1600×2400.
        let rotated = try TestImageFactory.makeImage(
            width: 2400,
            height: 1600,
            format: .jpeg,
            exifOrientation: 6
        )
        let rotatedMeta = try ImageMetadataService.metadata(of: rotated)
        XCTAssertEqual(rotatedMeta.orientation, 6)
        XCTAssertTrue(rotatedMeta.swapsDimensions)
        XCTAssertEqual(rotatedMeta.rawDimensions, ImageDimensions(width: 2400, height: 1600))
        XCTAssertEqual(rotatedMeta.orientedDimensions, ImageDimensions(width: 1600, height: 2400))

        // Orientation 3 = 180° rotation: dimensions are unchanged.
        let upsideDown = try TestImageFactory.makeImage(width: 800, height: 600, exifOrientation: 3)
        let upsideDownMeta = try ImageMetadataService.metadata(of: upsideDown)
        XCTAssertEqual(upsideDownMeta.orientation, 3)
        XCTAssertFalse(upsideDownMeta.swapsDimensions)
        XCTAssertEqual(upsideDownMeta.orientedDimensions, ImageDimensions(width: 800, height: 600))
    }

    func testMetadataRejectsUnreadableAndUnknownData() {
        XCTAssertThrowsError(try ImageMetadataService.metadata(of: Data("not an image".utf8)))
        XCTAssertThrowsError(try ImageMetadataService.metadata(of: Data()))
        XCTAssertEqual(ImageFormat.from(sourceType: "public.tiff"), .unknown)
        XCTAssertEqual(ImageFormat.from(fileExtension: "JPEG"), .jpeg)
        XCTAssertEqual(ImageFormat.from(fileExtension: "heic"), .heic)
        XCTAssertFalse(ImageFormat.unknown.isSupportedInput)
    }

    // MARK: - ImageCompressionService

    func testCompressionResizesAndPreservesAspectRatioForLandscapePortraitAndSmallImages() throws {
        let service = ImageCompressionService()

        let landscape = try service.optimize(data: try TestImageFactory.jpeg(width: 2400, height: 1600), id: "sample_01")
        XCTAssertEqual(landscape.original, ImageDimensions(width: 2400, height: 1600))
        XCTAssertEqual(landscape.stored, ImageDimensions(width: 1920, height: 1280))
        XCTAssertEqual(landscape.compression.algorithm, "jpeg")
        XCTAssertEqual(landscape.compression.version, 1)
        XCTAssertEqual(landscape.compression.quality, 0.85, accuracy: 0.0001)
        XCTAssertEqual(landscape.compression.isCompressed, true)
        XCTAssertEqual(landscape.stored.aspectRatio, landscape.original.aspectRatio, accuracy: 0.002)

        // Embedded bytes are real JPEG data with no leftover EXIF rotation.
        XCTAssertEqual(Array(landscape.data.prefix(3)), [0xFF, 0xD8, 0xFF])
        let storedMeta = try ImageMetadataService.metadata(of: landscape.data)
        XCTAssertEqual(storedMeta.format, .jpeg)
        XCTAssertEqual(storedMeta.orientation, 1)
        XCTAssertEqual(storedMeta.orientedDimensions, landscape.stored)
        XCTAssertEqual(landscape.checksum, ChecksumService.checksum(landscape.data))

        let portrait = try service.optimize(data: try TestImageFactory.jpeg(width: 1600, height: 2400), id: "sample_02")
        XCTAssertEqual(portrait.original, ImageDimensions(width: 1600, height: 2400))
        XCTAssertEqual(portrait.stored, ImageDimensions(width: 1280, height: 1920))
        XCTAssertEqual(portrait.stored.aspectRatio, portrait.original.aspectRatio, accuracy: 0.002)

        // Small sources are never upscaled.
        let small = try service.optimize(data: try TestImageFactory.jpeg(width: 800, height: 600), id: "sample_03")
        XCTAssertEqual(small.original, ImageDimensions(width: 800, height: 600))
        XCTAssertEqual(small.stored, ImageDimensions(width: 800, height: 600))

        let tiny = try service.optimize(data: try TestImageFactory.png(width: 320, height: 200), id: "sample_04")
        XCTAssertEqual(tiny.stored, ImageDimensions(width: 320, height: 200))
    }

    func testCompressionAppliesEXIFOrientation() throws {
        let service = ImageCompressionService()
        let rotated = try TestImageFactory.makeImage(
            width: 2400,
            height: 1600,
            format: .jpeg,
            exifOrientation: 6
        )
        let optimized = try service.optimize(data: rotated, id: "sample_01")
        // Orientation 6 swaps the axes: source pixels 2400×1600 become 1600×2400.
        XCTAssertEqual(optimized.original, ImageDimensions(width: 1600, height: 2400))
        XCTAssertEqual(optimized.stored, ImageDimensions(width: 1280, height: 1920))
        let storedMeta = try ImageMetadataService.metadata(of: optimized.data)
        XCTAssertEqual(storedMeta.orientation, 1, "Pixels are rotated physically, so no orientation tag remains")
        XCTAssertEqual(storedMeta.orientedDimensions, ImageDimensions(width: 1280, height: 1920))
        XCTAssertEqual(optimized.stored.aspectRatio, optimized.original.aspectRatio, accuracy: 0.002)
    }

    func testCompressionSupportsPNGAndHEICInputsAndRecordsMetadata() throws {
        let service = ImageCompressionService()

        let pngData = try TestImageFactory.png(width: 1200, height: 900)
        let fromPNG = try service.optimize(data: pngData, id: "sample_01")
        XCTAssertEqual(fromPNG.sourceFormat, .png)
        XCTAssertEqual(fromPNG.stored, ImageDimensions(width: 1200, height: 900))
        XCTAssertEqual(Array(fromPNG.data.prefix(3)), [0xFF, 0xD8, 0xFF], "PNG input is converted to JPEG")
        XCTAssertEqual(fromPNG.sourceChecksum, ChecksumService.checksum(pngData))

        let metadata = fromPNG.metadata()
        XCTAssertEqual(metadata.id, "sample_01")
        XCTAssertEqual(metadata.path, "photos/sample_01.jpg")
        XCTAssertEqual(metadata.format, "jpeg")
        XCTAssertEqual(metadata.original, ImageDimensions(width: 1200, height: 900))
        XCTAssertEqual(metadata.stored, ImageDimensions(width: 1200, height: 900))
        XCTAssertEqual(metadata.checksum, ChecksumService.checksum(fromPNG.data))
        XCTAssertEqual(metadata.sourceChecksum, ChecksumService.checksum(pngData))
        XCTAssertEqual(metadata.compression.isCompressed, true)

        if let heicData = TestImageFactory.heic(width: 2000, height: 1500) {
            let fromHEIC = try service.optimize(data: heicData, id: "sample_02")
            XCTAssertEqual(fromHEIC.sourceFormat, .heic)
            XCTAssertEqual(fromHEIC.original, ImageDimensions(width: 2000, height: 1500))
            XCTAssertEqual(fromHEIC.stored, ImageDimensions(width: 1920, height: 1440))
            XCTAssertEqual(Array(fromHEIC.data.prefix(3)), [0xFF, 0xD8, 0xFF], "HEIC input is converted to JPEG")
            XCTAssertEqual(fromHEIC.sourceChecksum, ChecksumService.checksum(heicData))
        } else {
            print("HEIC encoding not available on this system; skipping HEIC compression assertions")
        }

        XCTAssertThrowsError(try service.optimize(data: Data("plain text".utf8), id: "sample_03"))
    }

    func testCompressionRejectsUnsupportedImageFormat() {
        // A valid image container the pipeline does not accept (TIFF).
        var bytes = Array("II*\u{0}".utf8)
        bytes.append(contentsOf: [0x08, 0, 0, 0])
        XCTAssertThrowsError(try ImageCompressionService().optimize(data: Data(bytes), id: "sample_01"))
    }

    func testAdaptiveCompressionReducesQualityButNeverBelowMinimum() throws {
        let service = ImageCompressionService()
        let noisy = try TestImageFactory.jpeg(width: 2400, height: 1600, seed: 9, noisy: true)

        let initial = try service.optimize(data: noisy, id: "sample_01", byteBudget: nil)
        XCTAssertEqual(initial.compression.quality, 0.85, accuracy: 0.0001)

        // A budget slightly below the initial size is met by lowering quality.
        let achievableBudget = Int(Double(initial.data.count) * 0.85)
        let adaptive = try service.optimize(data: noisy, id: "sample_01", byteBudget: achievableBudget)
        XCTAssertLessThan(adaptive.compression.quality, 0.85)
        XCTAssertGreaterThanOrEqual(adaptive.compression.quality, 0.65)
        XCTAssertLessThanOrEqual(adaptive.data.count, achievableBudget, "The adaptive step should meet an achievable budget")
        XCTAssertEqual(adaptive.stored, initial.stored, "Adaptive compression only lowers quality, never dimensions")
        XCTAssertEqual(adaptive.checksum, ChecksumService.checksum(adaptive.data))

        // An unreachable budget stops at the quality floor and keeps the image
        // at acceptable quality instead of degrading further.
        let floor = try service.optimize(data: noisy, id: "sample_01", byteBudget: 1_000)
        XCTAssertEqual(floor.compression.quality, 0.65, accuracy: 0.0001)
        XCTAssertEqual(floor.stored, initial.stored)
        XCTAssertGreaterThan(floor.data.count, 1_000, "The size target is a target, not a hard limit")
        XCTAssertLessThan(floor.data.count, initial.data.count)
    }

    // MARK: - RecipeThumbnailService

    func testThumbnailGenerationPreservesAspectRatioAndNeverUpscales() throws {
        let service = RecipeThumbnailService()
        let checksum = ChecksumService.checksum(Data("cover-asset".utf8))

        let landscape = try service.generate(
            from: try TestImageFactory.jpeg(width: 3000, height: 2000),
            coverPhotoID: "sample_01",
            coverPhotoChecksum: checksum
        )
        XCTAssertEqual(landscape.metadata.path, "thumbnail.jpg")
        XCTAssertEqual(landscape.metadata.format, "jpeg")
        XCTAssertEqual(landscape.metadata.sourcePhotoID, "sample_01")
        XCTAssertEqual(landscape.metadata.sourceChecksum, checksum)
        XCTAssertEqual(landscape.metadata.original, ImageDimensions(width: 3000, height: 2000))
        XCTAssertEqual(landscape.metadata.stored, ImageDimensions(width: 640, height: 427))
        XCTAssertEqual(landscape.metadata.stored.aspectRatio, 1.5, accuracy: 0.01)
        XCTAssertEqual(landscape.metadata.checksum, ChecksumService.checksum(landscape.data))
        XCTAssertEqual(Array(landscape.data.prefix(3)), [0xFF, 0xD8, 0xFF])
        XCTAssertLessThanOrEqual(landscape.metadata.stored.width, 640)
        XCTAssertLessThanOrEqual(landscape.metadata.stored.height, 480)

        let portrait = try service.generate(
            from: try TestImageFactory.jpeg(width: 2000, height: 3000),
            coverPhotoID: "sample_01",
            coverPhotoChecksum: checksum
        )
        XCTAssertEqual(portrait.metadata.stored, ImageDimensions(width: 320, height: 480))
        XCTAssertEqual(portrait.metadata.stored.aspectRatio, 2.0 / 3.0, accuracy: 0.01)

        let fourThree = try service.generate(
            from: try TestImageFactory.jpeg(width: 3200, height: 2400),
            coverPhotoID: "sample_01",
            coverPhotoChecksum: checksum
        )
        XCTAssertEqual(fourThree.metadata.stored, ImageDimensions(width: 640, height: 480))

        // Small sources keep their own dimensions: no upscaling.
        let small = try service.generate(
            from: try TestImageFactory.jpeg(width: 300, height: 200),
            coverPhotoID: "sample_01",
            coverPhotoChecksum: checksum
        )
        XCTAssertEqual(small.metadata.original, ImageDimensions(width: 300, height: 200))
        XCTAssertEqual(small.metadata.stored, ImageDimensions(width: 300, height: 200))

        let smallPortrait = try service.generate(
            from: try TestImageFactory.png(width: 250, height: 400),
            coverPhotoID: "sample_01",
            coverPhotoChecksum: checksum
        )
        XCTAssertEqual(smallPortrait.metadata.stored, ImageDimensions(width: 250, height: 400))
    }

    func testThumbnailGenerationHandlesEXIFOrientation() throws {
        let service = RecipeThumbnailService()
        let rotated = try TestImageFactory.makeImage(
            width: 3000,
            height: 2000,
            format: .jpeg,
            exifOrientation: 6
        )
        let generated = try service.generate(
            from: rotated,
            coverPhotoID: "sample_01",
            coverPhotoChecksum: ChecksumService.checksum(rotated)
        )
        XCTAssertEqual(generated.metadata.original, ImageDimensions(width: 2000, height: 3000))
        XCTAssertEqual(generated.metadata.stored, ImageDimensions(width: 320, height: 480))
        let meta = try ImageMetadataService.metadata(of: generated.data)
        XCTAssertEqual(meta.orientation, 1)
    }

    func testThumbnailGenerationSupportsPNGAndHEIC() throws {
        let service = RecipeThumbnailService()
        let png = try TestImageFactory.png(width: 1600, height: 1200)
        let fromPNG = try service.generate(from: png, coverPhotoID: "sample_01", coverPhotoChecksum: ChecksumService.checksum(png))
        XCTAssertEqual(fromPNG.metadata.stored, ImageDimensions(width: 640, height: 480))

        if let heic = TestImageFactory.heic(width: 1600, height: 1200) {
            let fromHEIC = try service.generate(from: heic, coverPhotoID: "sample_01", coverPhotoChecksum: ChecksumService.checksum(heic))
            XCTAssertEqual(fromHEIC.metadata.stored, ImageDimensions(width: 640, height: 480))
            XCTAssertEqual(Array(fromHEIC.data.prefix(3)), [0xFF, 0xD8, 0xFF])
        }
    }

    func testThumbnailQualityStaysWithinConfiguredBounds() throws {
        let service = RecipeThumbnailService()
        let checksum = ChecksumService.checksum(Data("cover".utf8))

        let smooth = try service.generate(
            from: try TestImageFactory.jpeg(width: 3000, height: 2000),
            coverPhotoID: "sample_01",
            coverPhotoChecksum: checksum
        )
        XCTAssertGreaterThanOrEqual(smooth.metadata.compression.quality, 0.60)
        XCTAssertLessThanOrEqual(smooth.metadata.compression.quality, 0.80)
        if smooth.metadata.compression.quality > 0.60 {
            XCTAssertLessThanOrEqual(smooth.data.count, 100 * 1024, "Quality only drops when the 100 KB target is exceeded")
        }
        if smooth.data.count <= 100 * 1024 {
            XCTAssertEqual(smooth.metadata.compression.quality, 0.80, accuracy: 0.0001)
        }
        XCTAssertEqual(smooth.metadata.compression.algorithm, "jpeg")
        XCTAssertEqual(smooth.metadata.compression.version, 1)

        // Noise makes a large file: quality is reduced toward the 100 KB target
        // but never below the configured minimum.
        let noisy = try TestImageFactory.jpeg(width: 3000, height: 2000, seed: 5, noisy: true)
        let fromNoisy = try service.generate(from: noisy, coverPhotoID: "sample_01", coverPhotoChecksum: checksum)
        XCTAssertGreaterThanOrEqual(fromNoisy.metadata.compression.quality, 0.60)
        XCTAssertLessThanOrEqual(fromNoisy.metadata.compression.quality, 0.80)
        if fromNoisy.metadata.compression.quality > 0.60 {
            XCTAssertLessThanOrEqual(fromNoisy.data.count, 100 * 1024)
        }

        var tinyTarget = ThumbnailConfiguration.standard
        tinyTarget.targetMaxBytes = 2_000
        let tinyService = RecipeThumbnailService(configuration: tinyTarget)
        let tiny = try tinyService.generate(from: noisy, coverPhotoID: "sample_01", coverPhotoChecksum: checksum)
        XCTAssertEqual(tiny.metadata.compression.quality, 0.60, accuracy: 0.0001)
        XCTAssertGreaterThan(tiny.data.count, 2_000)
        XCTAssertEqual(tiny.metadata.stored, ImageDimensions(width: 640, height: 427))
    }

    func testThumbnailRegenerationDecisionReusesUnchangedThumbnail() throws {
        let service = RecipeThumbnailService()
        let coverChecksum = ChecksumService.checksum(Data("cover-asset".utf8))
        let generated = try service.generate(
            from: try TestImageFactory.jpeg(width: 3000, height: 2000),
            coverPhotoID: "sample_01",
            coverPhotoChecksum: coverChecksum
        )
        let metadata = generated.metadata
        let data = generated.data

        // Unchanged cover + configuration → reuse (nil reason).
        XCTAssertNil(service.regenerationReason(
            existing: metadata,
            existingData: data,
            coverPhotoID: "sample_01",
            coverPhotoChecksum: coverChecksum
        ))

        // Missing asset / metadata.
        XCTAssertEqual(
            service.regenerationReason(existing: nil, existingData: nil, coverPhotoID: "sample_01", coverPhotoChecksum: coverChecksum),
            .missing
        )
        XCTAssertEqual(
            service.regenerationReason(existing: metadata, existingData: nil, coverPhotoID: "sample_01", coverPhotoChecksum: coverChecksum),
            .corrupted
        )

        // Corrupted bytes.
        var tampered = data
        tampered[tampered.count - 1] ^= 0xFF
        XCTAssertEqual(
            service.regenerationReason(existing: metadata, existingData: tampered, coverPhotoID: "sample_01", coverPhotoChecksum: coverChecksum),
            .corrupted
        )

        // Cover photo changed (different id) or its source asset changed.
        XCTAssertEqual(
            service.regenerationReason(existing: metadata, existingData: data, coverPhotoID: "sample_02", coverPhotoChecksum: coverChecksum),
            .sourceChanged
        )
        XCTAssertEqual(
            service.regenerationReason(
                existing: metadata,
                existingData: data,
                coverPhotoID: "sample_01",
                coverPhotoChecksum: ChecksumService.checksum(Data("modified-cover".utf8))
            ),
            .sourceChanged
        )

        // Thumbnail settings / pipeline version changed.
        var nextVersion = ThumbnailConfiguration.standard
        nextVersion.version = 2
        XCTAssertEqual(
            RecipeThumbnailService(configuration: nextVersion).regenerationReason(
                existing: metadata,
                existingData: data,
                coverPhotoID: "sample_01",
                coverPhotoChecksum: coverChecksum
            ),
            .configurationChanged
        )
        var smaller = ThumbnailConfiguration.standard
        smaller.maxWidth = 320
        smaller.maxHeight = 240
        XCTAssertEqual(
            RecipeThumbnailService(configuration: smaller).regenerationReason(
                existing: metadata,
                existingData: data,
                coverPhotoID: "sample_01",
                coverPhotoChecksum: coverChecksum
            ),
            .configurationChanged
        )

        // Legacy metadata without source fields is preserved rather than regenerated.
        var legacy = metadata
        legacy.sourcePhotoID = nil
        legacy.sourceChecksum = nil
        XCTAssertNil(service.regenerationReason(
            existing: legacy,
            existingData: data,
            coverPhotoID: "sample_01",
            coverPhotoChecksum: coverChecksum
        ))
    }
}
