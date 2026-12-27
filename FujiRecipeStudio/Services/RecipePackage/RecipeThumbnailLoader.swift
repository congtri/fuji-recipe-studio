import AppKit
import CoreGraphics
import Foundation
import ImageIO

/// Loads Recipe Library thumbnails without touching full-resolution sample
/// photos. Decoded `NSImage`s are cached on the main actor, raw bytes are
/// cached by `RecipeThumbnailCache`, and decoding runs off the main thread.
@MainActor
final class RecipeThumbnailLoader {
    private let cache: RecipeThumbnailCache
    private let service: RecipePackageService
    private let decoded = NSCache<NSString, NSImage>()
    private var decodedKeysByRecipe: [UUID: Set<String>] = [:]
    private var inFlight: [String: Task<NSImage?, Never>] = [:]

    init(cache: RecipeThumbnailCache, service: RecipePackageService) {
        self.cache = cache
        self.service = service
        decoded.countLimit = 256
        decoded.totalCostLimit = 64 * 1024 * 1024
    }

    /// Synchronous memory hit; used to avoid flicker when scrolling.
    func cachedImage(recipeID: UUID, checksum: String?) -> NSImage? {
        guard let checksum, let normalized = ChecksumService.normalized(checksum) else { return nil }
        return decoded.object(forKey: Self.key(recipeID: recipeID, checksum: normalized) as NSString)
    }

    /// Returns the decoded thumbnail for `checksum`, loading it asynchronously
    /// when needed. Concurrent requests for the same thumbnail share one load.
    func image(for recipeID: UUID, checksum: String?) async -> NSImage? {
        guard let checksum, let normalized = ChecksumService.normalized(checksum) else { return nil }
        let cacheKey = Self.key(recipeID: recipeID, checksum: normalized)
        if let cached = decoded.object(forKey: cacheKey as NSString) {
            return cached
        }
        if let running = inFlight[cacheKey] {
            return await running.value
        }

        let cache = self.cache
        let service = self.service
        let task = Task<NSImage?, Never> {
            let data = await cache.data(recipeID: recipeID, checksum: normalized) {
                service.thumbnailData(for: recipeID, expectedChecksum: normalized)
            }
            guard let data, let decodedImage = await Self.decodeThumbnail(data) else { return nil }
            let cgImage = decodedImage.image
            return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        }
        inFlight[cacheKey] = task
        let image = await task.value
        inFlight[cacheKey] = nil

        if let image {
            let cost = Int(image.size.width * image.size.height * 4)
            decoded.setObject(image, forKey: cacheKey as NSString, cost: cost)
            decodedKeysByRecipe[recipeID, default: []].insert(cacheKey)
        }
        return image
    }

    /// Drops decoded and cached thumbnails of a recipe. Call after a save that
    /// may have produced a new thumbnail checksum, and after deletion.
    func invalidate(recipeID: UUID) {
        for key in decodedKeysByRecipe[recipeID] ?? [] {
            decoded.removeObject(forKey: key as NSString)
        }
        decodedKeysByRecipe[recipeID] = nil
        Task { await cache.invalidate(recipeID: recipeID) }
    }

    func removeAll() {
        decoded.removeAllObjects()
        decodedKeysByRecipe.removeAll()
        Task { await cache.removeAll() }
    }

    /// Nonisolated async function: runs on the cooperative pool, never on the
    /// main actor. Thumbnails are decoded at their stored size (max 640 px).
    nonisolated static func decodeThumbnail(_ data: Data) async -> SendableCGImage? {
        guard let source = CGImageSourceCreateWithData(
            data as CFData,
            [kCGImageSourceShouldCache: false] as CFDictionary
        ) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 640,
            kCGImageSourceShouldCacheImmediately: true
        ]
        if let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            return SendableCGImage(image: image)
        }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return SendableCGImage(image: image)
    }

    private static func key(recipeID: UUID, checksum: String) -> String {
        "\(recipeID.uuidString.lowercased())|\(checksum)"
    }
}
