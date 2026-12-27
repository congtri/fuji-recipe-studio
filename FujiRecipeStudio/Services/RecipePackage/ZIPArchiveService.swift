import Foundation
import zlib

/// Limits applied when creating and, more importantly, reading archives.
/// They protect the app from oversized or maliciously crafted `.frecipe` files.
struct ZIPArchiveLimits: Equatable, Sendable {
    var maxArchiveBytes: Int = 64 * 1024 * 1024
    var maxEntryCount: Int = 512
    var maxEntryUncompressedBytes: Int = 32 * 1024 * 1024
    var maxTotalUncompressedBytes: Int = 96 * 1024 * 1024
    var maxCompressionRatio: Double = 100
    var maxPathLength: Int = 256
    var maxPathComponents: Int = 8

    static let `default` = ZIPArchiveLimits()
}

enum ZIPArchiveError: Error, Equatable, Sendable {
    case invalidArchive
    case archiveTooLarge
    case tooManyEntries
    case unsafeEntryPath
    case duplicateEntry
    case unsupportedCompressionMethod
    case encryptedEntry
    case entryTooLarge
    case totalSizeTooLarge
    case compressionRatioTooHigh
    case checksumMismatch
}

/// An entry to write into a new archive.
struct ZIPArchiveEntryInput: Equatable, Sendable {
    let path: String
    let data: Data

    init(path: String, data: Data) {
        self.path = path
        self.data = data
    }
}

/// A validated, fully extracted archive entry.
struct ZIPArchiveEntry: Equatable, Sendable {
    let path: String
    let data: Data
    /// 0 = stored, 8 = deflate.
    let compressionMethod: UInt16
}

/// Minimal, native ZIP (PKZIP) reader/writer built on zlib. It supports the
/// stored and deflate methods, validates every path before use and never
/// writes extracted entries to disk by name, so path traversal cannot escape
/// a destination directory.
struct ZIPArchiveService: Sendable {
    let limits: ZIPArchiveLimits

    init(limits: ZIPArchiveLimits = .default) {
        self.limits = limits
    }

    // MARK: - Path safety

    /// Accepts only short, relative, ASCII file paths made of letters,
    /// digits, `.`, `_` and `-`. Rejects absolute paths, `..`, `.`, empty
    /// components, backslashes, drive letters and hidden files.
    static func validateEntryPath(_ path: String, limits: ZIPArchiveLimits = .default) throws {
        guard !path.isEmpty, path.utf8.count <= limits.maxPathLength else {
            throw ZIPArchiveError.unsafeEntryPath
        }
        guard !path.hasPrefix("/"), !path.hasSuffix("/"), !path.contains("\\"), !path.contains("\0"),
              !path.contains(":"), !path.contains("~") else {
            throw ZIPArchiveError.unsafeEntryPath
        }
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !components.isEmpty, components.count <= limits.maxPathComponents else {
            throw ZIPArchiveError.unsafeEntryPath
        }
        for component in components {
            guard !component.isEmpty, component != ".", component != "..",
                  let first = component.first, first != "." else {
                throw ZIPArchiveError.unsafeEntryPath
            }
            for scalar in component.unicodeScalars {
                let isAllowed = (scalar >= "a" && scalar <= "z")
                    || (scalar >= "A" && scalar <= "Z")
                    || (scalar >= "0" && scalar <= "9")
                    || scalar == "." || scalar == "_" || scalar == "-"
                guard isAllowed else { throw ZIPArchiveError.unsafeEntryPath }
            }
        }
    }

    // MARK: - Create

