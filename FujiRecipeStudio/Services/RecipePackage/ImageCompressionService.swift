import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Low-level, stateless image operations shared by the compression and
/// thumbnail services. Everything here is synchronous and runs on whichever
/// thread the caller uses, so callers can keep it off the main thread.
enum ImagePipeline {

    /// Scales `source` down so it fits inside `maxWidth × maxHeight` while
    /// preserving aspect ratio. EXIF orientation is applied, the full frame is
    /// kept (no cropping) and small images are never upscaled.
    static func downsampledImage(
        from source: CGImageSource,
        maxWidth: Int,
        maxHeight: Int
    ) -> CGImage? {
        guard let metadata = ImageMetadataService.metadata(from: source) else { return nil }
        let oriented = metadata.orientedDimensions
        guard oriented.isValid, maxWidth > 0, maxHeight > 0 else { return nil }

        let scale = min(
            1.0,
            Double(maxWidth) / Double(oriented.width),
            Double(maxHeight) / Double(oriented.height)
        )
        let targetWidth = max(1, Int((Double(oriented.width) * scale).rounded()))
        let targetHeight = max(1, Int((Double(oriented.height) * scale).rounded()))
        let maxPixelSize = max(targetWidth, targetHeight)

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return normalizedImage(image)
    }

    /// Redraws `image` into an sRGB bitmap with a white background so the
    /// encoded JPEG is always opaque and has a predictable color space.
    /// Orientation metadata is not carried over, so the result is "up".
    static func normalizedImage(_ image: CGImage) -> CGImage? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else {
            return nil
        }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.interpolationQuality = .high
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(rect)
        context.draw(image, in: rect)
        return context.makeImage()
    }

    /// Encodes `image` as JPEG at `quality` (0...1).
    static func jpegData(from image: CGImage, quality: Double) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        let clamped = min(max(quality, 0.0), 1.0)
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: clamped
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}

/// Settings for the sample photo optimization pipeline. Increment `version`
/// whenever the encoding behavior changes so manifests can be told apart.
struct ImageCompressionConfiguration: Codable, Hashable, Sendable {
    var algorithm: String
    var version: Int
    /// Maximum width or height of a stored sample photo.
    var maxDimension: Int
    /// JPEG quality used for a newly imported photo.
    var initialQuality: Double
    /// Lowest JPEG quality the adaptive step may drop to.
    var minQuality: Double
    var qualityStep: Double
    /// Combined size target for one package. A target, not a hard limit.
    var targetPackageBytes: Int

    static let standard = ImageCompressionConfiguration(
        algorithm: "jpeg",
        version: 1,
        maxDimension: 1920,
        initialQuality: 0.85,
        minQuality: 0.65,
        qualityStep: 0.05,
        targetPackageBytes: 1_000_000
    )
}

/// Compression information stored in `manifest.json`.
struct ImageCompressionInfo: Codable, Hashable, Sendable {
    var isCompressed: Bool?
    var algorithm: String
    var version: Int
    var quality: Double

    enum CodingKeys: String, CodingKey {
        case isCompressed = "is_compressed"
        case algorithm
        case version
        case quality
    }

    init(isCompressed: Bool? = nil, algorithm: String, version: Int, quality: Double) {
        self.isCompressed = isCompressed
        self.algorithm = algorithm
        self.version = version
        self.quality = quality
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isCompressed = try container.decodeIfPresent(Bool.self, forKey: .isCompressed)
        algorithm = (try? container.decode(String.self, forKey: .algorithm)) ?? "jpeg"
        version = (try? container.decode(Int.self, forKey: .version)) ?? 1
        quality = (try? container.decode(Double.self, forKey: .quality)) ?? 0
    }
}

/// Output of optimizing one sample photo.
struct OptimizedPhoto: Equatable, Sendable {
    let id: String
    let data: Data
    let original: ImageDimensions
    let stored: ImageDimensions
    let compression: ImageCompressionInfo
    /// SHA-256 of the optimized JPEG bytes.
    let checksum: String
    /// SHA-256 of the original source file bytes.
    let sourceChecksum: String
    let sourceFormat: ImageFormat

