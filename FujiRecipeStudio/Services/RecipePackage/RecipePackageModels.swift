import Foundation

// MARK: - Package constants

enum RecipePackageConstants {
    static let formatIdentifier = "frecipe"
    static let currentSchemaVersion = 1
    static let minimumSupportedSchemaVersion = 1
    static let fileExtension = "frecipe"
    static let manifestPath = "manifest.json"
    static let recipePath = "recipe.json"
    static let thumbnailPath = "thumbnail.jpg"
    static let photosDirectory = "photos"
    static let maxPhotoCount = 8
    static let defaultApplicationVersion = "1.0.0"
    static let packageSizeTargetBytes = ImageCompressionConfiguration.standard.targetPackageBytes
    /// Rough size of `manifest.json` + `recipe.json` used when estimating the
    /// combined package size while optimizing a photo.
    static let jsonOverheadEstimateBytes = 8 * 1024

    static func photoPath(for id: String) -> String {
        "\(photosDirectory)/\(id).jpg"
    }

    /// Photo identifiers become file names inside the package, so they are
    /// restricted to short ASCII letters, digits, `_` and `-`.
    static func isValidPhotoID(_ id: String) -> Bool {
        guard !id.isEmpty, id.count <= 40, let first = id.first, first.isASCII, first.isLetter || first.isNumber else {
            return false
        }
        return id.allSatisfy { character in
            character.isASCII && (character.isLetter || character.isNumber || character == "_" || character == "-")
        }
    }

    /// Next free `sample_NN` identifier.
    static func nextPhotoID(existing: [String]) -> String {
        let taken = Set(existing)
        for index in 1...(maxPhotoCount + 100) {
            let candidate = String(format: "sample_%02d", index)
            if !taken.contains(candidate) { return candidate }
        }
        return "sample_\(UUID().uuidString.prefix(8))"
    }

    static var applicationVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? defaultApplicationVersion
    }
}

// MARK: - Manifest models

/// `manifest.json` of a `.frecipe` package. Field names use snake_case to
/// match the documented package format.
struct RecipePackageManifest: Codable, Equatable, Sendable {
    var format: String
    var schemaVersion: Int
    var applicationVersion: String
    var recipeID: String
    var thumbnail: RecipeThumbnailMetadata?
    var photos: [RecipePhotoMetadata]

    enum CodingKeys: String, CodingKey {
        case format
        case schemaVersion = "schema_version"
        case applicationVersion = "application_version"
        case recipeID = "recipe_id"
        case thumbnail
        case photos
    }

    init(
        format: String = RecipePackageConstants.formatIdentifier,
        schemaVersion: Int = RecipePackageConstants.currentSchemaVersion,
        applicationVersion: String = RecipePackageConstants.applicationVersion,
        recipeID: String,
        thumbnail: RecipeThumbnailMetadata?,
        photos: [RecipePhotoMetadata]
    ) {
        self.format = format
        self.schemaVersion = schemaVersion
        self.applicationVersion = applicationVersion
        self.recipeID = recipeID
        self.thumbnail = thumbnail
        self.photos = photos
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        format = try container.decode(String.self, forKey: .format)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        recipeID = try container.decode(String.self, forKey: .recipeID)
        applicationVersion = (try? container.decodeIfPresent(String.self, forKey: .applicationVersion)) ?? "0.0.0"
        // Optional sections are decoded leniently: a package written by an
        // older or newer version without thumbnail metadata still loads.
        thumbnail = (try? container.decodeIfPresent(RecipeThumbnailMetadata.self, forKey: .thumbnail)) ?? nil
        photos = (try? container.decodeIfPresent([RecipePhotoMetadata].self, forKey: .photos)) ?? []
    }
}

