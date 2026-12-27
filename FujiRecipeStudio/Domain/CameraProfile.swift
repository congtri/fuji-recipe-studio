import Foundation

struct CameraProfile: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var name: String
    var model: CameraModel
    var firmwareVersion: String   // free text; may be empty
    var isDefault: Bool

    init(id: UUID = UUID(), name: String, model: CameraModel = .xt4, firmwareVersion: String = "", isDefault: Bool = false) {
        self.id = id
        self.name = name
        self.model = model
        self.firmwareVersion = firmwareVersion
        self.isDefault = isDefault
    }

    private enum CodingKeys: String, CodingKey { case id, name, model, firmwareVersion, isDefault }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        model = (try? c.decode(CameraModel.self, forKey: .model)) ?? .xt4
        firmwareVersion = (try? c.decode(String.self, forKey: .firmwareVersion)) ?? ""
        isDefault = (try? c.decode(Bool.self, forKey: .isDefault)) ?? false
    }

    /// Guarantees exactly one default profile when the list is not empty.
    static func normalized(_ profiles: [CameraProfile]) -> [CameraProfile] {
        guard !profiles.isEmpty else { return [] }
        var result = profiles
        let defaultIndices = result.indices.filter { result[$0].isDefault }
        if let keep = defaultIndices.first {
            for index in defaultIndices.dropFirst() {
                result[index].isDefault = false
            }
        } else {
            result[0].isDefault = true
        }
        return result
    }
}
