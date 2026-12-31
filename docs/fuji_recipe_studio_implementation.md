# Fuji Recipe Studio — macOS Implementation Specification

Version: 1.0 (based on mockup `fuji_recipe_studio_mockup_combobox.html`)
Platform: macOS 14 (Sonoma) or later
Language: Swift 5.10 or later, SwiftUI, with AppKit where needed
Companion document: `fuji_recipe_studio_design.md` (visual design, layout, components)

This document defines architecture, data model, behavior rules, persistence, and the camera transport boundary. It is the authoritative source for behavior. Visual details are in the design document. Where the mockup and this document differ, this document wins, and the difference should be recorded in section 14.

Status: concept. The camera transport is defined as an interface and implemented as a stub. No real camera communication is part of version 1.0.

---

## 1. Goals and scope

### 1.1 Goals
- Edit Fujifilm film simulation recipes with immediate feedback.
- Store and organize recipes locally.
- Write recipes to custom slots C1–C7 once a real transport is provided.
- Show only settings supported by the selected camera model.

### 1.2 In scope for version 1.0
- All six screens: Recipe Editor, My Recipes, Camera Transfer, Recipe Library, Camera Profiles, Settings.
- Local persistence of recipes, slots, profiles, and settings.
- Support rules for four camera generations (section 6).
- Camera transport protocol and a stub implementation.
- Localization in English and Vietnamese.
- Menu commands and keyboard shortcuts.

### 1.3 Out of scope for version 1.0
- Real camera communication, USB, or SDK integration.
- Pixel-accurate rendering of Fujifilm film simulations. Preview uses an approximation (section 9).
- Cloud sync, accounts, sharing.
- iOS, iPadOS.
- Camera models older than the generations in section 6.1.

---

## 2. Project setup

- Xcode 16 or later. Target: macOS 14.0.
- Single app target `FujiRecipeStudio`, plus a unit test target `FujiRecipeStudioTests` and a UI test target `FujiRecipeStudioUITests`.
- Swift language mode 6 if the toolchain allows; otherwise Swift 5 with strict concurrency warnings enabled.
- Frameworks: SwiftUI, AppKit (for the WB pad and table if needed), Observation (`@Observable`), Foundation, CoreImage (preview approximation), Combine not required.
- Persistence: JSON files in Application Support (section 10). SwiftData is acceptable but not required.
- Entitlements: App Sandbox on. Hardened Runtime on. The USB entitlement is not added in version 1.0. Add `com.apple.security.device.usb` only when real transport is implemented.
- Bundle identifier: placeholder `com.example.FujiRecipeStudio`, to be set by the owner.
- Swift package dependencies: none. Do not add third-party packages in version 1.0.
- External SDK dependency: the FUJIFILM X Series and GFX System Digital Camera Control SDK (macOS) is required to build and run the live camera transport. It is proprietary, governed by Fujifilm's End User License Agreement, and is not committed to this repository (`FujifilmSDK/` is git-ignored). Developers download it from `https://www.fujifilm-x.com/vi-vn/camera-control-sdk/` and run `scripts/setup_fujifilm_sdk.sh` (see `README.md`). The app loads `XAPI.bundle` at runtime instead of linking Fujifilm binaries at compile time. The Xcode build phase "Fujifilm SDK" runs `scripts/fujifilm_sdk_build.sh`: it stops the build with download/setup instructions when the runtime is missing, and otherwise copies `FujifilmSDK/REDISTRIBUTABLES/macOS/SDK_<version>/` (XAPI.bundle, FF*API.bundle, FTLPTP*.dylib, XSDK.DAT) into the app's Resources folder. The SDK version directory is discovered at build time and is not hardcoded in the Xcode project.

### 2.1 Folder layout

```
FujiRecipeStudio/
  App/
    FujiRecipeStudioApp.swift
    AppCommands.swift
    AppState.swift
  Domain/
    Recipe.swift
    RecipeParameters.swift
    ParameterSpec.swift          // ranges, steps, defaults, support rules
    CameraModel.swift
    CameraSlot.swift
    CameraProfile.swift
    LibraryItem.swift
    AppSettings.swift
    SupportRules.swift
  Services/
    RecipeStore.swift            // persistence
    SettingsStore.swift
    CameraTransport.swift        // protocol
    StubCameraTransport.swift
    PreviewRenderer.swift        // approximation
  Features/
    Editor/
      RecipeEditorView.swift
      PreviewCard.swift
      WBShiftPad.swift
      ParameterSliderView.swift
      ParameterPickerView.swift
      TooltipModifier.swift
    MyRecipes/
    CameraTransfer/
    Library/
    Profiles/
    Settings/
  Shared/
    ToolbarView.swift
    SidebarView.swift
    PanelView.swift
    StatusPill.swift
    NotSupportedBadge.swift
  Resources/
    Assets.xcassets
    Localizable.xcstrings
    SampleImages/
```

---

## 3. Architecture

### 3.1 Pattern
- Model layer: pure Swift value types (`struct`, `enum`). No UI imports.
- State layer: one `@Observable` `AppState` object owned by the app, injected with `.environment`. It holds the selected screen, the current recipe, the camera model, slots, profiles, library, and settings.
- Services: `RecipeStore`, `SettingsStore`, `CameraTransport`, `PreviewRenderer`. Each is a protocol or final class with no UI dependency.
- Views read from `AppState` and call intent methods on it. Views do not mutate models directly.

### 3.2 Main types

