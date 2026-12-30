# `.frecipe` Recipe Package Format

A `.frecipe` file is a self-contained, portable ZIP archive that holds one recipe,
its embedded sample photos and its dedicated Recipe Library thumbnail. It does
not reference image paths or files from the machine that created it.

## Package structure

```text
Classic-Chrome.frecipe
├── manifest.json
├── recipe.json
├── thumbnail.jpg            (omitted when the recipe has no sample photos)
└── photos/
    ├── sample_01.jpg
    ├── sample_02.jpg
    └── sample_03.jpg
```

* `manifest.json` – package format identifier, schema version, application
  version, recipe id, thumbnail metadata and one metadata entry per embedded
  photo (format, compression info, original/stored dimensions, SHA-256
  checksums and the optional checksum of the original imported file).
* `recipe.json` – the existing recipe model (film simulation, parameters,
  camera model, timestamps, preview mode, legacy reference image id) plus
  `cover_photo_id`, `isFavorite` (optional; missing means `false`),
  `recipe_url` (optional canonical source article URL; missing in older
  recipes/packages means no source link) and `additionalSetting` (optional
  `{ "isoSetting", "exposureCompensation" }` source text for settings applied
  manually on the camera with a dial or menu; never written by the app). The
  app also decodes older packages that stored `isoSetting` and
  `exposureCompensation` as top-level fields. `cover_photo_id` references an
  embedded photo; when it is absent or `null`, the first sample photo is the
  cover, and a recipe without sample photos stores `null`.
* `thumbnail.jpg` – the dedicated 4:3-display thumbnail. It is a separate asset,
  never Base64 inside `recipe.json`.
* `photos/sample_NN.jpg` – optimized JPEG copies of the sample photos
  (maximum dimension 1920 px, initial JPEG quality 0.85, adaptive down to a
  floor of 0.65, combined target about 1 MB).

ZIP entries are written deterministically (fixed timestamps, JSON deflated,
JPEG stored) so saving an unchanged recipe produces identical bytes.

### `manifest.json` example

```json
{
  "format": "frecipe",
  "schema_version": 1,
  "application_version": "1.0.0",
  "recipe_id": "A1000000-0000-4000-8000-000000000001",
  "thumbnail": {
    "path": "thumbnail.jpg",
    "format": "jpeg",
    "compression": { "algorithm": "jpeg", "version": 1, "quality": 0.8 },
    "original": { "width": 6000, "height": 4000 },
    "stored": { "width": 640, "height": 427 },
    "checksum": "sha256:...",
    "source_photo_id": "sample_01",
    "source_checksum": "sha256:..."
  },
  "photos": [
    {
      "id": "sample_01",
      "path": "photos/sample_01.jpg",
      "format": "jpeg",
      "compression": {
        "is_compressed": true,
        "algorithm": "jpeg",
        "version": 1,
        "quality": 0.85
      },
      "original": { "width": 6000, "height": 4000 },
      "stored": { "width": 1920, "height": 1280 },
      "checksum": "sha256:...",
      "source_checksum": "sha256:..."
    }
  ]
}
```

## Bundled default recipes