/// Manifest entry for one embedded sample photo.
struct RecipePhotoMetadata: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var path: String
    var format: String
    var compression: ImageCompressionInfo
    var original: ImageDimensions
    var stored: ImageDimensions
    var checksum: String
    /// Checksum of the original imported file. Lets the app detect a modified
    /// or replaced source without recompressing unchanged photos.
    var sourceChecksum: String?

    enum CodingKeys: String, CodingKey {
        case id
        case path
        case format
        case compression
        case original
        case stored
        case checksum
        case sourceChecksum = "source_checksum"
    }

    init(
        id: String,
        path: String,
        format: String,
        compression: ImageCompressionInfo,
        original: ImageDimensions,
        stored: ImageDimensions,
        checksum: String,
        sourceChecksum: String? = nil
    ) {
        self.id = id
        self.path = path
        self.format = format
        self.compression = compression
        self.original = original
        self.stored = stored
        self.checksum = checksum
        self.sourceChecksum = sourceChecksum
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        path = try container.decode(String.self, forKey: .path)
        checksum = try container.decode(String.self, forKey: .checksum)
        format = (try? container.decodeIfPresent(String.self, forKey: .format)) ?? "jpeg"
        compression = (try? container.decodeIfPresent(ImageCompressionInfo.self, forKey: .compression))
            ?? ImageCompressionInfo(algorithm: "unknown", version: 0, quality: 0)
        original = (try? container.decodeIfPresent(ImageDimensions.self, forKey: .original)) ?? .zero
        stored = (try? container.decodeIfPresent(ImageDimensions.self, forKey: .stored)) ?? .zero
        sourceChecksum = try? container.decodeIfPresent(String.self, forKey: .sourceChecksum)
    }
}

/// Manifest entry for the dedicated recipe thumbnail.
struct RecipeThumbnailMetadata: Codable, Equatable, Sendable {
    var path: String
    var format: String
    var compression: ImageCompressionInfo
    /// Oriented dimensions of the image the thumbnail was generated from.
    var original: ImageDimensions
    /// Dimensions of the stored thumbnail JPEG. Never larger than
    /// `maxWidth × maxHeight` and never upscaled.
    var stored: ImageDimensions
    var checksum: String
    /// Photo the thumbnail was generated from (the resolved cover photo).
    var sourcePhotoID: String?
    /// Checksum of the cover photo's optimized asset at generation time.
    var sourceChecksum: String?

    enum CodingKeys: String, CodingKey {
        case path
        case format
        case compression
        case original
        case stored
        case checksum
        case sourcePhotoID = "source_photo_id"
        case sourceChecksum = "source_checksum"
    }

    init(
        path: String = RecipePackageConstants.thumbnailPath,
        format: String = "jpeg",
        compression: ImageCompressionInfo,
        original: ImageDimensions,
        stored: ImageDimensions,
        checksum: String,
        sourcePhotoID: String? = nil,
        sourceChecksum: String? = nil
    ) {
        self.path = path
        self.format = format
        self.compression = compression
        self.original = original
        self.stored = stored
        self.checksum = checksum
        self.sourcePhotoID = sourcePhotoID
        self.sourceChecksum = sourceChecksum
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        checksum = try container.decode(String.self, forKey: .checksum)
        path = (try? container.decodeIfPresent(String.self, forKey: .path)) ?? RecipePackageConstants.thumbnailPath
        format = (try? container.decodeIfPresent(String.self, forKey: .format)) ?? "jpeg"
        compression = (try? container.decodeIfPresent(ImageCompressionInfo.self, forKey: .compression))
            ?? ImageCompressionInfo(algorithm: "unknown", version: 0, quality: 0)
        original = (try? container.decodeIfPresent(ImageDimensions.self, forKey: .original)) ?? .zero
        stored = (try? container.decodeIfPresent(ImageDimensions.self, forKey: .stored)) ?? .zero
        sourcePhotoID = try? container.decodeIfPresent(String.self, forKey: .sourcePhotoID)
        sourceChecksum = try? container.decodeIfPresent(String.self, forKey: .sourceChecksum)
    }
}

// MARK: - Errors & warnings

enum RecipePackageError: Error, Equatable, Sendable, LocalizedError {
    case notAPackage
    case invalidArchive
    case archiveTooLarge
    case tooManyEntries
    case unsafeEntryPath
    case unsupportedCompressionMethod
    case unsupportedSchemaVersion(found: Int)
    case invalidManifest
    case invalidRecipeData
    case recipeMismatch
    case unsupportedImageFormat
    case unsuitedImage
    case imageProcessingFailed
    case thumbnailGenerationFailed
    case photoLimitReached
    case invalidPhotoIdentifier
    case photoNotFound
    case missingAsset
    case saveFailed
    case validationFailed

