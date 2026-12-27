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
