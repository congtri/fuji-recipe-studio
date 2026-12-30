# Fuji Recipe Importer — Fuji Recipe Studio Edition

Standalone macOS/Python importer that creates one native `.frecipe` package per publicly accessible FUJI X WEEKLY recipe.

## Important compatibility note

The output schema follows the app's `Recipe` model and writes `manifest.json`, `recipe.json`, `thumbnail.jpg` (when sample photos exist), and `photos/sample_NN.jpg` using package schema version 1. In addition to the original recipe fields, `recipe.json` includes the optional canonical `recipe_url` captured from the article's canonical link/`og:url`/redirect target. The canonical source URL is never generated from the recipe name.

## Quick start: open the window

From the project folder, run:

```bash
./launch_ui.sh
```

The first run sets up a private `.venv` and installs the importer (about a minute); later runs open the window straight away. You need Python 3.10 or newer with Tk support. If the script reports that Tkinter is missing, install it as the script suggests (for example `brew install python-tk` on macOS).

If the script is not executable after copying the folder, run `chmod +x launch_ui.sh` once.

## Install

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
pip install -e .
```

## Discover first

```bash
fuji-recipe-importer --dry-run
```

## Run tests

```bash
pip install -e ".[dev]"
PYTHONPATH=src pytest
```

The suite includes gzip-compressed real FUJI X WEEKLY article fixtures covering
modern `br`-separated blocks, legacy parenthetical values, unsupported film
simulations, and multi-recipe pages, plus mocked end-to-end downloads/exports.

## Build `.frecipe` packages

```bash
fuji-recipe-importer --download-images
```

For a small test:

```bash
fuji-recipe-importer --categories x-trans-v --max-recipes 5 --download-images --max-photos 3
```

Without `--download-images`, packages are created without photos and without `thumbnail.jpg`, as permitted by the app format. With images enabled, JPEG assets are EXIF-oriented, downscaled to max 1920 px, optimized from quality 0.85 down to 0.65, and embedded. A dedicated thumbnail is generated from the first sample photo, max 640x480 without cropping/upscaling.

## Output

```text
output/
├── recipes/
│   ├── Grizzly Ride.frecipe
│   └── ...
├── imported.json
├── failed.json
└── discovered_urls.json   # after --dry-run
```

Each package contains the app's `recipe.json` keys: `cameraModel`, `cover_photo_id`, `createdAt`, `filmSimulation`, `id`, `isFavorite`, `name`, `parameters`, `previewMode`, `updatedAt`, `additionalSetting` (when ISO or exposure compensation was captured), and `recipe_url` (when a valid source URL was captured). Each package file is named after the article title (for example `Fujifilm-X-E4-X-Trans-IV-Film-Simulation-Recipe-Grizzly-Ride.frecipe`). Inside the package, `name` is the recipe name alone (`Grizzly Ride`).

ISO and exposure compensation are kept as the source text, exactly as written, inside `additionalSetting` in `recipe.json`: `isoSetting` (for example `Auto, up to ISO 6400`) and `exposureCompensation` (for example `+1/3 to +2/3 (typically)`). They are settings the photographer applies manually on the camera (dial or menu); the app's parameter list does not send them, so they sit beside `parameters` rather than inside it and are shown in the Recipe Editor's Additional settings section. They are also listed in `imported.json` under `shooting_settings`. Neither produces a warning. Older packages with top-level `isoSetting` / `exposureCompensation` fields are still decoded by the app.

White balance written as `xx/yy` is resolved in order: `xx` if the camera supports it, then `yy` if the camera supports it, otherwise `Auto` (with a `white_balance_fallback` warning).

Values are normalized to the exact camera models, film simulations, white balances, dynamic ranges, enum values and numeric ranges/step increments used by the Swift app. Conversions support source variants such as `Provia/STD`, `Velvia`, `Classic Negative`, `DR-Auto`, half-step Highlight/Shadow values with parenthetical descriptors, grain tuples (`Weak, Small`), Kelvin and Red/Blue white-balance shifts, `Toning: WC +1, MG 0`, and legacy camera models approximated to the closest supported generation with a warning.

Website parsing (`parser.py`) only extracts raw labels/values and metadata; schema normalization lives in `schema.py` / `normalization.py`. Unsupported or unmapped settings are never silently dropped: they are recorded under `unmapped_settings` and `warnings` (with stable warning codes) in `imported.json` and in the log output. Unsupported film simulations (for example `Forte Chrome`) use a documented fallback in `filmSimulation` while preserving `source_film_simulation` plus an `unsupported_film_simulation` warning. Import failures are recorded in `failed.json` with a `category` distinguishing `fetch`, `parse`, `normalization`, `validation` and `export`, plus the recipe name and URL when available.

The manifest contains `format=frecipe`, `schema_version=1`, `application_version`, `recipe_id`, photo metadata and optional thumbnail metadata. SHA-256 checksums use the `sha256:<hex>` form. JSON entries are deflated; JPEG entries are stored. ZIP entries use fixed timestamps for deterministic packaging of unchanged content.

## Caveats

- Website markup and archive URLs can change; discovery and extraction are best-effort.
- Sensor generation is not the same as a camera model. Known legacy cameras are mapped to the closest supported generation/model with a `camera_model_approximated` warning; if only a sensor generation is available the representative model is used and logged as `camera_model_inferred`; if neither is identified the fallback is logged as `camera_model_fallback`.
- Film simulation and parameter extraction may be incomplete. Review `parameter_count`, `warning_count`, `warning_details` and `unmapped_settings` in `imported.json` and inspect each recipe before using it. The importer logs every warning with the recipe name and URL.
- Articles containing multiple recipe blocks currently normalize and export the first block and emit `multiple_recipes_detected`; the other blocks can be exported separately if needed.
- Unsupported film simulations fall back to `PROVIA / Standard` in `filmSimulation` because the app's model only decodes supported simulations; the original value is preserved in `source_film_simulation` and the warning record.
- The parser recognizes common label variations and separator/whitespace differences; additional site wording can be added centrally in `schema.py` without per-article patches.
- Only public pages/images are requested. No login, paywall bypass, or Patron-only extraction.
- Keep source attribution and URLs; obtain permission before redistributing recipe text or images.