    var errorDescription: String? {
        switch self {
        case .notAPackage: return L("package.error.notAPackage")
        case .invalidArchive: return L("package.error.invalidArchive")
        case .archiveTooLarge: return L("package.error.archiveTooLarge")
        case .tooManyEntries: return L("package.error.tooManyEntries")
        case .unsafeEntryPath: return L("package.error.unsafeEntryPath")
        case .unsupportedCompressionMethod: return L("package.error.unsupportedCompression")
        case .unsupportedSchemaVersion(let found):
            return LF("package.error.unsupportedSchema", found)
        case .invalidManifest: return L("package.error.invalidManifest")
        case .invalidRecipeData: return L("package.error.invalidRecipe")
        case .recipeMismatch: return L("package.error.recipeMismatch")
        case .unsupportedImageFormat: return L("package.error.unsupportedImageFormat")
        case .unsuitedImage: return L("package.error.unsuitedImage")
        case .imageProcessingFailed: return L("package.error.imageProcessing")
        case .thumbnailGenerationFailed: return L("package.error.thumbnail")
        case .photoLimitReached: return LF("package.error.photoLimit", RecipePackageConstants.maxPhotoCount)
        case .invalidPhotoIdentifier: return L("package.error.invalidPhotoID")
        case .photoNotFound: return L("package.error.photoNotFound")
        case .missingAsset: return L("package.error.missingAsset")
        case .saveFailed: return L("package.error.save")
        case .validationFailed: return L("package.error.validation")
        }
    }

    /// Maps archive-layer failures onto package-level errors with user-facing
    /// messages.
    init(archiveError: ZIPArchiveError) {
        switch archiveError {
        case .unsafeEntryPath: self = .unsafeEntryPath
        case .archiveTooLarge, .entryTooLarge, .totalSizeTooLarge, .compressionRatioTooHigh:
            self = .archiveTooLarge
        case .tooManyEntries: self = .tooManyEntries
        case .unsupportedCompressionMethod: self = .unsupportedCompressionMethod
        default: self = .invalidArchive
        }
    }
}

/// Non-fatal problems found while saving or loading a package.
enum RecipePackageWarning: Equatable, Sendable {
    case missingPhoto(String)
    case corruptedPhoto(String)
    case unsupportedPhoto(String)
    case missingThumbnail
    case corruptedThumbnail
    case thumbnailRegenerated(ThumbnailRegenerationReason)
    case thumbnailUnavailable
    case packageExceedsTarget(bytes: Int)

    var message: String {
        switch self {
        case .missingPhoto(let id): return LF("package.warning.missingPhoto", id)
        case .corruptedPhoto(let id): return LF("package.warning.corruptedPhoto", id)
        case .unsupportedPhoto(let id): return LF("package.warning.unsupportedPhoto", id)
        case .missingThumbnail: return L("package.warning.missingThumbnail")
        case .corruptedThumbnail: return L("package.warning.corruptedThumbnail")
        case .thumbnailRegenerated: return L("package.warning.thumbnailRegenerated")
        case .thumbnailUnavailable: return L("package.warning.thumbnailUnavailable")
        case .packageExceedsTarget: return L("package.warning.exceedsTarget")
        }
    }
}

// MARK: - Working assets (managed application storage)

/// One sample photo owned by a recipe in the app's working storage.
struct RecipePhotoAsset: Equatable, Sendable, Identifiable {
    var id: String
    /// Saved metadata (checksum of the optimized asset, compression info...).
    var metadata: RecipePhotoMetadata
    /// Managed copy of the original imported file, when available.
    var originalURL: URL?
    var originalExtension: String?
    /// Managed file holding the exact optimized bytes that go into the package.
    var storedURL: URL

    /// File used for previews and thumbnail generation: the original when it
    /// is still available, otherwise the stored optimized copy.
    var previewURL: URL? {
        let fileManager = FileManager.default
        if let originalURL, fileManager.fileExists(atPath: originalURL.path) { return originalURL }
        if fileManager.fileExists(atPath: storedURL.path) { return storedURL }
        return nil
    }

