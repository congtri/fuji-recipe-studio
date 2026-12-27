import XCTest
@testable import FujiRecipeStudio

/// ZIPArchiveService tests: round-trips, determinism, path traversal
/// protection and archive / decompression limits (sections 10 and 12.7).
final class RecipePackageZIPTests: XCTestCase {

    func testCreateAndReadRoundTripStoresImagesAndDeflatesText() throws {
        let service = ZIPArchiveService()
        let text = Data(String(repeating: "{\"key\":\"value\",\"items\":[1,2,3]}\n", count: 400).utf8)
        let jpeg = try TestImageFactory.jpeg(width: 200, height: 150)
        let entries = [
            ZIPArchiveEntryInput(path: "manifest.json", data: text),
            ZIPArchiveEntryInput(path: "photos/sample_01.jpg", data: jpeg)
        ]

        let archive = try service.createArchive(entries: entries)
        let read = try service.readArchive(archive)
        XCTAssertEqual(read.map(\.path), ["manifest.json", "photos/sample_01.jpg"])
        XCTAssertEqual(read[0].data, text)
        XCTAssertEqual(read[0].compressionMethod, 8, "JSON text is deflated")
        XCTAssertEqual(read[1].data, jpeg)
        XCTAssertEqual(read[1].compressionMethod, 0, "JPEG payloads are stored as-is")
        XCTAssertLessThan(archive.count, text.count + jpeg.count)

        // Output is deterministic: identical input produces identical bytes.
        XCTAssertEqual(try service.createArchive(entries: entries), archive)
        XCTAssertEqual(try service.validateArchive(archive), ["manifest.json", "photos/sample_01.jpg"])
    }

    func testUnsafeEntryPathsAreRejectedOnCreate() {
        let service = ZIPArchiveService()
        let unsafePaths = [
            "../evil.txt",
            "/etc/passwd",
            "photos/../../evil.jpg",
            "photos\\sample_01.jpg",
            "photos//sample_01.jpg",
            "./manifest.json",
            ".hidden",
            "photos/..",
            "a/b/../../../x",
            "C:evil.txt",
            "photos/sample 01.jpg",
            "",
            "photos/sample\u{0}01.jpg",
            String(repeating: "a", count: 300)
        ]
        for path in unsafePaths {
            XCTAssertThrowsError(
                try service.createArchive(entries: [.init(path: path, data: Data("x".utf8))]),
                "Expected \(path.debugDescription) to be rejected"
            ) { error in
                XCTAssertEqual(error as? ZIPArchiveError, .unsafeEntryPath, "for \(path.debugDescription)")
            }
        }
        XCTAssertNoThrow(try service.createArchive(entries: [.init(path: "photos/sample_01.jpg", data: Data("x".utf8))]))
        XCTAssertNoThrow(try service.createArchive(entries: [.init(path: "thumbnail.jpg", data: Data("x".utf8))]))
    }

    func testReaderRejectsPathTraversalInCraftedArchives() {
        let service = ZIPArchiveService()
        let traversal = TestPackageToolbox.rawZip(entries: [
            ("manifest.json", Data("{}".utf8), 0, 0),
            ("../evil.txt", Data("boom".utf8), 0, 0)
        ])
        XCTAssertThrowsError(try service.readArchive(traversal)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .unsafeEntryPath)
        }

