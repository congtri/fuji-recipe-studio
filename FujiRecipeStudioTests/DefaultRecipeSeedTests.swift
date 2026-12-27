import XCTest
@testable import FujiRecipeStudio

final class DefaultRecipeSeedTests: XCTestCase {

    private func makeDirectory(_ label: String = "DefaultRecipeSeed") -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("FujiRecipeStudio\(label)Tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testBundledDefaultPackagesLoadCleanlyAndMatchSeedData() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = RecipePackageService(rootDirectory: directory, applicationVersion: "1.0.0")
        let seedRecipes = SeedData.recipes()

        XCTAssertEqual(SeedData.defaultPackageNames.count, 5)
        XCTAssertEqual(SeedData.defaultRecipeIDs.count, 5)
        XCTAssertEqual(seedRecipes.count, 5)

        let expectedPhotoCounts = [6, 6, 8, 6, 6]
        for (index, name) in SeedData.defaultPackageNames.enumerated() {
            let url = try XCTUnwrap(DefaultRecipeSeeder.packageURL(named: name), "Missing bundled package \(name).frecipe")
            let loaded = try service.load(from: url)
            XCTAssertTrue(loaded.warnings.isEmpty, "\(name) returned warnings: \(loaded.warnings)")
            XCTAssertEqual(loaded.schemaVersion, RecipePackageConstants.currentSchemaVersion)
            XCTAssertEqual(loaded.recipe.id, SeedData.defaultRecipeIDs[index], "\(name) id matches SeedData")
            XCTAssertEqual(loaded.recipe, seedRecipes[index], "\(name) package metadata matches SeedData.recipes()")
            XCTAssertEqual(loaded.recipe.coverPhotoID, "sample_01")
            XCTAssertEqual(loaded.photos.map(\.metadata.id), (1...expectedPhotoCounts[index]).map { String(format: "sample_%02d", $0) })
            XCTAssertNotNil(loaded.thumbnail, "\(name) has a dedicated library thumbnail")
            XCTAssertFalse(loaded.thumbnail?.wasRegenerated ?? true, "\(name) thumbnail metadata is reused as-is")
            XCTAssertEqual(loaded.thumbnail?.metadata.sourcePhotoID, "sample_01")
            XCTAssertEqual(loaded.thumbnail?.metadata.sourceChecksum, loaded.photo(withID: "sample_01")?.metadata.checksum)
        }
    }

    @MainActor
    func testFirstLaunchInstallsDefaultPhotosAndThumbnails() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = RecipeStore(directory: directory)
        let state = AppState(
            store: store,
            transport: StubCameraTransport(connectionDelay: .zero),
            autoConnect: false
        )

        XCTAssertEqual(state.recipes.map(\.name), [
            "Classic Cuban Negative", "CubanAce", "Nostalgic Negative", "Summer Chrome", "Vibrant Astia Soft"
        ])
        XCTAssertEqual(state.currentRecipe.id, SeedData.defaultRecipeIDs[0])
        let expectedPhotoCounts = [6, 6, 8, 6, 6]
        for (index, recipe) in state.recipes.enumerated() {
            let assets = state.assets(for: recipe.id)
            XCTAssertEqual(assets.photos.count, expectedPhotoCounts[index], "\(recipe.name) installed its sample photos")
            XCTAssertEqual(recipe.coverPhotoID, "sample_01")
            let thumbnail = try XCTUnwrap(assets.thumbnail, "\(recipe.name) has a library thumbnail")
            XCTAssertTrue(FileManager.default.fileExists(atPath: thumbnail.url.path))
            XCTAssertEqual(state.thumbnailChecksum(for: recipe.id), thumbnail.metadata.checksum)
            XCTAssertTrue(FileManager.default.fileExists(atPath: assets.photos[0].storedURL.path))
            XCTAssertNil(assets.photos[0].originalURL, "Seeded packages carry only the optimized embedded photos")
        }

