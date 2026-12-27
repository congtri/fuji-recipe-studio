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
  `cover_photo_id`. `cover_photo_id` references an embedded photo; when it is
  absent or `null`, the first sample photo is the cover, and a recipe without
  sample photos stores `null`.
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
  older recipe JSON (no `cover_photo_id`) are handled with safe defaults via
  `RecipePackageMigrator`.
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
  JPEG, HEIC and PNG files are accepted.
* **My Recipes** rows show the 4:3 rounded thumbnail (`aspectFill`) loaded
  asynchronously from cache; a placeholder is shown when no thumbnail exists.
  **Recipe Library** cards show the matching saved recipe's thumbnail when the
  sample recipe has been added to My Recipes, otherwise a placeholder.

The 4:3 thumbnail frame is a display container requirement: stored thumbnails
keep the source aspect ratio and are never cropped or upscaled, and the frame
uses `aspectFill` with rounded corners.
