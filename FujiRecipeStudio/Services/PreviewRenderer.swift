import CoreImage
import CoreImage.CIFilterBuiltins
import CoreGraphics
import Foundation

/// Everything that influences one preview render.
struct PreviewRequest: Equatable, Sendable {
    /// Bundled sample used when `customImageURL` is nil.
    let sampleName: String
    /// Recipe-specific photo used as the live-preview input instead of the sample.
    let customImageURL: URL?
    let filmSimulation: FilmSimulation
    let parameters: RecipeParameters
    let quality: PreviewQuality
    let showGrain: Bool
}

/// Approximates the look of a recipe with Core Image filters. This is an
/// illustration only and does not match camera JPEG rendering.
actor PreviewRenderer {
    private let context: CIContext
    private var lastRequest: PreviewRequest?
    private var lastImage: CGImage?
    private var sourceCache: [String: CIImage] = [:]

    init() {
        context = CIContext(options: [.cacheIntermediates: false])
    }

    /// Renders the sample image for a request. Runs off the main actor.
    func render(_ request: PreviewRequest) -> CGImage? {
        if request == lastRequest, let lastImage {
            return lastImage
        }
        guard let output = makeOutputImage(for: request) else { return nil }
        let extent = output.extent.integral
        guard let image = context.createCGImage(output, from: extent) else { return nil }
        lastRequest = request
        lastImage = image
        return image
    }

    // MARK: - Filter pipeline

    private func makeOutputImage(for request: PreviewRequest) -> CIImage? {
        guard let base = sourceImage(
            named: request.sampleName,
            customImageURL: request.customImageURL,
            quality: request.quality
        ) else { return nil }
        let extent = base.extent
        let params = request.parameters
        let film = request.filmSimulation
        let preset = FilmPreset.preset(for: film)

        var image = base

        // 1. White balance: base selection + R/B shift.
        let wbBase = WBBase.forParameters(params)
        let targetTemp = wbBase.temperature - Double(params.wbShiftR) * 190 + Double(params.wbShiftB) * 230 + preset.temperatureOffset
        let targetTint = wbBase.tint - Double(params.wbShiftR) * 0.6 + Double(params.wbShiftB) * 0.8 + preset.tintOffset
        image = applyTemperature(image, temperature: targetTemp, tint: targetTint)

        // 2. Film simulation colour preset.
        image = applyColorControls(
            image,
            saturation: max(0, preset.saturation * (1 + Double(params.color) * 0.075)),
            contrast: preset.contrast,
            brightness: preset.brightness
        )
        if film.isMonochromatic {
            // Monochrome starts neutral; the Color slider is not a hue control.
            image = applyColorControls(image, saturation: 0, contrast: 1, brightness: 0)
        }

        // 3. Highlight and shadow tone.
        image = applyHighlightShadow(
            image,
            highlight: params.highlight,
            shadow: params.shadow
        )

        // 4. Monochromatic toning (only used with ACROS / MONOCHROME).
        if film.isMonochromatic {
            let wc = Double(params.monochromaticWC)
            let mg = Double(params.monochromaticMG)
            if wc != 0 || mg != 0 {
                let warm = wc / 9 * 0.10
                let magenta = mg / 9 * 0.08
                let r = 1 + warm + magenta
                let g = 1 - magenta * 0.9 - max(0, warm) * 0.15
                let b = 1 - warm + magenta * 0.4
                image = applyChannelScales(image, r: max(0.6, r), g: max(0.6, g), b: max(0.6, b))
            }
        }

        // 5. Clarity and sharpness.
        if params.clarity > 0 {
            image = applyUnsharp(image, radius: 14, intensity: Double(params.clarity) * 0.055)
        } else if params.clarity < 0 {
            image = applyBlur(image, radius: Double(abs(params.clarity)) * 0.14, extent: extent)
        }
        if params.sharpness > 0 {
            image = applySharpen(image, amount: Double(params.sharpness) * 0.16)
        } else if params.sharpness < 0 {
            image = applyBlur(image, radius: Double(abs(params.sharpness)) * 0.14, extent: extent)
        }

        // 6. Grain overlay.
        if request.showGrain, params.grainRoughness != .off {
            image = applyGrain(
                image,
                strength: params.grainRoughness,
                size: params.grainSize,
                extent: extent
            )
        }

        return image.cropped(to: extent)
    }

    // MARK: - Individual filters

    private func applyColorControls(_ image: CIImage, saturation: Double, contrast: Double, brightness: Double) -> CIImage {
        let filter = CIFilter.colorControls()
        filter.inputImage = image
        filter.saturation = Float(saturation)
        filter.contrast = Float(contrast)
        filter.brightness = Float(brightness)
        return filter.outputImage ?? image
    }

    private func applyTemperature(_ image: CIImage, temperature: Double, tint: Double) -> CIImage {
        let filter = CIFilter.temperatureAndTint()
        filter.inputImage = image
        filter.neutral = CIVector(x: 6500, y: 0)
        filter.targetNeutral = CIVector(x: temperature, y: tint)
        return filter.outputImage ?? image
    }

    private func applyHighlightShadow(_ image: CIImage, highlight: Double, shadow: Double) -> CIImage {
        let filter = CIFilter.highlightShadowAdjust()
        filter.inputImage = image
        // highlight slider: -2 (lift) ... 4 (recover); 1 is the default.
        let highlightAmount = min(max(1.0 - (highlight - 1) * 0.07, 0.25), 1.0)
        filter.highlightAmount = Float(highlightAmount)
        filter.shadowAmount = Float(min(max(shadow * 0.075, -0.4), 0.45))
        return filter.outputImage ?? image
    }

    private func applyUnsharp(_ image: CIImage, radius: Double, intensity: Double) -> CIImage {
        let filter = CIFilter.unsharpMask()
        filter.inputImage = image
        filter.radius = Float(radius)
        filter.intensity = Float(intensity)
        return filter.outputImage ?? image
    }

    private func applySharpen(_ image: CIImage, amount: Double) -> CIImage {
        let filter = CIFilter.sharpenLuminance()
        filter.inputImage = image
        filter.sharpness = Float(amount)
        return filter.outputImage ?? image
    }

    private func applyBlur(_ image: CIImage, radius: Double, extent: CGRect) -> CIImage {
        guard radius > 0.01 else { return image }
        let filter = CIFilter.gaussianBlur()
        filter.inputImage = image.clampedToExtent()
        filter.radius = Float(radius)
        return (filter.outputImage ?? image).cropped(to: extent)
    }

    private func applyChannelScales(_ image: CIImage, r: Double, g: Double, b: Double) -> CIImage {
        let filter = CIFilter.colorMatrix()
        filter.inputImage = image
        filter.rVector = CIVector(x: r, y: 0, z: 0, w: 0)
        filter.gVector = CIVector(x: 0, y: g, z: 0, w: 0)
        filter.bVector = CIVector(x: 0, y: 0, z: b, w: 0)
        filter.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        filter.biasVector = CIVector(x: 0, y: 0, z: 0, w: 0)
        return filter.outputImage ?? image
    }

    private func applyGrain(_ image: CIImage, strength: Strength, size: GrainSize, extent: CGRect) -> CIImage {
        let opacity: Double
        switch strength {
        case .off: opacity = 0
        case .weak: opacity = 0.10
        case .strong: opacity = 0.22
        }
        guard opacity > 0 else { return image }

        let scale: CGFloat = size == .large ? 2.4 : 1.2
        let noise = CIFilter.randomGenerator().outputImage ?? image
        let scaled = noise.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let cropped = scaled.cropped(to: extent)

        let neutral = 0.5 * (1 - opacity)
        let matrix = CIFilter.colorMatrix()
        matrix.inputImage = cropped
        matrix.rVector = CIVector(x: opacity, y: 0, z: 0, w: 0)
        matrix.gVector = CIVector(x: 0, y: opacity, z: 0, w: 0)
        matrix.bVector = CIVector(x: 0, y: 0, z: opacity, w: 0)
        matrix.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        matrix.biasVector = CIVector(x: neutral, y: neutral, z: neutral, w: 0)
        guard let grainLayer = matrix.outputImage?.cropped(to: extent) else { return image }

        let overlay = CIFilter.overlayBlendMode()
        overlay.inputImage = grainLayer
        overlay.backgroundImage = image
        return (overlay.outputImage ?? image).cropped(to: extent)
    }

    // MARK: - Source loading

    private func sourceImage(named name: String, customImageURL: URL?, quality: PreviewQuality) -> CIImage? {
        let cacheKey = customImageURL?.path ?? name
        if let cached = sourceCache[cacheKey] {
            return scaled(cached, quality: quality)
        }
        let url = customImageURL ?? sampleURL(named: name)
        guard let url, let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
            return nil
        }
        sourceCache[cacheKey] = image
        return scaled(image, quality: quality)
    }

    private func sampleURL(named name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "jpg")
            ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "SampleImages")
            ?? Bundle.main.url(forResource: name, withExtension: "png")
    }

    private func scaled(_ image: CIImage, quality: PreviewQuality) -> CIImage {
        let scale: CGFloat = quality == .accurate ? 1.0 : 0.7
        return image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    }
}