```swift
@Observable final class AppState {
    var screen: AppScreen = .editor
    var currentRecipe: Recipe              // the recipe open in the editor
    var isDirty: Bool = false              // "Unsaved changes"
    var cameraModel: CameraModel = .xt4    // selected in editor header
    var recipes: [Recipe] = []             // My Recipes
    var slots: [CameraSlot] = CameraSlot.defaults
    var selectedSlotIndex: Int = 3         // 0-based; C4
    var profiles: [CameraProfile] = []
    var library: [LibraryItem] = []
    var settings: AppSettings = .default
    var transferStatus: String?

    func setParameter(_ key: ParameterKey, to value: ParameterValue)
    func save()
    func revert()
    func open(_ recipe: Recipe)
    func duplicate(_ recipe: Recipe)
    func delete(_ recipe: Recipe)
    func addFromLibrary(_ item: LibraryItem)
    func writeToSlot(_ index: Int) async throws
}

enum AppScreen: String, CaseIterable {
    case editor, recipes, transfer, library, profiles, settings
}
```

### 3.3 Threading
- All state mutation on the main actor (`@MainActor` on `AppState` and views).
- Persistence and camera transport run off the main actor. Results return to the main actor before updating state.
- Preview rendering runs off the main actor and is throttled to at most one render every 50 ms while a slider is dragged; the final value always renders.

---

## 4. Domain model

### 4.1 CameraModel and generations

```swift
enum CameraGeneration: Int, Comparable, CaseIterable {
    case gen2 = 0   // X-T1 (X-Trans II)
    case gen3 = 1   // X-T2, X-T3, X-T30, X-Pro2 (X-Trans III group)
    case gen4 = 2   // X-T4, X-Pro3, X-E4, X-T30 II, X-S10, X100V
    case gen5 = 3   // X-T5, X-H2, X-H2S, X-T30 III, X100VI
    case gen6 = 4   // X-T6
}

enum CameraModel: String, CaseIterable, Identifiable {
    case xt1                                     // gen2
    case xt2, xt3, xt30, xpro2                   // gen3
    case xt4, xpro3, xe4, xt30ii, xs10, x100v    // gen4
    case xt5, xh2, xh2s, xt30iii, x100vi         // gen5
    case xt6                                     // gen6

    var generation: CameraGeneration
    var displayName: String          // e.g. "X-T4"
    var groupName: String            // e.g. "Gen 4 (X-Trans IV)"
    var familyName: String           // e.g. "X-T4 / X-Pro3 / X-E4 / X-T30 II / X-S10 / X100V"
}
```

The editor's model menu lists generations, not individual models. Store the selected generation for editing, and a specific model for connection status and profiles. Default: `xt4`. Raw generation values are stable: `gen2 = 0` (X-T1), `gen3 = 1`, `gen4 = 2`, `gen5 = 3`, `gen6 = 4`. X-T1 uses `gen2` (core controls only); X-T2 shares the `gen3` feature set with X-T3/X-T30/X-Pro2. Additional SDK-listed models (X-S20, X-M5, GFX 50/100 series) are mapped to their nearest existing generation.

Note: the mockup dropdown lists generation groups with a representative model name. The implementation must keep the group label text exactly as in section 6.1 of the companion spec.

### 4.2 Recipe

```swift
struct Recipe: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var filmSimulation: FilmSimulation
    var parameters: RecipeParameters
    var createdAt: Date
    var updatedAt: Date
    var isFavorite: Bool = false   // starred in Recipe Library; favorites are listed first
    var recipeURL: URL? = nil      // optional canonical source article link
    var additionalSetting: AdditionalSetting = AdditionalSetting()
}

struct AdditionalSetting: Codable, Equatable {
    var isoSetting: String = ""           // source text, e.g. "Auto, up to ISO 6400"
    var exposureCompensation: String = "" // source text, e.g. "+1/3 to +2/3 (typically)"
}
```

`additionalSetting` holds informational settings the photographer sets
manually on the camera (dial or menu): ISO and exposure compensation. The
Recipe Editor shows them in an **Additional settings** section with a note
that they are set manually on the camera and the Dynamic Range ISO comment.
Double-clicking a value edits it inline and marks the recipe as unsaved.
They are not parameters, are not part of the transfer plan and are never
written to the camera. Older recipes
without the object decode with empty values; top-level `isoSetting` and
`exposureCompensation` fields from older importer output are accepted as a
fallback.

### 4.3 RecipeParameters

Every parameter is a stored value. Values are kept even when the current model does not support them, so switching models never loses data. Values that are not supported are excluded when writing to a camera (section 7.4).

```swift
struct RecipeParameters: Codable, Equatable {
    var whiteBalance: WhiteBalance = .auto
    var wbShiftR: Int = 0                     // -9...9
    var wbShiftB: Int = 0                     // -9...9
    var dynamicRange: DynamicRange = .auto
    var dRangePriority: DRangePriority = .off
    var areaOptimalDRange: OnOff = .off
    var highlight: Double = 0                 // -2...4, step 0.5
    var shadow: Double = 0                    // -2...4, step 0.5
    var color: Int = 0                        // -4...4
    var sharpness: Int = 0                    // -4...4
    var clarity: Int = 0                      // -5...5
    var highISONR: Int = 0                    // -4...4
    var monochromaticWC: Int = 0              // -9...9
    var monochromaticMG: Int = 0              // -9...9
    var colorChromeEffect: Strength = .off
    var colorChromeFXBlue: Strength = .off
    var grainRoughness: Strength = .off
    var grainSize: GrainSize = .small
    var smoothSkin: Strength = .off
}
```

Enums:

