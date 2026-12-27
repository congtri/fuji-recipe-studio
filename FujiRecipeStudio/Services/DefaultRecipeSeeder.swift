import Foundation

/// Installs the embedded photos and library thumbnail of the bundled default
/// recipes on first launch.
///
/// `SeedData.recipes()` writes the default recipe configurations to
/// `recipes.json`; this seeder restores each recipe's `.frecipe` package from
/// the app bundle into managed working storage (`RecipeAssets/<id>/`). It only
/// runs for the stable default recipe ids and only when no assets exist yet,
/// so user edits, deletions and imported copies are never touched.
enum DefaultRecipeSeeder {

    /// Stable ids of the placeholder demo recipes seeded by builds before the
    /// bundled default recipes existed. A one-time migration replaces them.
    static let legacyDemoRecipeIDs: Set<UUID> = [
        UUID(uuidString: "A1000000-0000-4000-8000-000000000001")!,
        UUID(uuidString: "A1000000-0000-4000-8000-000000000002")!,
        UUID(uuidString: "A1000000-0000-4000-8000-000000000003")!,
        UUID(uuidString: "A1000000-0000-4000-8000-000000000004")!,
        UUID(uuidString: "A1000000-0000-4000-8000-000000000005")!
    ]

    private static let legacyDemoSlotNames = [
        "Coastal Walk", "Everyday Nostalgia", "Soft Monochrome"
    ]

    /// Upgrades an existing data directory that still has only the old
    /// placeholder demo recipes: the legacy demo entries are replaced with the
    /// five bundled default recipes while user-created recipes are preserved.
    ///
    /// Runs at most once naturally: once the new default recipe ids exist the
    /// guard fails, so later user deletions of a default recipe are respected.
    @discardableResult
    static func migrateLegacyDemoContentIfNeeded(
        recipes: inout [Recipe],
        recipeAssets: inout [UUID: RecipeAssets],
        packageService: RecipePackageService
    ) -> Bool {
        let hasNewDefaults = recipes.contains { SeedData.defaultRecipeIDs.contains($0.id) }
        let legacyIDs = recipes.filter { legacyDemoRecipeIDs.contains($0.id) }.map(\.id)
        guard !hasNewDefaults, !legacyIDs.isEmpty else { return false }

        for id in legacyIDs {
            packageService.removeAssets(for: id)
            recipeAssets[id] = nil
        }
        recipes.removeAll { legacyDemoRecipeIDs.contains($0.id) }
        recipes.insert(contentsOf: SeedData.recipes(), at: 0)
        return true
    }

    /// Updates untouched seeded transfer slots C1–C3 from the legacy demo
    /// recipes to the replacement default recipes.
    @discardableResult
    static func migrateLegacySlotsIfNeeded(
        _ slots: inout [CameraSlot],
        defaults: [Recipe] = SeedData.recipes()
    ) -> Bool {
        var changed = false
        let count = min(legacyDemoSlotNames.count, slots.count, defaults.count)
        for index in 0..<count {
            guard let existing = slots[index].recipe,
                  existing.name == legacyDemoSlotNames[index] else {
                continue
            }
            let recipe = defaults[index]
            slots[index] = CameraSlot(
                index: slots[index].index,
                recipe: SlotRecipe(
                    name: recipe.name,
                    filmSimulation: recipe.filmSimulation,
                    writtenAt: existing.writtenAt,
                    parameters: recipe.parameters
                )
            )
            changed = true
        }
        return changed
    }

    /// Location of a bundled default package. Xcode's synchronized resource
    /// phase may copy the files either into the resources root or into a
    /// `DefaultRecipes` subdirectory, so both places are checked.
    static func packageURL(named name: String, in bundle: Bundle = .main) -> URL? {
        let fileExtension = RecipePackageConstants.fileExtension
        return bundle.url(forResource: name, withExtension: fileExtension)
            ?? bundle.url(forResource: name, withExtension: fileExtension, subdirectory: "DefaultRecipes")
    }

    /// Seeds the assets of every bundled default recipe that is present in
    /// `recipes` but has no entry in `recipeAssets` yet.
    ///
    /// - Returns: `true` when at least one default recipe received its assets.
    @discardableResult
    static func seedMissingDefaultAssets(
        recipes: inout [Recipe],
        recipeAssets: inout [UUID: RecipeAssets],
        packageService: RecipePackageService,
        bundle: Bundle = .main
    ) -> Bool {
        var changed = false
        for (index, name) in SeedData.defaultPackageNames.enumerated() {
            guard index < SeedData.defaultRecipeIDs.count else { break }
            let recipeID = SeedData.defaultRecipeIDs[index]
            guard let recipeIndex = recipes.firstIndex(where: { $0.id == recipeID }),
                  recipeAssets[recipeID] == nil,
                  let url = packageURL(named: name, in: bundle) else {
                continue
            }
            do {
                let loaded = try packageService.load(from: url)
                guard loaded.recipe.id == recipeID else { continue }
                let assets = try packageService.installLoadedPackage(loaded, for: recipeID)
                recipeAssets[recipeID] = assets
                if recipes[recipeIndex].coverPhotoID == nil {
                    recipes[recipeIndex].coverPhotoID = assets.resolvedCoverPhotoID(explicit: nil)
                }
                changed = true
            } catch {
                // A missing or unreadable bundle resource is not fatal: the
                // default recipe keeps its settings and shows the placeholder.
                continue
            }
        }
        return changed
    }
}
