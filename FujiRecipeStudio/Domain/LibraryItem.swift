import Foundation

struct LibraryItem: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var name: String
    var filmSimulation: FilmSimulation
    var compatibleModels: [CameraModel]
    var parameters: RecipeParameters   // sample values

    init(
        id: UUID = UUID(),
        name: String,
        filmSimulation: FilmSimulation,
        compatibleModels: [CameraModel],
        parameters: RecipeParameters = RecipeParameters()
    ) {
        self.id = id
        self.name = name
        self.filmSimulation = filmSimulation
        self.compatibleModels = compatibleModels
        self.parameters = parameters
    }

    private enum CodingKeys: String, CodingKey { case id, name, filmSimulation, compatibleModels, parameters }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        filmSimulation = (try? c.decode(FilmSimulation.self, forKey: .filmSimulation)) ?? .classicChrome
        compatibleModels = (try? c.decode([CameraModel].self, forKey: .compatibleModels)) ?? []
        parameters = (try? c.decode(RecipeParameters.self, forKey: .parameters)) ?? RecipeParameters()
    }

    /// First compatible model, used as the camera note when adding to My Recipes.
    var primaryModel: CameraModel { compatibleModels.first ?? .xt4 }
}
