import Foundation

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

    init(
        id: UUID = UUID(),
        name: String,
        filmSimulation: FilmSimulation = .classicChrome,
        parameters: RecipeParameters = RecipeParameters(),
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        cameraModel: CameraModel = .xt4
    ) {
        self.id = id
        self.name = name
        self.filmSimulation = filmSimulation
        self.parameters = parameters
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.cameraModel = cameraModel
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, filmSimulation, parameters, createdAt, updatedAt, cameraModel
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
    }

    func value(for key: ParameterKey) -> ParameterValue {
        if key == .filmSimulation { return .filmSimulation(filmSimulation) }
        return parameters.value(for: key)
    }
}