```swift
enum FilmSimulation: String, Codable, CaseIterable {
    case classicChrome = "Classic Chrome"
    case provia = "PROVIA / Standard"
    case velvia = "Velvia / Vivid"
    case astia = "ASTIA / Soft"
    case proNegHi = "PRO Neg. Hi"
    case proNegStd = "PRO Neg. Std"
    case classicNeg = "Classic Neg."
    case nostalgicNeg = "Nostalgic Neg."
    case realaAce = "REALA ACE"
    case eternaCinema = "ETERNA / Cinema"
    case eternaBleachBypass = "ETERNA Bleach Bypass"
    case acros = "ACROS"
    case monochrome = "MONOCHROME"
}

enum WhiteBalance: String, Codable, CaseIterable {
    case daylight = "Daylight", auto = "Auto", autoAmbiancePriority = "Auto Ambiance Priority",
         autoWhitePriority = "Auto White Priority", shade = "Shade",
         fluorescent1 = "Fluorescent 1", fluorescent2 = "Fluorescent 2", fluorescent3 = "Fluorescent 3",
         incandescent = "Incandescent", underwater = "Underwater"
}

enum DynamicRange: String, Codable, CaseIterable { case auto = "Auto", dr100 = "DR100", dr200 = "DR200", dr400 = "DR400" }
enum DRangePriority: String, Codable, CaseIterable { case off = "Off", auto = "Auto", weak = "Weak", strong = "Strong" }
enum OnOff: String, Codable, CaseIterable { case on = "On", off = "Off" }
enum Strength: String, Codable, CaseIterable { case off = "Off", weak = "Weak", strong = "Strong" }
enum GrainSize: String, Codable, CaseIterable { case small = "Small", large = "Large" }
```

Enum raw values are the display strings. Do not localize them; they are camera-facing names.

### 4.4 CameraSlot

```swift
struct CameraSlot: Codable, Equatable {
    var index: Int            // 0...6 for C1...C7
    var recipe: SlotRecipe?   // nil = empty
}

struct SlotRecipe: Codable, Equatable {
    var name: String
    var filmSimulation: FilmSimulation
    var writtenAt: Date
    var parameters: RecipeParameters   // snapshot at write time
}
```

Default slots for first run (seeded from the first three default recipes; the user can clear them):

| Slot | Name | Film simulation |
|---|---|---|
| C1 | Classic Cuban Negative | Classic Neg. |
| C2 | CubanAce | REALA ACE |
| C3 | Nostalgic Negative | Classic Chrome |
| C4–C7 | empty | — |

Seed data should be marked as demo in the data file so it can be removed.

### 4.4.1 Default recipes

The first launch seeds five default recipes whose configurations are defined in
`Domain/SeedData.swift` and whose embedded sample photos and library thumbnails
come from the bundled `.frecipe` packages in `Resources/DefaultRecipes/`:

| Recipe | Film simulation | Camera model | Photos |
|---|---|---|---|
| Classic Cuban Negative | Classic Neg. | X-T4 | 6 |
| CubanAce | REALA ACE | X-T5 | 6 |
| Nostalgic Negative | Classic Chrome | X-Pro3 | 8 |
| Summer Chrome | Classic Chrome | X-T4 | 6 |
| Vibrant Astia Soft | ASTIA / Soft | X-T4 | 6 |

`DefaultRecipeSeeder` installs each package into managed storage
(`RecipeAssets/<recipeID>/`) when the matching default recipe id has no assets
yet, so later launches, edits, deletions and imported copies are left alone.
Existing installs that still contain only the legacy placeholder demo recipes
(`Coastal Walk`, `Everyday Nostalgia`, …) are upgraded once: those legacy demo
entries and their untouched C1–C3 slots are replaced by the bundled default
recipes while user-created recipes are preserved. The same `.frecipe` files can
also be imported manually through **Import** or **File ▸ Open…**.

### 4.5 CameraProfile

```swift
struct CameraProfile: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var model: CameraModel
    var firmwareVersion: String   // free text; may be empty
    var isDefault: Bool
}
```

Rules:
- Exactly one profile has `isDefault == true` when any profile exists.
- The last remaining profile cannot be deleted.
- Setting a profile as default clears the flag on all others.

Demo seed: "X-T4 · Default" (X-T4, default), "X-T5 · Studio" (X-T5), "X-T3 · Travel" (X-T3). Use these English names; the mockup Vietnamese names are not used in the English build.

### 4.6 LibraryItem

```swift
struct LibraryItem: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var filmSimulation: FilmSimulation
    var compatibleModels: [CameraModel]
    var parameters: RecipeParameters  // sample values
}
```

The library is read-only in version 1.0. Adding an item creates a new `Recipe` with a fresh `id` and copies `name`, `filmSimulation`, `parameters`. Adding the same library item twice is prevented by comparing `name` against existing recipes (see the design document, section 5.4).

### 4.7 AppSettings

```swift
struct AppSettings: Codable, Equatable {
    var language: AppLanguage = .system          // .system, .english, .vietnamese
    var showTooltips: Bool = true
    var saveOnLeaveEditor: Bool = false
    var defaultGeneration: CameraGeneration = .gen4
    var confirmOverwriteSlot: Bool = true
    var autoSelectProfileOnConnect: Bool = true
    var previewQuality: PreviewQuality = .fast   // .fast, .accurate
    var showGrainInPreview: Bool = true
    static let `default` = AppSettings()
}
```

---

## 5. Parameter specification

This table drives sliders, pickers, validation, and writing to the camera. Put it in `ParameterSpec.swift` as data, not as scattered literals.