    /// Image used by the Recipe Library carousel. It prefers the optimized copy
    /// embedded in the package (`photos/<id>.jpg`) so full-resolution originals
    /// are never decoded just to display a card, and falls back to the original
    /// only when the optimized file is unavailable.
    var embeddedImageURL: URL? {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: storedURL.path) { return storedURL }
        if let originalURL, fileManager.fileExists(atPath: originalURL.path) { return originalURL }
        return nil
    }
}

struct RecipeThumbnailAsset: Equatable, Sendable {
    var metadata: RecipeThumbnailMetadata
    /// Managed `thumbnail.jpg`; holds the exact bytes embedded in the package.
    var url: URL
}

/// All embedded assets known for one recipe.
struct RecipeAssets: Equatable, Sendable {
    var recipeID: UUID
    var photos: [RecipePhotoAsset]
    var thumbnail: RecipeThumbnailAsset?
    /// Manifest written by the last successful save, when one exists.
    var manifest: RecipePackageManifest?

    init(
        recipeID: UUID,
        photos: [RecipePhotoAsset] = [],
        thumbnail: RecipeThumbnailAsset? = nil,
        manifest: RecipePackageManifest? = nil
    ) {
        self.recipeID = recipeID
        self.photos = photos
        self.thumbnail = thumbnail
        self.manifest = manifest
    }

    var photoIDs: [String] { photos.map(\.id) }

    func photo(id: String) -> RecipePhotoAsset? {
        photos.first { $0.id == id }
    }

    /// Cover selection priority: an explicit, existing photo id, then the
    /// first available photo, then `nil`.
    func resolvedCoverPhotoID(explicit: String?) -> String? {
        if let explicit, photos.contains(where: { $0.id == explicit }) { return explicit }
        return photos.first?.id
    }
}

// MARK: - Save / load results

enum ThumbnailOutcome: Equatable, Sendable {
    case reused(checksum: String)
    case regenerated(reason: ThumbnailRegenerationReason, checksum: String)
    case placeholder

    var checksum: String? {
        switch self {
        case .reused(let checksum), .regenerated(_, let checksum): return checksum
        case .placeholder: return nil
        }
    }

    var wasRegenerated: Bool {
        if case .regenerated = self { return true }
        return false
    }

    var wasReused: Bool {
        if case .reused = self { return true }
        return false
    }
}

struct RecipePackageSaveResult: Equatable, Sendable {
    /// Recipe with its resolved `coverPhotoID`.
    let recipe: Recipe
    /// Updated working assets (new metadata, stored paths and thumbnail).
    let assets: RecipeAssets
    let manifest: RecipePackageManifest
    /// Managed package location (`RecipePackages/<recipeID>.frecipe`).
    let packageURL: URL
    /// User-selected export destination, when an export copy was written.
    let exportedURL: URL?
    let packageSizeBytes: Int
    let exceedsTargetSize: Bool
    let compressedPhotoIDs: [String]
    let reusedPhotoIDs: [String]
    let droppedPhotoIDs: [String]
    let thumbnailOutcome: ThumbnailOutcome
    let warnings: [RecipePackageWarning]
}

struct LoadedPackagePhoto: Equatable, Sendable {
    let metadata: RecipePhotoMetadata
    let data: Data
}

struct LoadedPackageThumbnail: Equatable, Sendable {
    let metadata: RecipeThumbnailMetadata
    let data: Data
    /// True when the package thumbnail was missing or damaged and a new one
    /// had to be generated from the cover photo while loading.
    let wasRegenerated: Bool
}

struct LoadedRecipePackage: Equatable, Sendable {
    let schemaVersion: Int
    let recipe: Recipe
    let manifest: RecipePackageManifest
    let photos: [LoadedPackagePhoto]
    let thumbnail: LoadedPackageThumbnail?
    let warnings: [RecipePackageWarning]

    var coverPhotoID: String? { recipe.coverPhotoID }
    var thumbnailData: Data? { thumbnail?.data }

    func photo(withID id: String) -> LoadedPackagePhoto? {
        photos.first(where: { $0.metadata.id == id })
    }
}