        // A second launch restores the same assets from managed storage.
        let second = AppState(
            store: RecipeStore(directory: directory),
            transport: StubCameraTransport(connectionDelay: .zero),
            autoConnect: false
        )
        for recipe in second.recipes {
            let assets = second.assets(for: recipe.id)
            XCTAssertEqual(assets.photos.count, state.assets(for: recipe.id).photos.count)
            XCTAssertEqual(assets.thumbnail?.metadata.checksum, state.thumbnailChecksum(for: recipe.id))
        }
    }

    @MainActor
    func testLegacyDemoInstallIsUpgradedToDefaultRecipesAndKeepsUserRecipes() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = RecipeStore(directory: directory)
        let service = RecipePackageService(rootDirectory: directory, applicationVersion: "1.0.0")
        let legacyID1 = UUID(uuidString: "A1000000-0000-4000-8000-000000000001")!
        let legacyID2 = UUID(uuidString: "A1000000-0000-4000-8000-000000000002")!
        let legacyID3 = UUID(uuidString: "A1000000-0000-4000-8000-000000000003")!
        let legacyRecipes = [
            Recipe(id: legacyID1, name: "Coastal Walk", filmSimulation: .classicChrome),
            Recipe(id: legacyID2, name: "Everyday Nostalgia", filmSimulation: .classicNeg),
            Recipe(id: legacyID3, name: "Soft Monochrome", filmSimulation: .acros)
        ]
        let custom = Recipe(name: "My Custom Recipe", filmSimulation: .velvia)
        store.saveRecipesSync(legacyRecipes + [custom])
        let writtenAt = Date(timeIntervalSince1970: 1_700_000_000)
        let legacySlots = [
            CameraSlot(index: 0, recipe: SlotRecipe(name: "Coastal Walk", filmSimulation: .classicChrome, writtenAt: writtenAt, parameters: RecipeParameters())),
            CameraSlot(index: 1, recipe: SlotRecipe(name: "Everyday Nostalgia", filmSimulation: .classicNeg, writtenAt: writtenAt, parameters: RecipeParameters())),
            CameraSlot(index: 2, recipe: SlotRecipe(name: "Soft Monochrome", filmSimulation: .acros, writtenAt: writtenAt, parameters: RecipeParameters())),
            CameraSlot(index: 3, recipe: nil),
            CameraSlot(index: 4, recipe: nil),
            CameraSlot(index: 5, recipe: nil),
            CameraSlot(index: 6, recipe: nil)
        ]
        store.saveSlotsSync(legacySlots)
        let legacyAssetsDirectory = service.assetsDirectory(for: legacyID1)
        try FileManager.default.createDirectory(at: legacyAssetsDirectory, withIntermediateDirectories: true)

        let state = AppState(
            store: store,
            transport: StubCameraTransport(connectionDelay: .zero),
            autoConnect: false
        )

        XCTAssertEqual(state.recipes.map(\.name), [
            "Classic Cuban Negative", "CubanAce", "Nostalgic Negative", "Summer Chrome", "Vibrant Astia Soft",
            "My Custom Recipe"
        ])
        XCTAssertFalse(state.recipes.contains { DefaultRecipeSeeder.legacyDemoRecipeIDs.contains($0.id) })
        XCTAssertTrue(state.recipes.contains { $0.id == custom.id }, "User-created recipes are preserved")
        XCTAssertEqual(state.currentRecipe.id, SeedData.defaultRecipeIDs[0])
        XCTAssertEqual(state.assets(for: state.currentRecipe.id).photos.count, 6, "Replacement defaults get their photos")
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacyAssetsDirectory.path), "Legacy demo assets are removed")

        XCTAssertEqual(state.slots[0].recipe?.name, "Classic Cuban Negative")
        XCTAssertEqual(state.slots[0].recipe?.filmSimulation, .classicNeg)
        XCTAssertEqual(state.slots[1].recipe?.name, "CubanAce")
        XCTAssertEqual(state.slots[1].recipe?.filmSimulation, .realaAce)
        XCTAssertEqual(state.slots[2].recipe?.name, "Nostalgic Negative")
        XCTAssertEqual(state.slots[2].recipe?.filmSimulation, .classicChrome)
        XCTAssertTrue(state.slots[3...6].allSatisfy { $0.recipe == nil })

        let reloaded = RecipeStore(directory: directory)
        XCTAssertEqual(reloaded.loadRecipes().map(\.name), state.recipes.map(\.name))
        XCTAssertEqual(reloaded.loadSlots()[0].recipe?.name, "Classic Cuban Negative")

        // The migration is one-time: later deletion of a default recipe is respected.
        let editedRecipes = state.recipes.filter { $0.id != SeedData.defaultRecipeIDs[4] }
        store.saveRecipesSync(editedRecipes)
        let second = AppState(
            store: RecipeStore(directory: directory),
            transport: StubCameraTransport(connectionDelay: .zero),
            autoConnect: false
        )
        XCTAssertEqual(second.recipes.map(\.name), [
            "Classic Cuban Negative", "CubanAce", "Nostalgic Negative", "Summer Chrome", "My Custom Recipe"
        ])
        XCTAssertFalse(second.recipes.contains { $0.name == "Vibrant Astia Soft" })
    }

    @MainActor
    func testSeederOnlyTouchesMissingDefaultRecipes() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = RecipePackageService(rootDirectory: directory, applicationVersion: "1.0.0")
        var recipes = SeedData.recipes()
        recipes.remove(at: 2) // The user deleted "Nostalgic Negative".
        recipes[1].name = "CubanAce (edited)"
        let custom = Recipe(name: "User Recipe")
        recipes.append(custom)
        var assets: [UUID: RecipeAssets] = [:]

        let changed = DefaultRecipeSeeder.seedMissingDefaultAssets(
            recipes: &recipes,
            recipeAssets: &assets,
            packageService: service
        )
        XCTAssertTrue(changed)
        XCTAssertEqual(assets.count, 4, "Only the remaining default recipes get assets")
        XCTAssertNil(assets[SeedData.defaultRecipeIDs[2]], "A deleted default recipe is not restored")
        XCTAssertNil(assets[custom.id])
        XCTAssertEqual(recipes.first(where: { $0.id == SeedData.defaultRecipeIDs[1] })?.name, "CubanAce (edited)")

        let unchanged = DefaultRecipeSeeder.seedMissingDefaultAssets(
            recipes: &recipes,
            recipeAssets: &assets,
            packageService: service
        )
        XCTAssertFalse(unchanged, "Existing assets are never overwritten")
    }
}
