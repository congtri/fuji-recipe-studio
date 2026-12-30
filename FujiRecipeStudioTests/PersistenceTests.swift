import XCTest
@testable import FujiRecipeStudio

final class PersistenceTests: XCTestCase {

    private func makeTempDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("FujiRecipeStudioTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func jsonObject(at url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        let object = try JSONSerialization.jsonObject(with: data)
        return try XCTUnwrap(object as? [String: Any])
    }

    // MARK: Defensive decoding

    func testDecoderFallsBackToDefaultsForUnknownEnumValues() throws {
        let json = """
        {
          "whiteBalance": "Alien Light",
          "wbShiftR": 99,
          "wbShiftB": -99,
          "dynamicRange": "DR999",
          "dRangePriority": "Extreme",
          "areaOptimalDRange": "Maybe",
          "highlight": 99,
          "shadow": -99,
          "color": 50,
          "sharpness": 50,
          "clarity": -50,
          "highISONR": 50,
          "monochromaticWC": 100,
          "monochromaticMG": -100,
          "colorChromeEffect": "Mega",
          "colorChromeFXBlue": "Mega",
          "grainRoughness": "Mega",
          "grainSize": "Gigantic",
          "smoothSkin": "Mega"
        }
        """
        let decoded = try JSONDecoder().decode(RecipeParameters.self, from: Data(json.utf8))
        let defaults = RecipeParameters()

        XCTAssertEqual(decoded.whiteBalance, defaults.whiteBalance)
        XCTAssertEqual(decoded.dynamicRange, defaults.dynamicRange)
        XCTAssertEqual(decoded.dRangePriority, defaults.dRangePriority)
        XCTAssertEqual(decoded.areaOptimalDRange, defaults.areaOptimalDRange)
        XCTAssertEqual(decoded.colorChromeEffect, defaults.colorChromeEffect)
        XCTAssertEqual(decoded.colorChromeFXBlue, defaults.colorChromeFXBlue)
        XCTAssertEqual(decoded.grainRoughness, defaults.grainRoughness)
        XCTAssertEqual(decoded.grainSize, defaults.grainSize)
        XCTAssertEqual(decoded.smoothSkin, defaults.smoothSkin)

        // Numeric values are clamped to their spec ranges.
        XCTAssertEqual(decoded.wbShiftR, 9)
        XCTAssertEqual(decoded.wbShiftB, -9)
        XCTAssertEqual(decoded.highlight, 4)
        XCTAssertEqual(decoded.shadow, -2)
        XCTAssertEqual(decoded.color, 4)
        XCTAssertEqual(decoded.sharpness, 4)
        XCTAssertEqual(decoded.clarity, -5)
        XCTAssertEqual(decoded.highISONR, 4)
        XCTAssertEqual(decoded.monochromaticWC, 9)
        XCTAssertEqual(decoded.monochromaticMG, -9)
    }

