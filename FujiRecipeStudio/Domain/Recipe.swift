import Foundation

/// How the recipe preview treats its selected image. `reference` is the
/// default: the preview shows the image as a final result unless the user
/// switches to `live`.
enum PreviewMode: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Apply the recipe settings and white-balance shift to the image.
    case live
    /// Show the image as a final result without applying recipe settings.
    case reference

    var id: String { rawValue }
}

struct Recipe: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var name: String
    var filmSimulation: FilmSimulation
    var parameters: RecipeParameters
    var createdAt: Date
    var updatedAt: Date
    /// The camera the recipe was created for (shown on the Recipe Library card
    /// and in the editor).
    var cameraModel: CameraModel
    /// Identifier of the custom photo selected for this recipe, if any. The
    /// image bytes live beside the JSON store in `ReferenceImages/`. It is
    /// rendered live or shown as a reference according to `previewMode`.
    var referenceImageID: UUID?
    /// Whether the preview image is a live rendering or a final reference.
    var previewMode: PreviewMode
    /// Identifier of the sample photo selected as the recipe's cover, stored as
    /// `cover_photo_id`. When it is `nil` or does not reference an existing
    /// sample photo, the first available sample photo is used. It stays `nil`
    /// for recipes without sample photos.
    var coverPhotoID: String?
    /// Whether the user starred this recipe. Favorite recipes are listed first
    /// in the Recipe Library. Legacy recipes without the field default to `false`.
    var isFavorite: Bool
    /// Optional link to the original article for this recipe. Imported recipes
    /// carry the canonical source URL; recipes saved before this field existed
    /// decode with `nil`.
    var recipeURL: URL?
    /// Optional settings the user applies manually on the camera (dial or
    /// menu). They are shown in the Recipe Editor as guidance and are never
    /// written by the app. Legacy recipes decode with empty values.
    var additionalSetting: AdditionalSetting

    init(
        id: UUID = UUID(),
        name: String,
        filmSimulation: FilmSimulation = .provia,
        parameters: RecipeParameters = RecipeParameters(),
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        cameraModel: CameraModel = .xt4,
        referenceImageID: UUID? = nil,
        previewMode: PreviewMode = .reference,
        coverPhotoID: String? = nil,
        isFavorite: Bool = false,
        recipeURL: URL? = nil,
        additionalSetting: AdditionalSetting = AdditionalSetting()
    ) {
        self.id = id
        self.name = name
        self.filmSimulation = filmSimulation
        self.parameters = parameters
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.cameraModel = cameraModel
        self.referenceImageID = referenceImageID
        self.previewMode = previewMode
        self.coverPhotoID = coverPhotoID
        self.isFavorite = isFavorite
        self.recipeURL = recipeURL
        self.additionalSetting = additionalSetting
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, filmSimulation, parameters, createdAt, updatedAt, cameraModel, referenceImageID, previewMode
        case coverPhotoID = "cover_photo_id"
        case isFavorite
        case recipeURL = "recipe_url"
        case additionalSetting
    }

    /// Older builds may have used the camelCase key; accept both when reading.
    /// Older importer output stored ISO and exposure compensation as top-level
    /// fields; those are accepted as a fallback for `additionalSetting`.
    private enum AlternateCodingKeys: String, CodingKey {
        case coverPhotoID
        case isoSetting
        case exposureCompensation
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Recipe(name: "")
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? defaults.name
        filmSimulation = (try? c.decode(FilmSimulation.self, forKey: .filmSimulation)) ?? .provia
        parameters = (try? c.decode(RecipeParameters.self, forKey: .parameters)) ?? RecipeParameters()
        let created = try? c.decode(Date.self, forKey: .createdAt)
        let updated = try? c.decode(Date.self, forKey: .updatedAt)
        createdAt = created ?? Date()
        updatedAt = updated ?? createdAt
        cameraModel = (try? c.decode(CameraModel.self, forKey: .cameraModel)) ?? .xt4
        referenceImageID = try? c.decode(UUID.self, forKey: .referenceImageID)
        previewMode = (try? c.decode(PreviewMode.self, forKey: .previewMode)) ?? .reference
        // Missing `cover_photo_id` (legacy recipes) decodes to nil, which the
        // package layer resolves to the first available sample photo.
        let alternate = try? decoder.container(keyedBy: AlternateCodingKeys.self)
        if let value = try? c.decodeIfPresent(String.self, forKey: .coverPhotoID), !value.isEmpty {
            coverPhotoID = value
        } else if let legacy = try? alternate?.decodeIfPresent(String.self, forKey: .coverPhotoID), !legacy.isEmpty {
            coverPhotoID = legacy
        } else {
            coverPhotoID = nil
        }
        // Missing `isFavorite` (legacy recipes and older packages) means not starred.
        isFavorite = (try? c.decodeIfPresent(Bool.self, forKey: .isFavorite)) ?? false
        // Missing `recipe_url` (legacy recipes and older packages) means no link.
        let rawRecipeURL = try? c.decodeIfPresent(String.self, forKey: .recipeURL)
        recipeURL = Self.validExternalURL(rawRecipeURL)
        // Missing `additionalSetting` means no manual camera notes. Older
        // importer output stored the two values at the top level.
        if let nested = try? c.decode(AdditionalSetting.self, forKey: .additionalSetting) {
            additionalSetting = nested
        } else {
            let legacyISO = (try? alternate?.decodeIfPresent(String.self, forKey: .isoSetting)) ?? ""
            let legacyExposure = (try? alternate?.decodeIfPresent(String.self, forKey: .exposureCompensation)) ?? ""
            additionalSetting = AdditionalSetting(
                isoSetting: legacyISO,
                exposureCompensation: legacyExposure
            )
        }
    }

    /// Only absolute http/https URLs are accepted for the external recipe link.
    static func validExternalURL(_ value: String?) -> URL? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }

    /// Encodes `cover_photo_id` explicitly, including `null` when the recipe
    /// has no sample photos, as documented for the package `recipe.json`.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(filmSimulation, forKey: .filmSimulation)
        try c.encode(parameters, forKey: .parameters)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(cameraModel, forKey: .cameraModel)
        try c.encodeIfPresent(referenceImageID, forKey: .referenceImageID)
        try c.encode(previewMode, forKey: .previewMode)
        try c.encode(coverPhotoID, forKey: .coverPhotoID)
        try c.encode(isFavorite, forKey: .isFavorite)
        if let recipeURL {
            try c.encode(recipeURL.absoluteString, forKey: .recipeURL)
        }
        if !additionalSetting.isEmpty {
            try c.encode(additionalSetting, forKey: .additionalSetting)
        }
    }

    func value(for key: ParameterKey) -> ParameterValue {
        if key == .filmSimulation { return .filmSimulation(filmSimulation) }
        return parameters.value(for: key)
    }
}