    /// Writes a deterministic ZIP archive. Entries keep the order given;
    /// timestamps are fixed so identical input produces identical bytes.
    func createArchive(entries: [ZIPArchiveEntryInput]) throws -> Data {
        guard entries.count <= limits.maxEntryCount else { throw ZIPArchiveError.tooManyEntries }

        let (dosTime, dosDate) = Self.fixedDOSTimestamp
        var seen = Set<String>()
        var localSection = Data()
        var centralSection = Data()
        var totalUncompressed = 0

        for entry in entries {
            let nameData = Data(entry.path.utf8)
            do {
                try Self.validateEntryPath(entry.path, limits: limits)
            } catch {
                throw ZIPArchiveError.unsafeEntryPath
            }
            guard seen.insert(entry.path).inserted else { throw ZIPArchiveError.duplicateEntry }
            guard entry.data.count <= limits.maxEntryUncompressedBytes else { throw ZIPArchiveError.entryTooLarge }
            totalUncompressed += entry.data.count
            guard totalUncompressed <= limits.maxTotalUncompressedBytes else { throw ZIPArchiveError.totalSizeTooLarge }

            let crc = Self.crc32(of: entry.data)
            var method: UInt16 = 0
            var payload = entry.data
            // Store already-compressed data (JPEG/PNG/HEIC) as-is; deflate
            // text/JSON only when it actually saves space.
            if !entry.data.isEmpty, !Self.isAlreadyCompressed(entry.data),
               let deflated = Self.deflateRaw(entry.data), deflated.count + 8 < entry.data.count {
                method = 8
                payload = deflated
            }

            let localOffset = UInt32(localSection.count)
            localSection.appendLE(UInt32(0x04034b50))
            localSection.appendLE(UInt16(20))
            localSection.appendLE(Self.utf8Flag)
            localSection.appendLE(method)
            localSection.appendLE(dosTime)
            localSection.appendLE(dosDate)
            localSection.appendLE(crc)
            localSection.appendLE(UInt32(payload.count))
            localSection.appendLE(UInt32(entry.data.count))
            localSection.appendLE(UInt16(nameData.count))
            localSection.appendLE(UInt16(0))
            localSection.append(nameData)
            localSection.append(payload)

            centralSection.appendLE(UInt32(0x02014b50))
            centralSection.appendLE(UInt16(0x031E)) // made by: Unix, version 3.0
            centralSection.appendLE(UInt16(20))
            centralSection.appendLE(Self.utf8Flag)
            centralSection.appendLE(method)
            centralSection.appendLE(dosTime)
            centralSection.appendLE(dosDate)
            centralSection.appendLE(crc)
            centralSection.appendLE(UInt32(payload.count))
            centralSection.appendLE(UInt32(entry.data.count))
            centralSection.appendLE(UInt16(nameData.count))
            centralSection.appendLE(UInt16(0)) // extra
            centralSection.appendLE(UInt16(0)) // comment
            centralSection.appendLE(UInt16(0)) // disk start
            centralSection.appendLE(UInt16(0)) // internal attributes
            centralSection.appendLE(UInt32(0o100644) << 16) // external attributes: regular file 0644
            centralSection.appendLE(localOffset)
            centralSection.append(nameData)
        }

        let centralOffset = localSection.count
        var archive = localSection
        archive.append(centralSection)
        archive.appendLE(UInt32(0x06054b50))
        archive.appendLE(UInt16(0))
        archive.appendLE(UInt16(0))
        archive.appendLE(UInt16(entries.count))
        archive.appendLE(UInt16(entries.count))
        archive.appendLE(UInt32(centralSection.count))
        archive.appendLE(UInt32(centralOffset))
        archive.appendLE(UInt16(0))

        guard archive.count <= limits.maxArchiveBytes else { throw ZIPArchiveError.archiveTooLarge }
        return archive
    }

    // MARK: - Read