    func testDecoderFallsBackForMissingAndUnknownRecipeFields() throws {
        let json = """
        {
          "name": "Mystery",
          "filmSimulation": "Unknown Film",
          "parameters": {},
          "createdAt": "2026-01-02T03:04:05Z",
          "updatedAt": "2026-01-03T03:04:05Z"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let recipe = try decoder.decode(Recipe.self, from: Data(json.utf8))
        XCTAssertEqual(recipe.name, "Mystery")
        XCTAssertEqual(recipe.filmSimulation, .provia)
        XCTAssertEqual(recipe.cameraModel, .xt4)
        XCTAssertEqual(recipe.parameters, RecipeParameters())
        XCTAssertNotNil(recipe.id)
        XCTAssertLessThan(recipe.createdAt, recipe.updatedAt)
    }

    func testWhiteBalanceKelvinPersistsAndLegacyRecipesUseDefault() throws {
        // Legacy parameters without whiteBalanceKelvin decode to 5600 K and
        // keep their existing White Balance mode.
        let legacy = #"{"whiteBalance":"Shade","wbShiftR":2,"wbShiftB":-1}"#
        let legacyDecoded = try JSONDecoder().decode(RecipeParameters.self, from: Data(legacy.utf8))
        XCTAssertEqual(legacyDecoded.whiteBalance, .shade)
        XCTAssertEqual(legacyDecoded.whiteBalanceKelvin, 5600)

        // New recipes store mode and Kelvin separately as numeric data.
        var params = RecipeParameters()
        params.whiteBalance = .colorTemperature
        params.whiteBalanceKelvin = 5600
        let data = try JSONEncoder().encode(params)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["whiteBalance"] as? String, "Color Temperature")
        XCTAssertEqual(object["whiteBalanceKelvin"] as? Int, 5600)
        let decoded = try JSONDecoder().decode(RecipeParameters.self, from: data)
        XCTAssertEqual(decoded, params)

        // Out-of-range stored values clamp to the documented SDK range.
        let outOfRange = #"{"whiteBalanceKelvin":1200}"#
        let clamped = try JSONDecoder().decode(RecipeParameters.self, from: Data(outOfRange.utf8))
        XCTAssertEqual(clamped.whiteBalanceKelvin, 2500)
    }

    func testRecipeReferenceImageIDRoundTripsAndDefaultsToNil() throws {
        let legacyJSON = """
        {
          "name": "Legacy",
          "filmSimulation": "Classic Chrome",
          "parameters": {},
          "createdAt": "2026-01-02T03:04:05Z",
          "updatedAt": "2026-01-02T03:04:05Z",
          "cameraModel": "xt4"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let legacy = try decoder.decode(Recipe.self, from: Data(legacyJSON.utf8))
        XCTAssertNil(legacy.referenceImageID)
        XCTAssertEqual(legacy.previewMode, .reference, "Reference is the default preview mode when none is stored")

        let referenceID = UUID()
        let recipe = Recipe(
            name: "With Reference",
            referenceImageID: referenceID,
            previewMode: .reference
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(recipe)
        let decoded = try decoder.decode(Recipe.self, from: data)
        XCTAssertEqual(decoded.referenceImageID, referenceID)
        XCTAssertEqual(decoded.previewMode, .reference)
    }

    func testRecipeFavoriteFlagRoundTripsAndDefaultsToFalseForLegacyJSON() throws {
        let legacyJSON = """
        {
          "name": "Legacy",
          "filmSimulation": "Classic Chrome",
          "parameters": {},
          "createdAt": "2026-01-02T03:04:05Z",
          "updatedAt": "2026-01-02T03:04:05Z",
          "cameraModel": "xt4"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let legacy = try decoder.decode(Recipe.self, from: Data(legacyJSON.utf8))
        XCTAssertFalse(legacy.isFavorite, "Recipes saved before favorites existed are not starred")

        let favorite = Recipe(name: "Starred", isFavorite: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let encoded = try encoder.encode(favorite)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertEqual(object["isFavorite"] as? Bool, true)
        let decoded = try decoder.decode(Recipe.self, from: encoded)
        XCTAssertTrue(decoded.isFavorite)

        let plain = try decoder.decode(Recipe.self, from: try encoder.encode(Recipe(name: "Plain")))
        XCTAssertFalse(plain.isFavorite)
    }

    func testRecipeURLCodableRoundTripAndLegacyCompatibility() throws {
        let legacyJSON = """
        {
          "name": "Legacy",
          "filmSimulation": "Classic Chrome",
          "parameters": {},
          "createdAt": "2026-01-02T03:04:05Z",
          "updatedAt": "2026-01-02T03:04:05Z",
          "cameraModel": "xt4"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let legacy = try decoder.decode(Recipe.self, from: Data(legacyJSON.utf8))
        XCTAssertNil(legacy.recipeURL, "Recipes saved before recipe_url existed decode without a link")

        let sourceURL = URL(string: "https://fujixweekly.com/2024/10/31/fujifilm-negative-fujifilm-x-t5-x-trans-v-film-simulation-recipe/")!
        let linked = Recipe(name: "Linked", recipeURL: sourceURL)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let encoded = try encoder.encode(linked)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertEqual(object["recipe_url"] as? String, sourceURL.absoluteString)
        let decoded = try decoder.decode(Recipe.self, from: encoded)
        XCTAssertEqual(decoded.recipeURL, sourceURL)

        let plain = try decoder.decode(Recipe.self, from: try encoder.encode(Recipe(name: "Plain")))
        XCTAssertNil(plain.recipeURL)

        let invalidJSON = """
        {
          "name": "Bad Link",
          "filmSimulation": "Classic Chrome",
          "parameters": {},
          "recipe_url": "file:///tmp/recipe.html"
        }
        """
        let invalid = try decoder.decode(Recipe.self, from: Data(invalidJSON.utf8))
        XCTAssertNil(invalid.recipeURL, "Only absolute http/https recipe links are accepted")
    }

    func testAdditionalSettingRoundTripAndLegacyCompatibility() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        let legacyJSON = """
        {
          "name": "Legacy",
          "filmSimulation": "Classic Chrome",
          "parameters": {},
          "cameraModel": "xt4"
        }
        """
        let legacy = try decoder.decode(Recipe.self, from: Data(legacyJSON.utf8))
        XCTAssertTrue(legacy.additionalSetting.isEmpty, "Older recipes decode with no manual camera settings")

        let nestedJSON = """
        {
          "name": "Imported",
          "filmSimulation": "PRO Neg. Hi",
          "parameters": {},
          "cameraModel": "xt30",
          "additionalSetting": {
            "isoSetting": "Auto up to ISO 6400",
            "exposureCompensation": "0 to +2/3 (typically)"
          }
        }
        """
        let nested = try decoder.decode(Recipe.self, from: Data(nestedJSON.utf8))
        XCTAssertEqual(nested.additionalSetting.isoSetting, "Auto up to ISO 6400")
        XCTAssertEqual(nested.additionalSetting.exposureCompensation, "0 to +2/3 (typically)")

        // Older importer output stored the two values at the top level.
        let topLevelJSON = """
        {
          "name": "Older Import",
          "filmSimulation": "Classic Chrome",
          "parameters": {},
          "isoSetting": "ISO 800",
          "exposureCompensation": "+1/3 to +2/3 (typically)"
        }
        """
        let topLevel = try decoder.decode(Recipe.self, from: Data(topLevelJSON.utf8))
        XCTAssertEqual(topLevel.additionalSetting.isoSetting, "ISO 800")
        XCTAssertEqual(topLevel.additionalSetting.exposureCompensation, "+1/3 to +2/3 (typically)")

        let recipe = Recipe(
            name: "Manual",
            additionalSetting: AdditionalSetting(
                isoSetting: "Auto, up to ISO 3200",
                exposureCompensation: "-1/3 (typically)"
            )
        )
        let encoded = try encoder.encode(recipe)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        let nestedObject = try XCTUnwrap(object["additionalSetting"] as? [String: Any])
        XCTAssertEqual(nestedObject["isoSetting"] as? String, "Auto, up to ISO 3200")
        XCTAssertEqual(nestedObject["exposureCompensation"] as? String, "-1/3 (typically)")
        XCTAssertNil(object["isoSetting"])
        XCTAssertNil(object["exposureCompensation"])
        XCTAssertEqual(try decoder.decode(Recipe.self, from: encoded).additionalSetting, recipe.additionalSetting)

        let plain = try decoder.decode(Recipe.self, from: try encoder.encode(Recipe(name: "Plain")))
        XCTAssertTrue(plain.additionalSetting.isEmpty)
        let plainObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: try encoder.encode(Recipe(name: "Plain"))) as? [String: Any]
        )
        XCTAssertNil(plainObject["additionalSetting"], "Empty manual settings are omitted from JSON")
    }