// MARK: - Lookup tables

private struct WBBase {
    let temperature: Double
    let tint: Double

    static func forParameters(_ params: RecipeParameters) -> WBBase {
        if params.whiteBalance == .colorTemperature {
            return .init(temperature: Double(params.whiteBalanceKelvin), tint: 0)
        }
        return forWhiteBalance(params.whiteBalance)
    }

    static func forWhiteBalance(_ wb: WhiteBalance) -> WBBase {
        switch wb {
        case .daylight: return .init(temperature: 6500, tint: 0)
        case .auto: return .init(temperature: 6450, tint: 2)
        case .autoAmbiancePriority: return .init(temperature: 6300, tint: 4)
        case .autoWhitePriority: return .init(temperature: 6600, tint: 0)
        case .shade: return .init(temperature: 7050, tint: 5)
        case .fluorescent1: return .init(temperature: 6750, tint: 16)
        case .fluorescent2: return .init(temperature: 6750, tint: 12)
        case .fluorescent3: return .init(temperature: 6750, tint: 7)
        case .incandescent: return .init(temperature: 5850, tint: -5)
        case .underwater: return .init(temperature: 6200, tint: -8)
        case .colorTemperature: return .init(temperature: 5600, tint: 0)
        }
    }
}

private struct FilmPreset {
    let saturation: Double
    let contrast: Double
    let brightness: Double
    let temperatureOffset: Double
    let tintOffset: Double

