import Foundation

// The app's package layer references the localization helpers in error and
// warning descriptions. The generator never displays those strings, so tiny
// stubs are enough to link the real services into this standalone tool.
func L(_ key: String) -> String { key }
func LF(_ key: String, _ arguments: CVarArg...) -> String { key }

/// Builds the bundled default `.frecipe` packages from the recipes and sample
/// photos collected from the saved recipe pages.
///
/// Usage:
///   DefaultRecipeGenerator <source-directory> <output-directory>
///
/// `<source-directory>` is the folder that contains the saved `*_files`
/// directories (for example `~/Downloads/Recipes`). The generator runs every
/// photo through the app's real compression and thumbnail services so the
/// bundled packages are byte-for-byte what the app itself would save.
@main
struct DefaultRecipeGenerator {

    // MARK: - Helpers

    private static func date(_ daysAfterBase: Double = 0) -> Date {
        Date(timeIntervalSince1970: 1_768_000_000 + daysAfterBase * 86_400)
    }

    private static func uuid(_ string: String) -> UUID {
        UUID(uuidString: string) ?? UUID()
    }

    private static func params(_ configure: (inout RecipeParameters) -> Void = { _ in }) -> RecipeParameters {
        var p = RecipeParameters()
        configure(&p)
        return p
    }

    private struct Spec {
        let slug: String
        let recipe: Recipe
        let photoPaths: [String]
    }

    // MARK: - Default recipes

    private static let osanFiles = " — Osan Bilgi_files"
    private static let joeFiles = "Fujifilm Nostalgic Negative Recipes — JOE D'AGOSTINO _ PHOTOGRAPHY_files"

    private static var specs: [Spec] {
        [
            Spec(
                slug: "classic-cuban-negative",
                recipe: Recipe(
                    id: uuid("A2000000-0000-4000-8000-000000000001"),
                    name: "Classic Cuban Negative",
                    filmSimulation: .classicNeg,
                    parameters: params { p in
                        p.whiteBalance = .auto
                        p.wbShiftR = 4; p.wbShiftB = -5
                        p.dynamicRange = .dr400; p.dRangePriority = .off
                        p.highlight = -2; p.shadow = 1; p.color = 4; p.sharpness = 0
                        p.clarity = -4; p.highISONR = -4
                        p.colorChromeEffect = .strong; p.colorChromeFXBlue = .strong
                        p.grainRoughness = .strong; p.grainSize = .large; p.smoothSkin = .off
                    },
                    createdAt: date(0), updatedAt: date(4), cameraModel: .xt4, coverPhotoID: "sample_01"
                ),
                photoPaths: [
                    "Classic Cuban Negative\(osanFiles)/IMG_5799.JPG",
                    "Classic Cuban Negative\(osanFiles)/IMG_5857.JPG",
                    "Classic Cuban Negative\(osanFiles)/IMG_5870.JPG",
                    "Classic Cuban Negative\(osanFiles)/IMG_5871.JPG",
                    "Classic Cuban Negative\(osanFiles)/IMG_5896.JPG",
                    "Classic Cuban Negative\(osanFiles)/IMG_5897.JPG"
                ]
            ),
            Spec(
                slug: "cubanace",
                recipe: Recipe(
                    id: uuid("A2000000-0000-4000-8000-000000000002"),
                    name: "CubanAce",
                    filmSimulation: .realaAce,
                    parameters: params { p in
                        p.whiteBalance = .auto
                        p.wbShiftR = 4; p.wbShiftB = -5
                        p.dynamicRange = .dr400; p.dRangePriority = .off
                        p.highlight = -2; p.shadow = 1.5; p.color = 1; p.sharpness = 0
                        p.clarity = -4; p.highISONR = -4
                        p.colorChromeEffect = .strong; p.colorChromeFXBlue = .strong
                        p.grainRoughness = .strong; p.grainSize = .large; p.smoothSkin = .off
                    },
                    createdAt: date(1), updatedAt: date(5), cameraModel: .xt5, coverPhotoID: "sample_01"
                ),
                photoPaths: [
                    "CubanAce\(osanFiles)/IMG_5795.JPG",
                    "CubanAce\(osanFiles)/IMG_5898.JPG",
                    "CubanAce\(osanFiles)/IMG_5900.JPG",
                    "CubanAce\(osanFiles)/IMG_5899.JPG",
                    "CubanAce\(osanFiles)/IMG_5902.JPG",
                    "CubanAce\(osanFiles)/IMG_5901.JPG"
                ]
            ),
            Spec(
                slug: "nostalgic-negative",
                recipe: Recipe(
                    id: uuid("A2000000-0000-4000-8000-000000000003"),
                    name: "Nostalgic Negative",
                    filmSimulation: .classicChrome,
                    parameters: params { p in
                        p.whiteBalance = .auto
                        p.wbShiftR = 3; p.wbShiftB = -5
                        p.dynamicRange = .dr200; p.dRangePriority = .off
                        p.highlight = -1; p.shadow = 0; p.color = 4; p.sharpness = 0
                        p.clarity = -2; p.highISONR = -4
                        p.colorChromeEffect = .strong; p.colorChromeFXBlue = .strong
                        p.grainRoughness = .weak; p.grainSize = .small; p.smoothSkin = .off
                    },
                    createdAt: date(2), updatedAt: date(6), cameraModel: .xpro3, coverPhotoID: "sample_01"
                ),
                photoPaths: [
                    "\(joeFiles)/IMG_0731.JPG",
                    "\(joeFiles)/1-27.jpg",
                    "\(joeFiles)/1.jpg",
                    "\(joeFiles)/XPR33201.JPG",
                    "\(joeFiles)/XPR33413.JPG",
                    "\(joeFiles)/1-22.jpg",
                    "\(joeFiles)/1-25.jpg",
                    "\(joeFiles)/XPR33211.JPG"
                ]
            ),
            Spec(
                slug: "summer-chrome",
                recipe: Recipe(
                    id: uuid("A2000000-0000-4000-8000-000000000004"),
                    name: "Summer Chrome",
                    filmSimulation: .classicChrome,
                    parameters: params { p in
                        p.whiteBalance = .auto
                        p.wbShiftR = 5; p.wbShiftB = -6
                        p.dynamicRange = .dr400; p.dRangePriority = .off
                        p.highlight = -2; p.shadow = -2; p.color = 4; p.sharpness = 0
                        p.clarity = -4; p.highISONR = -4
                        p.colorChromeEffect = .strong; p.colorChromeFXBlue = .strong
                        p.grainRoughness = .strong; p.grainSize = .large; p.smoothSkin = .off
                    },
                    createdAt: date(3), updatedAt: date(7), cameraModel: .xt4, coverPhotoID: "sample_01"
                ),
                photoPaths: [
                    "Summer Chrome\(osanFiles)/IMG_5860.JPG",
                    "Summer Chrome\(osanFiles)/IMG_5856.JPG",
                    "Summer Chrome\(osanFiles)/IMG_5863.JPG",
                    "Summer Chrome\(osanFiles)/IMG_5906.JPG",
                    "Summer Chrome\(osanFiles)/IMG_5907.JPG",
                    "Summer Chrome\(osanFiles)/IMG_5854.JPG"
                ]
            ),
            Spec(
                slug: "vibrant-astia-soft",
                recipe: Recipe(
                    id: uuid("A2000000-0000-4000-8000-000000000005"),
                    name: "Vibrant Astia Soft",
                    filmSimulation: .astia,
                    parameters: params { p in
                        p.whiteBalance = .auto
                        p.wbShiftR = 2; p.wbShiftB = -2
                        p.dynamicRange = .dr400; p.dRangePriority = .off
                        p.highlight = -2; p.shadow = 1; p.color = 1; p.sharpness = -2
                        p.clarity = -4; p.highISONR = -4
                        p.colorChromeEffect = .strong; p.colorChromeFXBlue = .weak
                        p.grainRoughness = .strong; p.grainSize = .large; p.smoothSkin = .off
                    },
                    createdAt: date(4), updatedAt: date(8), cameraModel: .xt4, coverPhotoID: "sample_01"
                ),
                photoPaths: [
                    "Vibrant Astia Soft\(osanFiles)/DSCF8509.JPG",
                    "Vibrant Astia Soft\(osanFiles)/DSCF8487.JPG",
                    "Vibrant Astia Soft\(osanFiles)/DSCF8861.JPG",
                    "Vibrant Astia Soft\(osanFiles)/DSCF8873+2.JPG",
                    "Vibrant Astia Soft\(osanFiles)/DSCF8560.JPG",
                    "Vibrant Astia Soft\(osanFiles)/DSCF8866.JPG"
                ]
            )
        ]
    }

