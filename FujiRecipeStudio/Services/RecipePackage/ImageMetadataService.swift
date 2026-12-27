import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Image formats supported by the package pipeline.
enum ImageFormat: String, Codable, Hashable, Sendable, CaseIterable {
    case jpeg
    case heic
    case png
    case unknown

    /// File extension used for managed copies of an original import.
    var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .heic: return "heic"
        case .png: return "png"
        case .unknown: return "img"
        }
    }

    /// Whether the format can be imported as a sample photo. Embedded photos
    /// are always stored as JPEG inside a package.
    var isSupportedInput: Bool {
        self == .jpeg || self == .heic || self == .png
    }

    static func from(sourceType identifier: String?) -> ImageFormat {
        guard let identifier, let type = UTType(identifier) else { return .unknown }
        if type.conforms(to: .jpeg) { return .jpeg }
        if type.conforms(to: .heic) || type.conforms(to: .heif) { return .heic }
        if type.conforms(to: .png) { return .png }
        return .unknown
    }

    static func from(fileExtension raw: String) -> ImageFormat {
        switch raw.lowercased() {
        case "jpg", "jpeg": return .jpeg
        case "heic", "heif": return .heic
        case "png": return .png
        default: return .unknown
        }
    }
}

/// Pixel dimensions stored in manifests and compression metadata.
struct ImageDimensions: Codable, Hashable, Sendable {
    var width: Int
    var height: Int

    static let zero = ImageDimensions(width: 0, height: 0)

    var isValid: Bool { width > 0 && height > 0 }
    var aspectRatio: Double { height > 0 ? Double(width) / Double(height) : 0 }
    var maxDimension: Int { max(width, height) }
}

/// Everything read from an image's metadata without fully decoding it.
struct ImageMetadata: Equatable, Sendable {
    /// Container format detected from the image source.
    let format: ImageFormat
    /// Pixel width before EXIF orientation is applied.
    let pixelWidth: Int
    /// Pixel height before EXIF orientation is applied.
    let pixelHeight: Int
    /// EXIF orientation (1...8). 1 means "up" / no transform.
    let orientation: UInt32
    /// Number of frames in the container (animated formats may have more).
    let frameCount: Int

    var isSupportedInput: Bool { format.isSupportedInput }

    var rawDimensions: ImageDimensions {
        ImageDimensions(width: pixelWidth, height: pixelHeight)
    }

    /// Orientation values 5...8 rotate the image by 90° or 270°.
    var swapsDimensions: Bool { (5...8).contains(orientation) }

    /// Dimensions after EXIF orientation is applied.
    var orientedDimensions: ImageDimensions {
        swapsDimensions
            ? ImageDimensions(width: pixelHeight, height: pixelWidth)
            : ImageDimensions(width: pixelWidth, height: pixelHeight)
    }
}

enum ImageMetadataError: Error, Equatable, Sendable {
    case unreadable
}

/// Reads dimensions, format and EXIF orientation with ImageIO.
enum ImageMetadataService {

    static func metadata(of data: Data) throws -> ImageMetadata {
        guard let source = ImageMetadataService.makeSource(data: data),
              let metadata = metadata(from: source) else {
            throw ImageMetadataError.unreadable
        }
        return metadata
    }

    static func metadata(at url: URL) throws -> ImageMetadata {
        guard let source = makeSource(url: url),
              let metadata = metadata(from: source) else {
            throw ImageMetadataError.unreadable
        }
        return metadata
    }

    /// Creates an ImageIO source without caching decoded pixels.
    static func makeSource(data: Data) -> CGImageSource? {
        CGImageSourceCreateWithData(
            data as CFData,
            [kCGImageSourceShouldCache: false] as CFDictionary
        )
    }

    static func makeSource(url: URL) -> CGImageSource? {
        CGImageSourceCreateWithURL(
            url as CFURL,
            [kCGImageSourceShouldCache: false] as CFDictionary
        )
    }

    /// Reads metadata from the first frame of `source`.
    static func metadata(from source: CGImageSource) -> ImageMetadata? {
        let count = CGImageSourceGetCount(source)
        guard count > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }
        let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        guard width > 0, height > 0 else { return nil }

        let rawOrientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
        let orientation = (1...8).contains(rawOrientation) ? rawOrientation : 1
        let format = ImageFormat.from(sourceType: CGImageSourceGetType(source) as String?)

        return ImageMetadata(
            format: format,
            pixelWidth: width,
            pixelHeight: height,
            orientation: orientation,
            frameCount: count
        )
    }
}