| Key | Label (English) | Control | Range or options | Default | Supported from generation | Notes |
|---|---|---|---|---|---|---|
| `filmSimulation` | Film Simulation | Picker | FilmSimulation cases, subject to generation (section 5.1) | PROVIA / Standard | per option | |
| `whiteBalance` | White Balance | Picker | WhiteBalance cases; auto-priority variants from gen5 | Auto | per option | |
| `wbShift` | WB Shift (R / B) | 2D pad | R and B each −9…9, integers; one grid step = 5% of the pad | R 0, B 0 | gen2+ | Section 8; 19 × 19 = 361 dot grid at `(50 + r × 5%, 50 − b × 5%)` |
| `dynamicRange` | Dynamic Range | Picker | Auto, DR100, DR200, DR400 | Auto | gen2+ | ISO note, section 6.4 |
| `dRangePriority` | D-Range Priority | Picker | Off, Auto, Weak, Strong | Off | gen3–gen5 | Hidden on gen6 |
| `areaOptimalDRange` | Area Optimal D Range | Picker | On, Off | Off | gen6+ | Replaces D-Range Priority |
| `highlight` | Highlight | Slider | −2…4, step 0.5 | 0 | gen2+ | Paired with Shadow |
| `shadow` | Shadow | Slider | −2…4, step 0.5 | 0 | gen2+ | Paired with Highlight |
| `color` | Color | Slider | −4…4, step 1 | 0 | gen2+ | |
| `sharpness` | Sharpness | Slider | −4…4, step 1 | 0 | gen2+ | |
| `clarity` | Clarity | Slider | −5…5, step 1 | 0 | gen4+ | |
| `highISONR` | High ISO NR | Slider | −4…4, step 1 | 0 | gen2+ | |
| `monochromaticWC` | WC (Warm–Cool) | Slider | −9…9, step 1 | 0 | gen3+ | Only when film is ACROS or MONOCHROME |
| `monochromaticMG` | MG (Green–Magenta) | Slider | −9…9, step 1 | 0 | gen3+ | Only when film is ACROS or MONOCHROME |
| `colorChromeEffect` | Color Chrome Effect | Picker | Off, Weak, Strong | Off | gen3+ | |
| `colorChromeFXBlue` | Color Chrome FX Blue | Picker | Off, Weak, Strong | Off | gen4+ | |
| `grainRoughness` | Grain Effect | Picker | Off, Weak, Strong | Off | gen3+ | Roughness |
| `grainSize` | Grain Size | Picker | Small, Large | Small | gen4+ | |
| `smoothSkin` | Smooth Skin Effect | Picker | Off, Weak, Strong | Off | gen5+ | |

Use one enum `ParameterKey` for all keys. Each key maps to its `ParameterSpec` (label, control kind, range, step, default, minimum generation, tooltip).

### 5.1 Film simulation availability

| Film simulation | Supported from generation |
|---|---|
| PROVIA / Standard, Velvia / Vivid, ASTIA / Soft, Classic Chrome, PRO Neg. Hi, PRO Neg. Std, MONOCHROME | gen2 (X-T1 and newer) |
| Classic Neg., ACROS | gen3 (X-T2 and newer) |
| ETERNA / Cinema, ETERNA Bleach Bypass | gen4+ |
| Nostalgic Neg., REALA ACE | gen5+ |

Classic Chrome on the X-T1 assumes firmware 3.00 or later. Unsupported options are removed from the picker, not disabled.

### 5.2 White balance availability

| Option | Supported from generation |
|---|---|
| Daylight, Auto, Shade, Fluorescent 1–3, Incandescent, Underwater | gen2+ |
| Auto Ambiance Priority, Auto White Priority | gen5+ |

If the selected white balance becomes unsupported after a model change, set it to `.daylight`.

---

## 6. Camera support rules

### 6.1 Generation mapping
Use `CameraGeneration` to decide support. The mapping of models to generation is in section 4.1.

Supported models are those listed in section 4.1, including X-T1 (`gen2`) and X-T2 (`gen3`). Not covered: models not listed there (for example X-T20, X-T10, X-Pro1). Do not guess support for unlisted models; the app must report an unsupported camera instead of showing a default set.

### 6.2 Support evaluation
```swift
func isSupported(_ key: ParameterKey, on generation: CameraGeneration) -> Bool {
    generation >= ParameterSpec[key].minimumGeneration
}
```

Rules:
- A control whose key is not supported is rendered dimmed with a "Not supported" badge. Its value is not editable.
- Picker options that are not supported are removed from the list.
- If the current picker value is no longer supported, set it to the spec default.
- Highlight and Shadow are supported on all generations. Their explanatory tooltip changes by generation (section 9.2).
- Monochromatic WC and MG are shown only when film simulation is `.acros` or `.monochrome`, and only when the parameter is supported. Their minimum generation is gen3.

### 6.3 Feature table (for Camera Profiles)

Supported and unsupported lists on the profile screen are generated from the same spec, so they stay consistent. Do not hard-code a separate list.

### 6.4 ISO note
DR200 and DR400 need an ISO setting at least one or two stops above the camera's base ISO. Version 1.0 shows this as explanatory text only. The app does not read or set ISO.

### 6.5 Known uncertainty
The generation boundaries in section 5 come from public sources and have not been checked against Fujifilm's official specifications for every model. Before release, verify each row in section 5 and each model in section 4.1 against official documentation, and record the outcome in section 14.

---

## 7. Camera transport

### 7.1 Protocol

```swift
protocol CameraTransport: Sendable {
    var connectionState: AsyncStream<CameraConnectionState> { get }
    func connect() async throws
    func disconnect() async
    func readSlots() async throws -> [CameraSlot]
    func write(_ recipe: SlotRecipe, to index: Int, model: CameraModel) async throws
}

enum CameraConnectionState: Equatable {
    case notConnected
    case connecting
    case connected(model: CameraModel)
    case failed(message: String)
}

enum CameraTransportError: Error, Equatable {
    case notConnected
    case slotOutOfRange(Int)
    case unsupportedParameter(ParameterKey)
    case writeFailed(String)
}
```

### 7.2 Stub implementation
`StubCameraTransport` implements the protocol in memory:
- `connect()` moves to `.connected(model: .xt4)` after 300 ms.
- `write` stores the recipe in an in-memory array and succeeds. It never throws except for out-of-range indexes.
- `readSlots` returns the stub's in-memory slots.

The UI uses only this protocol. Swapping in a real implementation must not change any view code.

