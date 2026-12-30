import Foundation

/// Informational settings that are configured manually on the camera with a
/// dial or menu instead of being written by the app. Values keep the source
/// text as written (for example "Auto, up to ISO 6400" and
/// "+1/3 to +2/3 (typically)").
struct AdditionalSetting: Codable, Equatable, Sendable {
    var isoSetting: String
    var exposureCompensation: String

    init(isoSetting: String = "", exposureCompensation: String = "") {
        self.isoSetting = isoSetting
        self.exposureCompensation = exposureCompensation
    }

    /// True when neither manual setting has a value.
    var isEmpty: Bool {
        isoSetting.isEmpty && exposureCompensation.isEmpty
    }

    private enum CodingKeys: String, CodingKey {
        case isoSetting, exposureCompensation
    }

    /// Defensive decoder: missing or non-string values fall back to an empty
    /// string so older recipes without these fields keep loading.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isoSetting = (try? container.decodeIfPresent(String.self, forKey: .isoSetting)) ?? ""
        exposureCompensation = (try? container.decodeIfPresent(String.self, forKey: .exposureCompensation)) ?? ""
    }
}
