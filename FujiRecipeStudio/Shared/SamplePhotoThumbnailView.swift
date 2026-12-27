import AppKit
import CoreGraphics
import ImageIO
import SwiftUI

/// Small thumbnail for one sample photo's file (the managed original or the
/// optimized copy). ImageIO downsamples the file off the main thread and the
/// decoded image is cached, so large originals are never decoded at full size
/// just to draw a 42×32 strip item.
struct SamplePhotoThumbnailView: View {
    let url: URL?
    /// Changes whenever the underlying image changes, so replaced photos with
    /// the same URL never reuse a stale cached thumbnail.
    let version: String
    var maxPixelSize: Int = 128

    @State private var image: NSImage?

    private var loadID: String {
        "\(url?.path ?? "")|\(version)|\(maxPixelSize)"
    }

    var body: some View {
        ZStack {
            Color.wbFrame
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.medium)
                    .scaledToFill()
            }
        }
        .clipped()
        .task(id: loadID) {
            guard let url else {
                image = nil
                return
            }
            let loaded = await SamplePhotoThumbnailCache.shared.image(
                for: url,
                version: version,
                maxPixelSize: maxPixelSize
            )
            if !Task.isCancelled {
                image = loaded
            }
        }
    }
}

/// Decoded image cache keyed by file URL, image version (checksum) and pixel
/// size. Shared by the editor's sample photo strip (small 128 px thumbnails)
/// and the Recipe Library carousel (optimized photos downsampled to 1024 px),
/// so navigating between images or re-rendering a card never decodes the same
/// file twice.
@MainActor
final class SamplePhotoThumbnailCache {
    static let shared = SamplePhotoThumbnailCache()

    private let cache = NSCache<NSString, NSImage>()
    private var inFlight: [String: Task<NSImage?, Never>] = [:]

    private init() {
        // Holds a screenful of ~1024 px carousel photos plus small strip thumbnails.
        cache.countLimit = 300
        cache.totalCostLimit = 64 * 1024 * 1024
    }

    /// Synchronous memory hit, used to render an already-decoded image on the
    /// first frame when navigating back to it.
    func cachedImage(for url: URL, version: String, maxPixelSize: Int) -> NSImage? {
        cache.object(forKey: Self.key(url: url, version: version, maxPixelSize: maxPixelSize) as NSString)
    }

    func image(for url: URL, version: String, maxPixelSize: Int) async -> NSImage? {
        let key = Self.key(url: url, version: version, maxPixelSize: maxPixelSize)
        if let cached = cache.object(forKey: key as NSString) {
            return cached
        }
        if let running = inFlight[key] {
            return await running.value
        }
        let task = Task<NSImage?, Never> {
            guard let decoded = await Self.decode(url: url, maxPixelSize: maxPixelSize) else {
                return nil
            }
            let cgImage = decoded.image
            return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        }
        inFlight[key] = task
        let image = await task.value
        inFlight[key] = nil
        if let image {
            let cost = Int(image.size.width * image.size.height * 4)
            cache.setObject(image, forKey: key as NSString, cost: cost)
        }
        return image
    }

    private static func key(url: URL, version: String, maxPixelSize: Int) -> String {
        "\(url.path)|\(version)|\(maxPixelSize)"
    }

    /// Nonisolated async function: decoding runs on the cooperative pool.
    nonisolated static func decode(url: URL, maxPixelSize: Int) async -> SendableCGImage? {
        guard let source = CGImageSourceCreateWithURL(
            url as CFURL,
            [kCGImageSourceShouldCache: false] as CFDictionary
        ) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        if let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            return SendableCGImage(image: image)
        }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return SendableCGImage(image: image)
    }
}