### 7.3 Connection pill
- Connected: "{model} Connected" with a green dot.
- Connecting: "Connecting…" with a secondary dot.
- Not connected: "Not connected" with a grey dot.
- Failed: "Connection failed" with a red dot, and a tooltip with the error message.

In version 1.0 the stub connects automatically at launch. The status text then reads "X-T4 Connected", matching the mockup. The camera model shown in the pill comes from the transport, not from the editor's model menu. If the user changes the editor's model menu, the pill does not change.

### 7.4 Writing a recipe
Before writing:
1. Build the list of parameters to write from `currentRecipe.parameters`.
2. Drop every key that is not supported by the selected model.
3. Drop Monochromatic WC and MG unless film is ACROS or MONOCHROME.
4. Validate each remaining value against its spec range. Throw on invalid values.
5. Record the skipped keys so the UI can list them (section 9.3).

If `settings.confirmOverwriteSlot` is on and the target slot holds a recipe, show a confirmation sheet first.

After a successful write:
- Update `slots[index]` with a `SlotRecipe` snapshot.
- Set `transferStatus` to `Wrote "<name>" (<n> settings) to C<index+1>.`
- Do not change `isDirty`.

If the write fails, keep the slot unchanged and set `transferStatus` to the error message in red.

---

## 8. WB Shift pad behavior

### 8.1 Coordinate model
R and B are integers from −9 to +9 on each axis. Each step is 5% of the pad width or height. Value k sits at offset `50 + k × 5%` from the left (for R) and `50 − k × 5%` from the top (for B). The grid therefore has 19 × 19 = 361 dots, not 11 × 11.

Let `x` and `y` be the pointer position as a fraction (0…1) of the pad width and height, with `y` increasing downward. Map any pointer position to the nearest grid dot with:

```swift
let r = clamp(Int(((x - 0.5) / 0.05).rounded()), -9, 9)
let b = clamp(Int(((0.5 - y) / 0.05).rounded()), -9, 9)
```

The dot at `(r, b)` is the selected dot. Clicking or dragging anywhere inside the pad selects the nearest dot; there are no dead zones.

Position of the dot and selection-square centre from values:

```swift
let centreX = 0.5 + Double(r) * 0.05   // fraction of width
let centreY = 0.5 - Double(b) * 0.05   // fraction of height
```

### 8.2 Readout
Format: `R: +3   B: −4`. Use the ASCII hyphen-minus for negative numbers in the readout, and a plus sign for positive values. Separate R and B with three spaces. Mockup used an ideographic space (U+3000); the native build uses three regular spaces for consistency with system fonts. The readout stays beside the WB Shift title.

### 8.3 Selection square and rendering
- The pad is laid out inside a stage that is `padSize + 44 pt` on each side, with the pad inset 22 pt on every side. Pad side length: `min(220 pt, 22% of window height)`; it stays square at all window sizes.
- Static layer: pad frame with background `#171B21`, 1 pt `wb.frameBorder` border, 5 pt corner radius; the four mockup corner radial gradients (teal top-left, magenta top-right, green bottom-left, orange bottom-right), each fading to transparent at about 52% of the diagonal; all 361 dots (3 × 3 pt white squares); two 1 pt white axis lines at about 70% opacity through the centre.
- The static layer is drawn with a `Canvas` or `NSView` once when the pad size changes. Only the selection square moves on value changes.
- Selection square: exactly one grid step wide (5% of pad size), centred on the selected dot, so it surrounds that dot. Stroke: 1 pt white with a 1 pt dark outer shadow at about 55% black so it stays visible on bright gradient areas. Fill: none; the dot stays visible inside.
- Animation: animate the selection-square position only when Reduce Motion is off. Keep it under 120 ms (e.g. ease-out 0.11 s).
- Labels `B` (top), `Y` (bottom), `C` (left), `R` (right) sit outside the pad frame in the 22 pt stage margin. They are never drawn inside the pad. Style: 10 pt, weight heavy (800), colour `#606976`; top/bottom labels centred on the pad's vertical centre line, left/right labels centred on its horizontal centre line.

### 8.4 Input
- Pointer: a drag starts on pointer down and selects the nearest dot immediately; each move updates the values; release ends the drag. `DragGesture(minimumDistance: 0)` with pointer coordinates clamped to 0…1 before mapping.
- Keyboard, when the pad has focus: arrow keys change the selected value by 1 step; Shift + arrow changes it by 3 steps. Values clamp at −9 and +9.
- Focus ring: a 2 pt white ring adjacent to the pad with a 2 pt accent (`#C65B3E`) outer ring.

### 8.5 Accessibility
- The pad is exposed as an adjustable control (two adjustable axes, one for R and one for B).
- VoiceOver announces the R and B values (signed integer text) and exposes increment and decrement actions for each axis.
- The visual axis labels B / Y / C / R are decorative and hidden from accessibility; the pad's accessible labels come from the parameter names and values.

### 8.6 Side notes
Beside the pad, a column of plain-text notes in 10 pt secondary:
- "Blue ↔ Yellow on the vertical axis"
- "Cyan ↔ Red on the horizontal axis"
- "Click any point in the pad, or use the arrow keys."
- "Increase R: warmer, pinker · Increase B: cooler, bluer"

### 8.7 Writing WB shift to the camera
Write `wbShiftR` and `wbShiftB` as two separate values. Support is gen 1 for all models.

---

## 9. Editor behavior

### 9.1 Layout
See the design document, sections 2.2, 3.3, 5 and 5.1. No screen scrolls.

**Shared spacing token.** Define `Spacing.area` once and use the same value on every screen:

```swift
let area = windowWidth >= 1440 ? 10.0 : 8.0   // Spacing.area, in pt
```