    /// Validates the archive structure and safely extracts every entry into
    /// memory. Rejects multi-disk archives, Zip64 markers, encrypted entries,
    /// unsupported methods, unsafe paths, duplicates and size-limit violations.
    func readArchive(_ data: Data) throws -> [ZIPArchiveEntry] {
        let bytes = [UInt8](data)
        guard bytes.count >= Self.endOfCentralDirectorySize else { throw ZIPArchiveError.invalidArchive }
        guard bytes.count <= limits.maxArchiveBytes else { throw ZIPArchiveError.archiveTooLarge }

        // Locate the end-of-central-directory record (it may be followed by a
        // comment of up to 64 KB).
        let minimumEOCD = bytes.count - Self.endOfCentralDirectorySize - Int(UInt16.max)
        let searchStart = max(0, minimumEOCD)
        var eocdOffset: Int?
        var cursor = bytes.count - Self.endOfCentralDirectorySize
        while cursor >= searchStart {
            if Self.readUInt32(bytes, cursor) == 0x06054b50 {
                let commentLength = Int(Self.readUInt16(bytes, cursor + 20))
                if cursor + Self.endOfCentralDirectorySize + commentLength == bytes.count {
                    eocdOffset = cursor
                    break
                }
            }
            cursor -= 1
        }
        guard let eocd = eocdOffset else { throw ZIPArchiveError.invalidArchive }

        let diskNumber = Self.readUInt16(bytes, eocd + 4)
        let centralDisk = Self.readUInt16(bytes, eocd + 6)
        let entriesOnDisk = Self.readUInt16(bytes, eocd + 8)
        let totalEntries = Self.readUInt16(bytes, eocd + 10)
        let centralSize = Int(Self.readUInt32(bytes, eocd + 12))
        let centralOffset = Int(Self.readUInt32(bytes, eocd + 16))

        // Multi-disk and Zip64 archives are not supported by this format.
        guard diskNumber == 0, centralDisk == 0, entriesOnDisk == totalEntries,
              totalEntries != 0xFFFF, centralSize != 0xFFFF_FFFF, centralOffset != 0xFFFF_FFFF else {
            throw ZIPArchiveError.invalidArchive
        }
        guard totalEntries <= limits.maxEntryCount else { throw ZIPArchiveError.tooManyEntries }
        guard centralOffset >= 0, centralSize >= 0, centralOffset + centralSize <= eocd else {
            throw ZIPArchiveError.invalidArchive
        }

        var entries: [ZIPArchiveEntry] = []
        var seen = Set<String>()
        var totalExtracted = 0
        var position = centralOffset

        for _ in 0..<totalEntries {
            guard position + Self.centralHeaderSize <= centralOffset + centralSize,
                  Self.readUInt32(bytes, position) == 0x02014b50 else {
                throw ZIPArchiveError.invalidArchive
            }
            let flags = Self.readUInt16(bytes, position + 8)
            let method = Self.readUInt16(bytes, position + 10)
            let crc = Self.readUInt32(bytes, position + 16)
            let compressedSize = Int(Self.readUInt32(bytes, position + 20))
            let uncompressedSize = Int(Self.readUInt32(bytes, position + 24))
            let nameLength = Int(Self.readUInt16(bytes, position + 28))
            let extraLength = Int(Self.readUInt16(bytes, position + 30))
            let commentLength = Int(Self.readUInt16(bytes, position + 32))
            let localOffset = Int(Self.readUInt32(bytes, position + 42))

            guard position + Self.centralHeaderSize + nameLength + extraLength + commentLength <= centralOffset + centralSize else {
                throw ZIPArchiveError.invalidArchive
            }
            guard flags & 0x0001 == 0 else { throw ZIPArchiveError.encryptedEntry }
            guard let name = String(bytes: bytes[(position + Self.centralHeaderSize)..<(position + Self.centralHeaderSize + nameLength)], encoding: .utf8) else {
                throw ZIPArchiveError.invalidArchive
            }
            do {
                try Self.validateEntryPath(name, limits: limits)
            } catch {
                throw ZIPArchiveError.unsafeEntryPath
            }
            guard seen.insert(name).inserted else { throw ZIPArchiveError.duplicateEntry }
            guard method == 0 || method == 8 else { throw ZIPArchiveError.unsupportedCompressionMethod }
            guard uncompressedSize <= limits.maxEntryUncompressedBytes else { throw ZIPArchiveError.entryTooLarge }
            guard totalExtracted + uncompressedSize <= limits.maxTotalUncompressedBytes else {
                throw ZIPArchiveError.totalSizeTooLarge
            }
            if uncompressedSize > 64 * 1024 {
                guard compressedSize > 0,
                      Double(uncompressedSize) / Double(compressedSize) <= limits.maxCompressionRatio else {
                    throw ZIPArchiveError.compressionRatioTooHigh
                }
            }
            guard compressedSize >= 0, localOffset >= 0, localOffset + Self.localHeaderSize <= centralOffset else {
                throw ZIPArchiveError.invalidArchive
            }

            // Local file header: verify it matches the central directory.
            guard Self.readUInt32(bytes, localOffset) == 0x04034b50 else { throw ZIPArchiveError.invalidArchive }
            let localMethod = Self.readUInt16(bytes, localOffset + 8)
            let localNameLength = Int(Self.readUInt16(bytes, localOffset + 26))
            let localExtraLength = Int(Self.readUInt16(bytes, localOffset + 28))
            let localNameStart = localOffset + Self.localHeaderSize
            guard localNameStart + localNameLength + localExtraLength <= centralOffset,
                  localMethod == method,
                  localNameLength == nameLength,
                  String(bytes: bytes[localNameStart..<(localNameStart + localNameLength)], encoding: .utf8) == name else {
                throw ZIPArchiveError.invalidArchive
            }
            let payloadStart = localNameStart + localNameLength + localExtraLength
            guard payloadStart + compressedSize <= centralOffset else { throw ZIPArchiveError.invalidArchive }
            let payload = data.subdata(in: (data.startIndex + payloadStart)..<(data.startIndex + payloadStart + compressedSize))

            let extracted: Data
            if method == 0 {
                guard compressedSize == uncompressedSize else { throw ZIPArchiveError.invalidArchive }
                extracted = payload
            } else {
                extracted = try Self.inflateRaw(payload, expectedSize: uncompressedSize, limit: limits.maxEntryUncompressedBytes)
            }
            guard extracted.count == uncompressedSize, Self.crc32(of: extracted) == crc else {
                throw ZIPArchiveError.checksumMismatch
            }

            totalExtracted += uncompressedSize
            entries.append(ZIPArchiveEntry(path: name, data: extracted, compressionMethod: UInt16(method)))
            position += Self.centralHeaderSize + nameLength + extraLength + commentLength
        }

        guard position == centralOffset + centralSize else { throw ZIPArchiveError.invalidArchive }
        return entries
    }

