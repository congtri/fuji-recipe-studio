# Fuji Recipe Studio

A native macOS SwiftUI app for editing Fujifilm film simulation recipes and writing them to camera custom slots.

> **Development status:** This app is still under development and may be unstable or contain bugs. Back up your camera settings before writing to the camera.

![](docs/recipe-editor.png)

## Requirements

- macOS 14 or later
- Xcode 16 or later (Swift 6)
- The **FUJIFILM X Series and GFX System Digital Camera Control SDK** (macOS), downloaded separately from Fujifilm

## Fujifilm SDK setup (required before building)

The Fujifilm SDK is proprietary and is governed by Fujifilm's End User License Agreement. It is **not committed to this repository** (`FujifilmSDK/` is in `.gitignore`). Every developer must download it directly from Fujifilm:

1. Open <https://www.fujifilm-x.com/vi-vn/camera-control-sdk/>.
2. Choose **For Individuals**, read and accept the End User License Agreement, and download the SDK zip.
3. Install the macOS runtime into this repository with:

   ```bash
   ./scripts/setup_fujifilm_sdk.sh
   ```

   The script opens the Fujifilm page, waits while you download the SDK, then finds the downloaded zip in `~/Downloads` (or you can pass the path explicitly):

   ```bash
   ./scripts/setup_fujifilm_sdk.sh ~/Downloads/SDK13410.zip
   ```

You can also extract the SDK manually and place its macOS runtime so the project ends up with:

```text
FujifilmSDK/
  REDISTRIBUTABLES/
    macOS/
      SDK_<version>/
        XAPI.bundle
        FTLPTP.dylib
        FTLPTPIP.dylib
        XSDK.DAT
        FF0000API.bundle ... FF0022API.bundle
```

Only `REDISTRIBUTABLES/macOS/SDK_<version>/` is needed for building; headers, manuals, other platforms, and samples can be omitted.

If you open the project in Xcode before installing the SDK, the **Fujifilm SDK** build phase stops the build with an error that includes the Fujifilm download URL and the setup command. When the SDK is present, that build phase copies the runtime files into the app's `Resources` folder automatically, so the app loads `XAPI.bundle` at runtime. The version folder name does not need to be changed in the Xcode project when Fujifilm releases a newer SDK.

## Build and run

Quickest way to build and open the app for testing:

```bash
./scripts/build_and_run.sh          # real camera transport (default)
./scripts/build_and_run.sh --stub   # demo transport, auto-connects X-T4
```

The script installs the SDK first if needed, builds with `xcodebuild`, closes any already-running app instance, refreshes the Dock/LaunchServices icon cache for the rebuilt app, and opens the newly built app. It builds into `~/Library/Developer/Xcode/DerivedData/FujiRecipeStudio-Build` (outside the repository; override with `FUJI_RECIPE_STUDIO_DERIVED_DATA`). Use `--release` for a Release build, `--verbose` for full `xcodebuild` output, or `--help` for options.

You can also open `FujiRecipeStudio.xcodeproj` in Xcode and run the `FujiRecipeStudio` scheme, or build from the command line:

```bash
xcodebuild build \
  -project FujiRecipeStudio.xcodeproj \
  -scheme FujiRecipeStudio \
  -destination 'platform=macOS'
```

Run tests:

```bash
xcodebuild test \
  -project FujiRecipeStudio.xcodeproj \
  -scheme FujiRecipeStudio \
  -destination 'platform=macOS' \
  -derivedDataPath /tmp/fuji-derived-data
```

> **Note:** If the repository lives inside `~/Documents`, `~/Desktop` or
> `~/Downloads`, a sandboxed app built into the repository (for example
> `build/DerivedData`) may trigger the macOS "access files in your Documents
> folder" prompt when it launches, which can block UI tests. Keep DerivedData
> (the built app, unit test host and UI test runner) outside those folders, for
> example with `-derivedDataPath /tmp/fuji-derived-data`. macOS also caches app
> icons per bundle path; if the Dock keeps showing an older icon after an icon
> change, re-register the bundle (`lsregister -f <app>`) and restart the Dock
> (`killall Dock`) — `scripts/build_and_run.sh` does this automatically.

## Recipe packages (`.frecipe`)

Each saved recipe is stored as a self-contained `.frecipe` ZIP package (recipe
configuration, embedded JPEG sample photos with metadata and SHA-256 checksums,
and a dedicated Recipe Library thumbnail). Export a portable copy from the
toolbar **Export** button or **File ▸ Export Recipe Package…** (⇧⌘E), and load
one with **Import** or **File ▸ Open…** (⌘O). Legacy recipe JSON files still
import. See [`docs/frecipe_package_format.md`](docs/frecipe_package_format.md)
for the package format, storage layout and asset lifecycle.

The app ships five default recipe packages in
`FujiRecipeStudio/Resources/DefaultRecipes/` (Classic Cuban Negative, CubanAce,
Nostalgic Negative, Summer Chrome and Vibrant Astia Soft). They are seeded
with their sample photos on first launch and can also be imported manually from
that folder. Regenerate them with `./scripts/generate_default_recipes.sh`.

Default recipe credits:

- **Nostalgic Negative for the rest of us** — Joe D'Agostino, [josephdagostinophotography.com](https://www.josephdagostinophotography.com)
- **Classic Cuban Negative, CubanAce, Summer Chrome and Vibrant Astia Soft** — Osan Bilgi, [osan-bilgi.com](https://www.osan-bilgi.com)

Thank you to Joe D'Agostino and Osan Bilgi for sharing these recipes and sample photos.

## Demo stub transport

No camera is required. To run with the in-memory demo transport instead of probing USB for a real camera, set `FUJI_RECIPE_STUDIO_TRANSPORT=stub` in the scheme's environment variables. UI tests use this automatically.

## License

This project's source code is licensed under the [MIT License](LICENSE).

The proprietary FUJIFILM X Series and GFX System Digital Camera Control SDK is
not part of this repository and is not covered by the MIT License. Its use is
governed by Fujifilm's End User License Agreement.

## Project files

- `FujiRecipeStudio/` — app source, features, services, and resources
- `Config/` — entitlements and C bridging header
- `FujiRecipeStudioTests/`, `FujiRecipeStudioUITests/` — unit and UI tests
- `docs/` — design and implementation specifications
- `scripts/` — SDK setup/build helpers and asset/project generators
- `scripts/generate_xcodeproj.py` — regenerates `FujiRecipeStudio.xcodeproj` if needed