- The value depends only on window width (10 pt at ≥1440 pt, 8 pt below 1440 pt), never on the open screen.
- Used as the **outer padding** of the content area on all four sides (replacing the old compact/normal 14/18 pt values).
- Used as the **gap between panels** in both directions on every screen: editor columns and preview/WB Shift stack, Camera Transfer panels, Camera Profiles list/detail panels, the four Settings panels, and Recipe Library cards.
- Used as the **sidebar top, bottom and left padding** (top/bottom/left; the trailing side uses the same value for symmetry), replacing the old vertical padding.
- Used as the **toolbar horizontal padding**: the 52 pt toolbar spans the content column to the right of the full-height sidebar; the first toolbar item starts `Spacing.area` from the toolbar's left edge and the last item ends `Spacing.area` from its right edge. The native window controls sit at the top-left of the sidebar, with a clear lane above the sidebar content.
- The **toolbar title is display-only** (not an editable text field): topbar text is non-selectable, and dragging the title or empty toolbar space moves the window. The editor recipe name still updates in the title when state changes.
- Does **not** change padding inside panels (header, body, footer insets), spacing between rows inside panels, spacing between sidebar items, corner radii, borders or font sizes.
- If the spacing change frees space, do not enlarge controls; leave the space empty.

Implementation notes:
- Expose the token from `AppState` using the current window frame width (`windowSize.width`) so every screen recomputes it on resize; do not use per-screen compact gap constants.
- Content outer padding and inter-panel gaps are both `Spacing.area`; recompute column widths (for example the editor split and Camera Profiles detail width) from the remaining width after the token padding and gap.
- Size the WB pad to `min(220, 0.22 × window height)` on windows at least 860 pt tall; keep it square and lay it out on a `padSize + 44 pt` stage (22 pt margin on each side) so the B/Y/C/R labels stay outside the frame at every size.
- The WB Shift panel height is `padSize + 44 + bodyPadding.top + bodyPadding.bottom` (not half the column). Inside it, two columns sit side by side: the pad stage on the left and, on the right, the WB Shift title/hint/readout, the White Balance dropdown, and the explanatory notes. The Image preview panel takes the remaining left-column height (`columnHeight - gap - wbHeight`). The Recipe settings panel remains full column height and its layout/content are not changed by this split.
- On windows shorter than 860 pt, the WB Shift body uses 10 pt top, 16 pt leading/trailing and 12 pt bottom padding, and the WB pad side length becomes `min(200, 0.20 × window height)`.
- Editor labels (Recipe settings and WB Shift panels) are plain text with no dotted tooltip underline; hover and keyboard tooltips still work. The picker grid uses 10 pt row spacing on compact-height windows (height ≤ 960 pt) and 11 pt otherwise, measured from a dropdown's bottom edge to the next row's label. The "● Unsaved changes" label sits immediately after the recipe name (10 pt spacing), not at a fixed column.
- Preview minimum height 200 pt; it takes the remaining height.
- Settings panels use `VStack` with `.frame(maxHeight: .infinity)` and no `ScrollView`; all screens must fit without scrolling at 1920×1080, 1440×900 and 1280×800 in English and Vietnamese.

### 9.2 Model change
When the user changes the editor's generation:
1. Set `AppState.editorGeneration`.
2. For each parameter: if unsupported, keep its stored value, mark the control unsupported.
3. For pickers: if the selected option is unsupported, set the spec default.
4. Update the Highlight & Shadow explanation.
5. Update the connection pill only if the transport reports a different model. Do not change it from the editor menu.

Highlight & Shadow explanation text:
- Generation 1–2: "Highlight: lower it to reduce burned-out sky and skin. Shadow: raise or lower shadow depth. Called H Tone / S Tone on this model. Step 1/2 stop."
- Generation 3 and later: "Highlight: lower it to reduce burned-out sky and skin. Shadow: raise or lower shadow depth. Called Tone Curve (H / S) on this model. Step 1/2 stop."

Only the name changes. The control is the same on all generations.

### 9.3 Transfer panel contents
The transfer panel lists every parameter that will be written, in editor order, then lists skipped keys. Skipped keys are those unsupported by the selected transfer model, plus unused Monochromatic values when film is not ACROS or MONOCHROME.

Text when nothing is skipped: "All settings are supported by this camera model."
Text when something is skipped: "Skipped because this camera model does not support them: <comma-separated names>."

### 9.4 Dirty state
- Any parameter, film simulation, or model change while a recipe is open sets `isDirty = true`.
- `save()` writes the current recipe, sets `updatedAt`, and sets `isDirty = false`.
- `revert()` restores the last saved parameters from storage, and sets `isDirty = false`.
- Opening a different recipe with unsaved changes asks: "Save changes to <name>?" with Save, Discard, Cancel. If `settings.saveOnLeaveEditor` is on, save silently.

