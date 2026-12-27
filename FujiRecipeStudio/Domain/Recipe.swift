import Foundation

/// How the recipe preview treats its selected image.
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
    /// The camera the recipe was created for (shown in the My Recipes table
    /// and copied from the first compatible model when added from the library).
    var cameraModel: CameraModel
    /// Identifier of the custom photo selected for this recipe, if any. The
    /// image bytes live beside the JSON store in `ReferenceImages/`. It is
    /// rendered live or shown as a reference according to `previewMode`.
    var referenceImageID: UUID?
    /// Whether the preview image is a live rendering or a final reference.
    var previewMode: PreviewMode

    init(
        id: UUID = UUID(),
        name: String,
        filmSimulation: FilmSimulation = .classicChrome,
        parameters: RecipeParameters = RecipeParameters(),
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        cameraModel: CameraModel = .xt4,
        referenceImageID: UUID? = nil,
        previewMode: PreviewMode = .live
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
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, filmSimulation, parameters, createdAt, updatedAt, cameraModel, referenceImageID, previewMode
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Recipe(name: "")
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? defaults.name
        filmSimulation = (try? c.decode(FilmSimulation.self, forKey: .filmSimulation)) ?? .classicChrome
        parameters = (try? c.decode(RecipeParameters.self, forKey: .parameters)) ?? RecipeParameters()
        let created = try? c.decode(Date.self, forKey: .createdAt)
        let updated = try? c.decode(Date.self, forKey: .updatedAt)
        createdAt = created ?? Date()
        updatedAt = updated ?? createdAt
        cameraModel = (try? c.decode(CameraModel.self, forKey: .cameraModel)) ?? .xt4
        referenceImageID = try? c.decode(UUID.self, forKey: .referenceImageID)
        previewMode = (try? c.decode(PreviewMode.self, forKey: .previewMode)) ?? .live
    }

    func value(for key: ParameterKey) -> ParameterValue {
        if key == .filmSimulation { return .filmSimulation(filmSimulation) }
        return parameters.value(for: key)
    }
}