    static func preset(for film: FilmSimulation) -> FilmPreset {
        switch film {
        case .classicChrome:
            return .init(saturation: 0.82, contrast: 1.07, brightness: 0.0, temperatureOffset: 120, tintOffset: 0)
        case .provia:
            return .init(saturation: 1.04, contrast: 1.03, brightness: 0.0, temperatureOffset: 0, tintOffset: 0)
        case .velvia:
            return .init(saturation: 1.36, contrast: 1.12, brightness: -0.01, temperatureOffset: -120, tintOffset: 0)
        case .astia:
            return .init(saturation: 0.96, contrast: 0.97, brightness: 0.025, temperatureOffset: 140, tintOffset: 3)
        case .proNegHi:
            return .init(saturation: 0.92, contrast: 1.09, brightness: 0.0, temperatureOffset: 110, tintOffset: 1)
        case .proNegStd:
            return .init(saturation: 0.80, contrast: 0.98, brightness: 0.02, temperatureOffset: 160, tintOffset: 2)
        case .classicNeg:
            return .init(saturation: 0.86, contrast: 1.10, brightness: -0.01, temperatureOffset: 300, tintOffset: -4)
        case .nostalgicNeg:
            return .init(saturation: 1.02, contrast: 1.05, brightness: 0.01, temperatureOffset: 420, tintOffset: 7)
        case .realaAce:
            return .init(saturation: 1.08, contrast: 1.04, brightness: 0.01, temperatureOffset: 40, tintOffset: 0)
        case .eternaCinema:
            return .init(saturation: 0.66, contrast: 0.93, brightness: 0.03, temperatureOffset: -160, tintOffset: 3)
        case .eternaBleachBypass:
            return .init(saturation: 0.46, contrast: 1.22, brightness: 0.0, temperatureOffset: -80, tintOffset: 0)
        case .acros:
            return .init(saturation: 0.0, contrast: 1.14, brightness: 0.0, temperatureOffset: 0, tintOffset: 0)
        case .monochrome:
            return .init(saturation: 0.0, contrast: 1.04, brightness: 0.01, temperatureOffset: 0, tintOffset: 0)
        }
    }
}
