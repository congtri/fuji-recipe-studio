import CoreGraphics
import Foundation

/// Wrapper that lets an immutable `CGImage` cross concurrency boundaries.
struct SendableCGImage: @unchecked Sendable {
    let image: CGImage
}

/// Two-level thumbnail cache (in-memory + on-disk) keyed by recipe id and
/// thumbnail checksum.
///
/// The checksum is part of every key, so a regenerated thumbnail with a new
/// checksum can never hit an older cached image; old files for the recipe are
/// pruned when the new checksum is written. All operations run on the actor's
/// executor, never on the main thread.
actor RecipeThumbnailCache {
    private let directory: URL
    private let memory = NSCache<NSString, NSData>()
    private let fileManager = FileManager.default
    /// Memory-cache keys per recipe so invalidation can enumerate them.
    private var keysByRecipe: [UUID: Set<String>] = [:]

    init(directory: URL, memoryLimitBytes: Int = 32 * 1024 * 1024) {
        self.directory = directory
        memory.totalCostLimit = memoryLimitBytes
        memory.countLimit = 256
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Disk location of a cached thumbnail: `<directory>/<recipeID>/<hex>.jpg`.
    nonisolated func diskURL(recipeID: UUID, checksum: String) -> URL? {
        guard let hex = ChecksumService.hexPart(checksum) else { return nil }
        return directory
            .appendingPathComponent(recipeID.uuidString.lowercased(), isDirectory: true)
            .appendingPathComponent("\(hex).jpg", isDirectory: false)
    }

    /// Disk location of a cached thumbnail when one exists for the checksum.
    nonisolated func existingDiskURL(recipeID: UUID, checksum: String) -> URL? {
        guard let url = diskURL(recipeID: recipeID, checksum: checksum),
              FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        return url
    }

    /// Returns thumbnail bytes for `checksum` from memory, then disk, then
    /// `source`. Every result is verified against `checksum` before it is
    /// returned or cached.
    func data(
        recipeID: UUID,
        checksum: String,
        source: @Sendable () async -> Data?
    ) async -> Data? {
        guard let normalized = ChecksumService.normalized(checksum) else { return nil }
        let key = Self.cacheKey(recipeID: recipeID, checksum: normalized)

        if let cached = memory.object(forKey: key as NSString) {
            return cached as Data
        }

        if let url = diskURL(recipeID: recipeID, checksum: normalized) {
            if let disk = try? Data(contentsOf: url), ChecksumService.verify(disk, matches: normalized) {
                memory.setObject(disk as NSData, forKey: key as NSString, cost: disk.count)
                keysByRecipe[recipeID, default: []].insert(key)
                return disk
            }
            // Stale or damaged cache file: drop it and fall through to source.
            try? fileManager.removeItem(at: url)
        }

        guard let loaded = await source(), ChecksumService.verify(loaded, matches: normalized) else {
            return nil
        }
        store(loaded, recipeID: recipeID, checksum: normalized)
        return loaded
    }

    /// Stores verified bytes in memory and on disk. Best effort: cache write
    /// failures never affect the recipe itself.
    func store(_ data: Data, recipeID: UUID, checksum: String) {
        guard let normalized = ChecksumService.normalized(checksum),
              ChecksumService.verify(data, matches: normalized) else {
            return
        }
        let key = Self.cacheKey(recipeID: recipeID, checksum: normalized)
        memory.setObject(data as NSData, forKey: key as NSString, cost: data.count)
        keysByRecipe[recipeID, default: []].insert(key)

        guard let url = diskURL(recipeID: recipeID, checksum: normalized) else { return }
        let recipeDirectory = url.deletingLastPathComponent()
        do {
            try fileManager.createDirectory(at: recipeDirectory, withIntermediateDirectories: true)
            let fileName = url.lastPathComponent
            if let files = try? fileManager.contentsOfDirectory(
                at: recipeDirectory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) {
                for file in files where file.lastPathComponent != fileName {
                    try? fileManager.removeItem(at: file)
                }
            }
            try data.write(to: url, options: .atomic)
        } catch {
            // Cache writes are best effort.
        }
    }

    /// Bytes currently held in the memory cache, if any.
    func cachedData(recipeID: UUID, checksum: String) -> Data? {
        guard let normalized = ChecksumService.normalized(checksum) else { return nil }
        return memory.object(forKey: Self.cacheKey(recipeID: recipeID, checksum: normalized) as NSString) as Data?
    }

    /// Removes memory entries and the disk folder of one recipe.
    func invalidate(recipeID: UUID) {
        for key in keysByRecipe[recipeID] ?? [] {
            memory.removeObject(forKey: key as NSString)
        }
        keysByRecipe[recipeID] = nil
        try? fileManager.removeItem(at: directory.appendingPathComponent(recipeID.uuidString.lowercased(), isDirectory: true))
    }

    func removeAll() {
        memory.removeAllObjects()
        keysByRecipe.removeAll()
        try? fileManager.removeItem(at: directory)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private static func cacheKey(recipeID: UUID, checksum: String) -> String {
        "\(recipeID.uuidString.lowercased())|\(checksum)"
    }
}