        let absolute = TestPackageToolbox.rawZip(entries: [("/abs/path.txt", Data("boom".utf8), 0, 0)])
        XCTAssertThrowsError(try service.readArchive(absolute)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .unsafeEntryPath)
        }

        let backslash = TestPackageToolbox.rawZip(entries: [("photos\\x.jpg", Data("boom".utf8), 0, 0)])
        XCTAssertThrowsError(try service.readArchive(backslash)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .unsafeEntryPath)
        }
    }

    func testDuplicateEntriesAreRejected() {
        let service = ZIPArchiveService()
        XCTAssertThrowsError(try service.createArchive(entries: [
            .init(path: "manifest.json", data: Data("1".utf8)),
            .init(path: "manifest.json", data: Data("2".utf8))
        ])) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .duplicateEntry)
        }

        let duplicate = TestPackageToolbox.rawZip(entries: [
            ("manifest.json", Data("{}".utf8), 0, 0),
            ("manifest.json", Data("{}".utf8), 0, 0)
        ])
        XCTAssertThrowsError(try service.readArchive(duplicate)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .duplicateEntry)
        }
    }

    func testCorruptedAndTruncatedArchivesAreRejected() throws {
        let service = ZIPArchiveService()
        let archive = try service.createArchive(entries: [
            .init(path: "manifest.json", data: Data("{\"format\":\"frecipe\"}".utf8)),
            .init(path: "photos/sample_01.jpg", data: Data("payload-bytes".utf8))
        ])

        XCTAssertThrowsError(try service.readArchive(Data()))
        XCTAssertThrowsError(try service.readArchive(Data("not a zip at all".utf8)))
        XCTAssertThrowsError(try service.readArchive(archive.prefix(archive.count - 10)))
        XCTAssertThrowsError(try service.readArchive(archive + Data("trailing".utf8)))

        // A CRC mismatch inside a stored payload is detected.
        var raw = TestPackageToolbox.rawZip(entries: [("photos/sample_01.jpg", Data("payload-data".utf8), 0, 0)])
        let payloadOffset = 30 + "photos/sample_01.jpg".utf8.count
        raw[payloadOffset] ^= 0xFF
        XCTAssertThrowsError(try service.readArchive(raw)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .checksumMismatch)
        }
    }

    func testEncryptedUnsupportedAndMultiDiskArchivesAreRejected() throws {
        let service = ZIPArchiveService()

        let encrypted = TestPackageToolbox.rawZip(entries: [("photos/sample_01.jpg", Data("data".utf8), 0x0001, 0)])
        XCTAssertThrowsError(try service.readArchive(encrypted)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .encryptedEntry)
        }

        let unsupportedMethod = TestPackageToolbox.rawZip(entries: [("photos/sample_01.jpg", Data("data".utf8), 0, 12)])
        XCTAssertThrowsError(try service.readArchive(unsupportedMethod)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .unsupportedCompressionMethod)
        }

        let multiDisk = TestPackageToolbox.rawZip(entries: [("manifest.json", Data("{}".utf8), 0, 0)], diskNumber: 1)
        XCTAssertThrowsError(try service.readArchive(multiDisk)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .invalidArchive)
        }

        // Zip64 markers in the end-of-central-directory record are rejected.
        var zip64Marker = TestPackageToolbox.rawZip(entries: [("manifest.json", Data("{}".utf8), 0, 0)])
        let eocd = zip64Marker.count - 22
        zip64Marker[eocd + 10] = 0xFF
        zip64Marker[eocd + 11] = 0xFF
        XCTAssertThrowsError(try service.readArchive(zip64Marker)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .invalidArchive)
        }
    }

    func testArchiveAndDecompressionSizeLimitsAreEnforced() throws {
        // Entry count limit.
        var smallCount = ZIPArchiveLimits.default
        smallCount.maxEntryCount = 2
        let countService = ZIPArchiveService(limits: smallCount)
        let threeEntries = (0..<3).map { ZIPArchiveEntryInput(path: "file\($0).json", data: Data("{}".utf8)) }
        XCTAssertThrowsError(try countService.createArchive(entries: threeEntries)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .tooManyEntries)
        }
        let threeRaw = TestPackageToolbox.rawZip(entries: (0..<3).map { ("file\($0).json", Data("{}".utf8), 0, 0) })
        XCTAssertThrowsError(try countService.readArchive(threeRaw)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .tooManyEntries)
        }

        // Whole archive size limit, checked before parsing. The payload is
        // pseudo-random so deflate cannot shrink it below the limit.
        var tinyArchive = ZIPArchiveLimits.default
        tinyArchive.maxArchiveBytes = 200
        let archiveService = ZIPArchiveService(limits: tinyArchive)
        var state: UInt32 = 12_345
        let incompressible = Data((0..<400).map { _ -> UInt8 in
            state = state &* 1_664_525 &+ 1_013_904_223
            return UInt8((state >> 16) & 0xFF)
        })
        XCTAssertThrowsError(try archiveService.createArchive(entries: [
            .init(path: "manifest.json", data: incompressible)
        ])) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .archiveTooLarge)
        }
        let bigRaw = TestPackageToolbox.rawZip(entries: [("manifest.json", Data(repeating: 0x41, count: 400), 0, 0)])
        XCTAssertThrowsError(try archiveService.readArchive(bigRaw)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .archiveTooLarge)
        }

        // Per-entry uncompressed size limit.
        var tinyEntry = ZIPArchiveLimits.default
        tinyEntry.maxEntryUncompressedBytes = 100
        let entryService = ZIPArchiveService(limits: tinyEntry)
        XCTAssertThrowsError(try entryService.createArchive(entries: [
            .init(path: "manifest.json", data: Data(repeating: 0x41, count: 200))
        ])) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .entryTooLarge)
        }
        let oversizedRaw = TestPackageToolbox.rawZip(entries: [("manifest.json", Data(repeating: 0x41, count: 200), 0, 0)])
        XCTAssertThrowsError(try entryService.readArchive(oversizedRaw)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .entryTooLarge)
        }

        // Total decompressed size limit across entries.
        var tinyTotal = ZIPArchiveLimits.default
        tinyTotal.maxEntryUncompressedBytes = 1_000
        tinyTotal.maxTotalUncompressedBytes = 150
        let totalService = ZIPArchiveService(limits: tinyTotal)
        let twoEntries = [
            ZIPArchiveEntryInput(path: "recipe.json", data: Data(repeating: 0x41, count: 100)),
            ZIPArchiveEntryInput(path: "manifest.json", data: Data(repeating: 0x42, count: 100))
        ]
        XCTAssertThrowsError(try totalService.createArchive(entries: twoEntries)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .totalSizeTooLarge)
        }
        let totalRaw = TestPackageToolbox.rawZip(entries: [
            ("recipe.json", Data(repeating: 0x41, count: 100), 0, 0),
            ("manifest.json", Data(repeating: 0x42, count: 100), 0, 0)
        ])
        XCTAssertThrowsError(try totalService.readArchive(totalRaw)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .totalSizeTooLarge)
        }
    }

    func testHighlyCompressedDecompressionBombIsRejected() throws {
        // 400 KB of zeros compresses to a tiny deflate stream: a classic bomb shape.
        let zeros = Data(repeating: 0x30, count: 400_000)
        let archive = try ZIPArchiveService().createArchive(entries: [.init(path: "manifest.json", data: zeros)])

        var ratioLimited = ZIPArchiveLimits.default
        ratioLimited.maxCompressionRatio = 5
        XCTAssertThrowsError(try ZIPArchiveService(limits: ratioLimited).readArchive(archive)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .compressionRatioTooHigh)
        }

        var sizeLimited = ZIPArchiveLimits.default
        sizeLimited.maxEntryUncompressedBytes = 100_000
        XCTAssertThrowsError(try ZIPArchiveService(limits: sizeLimited).readArchive(archive)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .entryTooLarge)
        }

        // The default ratio limit also treats this highly repetitive payload as a bomb.
        XCTAssertThrowsError(try ZIPArchiveService().readArchive(archive)) { error in
            XCTAssertEqual(error as? ZIPArchiveError, .compressionRatioTooHigh)
        }
        // A normal JSON payload of the same uncompressed size is accepted by the default limits.
        var textState: UInt32 = 99
        let jsonLike = Data((0..<400_000).map { index -> UInt8 in
            textState = textState &* 1_664_525 &+ 1_013_904_223
            return UInt8(97 + Int((textState >> 24) % 26))
        })
        let ordinary = try ZIPArchiveService().createArchive(entries: [.init(path: "manifest.json", data: jsonLike)])
        XCTAssertEqual(try ZIPArchiveService().readArchive(ordinary).first?.data, jsonLike)
    }
}