### 9.5 Preview
- `PreviewRenderer` takes a sample image and a `RecipeParameters` value, and returns a `CGImage`.
- Version 1.0 approximates the look using Core Image: tone adjustments for Highlight, Shadow, Color, Sharpness, Clarity, white balance shift via temperature and tint, and a grain overlay controlled by `grainRoughness` and `grainSize`. Film simulation is approximated as a per-simulation color preset.
- The preview must be labeled "Preview is illustrative · rendering may differ from camera JPEG" (localized).
- Do not claim the approximation matches camera output.
- Render on a background actor. Throttle to 50 ms during drags. Cache the last result.
- Setting `previewQuality` to `.accurate` may use a higher-resolution sample. Setting `showGrainInPreview` to off removes the grain overlay.
- **Image fitting and background:** the preview area has a solid `Color.black` background. `PreviewImageFit.fittedSize(container:sourceAspect:)` computes the largest size with the source aspect ratio that fits entirely within the current preview geometry (aspect-fit / contain); `AspectFitImage` centers the image at that size with no crop or distortion, leaving black letterbox/pillarbox space. Aspect ratios are taken from the source image dimensions (for rendered custom images, the rendered `CGImage` width/height; bundled samples are 1.6; raw reference images use `NSImage.size`). The fit recomputes whenever the preview geometry changes. The non-interactive image area ignores hit testing so overflowing content can never block header controls.
- **Recipe preview mode and custom photo:** `Recipe.previewMode` is `.live` or `.reference` (default `.live`, unknown values decode as `.live`) and `Recipe.referenceImageID` optionally points to a copied custom image in `ReferenceImages/<uuid>.<ext>`. The preview header shows a sliding **Live | Reference** toggle; switching it updates `previewMode` and marks the recipe dirty. In Live mode the renderer applies the recipe approximation and white-balance shift to the current source image: the copied custom photo when `referenceImageID` is set and the file exists, otherwise the selected bundled sample (`PreviewRequest.customImageURL` selects the source, and `CIImage(contentsOf:options:)` applies orientation). In Reference mode the preview skips rendering and displays the selected image unmodified (custom photo if present, otherwise the raw sample) with the "REFERENCE PHOTO" tag and reference hint.
- **Change photo** opens `NSOpenPanel` restricted to images (`UTType.image`), validates that ImageIO can decode the selection, copies it into the store, assigns a new ID to the current recipe, and marks the recipe dirty; it keeps the active Live/Reference mode. When a custom photo is set, the thumbnail row shows that photo, a mode-specific caption, and a "Use sample" button that clears `referenceImageID`, resets `previewMode` to `.live`, and returns to the sample preview. Save persists the ID and mode and removes unreferenced image files; Reset restores the saved snapshot (including mode/photo); Duplicate copies the image under a new ID and keeps the mode; Import clears `referenceImageID` and resets `previewMode` to `.live` because a recipe JSON file does not carry another machine's local image. If the referenced file is missing, Live mode falls back to the sample renderer.

---

## 10. Persistence

### 10.1 Location
`~/Library/Application Support/FujiRecipeStudio/`:

| File | Content |
|---|---|
| `recipes.json` | `[Recipe]` |
| `slots.json` | `[CameraSlot]` |
| `profiles.json` | `[CameraProfile]` |
| `settings.json` | `AppSettings` |
| `library.json` | `[LibraryItem]`; ships as bundled read-only data, copied on first launch |
| `ReferenceImages/<uuid>.<ext>` | Per-recipe custom photos referenced by `Recipe.referenceImageID`; used live or as a reference according to `Recipe.previewMode`; unreferenced files are cleaned up on save/revert/delete |

### 10.2 Rules
- Write atomically (`Data.write(options: .atomic)`).
- Encode with ISO 8601 dates.
- Decode defensively: unknown enum values fall back to defaults, and the app logs a warning. Never crash on a malformed file; move the bad file aside as `<name>.corrupt-<timestamp>.json` and start with defaults.
- Schema version field `"schemaVersion": 1` at the top of each file. Migration code is added when version 2 exists.
- Save on change with a debounce of 500 ms. Save immediately on quit.

### 10.3 Seed data
On first launch with no files, write the demo recipes, slots, and profiles from section 4. Mark demo recipes with a `isDemo` flag in a wrapper file, so the user can delete them later. (Add the flag as a top-level `"demo": true` in each file.)

---

## 11. Screens: behavior

### 11.1 My Recipes
- Search: case-insensitive substring match on `name`.
- Film filter: exact match on `filmSimulation`; empty means all.
- Open: sets `currentRecipe`, clears `isDirty`, switches to `.editor`. If the current recipe is dirty, apply the rule in 9.4 first.
- Duplicate: creates a copy with a new `id`, name `<name> (copy)`, new timestamps.
- Delete: confirmation sheet, then remove. Deleting the open recipe leaves the editor with a new empty recipe named "Untitled".
- "+ New recipe": create `Recipe` with default parameters (0, Auto, Off, PROVIA / Standard), name "Untitled", open it.
- Empty result: show "No recipes match." row.

### 11.2 Camera Transfer
- Slot list: seven rows. Selecting a row sets `selectedSlotIndex`.
- "Write to" picker: stays in sync with the list selection.
- Primary button title: "Write to C<n>" for empty slots, "Overwrite C<n>" for filled slots.
- Parameter list: from section 9.3, live-updating while visible.
- The button triggers `writeToSlot`. The status line shows `transferStatus`.
- "Read from camera" reloads C1–C7 into the slot list. "Back up recipes" asks for a folder, reads the camera's C1–C7 slots, and writes each non-empty slot as a standalone `.frecipe` package (sanitized recipe name, numeric suffix for duplicate names) without adding it to the recipe library or changing the camera.

### 11.3 Recipe Library
- Search and film filter, as in 11.1.
- "Add to My Recipes": creates a recipe from the item, using the first compatible model as the note. If a recipe with the same name exists, disable the button and show "Added".

### 11.4 Camera Profiles
- Selecting a profile in the list updates the detail pane. Profile rows use the same card/selection style as the Camera Transfer custom slot rows (accent border, `accent.soft` fill, 2 pt outer selected ring with 3 pt padding), but keep the profile row content size rather than expanding to fill the panel height; the list has 2 pt inset so borders/rings never clip.
- Name: editable text field, saves on submit or focus loss. Must not be empty; reject with an inline message.
- Model: picker of `CameraModel` cases, grouped by generation.
- Firmware: free text, optional.
- "Set as default": clears others, sets this one.
- "Delete profile": confirmation sheet. Disabled when only one profile remains. If the deleted profile was default, make the first remaining profile default.
- "+ New profile": creates "New profile" with model `.xt4`, not default, and selects it.