The app ships five `.frecipe` packages in `FujiRecipeStudio/Resources/DefaultRecipes/`
(they are copied into the app bundle's resources root):

| Package | Recipe | Photos |
| --- | --- | --- |
| `classic-cuban-negative.frecipe` | Classic Cuban Negative | 6 |
| `cubanace.frecipe` | CubanAce | 6 |
| `nostalgic-negative.frecipe` | Nostalgic Negative | 8 |
| `summer-chrome.frecipe` | Summer Chrome | 6 |
| `vibrant-astia-soft.frecipe` | Vibrant Astia Soft | 6 |

The recipe parameters were taken from five saved Fujifilm recipe articles
(Osan Bilgi's *Classic Cuban Negative*, *CubanAce*, *Summer Chrome* and
*Vibrant Astia Soft*, and Joe D'Agostino's *Nostalgic Negative*); the embedded
sample photos are the example JPEGs saved with those pages. All five packages
were produced with the app's own package service, so they follow the exact
structure, compression, thumbnail and validation rules above.

On first launch `SeedData.recipes()` writes their configurations to
`recipes.json`, and `DefaultRecipeSeeder` installs each package's embedded
photos and thumbnail into `RecipeAssets/<recipeID>/` when no assets exist for
that default recipe id yet. Existing data directories that still contain only
the legacy placeholder demo recipes are migrated once to these defaults while
keeping user-created recipes. They can also be imported manually like any other
`.frecipe` file. To regenerate them after changing a recipe definition or a
source photo, run:

```bash
./scripts/generate_default_recipes.sh /path/to/saved-recipes-folder
```

## Services

All package, image and archive logic lives in `FujiRecipeStudio/Services/RecipePackage/`
and has no SwiftUI dependency:

| Service | Responsibility |
| --- | --- |
| `ChecksumService` | SHA-256 checksums (`sha256:<hex>`) with CryptoKit, verification and normalization. |
| `ImageMetadataService` | ImageIO-based format detection (JPEG/HEIC/PNG), pixel dimensions and EXIF orientation. |
| `ImageCompressionService` | Aspect-preserving downscale, EXIF orientation, JPEG encoding, adaptive quality loop and compression metadata. |
| `RecipeThumbnailService` | Thumbnail generation (max 640×480, JPEG quality 0.80 → floor 0.60, target 100 KB, never upscaled) and the reuse/regeneration decision. |
| `ZIPArchiveService` | Native zlib ZIP writer/reader with path-traversal protection and archive/decompression limits. |
| `RecipePackageService` | Orchestrates saving, loading, validation, schema migration, atomic replacement and managed working storage. |
| `DefaultRecipeSeeder` | Restores the bundled default recipes' embedded photos and thumbnails into managed storage on first launch. |
| `RecipeThumbnailCache` / `RecipeThumbnailLoader` | Actor-based memory + disk thumbnail cache keyed by checksum, and the main-actor loader used by Library views. |

## Managed storage

Under the app data directory (`~/Library/Application Support/FujiRecipeStudio/`):

```text
RecipePackages/<recipeID>.frecipe        canonical saved package
RecipeAssets/<recipeID>/
    manifest.json                        manifest of the last successful save
    thumbnail.jpg                        exact thumbnail bytes in the package
    photos/<photoID>.jpg                 exact optimized photo bytes
    originals/<photoID>-<hash>.<ext>     original imported files (optional)
ThumbnailCache/<recipeID>/<checksum>.jpg decoded-thumbnail disk cache
```

`recipes.json` keeps the recipe list as before; `cover_photo_id` is stored on
each recipe. On launch the app restores each recipe's assets from
`RecipeAssets/<recipeID>/manifest.json`.

## Compression & thumbnail lifecycle

* Photos are compressed once when imported or replaced. The original bytes are
  copied unchanged into `originals/`; only the optimized copy enters the package.
* On save, a photo is reused byte for byte when its stored asset still matches
  the recorded checksum and its original still matches `source_checksum`. It is
  recompressed only when it is new, replaced, its original changed, or its
  stored asset is missing/corrupt.
* Packages loaded on another Mac have no originals; their verified embedded
  bytes are always reused and never recompressed.
* A thumbnail is reused when its bytes verify, its compression configuration
  matches, and both `source_photo_id` and `source_checksum` still match the
  resolved cover photo. Changing the cover photo, its asset or the thumbnail
  configuration regenerates only the thumbnail.
* Adaptive JPEG quality is reduced only down to the configured minimum
  (0.65 for photos, 0.60 for thumbnails); if the size target still cannot be
  met, quality is preserved and the package is allowed to exceed 1 MB. The UI
  reports this with a notice.

## Validation and safety

* Archive limits: 64 MB archive, 512 entries, 32 MB per entry, 96 MB total
  uncompressed, compression-ratio limit, no multi-disk or Zip64 archives,
  no encrypted entries, only stored/deflate methods.
* Entry names are restricted to short relative ASCII paths; `..`, absolute
  paths, backslashes and hidden files are rejected before extraction. Archives
  are extracted into memory only, never by entry name.
* `manifest.json` is validated (format, schema version, recipe id, photo ids,
  safe paths, checksum format). Supported schema versions: 1. Newer versions
  fail with `unsupportedSchemaVersion(found:)`; missing optional fields and
  older recipe JSON (no `cover_photo_id` or `recipe_url`) are handled with safe
  defaults via `RecipePackageMigrator`. Non-http/https `recipe_url` values are
  ignored.
* Embedded assets are checksum-verified before use. Missing or corrupt photos
  are skipped with a warning; a valid cover fallback is chosen. A missing or
  corrupt thumbnail is regenerated from the cover photo only when a valid photo
  exists, otherwise the Library shows the placeholder.
* Saves build and validate the archive in memory, write it to a temporary file
  next to the destination and atomically replace the destination. Failures
  leave the existing package/destination untouched and clean up temporary files.

## UI integration

* **Save recipe** (⌘S): persists the recipe and writes `RecipePackages/<id>.frecipe`.
* **Export** (toolbar / File ▸ Export Recipe Package…, ⇧⌘E): writes a copy of
  the validated package to a user-selected destination via `NSSavePanel`.
* **Import** (toolbar) and **File ▸ Open…** (⌘O): load `.frecipe` packages
  (legacy recipe JSON still supported). Loading restores configuration, sample
  photos, thumbnail and cover into a fresh recipe id.
* **Editor preview**: the strip below the image shows the recipe's sample
  photos with a cover badge, **Set as cover**, **Add photo**, and a context menu.
  **Change photo** adds the first sample photo or replaces the selected one.
  JPEG, HEIC and PNG files are accepted. The image area uses the same carousel
  interaction as Recipe Library cards while keeping the existing preview design:
  with more than one image (embedded sample photos, or the three bundled samples
  when the recipe has no photos), the left/right image halves switch images with
  wrap-around, the hovered side shows a chevron, horizontal swipe moves one
  image, and centered clickable pagination dots show and jump to the current
  image. The thumbnail row stays in sync; a single embedded photo and a legacy
  single custom photo show no navigation controls.
* **Editor topbar title**: double-click the recipe name to rename it inline
  (Return or clicking away commits, Escape cancels). Renaming uses the existing
  recipe rename path, so it is undoable and marks the recipe unsaved.
* **Recipe Library** is the single home of the saved recipes (the former
  "My Recipes" screen and the bundled sample-recipe list were removed). Cards
  keep the 3-column × 2-row layout (six cards per page) and are dominated by a
  large 4:3 image container (card width minus padding, ~77% of the card height)
  with `aspectFill`, rounded corners and a placeholder when the recipe has no
  photos. Below the image are the name, a compact metadata line (film
  simulation · camera model · updated date) and **Open / Duplicate / Delete**.
  A star button sits immediately before each recipe name: clicking it toggles
  the recipe's persisted `isFavorite` flag without marking the recipe unsaved.
  Favorite recipes are listed first (preserving relative order within the
  favorite and non-favorite groups) before pagination is applied.
  Search and the film filter apply to the cards; when the filtered list needs
  more than six cards, `<` and `>` buttons with a `Page X of Y` indicator switch
  pages (changing the search/filter resets to page 1, deleting the last card of
  the last page falls back to the previous page). The panel header also has the
  `+ New recipe` action.
* **Recipe Library image carousel** (`RecipeCarousel`, `LibraryRecipeCard`):
  a card displays the recipe's embedded sample photos, ordered with the selected
  cover photo first and the remaining photos in their stored order (the first
  photo when no cover is set). With two or more photos:
  * the left and right halves of the image are click zones for previous / next
    photo with wrap-around (last → first, first → last);
  * the hovered side shows a subtle translucent chevron (never over the dots or
    the text below); horizontal swipe (trackpad click-drag / Magic Mouse) also
    moves one photo;
  * clickable pagination dots sit centered near the bottom of the image on a
    translucent capsule, highlighting the current photo; clicking a dot jumps
    directly to it;
  * navigation never opens the recipe and never touches package files,
    recompression or thumbnail regeneration.

  With one photo the image is shown without zones, arrows or dots; with no
  photos the existing placeholder is shown. Each card keeps its own current
  image index in local view state, reset to the cover when the card's photo set
  changes or the page is revisited. Images are decoded off the main thread from
  the optimized embedded copy (`photos/<id>.jpg`, never the full-resolution
  original) with ImageIO at 1024 px, served from `SamplePhotoThumbnailCache`
  (synchronous cache hits + hover prefetch of the neighbor, 64 MB / 300 items).
  The dedicated thumbnail (`thumbnail.jpg`) is shown as an instant low-res
  backdrop behind the cover photo while the optimized photo decodes.

The 4:3 thumbnail frame is a display container requirement: stored thumbnails
keep the source aspect ratio and are never cropped or upscaled, and the frame
uses `aspectFill` with rounded corners.