    /// Validates the archive and returns its entries without exposing data.
    func validateArchive(_ data: Data) throws -> [String] {
        try readArchive(data).map(\.path)
    }

    // MARK: - Constants

    private static let localHeaderSize = 30
    private static let centralHeaderSize = 46
    private static let endOfCentralDirectorySize = 22
    private static let utf8Flag: UInt16 = 0x0800
    /// 2020-01-01 00:00:00 in DOS format.
    private static let fixedDOSTimestamp: (time: UInt16, date: UInt16) = (0, 0x5021)

    // MARK: - Byte helpers

    /// JPEG, PNG and ISO-BMFF (HEIC) payloads are already compressed.
    private static func isAlreadyCompressed(_ data: Data) -> Bool {
        let prefix = [UInt8](data.prefix(12))
        if prefix.count >= 3, prefix[0] == 0xFF, prefix[1] == 0xD8, prefix[2] == 0xFF { return true }
        if prefix.count >= 4, prefix[0] == 0x89, prefix[1] == 0x50, prefix[2] == 0x4E, prefix[3] == 0x47 { return true }
        if prefix.count >= 8, Array(prefix[4..<8]) == Array("ftyp".utf8) { return true }
        return false
    }

    private static func readUInt16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func readUInt32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }

    // MARK: - zlib

    static func crc32(of data: Data) -> UInt32 {
        guard !data.isEmpty else { return 0 }
        return data.withUnsafeBytes { raw in
            UInt32(zlib.crc32(0, raw.bindMemory(to: Bytef.self).baseAddress, uInt(data.count)))
        }
    }

    private static func deflateRaw(_ data: Data) -> Data? {
        guard !data.isEmpty else { return nil }
        var stream = z_stream()
        let status = deflateInit2_(
            &stream,
            Z_DEFAULT_COMPRESSION,
            Z_DEFLATED,
            -MAX_WBITS,
            8,
            Z_DEFAULT_STRATEGY,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard status == Z_OK else { return nil }
        defer { deflateEnd(&stream) }

        let chunkSize = 64 * 1024
        var buffer = [UInt8](repeating: 0, count: chunkSize)
        var output = Data()
        var result: Int32 = Z_OK

        data.withUnsafeBytes { raw in
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: raw.bindMemory(to: Bytef.self).baseAddress)
            stream.avail_in = uInt(data.count)
            repeat {
                let produced = buffer.withUnsafeMutableBytes { outRaw -> Int in
                    stream.next_out = outRaw.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    result = deflate(&stream, Z_FINISH)
                    return chunkSize - Int(stream.avail_out)
                }
                if produced > 0 {
                    output.append(contentsOf: buffer[0..<produced])
                }
                if result != Z_OK && result != Z_STREAM_END { break }
            } while result != Z_STREAM_END
        }
        return result == Z_STREAM_END ? output : nil
    }

    private static func inflateRaw(_ data: Data, expectedSize: Int, limit: Int) throws -> Data {
        guard expectedSize <= limit else { throw ZIPArchiveError.entryTooLarge }
        guard !data.isEmpty else {
            if expectedSize == 0 { return Data() }
            throw ZIPArchiveError.invalidArchive
        }
        var stream = z_stream()
        guard inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw ZIPArchiveError.invalidArchive
        }
        defer { inflateEnd(&stream) }

        let chunkSize = 64 * 1024
        var buffer = [UInt8](repeating: 0, count: chunkSize)
        var output = Data()
        output.reserveCapacity(min(expectedSize, 8 * 1024 * 1024))
        var finished = false

        try data.withUnsafeBytes { raw in
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: raw.bindMemory(to: Bytef.self).baseAddress)
            stream.avail_in = uInt(data.count)
            while true {
                let produced = buffer.withUnsafeMutableBytes { outRaw -> Int in
                    stream.next_out = outRaw.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    let status = inflate(&stream, Z_NO_FLUSH)
                    if status == Z_STREAM_END {
                        finished = true
                    } else if status != Z_OK {
                        finished = false
                    }
                    return chunkSize - Int(stream.avail_out)
                }
                if output.count + produced > limit {
                    throw ZIPArchiveError.entryTooLarge
                }
                if produced > 0 {
                    output.append(contentsOf: buffer[0..<produced])
                }
                if finished { break }
                if stream.avail_in == 0 && produced == 0 {
                    throw ZIPArchiveError.invalidArchive
                }
            }
        }
        guard finished, output.count == expectedSize else { throw ZIPArchiveError.invalidArchive }
        return output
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