    /// Manifest metadata for this photo. `format` and `path` describe the
    /// stored JPEG; the original format is intentionally not needed to read
    /// the package.
    func metadata() -> RecipePhotoMetadata {
        RecipePhotoMetadata(
            id: id,
            path: RecipePackageConstants.photoPath(for: id),
            format: ImageCompressionConfiguration.standard.algorithm,
            compression: compression,
            original: original,
            stored: stored,
            checksum: checksum,
            sourceChecksum: sourceChecksum
        )
    }
}

/// Source image that has been decoded once and scaled to the pipeline's
/// maximum dimension, so the adaptive quality loop can re-encode it without
/// decoding again. `CGImage` is immutable and safe to share.
struct PreparedPhoto: @unchecked Sendable {
    let image: CGImage
    let original: ImageDimensions
    let sourceFormat: ImageFormat
}

/// Resizes and JPEG-compresses sample photos. EXIF orientation is applied,
/// aspect ratio is preserved, nothing is cropped and images are never upscaled.
struct ImageCompressionService: Sendable {
    let configuration: ImageCompressionConfiguration

    init(configuration: ImageCompressionConfiguration = .standard) {
        self.configuration = configuration
    }

    /// Decodes `data`, applies EXIF orientation and scales it to fit the
    /// configured maximum dimension.
    func prepare(data: Data, metadata: ImageMetadata? = nil) throws -> PreparedPhoto {
        let info: ImageMetadata
        if let metadata {
            info = metadata
        } else {
            do {
                info = try ImageMetadataService.metadata(of: data)
            } catch {
                throw RecipePackageError.unsuitedImage
            }
        }
        guard info.isSupportedInput else { throw RecipePackageError.unsupportedImageFormat }
        guard let source = ImageMetadataService.makeSource(data: data),
              let image = ImagePipeline.downsampledImage(
                from: source,
                maxWidth: configuration.maxDimension,
                maxHeight: configuration.maxDimension
              ) else {
            throw RecipePackageError.unsuitedImage
        }
        return PreparedPhoto(image: image, original: info.orientedDimensions, sourceFormat: info.format)
    }

    /// Encodes a prepared image at a fixed quality.
    func encode(_ prepared: PreparedPhoto, quality: Double) throws -> Data {
        guard let data = ImagePipeline.jpegData(from: prepared.image, quality: quality) else {
            throw RecipePackageError.imageProcessingFailed
        }
        return data
    }

    /// Optimizes one imported photo.
    ///
    /// - Parameter byteBudget: Optional size budget for this photo, derived
    ///   from the combined package target. When the initial encoding exceeds
    ///   it, quality is lowered in steps down to `configuration.minQuality`
    ///   and never further: visual quality wins over the size target.
    func optimize(data: Data, id: String, byteBudget: Int? = nil) throws -> OptimizedPhoto {
        let prepared = try prepare(data: data)
        let initialQuality = configuration.initialQuality
        var encoded = try encode(prepared, quality: initialQuality)
        var quality = initialQuality

        if let byteBudget, byteBudget > 0, encoded.count > byteBudget, configuration.qualityStep > 0 {
            let span = configuration.initialQuality - configuration.minQuality
            let steps = max(0, Int((span / configuration.qualityStep).rounded()))
            if steps > 0 {
                for step in 1...steps {
                    let candidateQuality = max(
                        configuration.minQuality,
                        configuration.initialQuality - Double(step) * configuration.qualityStep
                    )
                    guard let candidate = ImagePipeline.jpegData(from: prepared.image, quality: candidateQuality) else {
                        break
                    }
                    encoded = candidate
                    quality = candidateQuality
                    if candidate.count <= byteBudget || candidateQuality <= configuration.minQuality + 1e-9 {
                        break
                    }
                }
            }
        }

        let stored = ImageDimensions(width: prepared.image.width, height: prepared.image.height)
        let roundedQuality = (quality * 100).rounded() / 100
        let compression = ImageCompressionInfo(
            isCompressed: true,
            algorithm: configuration.algorithm,
            version: configuration.version,
            quality: roundedQuality
        )
        return OptimizedPhoto(
            id: id,
            data: encoded,
            original: prepared.original,
            stored: stored,
            compression: compression,
            checksum: ChecksumService.checksum(encoded),
            sourceChecksum: ChecksumService.checksum(data),
            sourceFormat: prepared.sourceFormat
        )
    }
}
