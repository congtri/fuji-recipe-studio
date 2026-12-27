import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
import zlib
@testable import FujiRecipeStudio

enum TestImageError: Error {
    case cannotEncode
}

/// Generates deterministic test images (smooth gradients or pseudo-random
/// noise) in JPEG, PNG or HEIC, optionally carrying an EXIF orientation.
enum TestImageFactory {
    static func makeImage(
        width: Int,
        height: Int,
        format: ImageFormat = .jpeg,
        quality: Double = 0.9,
        exifOrientation: UInt32? = nil,
        seed: UInt8 = 1,
        noisy: Bool = false
    ) throws -> Data {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width * 4,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ),
              let raw = context.data else {
            throw TestImageError.cannotEncode
        }
        let pixels = raw.bindMemory(to: UInt8.self, capacity: width * height * 4)
        var state = UInt32(seed) &* 2_654_435_761 &+ 12_345
        func nextByte() -> UInt8 {
            state = state &* 1_664_525 &+ 1_013_904_223
            return UInt8((state >> 16) & 0xFF)
        }
        for y in 0..<height {
            for x in 0..<width {
                let index = (y * width + x) * 4
                if noisy {
                    pixels[index] = nextByte()
                    pixels[index + 1] = nextByte()
                    pixels[index + 2] = nextByte()
                } else {
                    let fx = Double(x) / Double(max(width - 1, 1))
                    let fy = Double(y) / Double(max(height - 1, 1))
                    let checker: Double = ((x / 48) + (y / 48)) % 2 == 0 ? 0.10 : 0.0
                    pixels[index] = UInt8(min(255, max(0, fx * 170 + checker * 255 + Double(seed % 50))))
                    pixels[index + 1] = UInt8(min(255, max(0, fy * 150 + 70 + checker * 110)))
                    pixels[index + 2] = UInt8(min(255, max(0, (1 - fx) * 130 + 80 + checker * 70)))
                }
                pixels[index + 3] = 255
            }
        }
        guard let image = context.makeImage() else { throw TestImageError.cannotEncode }
        let type: UTType
        switch format {
        case .jpeg: type = .jpeg
        case .png: type = .png
        case .heic: type = .heic
        case .unknown: type = .jpeg
        }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output,
            type.identifier as CFString,
            1,
            nil
        ) else {
            throw TestImageError.cannotEncode
        }
        var properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        if let exifOrientation {
            properties[kCGImagePropertyOrientation] = exifOrientation
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw TestImageError.cannotEncode }
        return output as Data
    }

    static func jpeg(width: Int, height: Int, seed: UInt8 = 1, noisy: Bool = false) throws -> Data {
        try makeImage(width: width, height: height, format: .jpeg, quality: 0.95, seed: seed, noisy: noisy)
    }

    static func png(width: Int, height: Int, seed: UInt8 = 2) throws -> Data {
        try makeImage(width: width, height: height, format: .png, seed: seed)
    }

    /// Returns HEIC data, or `nil` when the system cannot encode HEIC.
    static func heic(width: Int, height: Int, seed: UInt8 = 3) -> Data? {
        try? makeImage(width: width, height: height, format: .heic, quality: 0.9, seed: seed)
    }
}

/// Creates and removes a temporary workspace directory.
final class TestWorkspace {
    let root: URL

    init(_ label: String = "Package") {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FujiRecipeStudio\(label)Tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    var packagesDirectory: URL { root.appendingPathComponent("RecipePackages", isDirectory: true) }
    var assetsDirectory: URL { root.appendingPathComponent("RecipeAssets", isDirectory: true) }

    func write(_ data: Data, to name: String) -> URL {
        let url = root.appendingPathComponent(name)
        try? data.write(to: url)
        return url
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: root)
    }
}

