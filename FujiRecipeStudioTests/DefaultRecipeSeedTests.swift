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