    // MARK: - Main

    static func main() throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 3 else {
            FileHandle.standardError.write(Data("usage: DefaultRecipeGenerator <source-directory> <output-directory>\n".utf8))
            exit(2)
        }
        let sourceDirectory = URL(fileURLWithPath: arguments[1], isDirectory: true)
        let outputDirectory = URL(fileURLWithPath: arguments[2], isDirectory: true)
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        let workingDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("FujiDefaultRecipes-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: workingDirectory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: workingDirectory) }

        let service = RecipePackageService(rootDirectory: workingDirectory, applicationVersion: "1.0.0")

        for spec in specs {
            var recipe = spec.recipe
            var assets = RecipeAssets(recipeID: recipe.id)
            for relativePath in spec.photoPaths {
                let url = sourceDirectory.appendingPathComponent(relativePath)
                guard let data = try? Data(contentsOf: url) else {
                    throw GeneratorError.missingSourcePhoto(relativePath)
                }
                let added = try service.addPhoto(
                    originalData: data,
                    originalExtension: url.pathExtension,
                    to: assets
                )
                assets = added.assets
            }
            recipe.coverPhotoID = "sample_01"
            assets = try service.refreshAssetsAfterCoverChange(assets: assets, coverPhotoID: recipe.coverPhotoID)
            let saved = try service.save(recipe: recipe, assets: assets)
            let packageData = try Data(contentsOf: saved.packageURL)
            let destination = outputDirectory.appendingPathComponent("\(spec.slug).frecipe")
            try packageData.write(to: destination, options: .atomic)

            let size = ByteCountFormatter.string(fromByteCount: Int64(packageData.count), countStyle: .file)
            print("\(spec.slug).frecipe — \(spec.recipe.name): \(assets.photos.count) photos, \(size)")
        }
    }

    enum GeneratorError: Error, CustomStringConvertible {
        case missingSourcePhoto(String)

        var description: String {
            switch self {
            case .missingSourcePhoto(let path): return "Missing source photo: \(path)"
            }
        }
    }
}
