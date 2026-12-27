import Foundation

/// Demo content written on first launch (and bundled library seed).
enum SeedData {

    private static func params(_ configure: (inout RecipeParameters) -> Void = { _ in }) -> RecipeParameters {
        var p = RecipeParameters()
        configure(&p)
        return p
    }

    private static func date(_ daysAfterBase: Double = 0) -> Date {
        Date(timeIntervalSince1970: 1_768_000_000 + daysAfterBase * 86_400)
    }

    private static func uuid(_ string: String) -> UUID {
        UUID(uuidString: string) ?? UUID()
    }

    // MARK: - Recipes

    static func recipes() -> [Recipe] {
        [
            Recipe(
                id: uuid("A1000000-0000-4000-8000-000000000001"),
                name: "Coastal Walk",
                filmSimulation: .classicChrome,
                parameters: params { p in
                    p.whiteBalance = .daylight
                    p.wbShiftR = 3; p.wbShiftB = -4
                    p.dynamicRange = .dr400; p.dRangePriority = .off
                    p.highlight = 1; p.shadow = 0; p.color = 2; p.sharpness = -1
                    p.clarity = -2; p.highISONR = -4
                    p.colorChromeEffect = .strong; p.colorChromeFXBlue = .weak
                    p.grainRoughness = .weak; p.grainSize = .small; p.smoothSkin = .off
                },
                createdAt: date(0), updatedAt: date(4), cameraModel: .xt4
            ),
            Recipe(
                id: uuid("A1000000-0000-4000-8000-000000000002"),
                name: "Everyday Nostalgia",
                filmSimulation: .classicNeg,
                parameters: params { p in
                    p.whiteBalance = .auto
                    p.wbShiftR = 2; p.wbShiftB = -3
                    p.dynamicRange = .dr200; p.dRangePriority = .auto
                    p.highlight = -1; p.shadow = 2; p.color = 3; p.sharpness = -2
                    p.clarity = -1; p.highISONR = -2
                    p.colorChromeEffect = .strong; p.colorChromeFXBlue = .strong
                    p.grainRoughness = .strong; p.grainSize = .large; p.smoothSkin = .off
                },
                createdAt: date(1), updatedAt: date(5), cameraModel: .xt5
            ),
            Recipe(
                id: uuid("A1000000-0000-4000-8000-000000000003"),
                name: "Soft Monochrome",
                filmSimulation: .acros,
                parameters: params { p in
                    p.whiteBalance = .daylight
                    p.wbShiftR = 1; p.wbShiftB = -1
                    p.dynamicRange = .dr400; p.dRangePriority = .off
                    p.highlight = 1; p.shadow = 2; p.color = 1; p.sharpness = 0
                    p.clarity = 1; p.highISONR = -4
                    p.monochromaticWC = 2; p.monochromaticMG = -1
                    p.colorChromeEffect = .strong; p.colorChromeFXBlue = .weak
                    p.grainRoughness = .weak; p.grainSize = .small; p.smoothSkin = .off
                },
                createdAt: date(2), updatedAt: date(6), cameraModel: .xt4
            ),
            Recipe(
                id: uuid("A1000000-0000-4000-8000-000000000004"),
                name: "Golden Hour",
                filmSimulation: .velvia,
                parameters: params { p in
                    p.whiteBalance = .shade
                    p.wbShiftR = 4; p.wbShiftB = -2
                    p.dynamicRange = .dr200; p.dRangePriority = .off
                    p.highlight = -1; p.shadow = 1; p.color = 4; p.sharpness = 1
                    p.clarity = 0; p.highISONR = -3
                    p.colorChromeEffect = .strong; p.colorChromeFXBlue = .off
                    p.grainRoughness = .off; p.grainSize = .small; p.smoothSkin = .off
                },
                createdAt: date(3), updatedAt: date(7), cameraModel: .xt4
            ),
            Recipe(
                id: uuid("A1000000-0000-4000-8000-000000000005"),
                name: "Cinema Evening",
                filmSimulation: .eternaCinema,
                parameters: params { p in
                    p.whiteBalance = .auto
                    p.wbShiftR = 1; p.wbShiftB = 2
                    p.dynamicRange = .dr400; p.dRangePriority = .weak
                    p.highlight = -2; p.shadow = 3; p.color = -2; p.sharpness = -3
                    p.clarity = -2; p.highISONR = -1
                    p.colorChromeEffect = .weak; p.colorChromeFXBlue = .weak
                    p.grainRoughness = .weak; p.grainSize = .large; p.smoothSkin = .off
                },
                createdAt: date(4), updatedAt: date(8), cameraModel: .x100v
            )
        ]
    }

    // MARK: - Slots

