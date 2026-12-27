import Foundation

/// Manual White Balance Color Temperature (Kelvin) capability of a camera.
///
/// The connected-camera path fills this from the official Fujifilm SDK calls
/// `XSDK_CapWBMode` and `XSDK_CapWBColorTemp` (SDK 1.34 Programming Reference
/// sections 4.1.10.1 and 4.1.10.4). The static fallbacks below only use values
/// documented in `XAPI.H` / `XAPIOpt.H` and are used while no camera is
/// connected or the SDK capability queries are unavailable.
struct ColorTemperatureCapabilities: Equatable, Sendable {
    /// Official SDK range for `XSDK_SetWBColorTemp` / `XSDK_GetWBColorTemp`.
    static let minimumKelvin = 2500
    static let maximumKelvin = 10000
    static let referenceRange = minimumKelvin...maximumKelvin

    /// The named `XSDK_WB_COLORTEMP_*` values documented in XAPI.H.
    static let documentedValues: [Int] = [
        2500, 2550, 2650, 2700, 2800, 2850, 2950, 3000, 3100, 3200,
        3300, 3400, 3600, 3700, 3800, 4000, 4200, 4300, 4500, 4800,
        5000, 5300, 5600, 5900, 6300, 6700, 7100, 7700, 8300, 9100,
        10000
    ]

    /// SDK Programming Reference section 4.1.10.4 note: cameras later than
    /// the X-Pro3 accept color temperatures in 10 K increments (2500–10000 K).
    static let tenKelvinValues: [Int] = Array(
        stride(from: minimumKelvin, through: maximumKelvin, by: 10)
    )

    static let unsupported = ColorTemperatureCapabilities(isSupported: false, supportedValues: [])

    /// True when the camera supports the Color Temperature white balance mode
    /// and reports at least one settable Kelvin value.
    let isSupported: Bool
    /// Sorted unique settable Kelvin values. The slider only snaps to these.
    let supportedValues: [Int]

    init(isSupported: Bool, supportedValues: [Int]) {
        let filtered = supportedValues.filter { Self.referenceRange.contains($0) }
        let unique = Array(Set(filtered)).sorted()
        self.supportedValues = unique
        self.isSupported = isSupported && !unique.isEmpty
    }

    var minimum: Int? { supportedValues.first }
    var maximum: Int? { supportedValues.last }

    func supports(_ kelvin: Int) -> Bool {
        isSupported && supportedValues.contains(kelvin)
    }

    /// Closest settable value. Returns the clamped input when no values are
    /// known so the stored recipe value can still be displayed meaningfully.
    func nearest(to kelvin: Int) -> Int {
        guard !supportedValues.isEmpty else {
            return min(max(kelvin, Self.minimumKelvin), Self.maximumKelvin)
        }
        var best = supportedValues[0]
        var bestDistance = abs(best - kelvin)
        for value in supportedValues.dropFirst() {
            let distance = abs(value - kelvin)
            if distance < bestDistance {
                best = value
                bestDistance = distance
            }
        }
        return best
    }

    /// Index of the closest settable value, for index-based sliders.
    func index(nearestTo kelvin: Int) -> Int? {
        guard !supportedValues.isEmpty else { return nil }
        let nearest = nearest(to: kelvin)
        return supportedValues.firstIndex(of: nearest)
    }

    /// Builds capabilities from the official SDK capability queries.
    static func fromCamera(
        supportsColorTemperatureMode: Bool,
        temperatures: [Int]
    ) -> ColorTemperatureCapabilities {
        guard supportsColorTemperatureMode else { return .unsupported }
        return ColorTemperatureCapabilities(isSupported: true, supportedValues: temperatures)
    }

    /// Model-based fallback used while disconnected. Every supported Fujifilm
    /// model advertises Color Temperature WB in the SDK; the Kelvin list uses
    /// the documented 10 K step only for models newer than the X-Pro3.
    static func fallback(for model: CameraModel) -> ColorTemperatureCapabilities {
        let usesTenKelvinSteps: Bool
        switch model {
        case .xt1, .xt2, .xt3, .xt30, .xpro2, .xpro3,
             .gfx50s, .gfx50r, .gfx100:
            usesTenKelvinSteps = false
        default:
            usesTenKelvinSteps = true
        }
        return ColorTemperatureCapabilities(
            isSupported: true,
            supportedValues: usesTenKelvinSteps ? tenKelvinValues : documentedValues
        )
    }
}

extension CameraModel {
    /// Capability reported for this model when no live camera query is available.
    var colorTemperatureCapabilities: ColorTemperatureCapabilities {
        .fallback(for: self)
    }
}
