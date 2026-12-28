import Foundation

/// Default content written on first launch.
///
/// The five default recipes mirror the bundled `.frecipe` packages in
/// `Resources/DefaultRecipes/` (same ids, names, parameters, camera models and
/// cover photos). `AppState` installs each package's embedded photos and
/// thumbnail the first time the recipe is seen.
enum SeedData {

    private static func params(_ configure: (inout RecipeParameters) -> Void = { _ in }) -> RecipeParameters {
        var p = RecipeParameters()
        // The bundled packages were authored with Area Optimal D-Range On.
        p.areaOptimalDRange = .on
        configure(&p)
        return p
    }

    private static func date(_ daysAfterBase: Double = 0) -> Date {
        Date(timeIntervalSince1970: 1_768_000_000 + daysAfterBase * 86_400)
    }

    private static func uuid(_ string: String) -> UUID {
        UUID(uuidString: string) ?? UUID()
    }

    // MARK: - Default recipe packages

    /// File names (without extension) of the bundled default `.frecipe`
    /// packages, in Library order.
    static let defaultPackageNames = [
        "classic-cuban-negative",
        "cubanace",
        "nostalgic-negative",
        "summer-chrome",
        "vibrant-astia-soft"
    ]

    /// Stable identifiers of the five bundled default recipes.
    static let defaultRecipeIDs: [UUID] = [
        uuid("A2000000-0000-4000-8000-000000000001"),
        uuid("A2000000-0000-4000-8000-000000000002"),
        uuid("A2000000-0000-4000-8000-000000000003"),
        uuid("A2000000-0000-4000-8000-000000000004"),
        uuid("A2000000-0000-4000-8000-000000000005")
    ]

    // MARK: - Recipes

    static func recipes() -> [Recipe] {
        [
            Recipe(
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
            Recipe(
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
            Recipe(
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
            Recipe(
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
            Recipe(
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
            )
        ]
    }

    // MARK: - Slots

    static func slots() -> [CameraSlot] {
        let recipes = recipes()
        func snapshot(_ recipe: Recipe, _ offset: Double) -> SlotRecipe {
            SlotRecipe(
                name: recipe.name,
                filmSimulation: recipe.filmSimulation,
                writtenAt: date(9 + offset),
                parameters: recipe.parameters
            )
        }
        return [
            CameraSlot(index: 0, recipe: snapshot(recipes[0], 0)),
            CameraSlot(index: 1, recipe: snapshot(recipes[1], 1)),
            CameraSlot(index: 2, recipe: snapshot(recipes[2], 2)),
            CameraSlot(index: 3, recipe: nil),
            CameraSlot(index: 4, recipe: nil),
            CameraSlot(index: 5, recipe: nil),
            CameraSlot(index: 6, recipe: nil)
        ]
    }

    // MARK: - Profiles

    static func profiles() -> [CameraProfile] {
        [
            CameraProfile(
                id: uuid("B1000000-0000-4000-8000-000000000001"),
                name: "X-T4 · Default", model: .xt4, firmwareVersion: "1.42", isDefault: true
            ),
            CameraProfile(
                id: uuid("B1000000-0000-4000-8000-000000000002"),
                name: "X-T5 · Studio", model: .xt5, firmwareVersion: "2.10", isDefault: false
            ),
            CameraProfile(
                id: uuid("B1000000-0000-4000-8000-000000000003"),
                name: "X-T3 · Travel", model: .xt3, firmwareVersion: "5.01", isDefault: false
            )
        ]
    }

}