    static func slots() -> [CameraSlot] {
        let recipes = recipes()
        func snapshot(_ recipe: Recipe, _ offset: Double, film: FilmSimulation? = nil) -> SlotRecipe {
            SlotRecipe(
                name: recipe.name,
                filmSimulation: film ?? recipe.filmSimulation,
                writtenAt: date(9 + offset),
                parameters: recipe.parameters
            )
        }
        return [
            CameraSlot(index: 0, recipe: snapshot(recipes[0], 0)),
            CameraSlot(index: 1, recipe: snapshot(recipes[1], 1, film: .nostalgicNeg)),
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

    // MARK: - Library

    static func library() -> [LibraryItem] {
        [
            LibraryItem(
                id: uuid("C1000000-0000-4000-8000-000000000001"),
                name: "Kodachrome Skies",
                filmSimulation: .classicChrome,
                compatibleModels: [.xt4, .xt5, .x100vi],
                parameters: params { p in
                    p.whiteBalance = .daylight; p.wbShiftR = 3; p.wbShiftB = -4
                    p.dynamicRange = .dr400; p.dRangePriority = .off
                    p.highlight = 0; p.shadow = 1; p.color = 3; p.sharpness = 0
                    p.clarity = 1; p.highISONR = -4
                    p.colorChromeEffect = .strong; p.colorChromeFXBlue = .weak
                    p.grainRoughness = .weak; p.grainSize = .small; p.smoothSkin = .off
                }
            ),
            LibraryItem(
                id: uuid("C1000000-0000-4000-8000-000000000002"),
                name: "Nostalgic Summer",
                filmSimulation: .nostalgicNeg,
                compatibleModels: [.xt5, .xh2, .x100vi],
                parameters: params { p in
                    p.whiteBalance = .auto; p.wbShiftR = 2; p.wbShiftB = -2
                    p.dynamicRange = .dr400; p.dRangePriority = .auto
                    p.highlight = -1; p.shadow = 2; p.color = 2; p.sharpness = -1
                    p.clarity = -1; p.highISONR = -3
                    p.colorChromeEffect = .strong; p.colorChromeFXBlue = .strong
                    p.grainRoughness = .weak; p.grainSize = .large; p.smoothSkin = .off
                }
            ),
            LibraryItem(
                id: uuid("C1000000-0000-4000-8000-000000000003"),
                name: "Neon Night",
                filmSimulation: .classicNeg,
                compatibleModels: [.xt4, .x100v, .xs10],
                parameters: params { p in
                    p.whiteBalance = .auto; p.wbShiftR = 4; p.wbShiftB = -5
                    p.dynamicRange = .dr200; p.dRangePriority = .off
                    p.highlight = -2; p.shadow = 2; p.color = 2; p.sharpness = -1
                    p.clarity = 1; p.highISONR = -4
                    p.colorChromeEffect = .strong; p.colorChromeFXBlue = .strong
                    p.grainRoughness = .strong; p.grainSize = .large; p.smoothSkin = .off
                }
            ),
            LibraryItem(
                id: uuid("C1000000-0000-4000-8000-000000000004"),
                name: "Emerald Forest",
                filmSimulation: .velvia,
                compatibleModels: [.xt4, .xt30ii, .xs10],
                parameters: params { p in
                    p.whiteBalance = .daylight; p.wbShiftR = 1; p.wbShiftB = -2
                    p.dynamicRange = .dr400; p.dRangePriority = .off
                    p.highlight = -1; p.shadow = 2; p.color = 4; p.sharpness = 1
                    p.clarity = 1; p.highISONR = -4
                    p.colorChromeEffect = .strong; p.colorChromeFXBlue = .weak
                    p.grainRoughness = .off; p.grainSize = .small; p.smoothSkin = .off
                }
            ),
            LibraryItem(
                id: uuid("C1000000-0000-4000-8000-000000000005"),
                name: "Silver Grain",
                filmSimulation: .acros,
                compatibleModels: [.xt4, .xpro3, .xt30ii],
                parameters: params { p in
                    p.whiteBalance = .daylight; p.wbShiftR = 2; p.wbShiftB = -1
                    p.dynamicRange = .dr400; p.dRangePriority = .off
                    p.highlight = 1; p.shadow = 2; p.color = 0; p.sharpness = 1
                    p.clarity = 2; p.highISONR = -4
                    p.monochromaticWC = 3; p.monochromaticMG = -2
                    p.colorChromeEffect = .strong; p.colorChromeFXBlue = .weak
                    p.grainRoughness = .strong; p.grainSize = .large; p.smoothSkin = .off
                }
            ),
            LibraryItem(
                id: uuid("C1000000-0000-4000-8000-000000000006"),
                name: "REALA Portrait",
                filmSimulation: .realaAce,
                compatibleModels: [.xt5, .xh2, .x100vi, .xt6],
                parameters: params { p in
                    p.whiteBalance = .auto; p.wbShiftR = 1; p.wbShiftB = 1
                    p.dynamicRange = .dr400; p.dRangePriority = .auto
                    p.highlight = -1; p.shadow = 1; p.color = 1; p.sharpness = -1
                    p.clarity = -1; p.highISONR = -3
                    p.colorChromeEffect = .strong; p.colorChromeFXBlue = .weak
                    p.grainRoughness = .off; p.grainSize = .small; p.smoothSkin = .weak
                }
            )
        ]
    }
}