### 11.5 Settings
- Every control writes to `AppState.settings` immediately and persists through `SettingsStore`.
- Language: changing it takes effect after restart; show a short note "Restart to apply" beside the picker.
- "Default camera model": used when the app starts and no profile is selected.
- "Confirm before overwriting a slot": controls the confirmation in section 7.4.
- "Auto select profile on connect": applies when the transport reports a connection.
- "Preview quality" and "Show grain in preview": see section 9.5.
- Read-only rows: version from the bundle's `CFBundleShortVersionString`, and connection status from the transport.

---

## 12. Commands and shortcuts

Implement with SwiftUI `Commands`.

| Menu item | Shortcut | Action |
|---|---|---|
| New Recipe | ⌘N | New recipe, open editor |
| Save Recipe | ⌘S | `save()` |
| Duplicate Recipe | ⇧⌘D | Duplicate the open recipe |
| Delete Recipe | ⌫ with focus in My Recipes | Delete with confirmation |
| Undo | ⌘Z | Undo parameter changes (see 12.1) |
| Redo | ⇧⌘Z | Redo |
| Reset Recipe | ⇧⌘R | `revert()` |
| Show Recipe Editor | ⌘1 | `screen = .editor` |
| My Recipes | ⌘2 | `screen = .recipes` |
| Camera Transfer | ⌘3 | `screen = .transfer` |
| Recipe Library | ⌘4 | `screen = .library` |
| Camera Profiles | ⌘5 | `screen = .profiles` |
| Settings | ⌘, | `screen = .settings` |
| Send to Camera | ⇧⌘T | `screen = .transfer` |
| Write to Selected Slot | ⌘↩ | `writeToSlot(selectedSlotIndex)` |

### 12.1 Undo
- Record each parameter change as one undo step, coalescing consecutive changes to the same key within 0.5 s.
- Use `UndoManager` from the window. Do not implement a custom stack.

---

## 13. Localization

- Strings: `Localizable.xcstrings`, English and Vietnamese.
- Use `String(localized:)` or the SwiftUI `Text` initializer with string literals so Xcode extracts them.
- Film simulation and camera model names: not localized. Display their raw values.
- Numbers: plain integers and one-decimal half steps. Do not use locale-specific minus signs in the WB readout.
- Test Vietnamese at 1280×800. Vietnamese labels are longer; check that no label truncates into an unreadable state. Allow truncation with an ellipsis for names only.

---

## 14. Open questions and verification

1. **Generation boundaries.** Verify every row in section 5 and every model in section 4.1 against Fujifilm's official specifications. Record the result here.
2. **Parameter ranges.** Verify Highlight, Shadow, and Monochromatic ranges against official documentation.
3. **Film simulation list.** Confirm which simulations each generation supports, including filter variants for ACROS and MONOCHROME (R, Ye, G), which are not in version 1.0.
4. **Smooth Skin Effect and Area Optimal D Range.** Confirm generation support.
5. **Transport protocol.** No protocol is defined in version 1.0. The `CameraTransport` interface is a placeholder and must be revised once the real method is chosen.
6. **Mockup discrepancies.** The mockup's Settings "Default camera model" is not linked to the editor. Decide whether the editor's model menu defaults to this setting on launch.
7. **Mockup stale elements.** The Camera Connection and Activity Log panels were removed from the mockup. Confirm they stay removed.
8. **Save and Reset semantics.** Confirm the behavior in section 9.4 with the product owner.
9. **Preview fidelity.** Decide whether preview approximation is acceptable for v1, or whether it should be labeled more strongly.
10. **Bundle identifier, icon, and sample image license.** Assign before release.

---

## 15. Acceptance tests

Unit tests (`FujiRecipeStudioTests`):
- Coordinate mapping round-trips for every integer pair in −9…9 (all 361 grid dots) through the 5%-step model; pointer positions map to the nearest dot, including the four corners and centre, and clamp at −9 / +9.
- Editor layout: the Recipe settings column is 70% of its base width, the left column expands by the freed width, and the picker grid uses two columns.
- Support evaluation returns the expected result for every key and generation pair in section 5.
- Writing drops unsupported keys and keeps supported ones; Monochromatic keys are dropped unless film is ACROS or MONOCHROME.
- Setting a default profile clears all others; deleting the last profile is refused.
- Decoder falls back to defaults on unknown enum values and moves a corrupt file aside.
- Library add prevents duplicates by name.
- Undo coalesces changes within 0.5 s.

UI tests (`FujiRecipeStudioUITests`):
- Launch, switch through all six screens with the sidebar and ⌘1–⌘5, and confirm each screen's title.
- Change the camera generation to gen 1; confirm "Not supported" appears on Clarity and that Color Chrome FX Blue is dimmed.
- Select ACROS; confirm Monochromatic Color appears.
- Write to an empty slot; confirm the slot updates and the status line appears.
- Write to a filled slot with confirmation on; cancel and confirm no change; confirm and see the update.
- Create, duplicate, and delete a recipe in My Recipes.

Manual checks:
- Layout at 1920×1080, 1440×900, and 1280×800: no scrolling in the editor, all panels visible; the Recipe settings column is 30% narrower with two combobox columns; no truncated-unreadable labels.
- Vietnamese build: no truncated labels, no overlapping controls, at 1280×800 and 1440×900.
- WB Shift pad: click several points including the four corners and the centre; each time the selection square surrounds the nearest dot and the readout matches the dot. Check the selection square is visible on the bright orange and teal corners.
- WB Shift pad labels B, Y, C and R sit outside the pad frame at 1280×800, 1440×900, and 1920×1080, in both English and Vietnamese.
- WB Shift pad keyboard: arrow keys move by 1 step and Shift + arrow by 3 steps, stopping at −9 and +9; the 2 pt white + 2 pt accent focus ring is visible.
- VoiceOver on the pad announces the correct R and B values and provides increment/decrement for each axis.
- Tooltips appear on hover and on keyboard focus.
- VoiceOver reads every control with its label and value.
- App runs in the sandbox with no entitlement warnings.
