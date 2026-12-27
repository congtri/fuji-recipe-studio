import Foundation

struct CameraSlot: Codable, Equatable, Identifiable, Sendable {
    var index: Int            // 0...6 for C1...C7
    var recipe: SlotRecipe?   // nil = empty

    var id: Int { index }
    var title: String { "C\(index + 1)" }
    var isEmpty: Bool { recipe == nil }

    init(index: Int, recipe: SlotRecipe? = nil) {
        self.index = index
        self.recipe = recipe
    }

    private enum CodingKeys: String, CodingKey { case index, recipe }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        index = (try? c.decode(Int.self, forKey: .index)) ?? 0
        recipe = try? c.decodeIfPresent(SlotRecipe.self, forKey: .recipe)
    }

    /// Always returns seven slots ordered C1...C7.
    static func normalized(_ slots: [CameraSlot]) -> [CameraSlot] {
        (0..<7).map { index in
            if let existing = slots.first(where: { $0.index == index }) {
                return CameraSlot(index: index, recipe: existing.recipe)
            }
            return CameraSlot(index: index, recipe: nil)
        }
    }

    static var defaults: [CameraSlot] {
        let seeds = SeedData.slots()
        return normalized(seeds)
    }
}

struct SlotRecipe: Codable, Equatable, Sendable {
    var name: String
    var filmSimulation: FilmSimulation
    var writtenAt: Date
    var parameters: RecipeParameters

    init(name: String, filmSimulation: FilmSimulation, writtenAt: Date = Date(), parameters: RecipeParameters) {
        self.name = name
        self.filmSimulation = filmSimulation
        self.writtenAt = writtenAt
        self.parameters = parameters
    }

    private enum CodingKeys: String, CodingKey { case name, filmSimulation, writtenAt, parameters }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        filmSimulation = (try? c.decode(FilmSimulation.self, forKey: .filmSimulation)) ?? .classicChrome
        writtenAt = (try? c.decode(Date.self, forKey: .writtenAt)) ?? Date()
        parameters = (try? c.decode(RecipeParameters.self, forKey: .parameters)) ?? RecipeParameters()
    }
}
