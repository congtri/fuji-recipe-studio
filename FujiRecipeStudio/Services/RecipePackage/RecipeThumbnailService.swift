import CoreGraphics
import Foundation
import ImageIO

/// Settings for the dedicated recipe thumbnail. Increment `version` whenever
/// the generation behavior changes so existing thumbnails are regenerated.
struct ThumbnailConfiguration: Codable, Hashable, Sendable {
    var algorithm: String = "jpeg"
    var version: Int = 1
    var maxWidth: Int = 640
    var maxHeight: Int = 480
    var initialQuality: Double = 0.80
    var minQuality: Double = 0.60
    var qualityStep: Double = 0.05
    var targetMaxBytes: Int = 100 * 1024
    var targetMinBytes: Int = 50 * 1024

    static let standard = ThumbnailConfiguration()

    func compressionInfo(quality: Double) -> ImageCompressionInfo {
        ImageCompressionInfo(
            isCompressed: nil,
            algorithm: algorithm,
            version: version,
            quality: (quality * 100).rounded() / 100
        )
    }
}

/// Why an existing thumbnail cannot be reused.
enum ThumbnailRegenerationReason: String, Equatable, Sendable {
    /// No thumbnail asset exists yet.
    case missing
    /// The stored bytes are missing or no longer match the recorded checksum.
    case corrupted
    /// Thumbnail settings / pipeline version differ from the current configuration.
    case configurationChanged
    /// The cover photo changed, or the cover photo's source asset changed.
    case sourceChanged
}

struct GeneratedThumbnail: Equatable, Sendable {
    let data: Data
    let metadata: RecipeThumbnailMetadata
}

/// Generates and validates the dedicated 4:3-display thumbnail. The stored
/// image keeps the source aspect ratio (fitted inside 640×480, never upscaled,
/// never cropped) and the Library displays it with `aspectFill` in a 4:3 frame.
struct RecipeThumbnailService: Sendable {
    /// Display container aspect ratio used by the Recipe Library.
    static let displayAspectRatio: Double = 4.0 / 3.0

    let configuration: ThumbnailConfiguration

    init(configuration: ThumbnailConfiguration = .standard) {
        self.configuration = configuration
    }

    /// Returns `nil` when the existing thumbnail bytes can be reused, or the
    /// reason a new thumbnail must be generated.
    ///
    /// Metadata from older packages may omit `source_photo_id` /
    /// `source_checksum`; those are treated as "unknown but matching" so a
    /// valid legacy thumbnail is preserved instead of regenerated.
    func regenerationReason(
        existing: RecipeThumbnailMetadata?,
        existingData: Data?,
        coverPhotoID: String?,
        coverPhotoChecksum: String?
    ) -> ThumbnailRegenerationReason? {
        guard let existing else { return .missing }
        guard let existingData, ChecksumService.verify(existingData, matches: existing.checksum) else {
            return .corrupted
        }
        if existing.compression.algorithm.lowercased() != configuration.algorithm
            || existing.compression.version != configuration.version
            || existing.format.lowercased() != "jpeg"
            || existing.stored.width <= 0 || existing.stored.height <= 0
            || existing.stored.width > configuration.maxWidth
            || existing.stored.height > configuration.maxHeight
            || existing.compression.quality > configuration.initialQuality + 1e-9
            || existing.compression.quality < configuration.minQuality - 1e-9 {
            return .configurationChanged
        }
        if let coverPhotoID, let existingSource = existing.sourcePhotoID, existingSource != coverPhotoID {
            return .sourceChanged
        }
        if let coverPhotoChecksum {
            if let existingSourceChecksum = existing.sourceChecksum {
                guard let existingNormalized = ChecksumService.normalized(existingSourceChecksum),
                      let coverNormalized = ChecksumService.normalized(coverPhotoChecksum),
                      existingNormalized == coverNormalized else {
                    return .sourceChanged
                }
            }
        }
        return nil
    }

    /// Generates a thumbnail from JPEG, HEIC or PNG data. EXIF orientation is
    /// applied, the aspect ratio is preserved, the image is never upscaled and
    /// small sources keep their own dimensions.
    func generate(
        from data: Data,
        coverPhotoID: String,
        coverPhotoChecksum: String
    ) throws -> GeneratedThumbnail {
        guard let source = ImageMetadataService.makeSource(data: data),
              let metadata = ImageMetadataService.metadata(from: source),
              metadata.isSupportedInput else {
            throw RecipePackageError.unsupportedImageFormat
        }
        guard let image = ImagePipeline.downsampledImage(
            from: source,
            maxWidth: configuration.maxWidth,
            maxHeight: configuration.maxHeight
        ) else {
            throw RecipePackageError.thumbnailGenerationFailed
        }

        var quality = configuration.initialQuality
        guard var best = ImagePipeline.jpegData(from: image, quality: quality) else {
            throw RecipePackageError.thumbnailGenerationFailed
        }

        if best.count > configuration.targetMaxBytes, configuration.qualityStep > 0 {
            let span = configuration.initialQuality - configuration.minQuality
            let steps = max(0, Int((span / configuration.qualityStep).rounded()))
            if steps > 0 {
                for step in 1...steps {
                    let candidateQuality = max(
                        configuration.minQuality,
                        configuration.initialQuality - Double(step) * configuration.qualityStep
                    )
                    guard let candidate = ImagePipeline.jpegData(from: image, quality: candidateQuality) else {
                        break
                    }
                    best = candidate
                    quality = candidateQuality
                    if candidate.count <= configuration.targetMaxBytes
                        || candidateQuality <= configuration.minQuality + 1e-9 {
                        break
                    }
                }
            }
        }

        let roundedQuality = (quality * 100).rounded() / 100
        let thumbnailMetadata = RecipeThumbnailMetadata(
            path: RecipePackageConstants.thumbnailPath,
            format: "jpeg",
            compression: configuration.compressionInfo(quality: roundedQuality),
            original: metadata.orientedDimensions,
            stored: ImageDimensions(width: image.width, height: image.height),
            checksum: ChecksumService.checksum(best),
            sourcePhotoID: coverPhotoID,
            sourceChecksum: ChecksumService.normalized(coverPhotoChecksum) ?? coverPhotoChecksum
        )
        return GeneratedThumbnail(data: best, metadata: thumbnailMetadata)
    }
}
