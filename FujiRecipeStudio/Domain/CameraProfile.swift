import Foundation

/// Metadata for the complete camera settings backup stored with a profile.
/// The raw `FUJIFILMX-BACKUP` bytes live beside `profiles.json` in
/// `ProfileBackups/<profile-id>.bin`.
struct CameraBackupInfo: Codable, Equatable, Sendable {
    var createdAt: Date
    var byteCount: Int
    var sha256: String
    var cameraModel: CameraModel

    var formattedDate: String {
        createdAt.formatted(.dateTime.month(.abbreviated).day().year().hour().minute())
    }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)
    }

    var summary: String {
        LF("profiles.backup.lastFormat", formattedDate, formattedSize)
    }
}

struct CameraProfile: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var name: String
    var model: CameraModel
    var firmwareVersion: String   // free text; may be empty
    var isDefault: Bool
    /// Metadata of the latest complete camera settings backup saved in this
    /// profile, or nil when the profile has no backup yet.
    var backup: CameraBackupInfo?

    init(
        id: UUID = UUID(),
        name: String,
        model: CameraModel = .xt4,
        firmwareVersion: String = "",
        isDefault: Bool = false,
        backup: CameraBackupInfo? = nil
    ) {
        self.id = id
        self.name = name
        self.model = model
        self.firmwareVersion = firmwareVersion
        self.isDefault = isDefault
        self.backup = backup
    }

    private enum CodingKeys: String, CodingKey { case id, name, model, firmwareVersion, isDefault, backup }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        model = (try? c.decode(CameraModel.self, forKey: .model)) ?? .xt4
        firmwareVersion = (try? c.decode(String.self, forKey: .firmwareVersion)) ?? ""
        isDefault = (try? c.decode(Bool.self, forKey: .isDefault)) ?? false
        backup = (try? c.decodeIfPresent(CameraBackupInfo.self, forKey: .backup)) ?? nil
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