    func testRecipeStoreSavesCopiesAndDeletesReferenceImages() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = RecipeStore(directory: directory)
        let imageData = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAGCAIAAABxZ0isAAAAFElEQVR4nGM8Fm3HgA0wYRWlkwQAz44Ba/qjNpoAAAAASUVORK5CYII=")!
        let firstID = UUID()
        let secondID = UUID()

        XCTAssertTrue(store.saveReferenceImage(data: imageData, id: firstID, fileExtension: "PNG"))
        let firstURL = try XCTUnwrap(store.referenceImageURL(for: firstID))
        XCTAssertEqual(firstURL.pathExtension, "png", "Extensions are sanitized to lowercase")
        XCTAssertEqual(try Data(contentsOf: firstURL), imageData)

        XCTAssertTrue(store.copyReferenceImage(from: firstID, to: secondID))
        let secondURL = try XCTUnwrap(store.referenceImageURL(for: secondID))
        XCTAssertNotEqual(firstURL, secondURL)
        XCTAssertEqual(try Data(contentsOf: secondURL), imageData)

        store.deleteReferenceImage(id: firstID)
        XCTAssertNil(store.referenceImageURL(for: firstID))
        XCTAssertNotNil(store.referenceImageURL(for: secondID))

        store.deleteUnreferencedReferenceImages(keeping: [])
        XCTAssertNil(store.referenceImageURL(for: secondID))
    }

    func testAppSettingsDecodingFallsBackForUnknownEnums() throws {
        let json = """
        {
          "appearance": "neon",
          "language": "klingon",
          "showTooltips": false,
          "saveOnLeaveEditor": true,
          "defaultGeneration": 99,
          "confirmOverwriteSlot": false,
          "autoSelectProfileOnConnect": false,
          "previewQuality": "Ultra",
          "showGrainInPreview": false
        }
        """
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertEqual(settings.appearance, .system)
        XCTAssertEqual(settings.language, .system)
        XCTAssertEqual(settings.defaultGeneration, .gen4)
        XCTAssertEqual(settings.previewQuality, .fast)
        XCTAssertFalse(settings.showTooltips)
        XCTAssertTrue(settings.saveOnLeaveEditor)
        XCTAssertFalse(settings.confirmOverwriteSlot)
        XCTAssertFalse(settings.autoSelectProfileOnConnect)
        XCTAssertFalse(settings.showGrainInPreview)
    }

    // MARK: First launch seeds and envelope format

    func testFirstLaunchSeedsDemoFilesWithSchemaVersionAndDemoFlag() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = RecipeStore(directory: directory)

        let recipes = store.loadRecipes()
        XCTAssertEqual(recipes.map(\.name), [
            "Classic Cuban Negative", "CubanAce", "Nostalgic Negative", "Summer Chrome", "Vibrant Astia Soft"
        ])

        let recipesEnvelope = try jsonObject(at: directory.appendingPathComponent("recipes.json"))
        XCTAssertEqual(recipesEnvelope["schemaVersion"] as? Int, 1)
        XCTAssertEqual(recipesEnvelope["demo"] as? Bool, true)
        XCTAssertEqual((recipesEnvelope["recipes"] as? [Any])?.count, 5)
        // Dates are encoded as ISO 8601 strings.
        let firstRecipe = try XCTUnwrap((recipesEnvelope["recipes"] as? [[String: Any]])?.first)
        let createdAt = try XCTUnwrap(firstRecipe["createdAt"] as? String)
        XCTAssertNotNil(ISO8601DateFormatter().date(from: createdAt))

        let slots = store.loadSlots()
        XCTAssertEqual(slots.count, 7)
        XCTAssertEqual(slots[0].recipe?.name, "Classic Cuban Negative")
        XCTAssertEqual(slots[1].recipe?.name, "CubanAce")
        XCTAssertEqual(slots[1].recipe?.filmSimulation, .realaAce)
        XCTAssertEqual(slots[2].recipe?.name, "Nostalgic Negative")
        XCTAssertEqual(slots[2].recipe?.filmSimulation, .classicChrome)
        XCTAssertTrue(slots[3...6].allSatisfy { $0.recipe == nil })

        let slotsEnvelope = try jsonObject(at: directory.appendingPathComponent("slots.json"))
        XCTAssertEqual(slotsEnvelope["schemaVersion"] as? Int, 1)
        XCTAssertEqual(slotsEnvelope["demo"] as? Bool, true)

        let profiles = store.loadProfiles()
        XCTAssertEqual(profiles.map(\.name), ["X-T4 · Default", "X-T5 · Studio", "X-T3 · Travel"])
        XCTAssertEqual(profiles.filter(\.isDefault).map(\.model), [.xt4])

        let profilesEnvelope = try jsonObject(at: directory.appendingPathComponent("profiles.json"))
        XCTAssertEqual(profilesEnvelope["schemaVersion"] as? Int, 1)
        XCTAssertEqual(profilesEnvelope["demo"] as? Bool, true)
    }

    func testSavingClearsDemoFlagAndPersistsAcrossReload() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = RecipeStore(directory: directory)
        var recipes = store.loadRecipes()
        recipes[0].name = "Renamed Walk"
        store.saveRecipesSync(recipes)

        let envelope = try jsonObject(at: directory.appendingPathComponent("recipes.json"))
        XCTAssertEqual(envelope["schemaVersion"] as? Int, 1)
        XCTAssertEqual(envelope["demo"] as? Bool, false)

        let reloaded = RecipeStore(directory: directory).loadRecipes()
        XCTAssertEqual(reloaded.first?.name, "Renamed Walk")

        let settingsStore = SettingsStore(store: store)
        var settings = settingsStore.load()
        settings.language = .vietnamese
        settings.showGrainInPreview = false
        settingsStore.saveSync(settings)
        let reloadedSettings = SettingsStore(store: RecipeStore(directory: directory)).load()
        XCTAssertEqual(reloadedSettings.language, .vietnamese)
        XCTAssertFalse(reloadedSettings.showGrainInPreview)
    }

    // MARK: Corrupt files

    func testCorruptFileIsMovedAsideAndDefaultsAreRestored() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let recipesURL = directory.appendingPathComponent("recipes.json")
        try Data("{ this is not valid json".utf8).write(to: recipesURL)

        let store = RecipeStore(directory: directory)
        let recipes = store.loadRecipes()
        XCTAssertEqual(recipes.count, SeedData.recipes().count)
        XCTAssertEqual(recipes.first?.name, "Classic Cuban Negative")

        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        let corrupt = files.filter { $0.hasPrefix("recipes.corrupt-") && $0.hasSuffix(".json") }
        XCTAssertEqual(corrupt.count, 1, "Expected the malformed file to be moved aside, got \(files)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent(corrupt[0]).path + ".tmp"))

        // A fresh, valid demo file is written in its place.
        let envelope = try jsonObject(at: recipesURL)
        XCTAssertEqual(envelope["schemaVersion"] as? Int, 1)
        XCTAssertEqual(envelope["demo"] as? Bool, true)
        XCTAssertEqual((envelope["recipes"] as? [Any])?.count, 5)
    }

    func testFileWithMissingPayloadIsTreatedAsCorrupt() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let profilesURL = directory.appendingPathComponent("profiles.json")
        try Data("{\"schemaVersion\": 1, \"demo\": false, \"wrongKey\": []}".utf8).write(to: profilesURL)

        let store = RecipeStore(directory: directory)
        let profiles = store.loadProfiles()
        XCTAssertEqual(profiles.count, 3)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertEqual(files.filter { $0.hasPrefix("profiles.corrupt-") }.count, 1)
    }

    func testLenientEnumValuesInsideValidFileDoNotMoveFileAside() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let recipesURL = directory.appendingPathComponent("recipes.json")
        let json = """
        {
          "schemaVersion": 1,
          "demo": false,
          "recipes": [
            {
              "id": "A1000000-0000-4000-8000-0000000000FF",
              "name": "Future Recipe",
              "filmSimulation": "Film From The Future",
              "parameters": { "whiteBalance": "Future Light", "highlight": 50 },
              "createdAt": "2026-01-02T03:04:05Z",
              "updatedAt": "2026-01-02T03:04:05Z",
              "cameraModel": "xt4"
            }
          ]
        }
        """
        try Data(json.utf8).write(to: recipesURL)

        let store = RecipeStore(directory: directory)
        let recipes = store.loadRecipes()
        XCTAssertEqual(recipes.count, 1)
        XCTAssertEqual(recipes.first?.filmSimulation, .provia)
        XCTAssertEqual(recipes.first?.parameters.whiteBalance, .auto)
        XCTAssertEqual(recipes.first?.parameters.highlight, 4)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertFalse(files.contains { $0.contains(".corrupt-") })
    }

    func testCorruptSettingsFallBackToDefault() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let settingsURL = directory.appendingPathComponent("settings.json")
        try Data("not json".utf8).write(to: settingsURL)

        let store = RecipeStore(directory: directory)
        let settings = store.loadSettings()
        XCTAssertEqual(settings, AppSettings.default)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertEqual(files.filter { $0.hasPrefix("settings.corrupt-") }.count, 1)
    }
}