/// Helpers for building and inspecting packages in tests.
enum TestPackageToolbox {
    /// A recipe with non-default settings so configuration round-trips are meaningful.
    static func makeRecipe(
        id: UUID = UUID(),
        name: String = "Classic Chrome",
        coverPhotoID: String? = nil
    ) -> Recipe {
        var parameters = RecipeParameters()
        parameters.whiteBalance = .shade
        parameters.wbShiftR = 4
        parameters.wbShiftB = -2
        parameters.dynamicRange = .dr200
        parameters.highlight = -1.5
        parameters.shadow = 2.5
        parameters.color = 3
        parameters.sharpness = 2
        parameters.clarity = 1
        parameters.grainRoughness = .strong
        parameters.grainSize = .large
        parameters.colorChromeEffect = .strong
        parameters.colorChromeFXBlue = .weak
        return Recipe(
            id: id,
            name: name,
            filmSimulation: .classicChrome,
            parameters: parameters,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_100),
            cameraModel: .xt5,
            previewMode: .live,
            coverPhotoID: coverPhotoID
        )
    }

    static func makeService(
        root: URL,
        compression: ImageCompressionConfiguration = .standard,
        thumbnail: ThumbnailConfiguration = .standard,
        zipLimits: ZIPArchiveLimits = .default
    ) -> RecipePackageService {
        RecipePackageService(
            rootDirectory: root,
            compressionConfiguration: compression,
            thumbnailConfiguration: thumbnail,
            zipLimits: zipLimits,
            applicationVersion: "1.0.0"
        )
    }

    /// Adds a photo to `assets` using `data` and returns the updated assets + record.
    static func addPhoto(
        _ data: Data,
        fileExtension: String = "jpg",
        to assets: RecipeAssets,
        replacing: String? = nil,
        service: RecipePackageService
    ) throws -> (assets: RecipeAssets, photo: RecipePhotoAsset) {
        try service.addPhoto(
            originalData: data,
            originalExtension: fileExtension,
            to: assets,
            replacingPhotoID: replacing
        )
    }

    static func entries(in archive: Data) throws -> [ZIPArchiveEntry] {
        try ZIPArchiveService().readArchive(archive)
    }

    static func payloads(in archive: Data) throws -> [String: Data] {
        var result: [String: Data] = [:]
        for entry in try entries(in: archive) {
            result[entry.path] = entry.data
        }
        return result
    }

    static func manifest(in archive: Data) throws -> RecipePackageManifest {
        let data = try XCTUnwrap(try payloads(in: archive)["manifest.json"])
        return try JSONDecoder().decode(RecipePackageManifest.self, from: data)
    }

    static func recipeJSON(in archive: Data) throws -> [String: Any] {
        let data = try XCTUnwrap(try payloads(in: archive)["recipe.json"])
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// Rebuilds an archive after letting `modify` edit its payload dictionary.
    static func rebuild(
        _ archive: Data,
        modify: (inout [String: Data]) throws -> Void
    ) throws -> Data {
        let original = try entries(in: archive)
        var payloads = try payloads(in: archive)
        try modify(&payloads)
        let orderedPaths = original.map(\.path).filter { payloads[$0] != nil }
            + payloads.keys.filter { key in !original.contains(where: { $0.path == key }) }.sorted()
        let inputs = orderedPaths.compactMap { path -> ZIPArchiveEntryInput? in
            guard let data = payloads[path] else { return nil }
            return ZIPArchiveEntryInput(path: path, data: data)
        }
        return try ZIPArchiveService().createArchive(entries: inputs)
    }

    // MARK: - Raw ZIP construction for hostile archives

    /// Builds a ZIP with complete control over entry names, data and header
    /// flags, bypassing the validating writer. Used to exercise the reader.
    static func rawZip(
        entries: [(name: String, data: Data, flags: UInt16, method: UInt16)],
        diskNumber: UInt16 = 0
    ) -> Data {
        var local = Data()
        var central = Data()
        for entry in entries {
            let nameData = Data(entry.name.utf8)
            let crc = UInt32(zlib.crc32(0, [UInt8](entry.data), uInt(entry.data.count)))
            let offset = UInt32(local.count)
            local.appendLE(UInt32(0x04034b50))
            local.appendLE(UInt16(20))
            local.appendLE(entry.flags)
            local.appendLE(entry.method)
            local.appendLE(UInt16(0))
            local.appendLE(UInt16(0x5021))
            local.appendLE(crc)
            local.appendLE(UInt32(entry.data.count))
            local.appendLE(UInt32(entry.data.count))
            local.appendLE(UInt16(nameData.count))
            local.appendLE(UInt16(0))
            local.append(nameData)
            local.append(entry.data)

            central.appendLE(UInt32(0x02014b50))
            central.appendLE(UInt16(0x031E))
            central.appendLE(UInt16(20))
            central.appendLE(entry.flags)
            central.appendLE(entry.method)
            central.appendLE(UInt16(0))
            central.appendLE(UInt16(0x5021))
            central.appendLE(crc)
            central.appendLE(UInt32(entry.data.count))
            central.appendLE(UInt32(entry.data.count))
            central.appendLE(UInt16(nameData.count))
            central.appendLE(UInt16(0))
            central.appendLE(UInt16(0))
            central.appendLE(UInt16(0))
            central.appendLE(UInt16(0))
            central.appendLE(UInt32(0o100644) << 16)
            central.appendLE(offset)
            central.append(nameData)
        }
        var archive = local
        archive.append(central)
        archive.appendLE(UInt32(0x06054b50))
        archive.appendLE(diskNumber)
        archive.appendLE(diskNumber)
        archive.appendLE(UInt16(entries.count))
        archive.appendLE(UInt16(entries.count))
        archive.appendLE(UInt32(central.count))
        archive.appendLE(UInt32(local.count))
        archive.appendLE(UInt16(0))
        return archive
    }
}

/// Thread-safe counter/recorder for cache source closures.
final class CacheProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var callCount = 0
    private var mainThreadCalls = 0

    func record() {
        lock.lock()
        defer { lock.unlock() }
        callCount += 1
        if Thread.isMainThread { mainThreadCalls += 1 }
    }

    var calls: Int {
        lock.lock()
        defer { lock.unlock() }
        return callCount
    }

    var callsOnMainThread: Int {
        lock.lock()
        defer { lock.unlock() }
        return mainThreadCalls
    }
}

private extension Data {
    mutating func appendLE(_ value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
    }

    mutating func appendLE(_ value: UInt32) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 24) & 0xFF))
    }
}
