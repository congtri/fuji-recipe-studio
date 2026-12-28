# Fuji Recipe Studio — macOS Design Specification

Version: 1.0 (based on mockup `fuji_recipe_studio_mockup_combobox.html`)
Platform: macOS 14 (Sonoma) or later
Language: English (UI strings are localizable; see the implementation spec)

This document defines the visual design, layout, components, and interaction rules for the macOS app. The mockup is the visual reference. Where this document and the mockup differ, this document wins. Behavioral details (camera support rules, data model, transfer logic) are in the implementation spec.

Status: concept. The app does not yet communicate with a real camera.

---

## 1. Design principles

1. **One screen, no scrolling.** The main editor fits in a single window at 1440×900 and 1920×1080 without scrolling. Content is never scrolled inside a panel. If something does not fit, the layout is compacted, not scrolled.
2. **Two things at once.** The preview and the controls are always visible together. Changing a value updates the preview without a dialog or a mode change.
3. **Show only what the camera supports.** Controls the selected camera model does not support are dimmed and labeled, not removed. Options the model does not have are hidden from menus.
4. **Explain on demand.** Each label has a short explanation shown on hover or keyboard focus. The layout itself stays free of explanatory text.
5. **Feel native to macOS.** Use system fonts, standard controls, system colors where practical, standard menus and keyboard shortcuts. The custom visual language (warm accent, light panels, dark sidebar) is applied on top of native controls.

---

## 2. Window and layout

### 2.1 Window
- Single main window. The sidebar runs the full window height and hosts the macOS traffic-light window controls at its top-left; the content area to its right has a 52 pt toolbar above the active screen, described in section 2.3.
- Default size: 1440×900 pt. Minimum size: 1280×800 pt. Resizable.
- Full-screen is supported. Layout adapts to the available height.
- No Settings window for the main app; Settings is a screen inside the main window, and also reachable from the macOS Settings menu (⌘,).

### 2.2 Global structure
Two columns:

| Region | Width | Behavior |
|---|---|---|
| Sidebar | 238 pt (64 pt when the window is narrower than 1100 pt) | Fixed, full window height (including the titlebar area). Hosts the native window controls (close / minimize / zoom) at its top-left. Never scrolls. |
| Content | Fills the remaining width | A 52 pt toolbar above the active screen; shows one screen at a time. |

Below 1100 pt window width, the sidebar collapses to icons only. Labels appear as tooltips on hover.

**Shared area spacing token.** One token, `Spacing.area`, is shared by all six screens:

- `Spacing.area = 10 pt` when the window is at least 1440 pt wide.
- `Spacing.area = 8 pt` when the window is narrower than 1440 pt.
- The value depends only on window width, never on which screen is open.

`Spacing.area` applies to:

1. **Content area outer padding:** the distance from the content area's edges to the window's edges, below the toolbar and to the right of the sidebar, on all four sides.
2. **Gap between panels** in both directions on every screen: between the editor columns and left-stack panels, between the Camera Transfer panels, between the Camera Profiles list and detail panels, between the four Settings panels, and between the Recipe Library cards.
3. **Sidebar padding:** top, bottom and left padding of the sidebar (the same value is used on the trailing side for symmetry).
4. **Toolbar spacing:** the toolbar occupies the top of the content column to the right of the sidebar; the first toolbar item (title) starts `Spacing.area` from the toolbar's left edge and the last toolbar item ends `Spacing.area` from its right edge (the window's right edge).

It does not change padding inside a panel (header, body, footer insets), spacing between rows inside a panel (slider rows, dropdown rows, table rows), spacing between sidebar items, corner radii, borders or font sizes. If the smaller spacing frees space, leave the space empty rather than enlarging controls. No screen scrolls.

### 2.3 Toolbar
The toolbar is a 52 pt bar at the top of the content column, to the right of the full-height sidebar (the window controls live in the sidebar, not here). It uses `Spacing.area` (10 pt at windows ≥1440 pt wide, 8 pt below) as horizontal padding on both sides, so the first item starts `Spacing.area` from the toolbar's left edge and the last item ends `Spacing.area` from its right edge.

Left to right:
- Screen title. In the editor, the recipe name. Bold, 15 pt. Display-only chrome: topbar text is not selectable.
- In the editor only: a small accent label "● Unsaved changes" (12 pt, accent color) when the recipe has unsaved changes.
- Spacer.
- Camera status pill: green dot + "{model} Connected" (for example "X-T4 Connected"). Hidden when the window is narrower than 1100 pt.
- Buttons, in this order:
  - **Import** (bordered)
  - **Reset** (bordered, with a counterclockwise arrow icon)
  - **Send to camera** (dark, with an up-arrow icon). Switches to the Camera Transfer screen.
  - **Save recipe** (prominent, accent color). Primary action.

Buttons use the standard macOS bordered button style, with rounded corners of 8 pt.

### 2.4 Sidebar
- Spans the full window height, including the titlebar area. The native macOS window controls (close, minimize, zoom) sit at its top-left over the dark background; the sidebar content starts below a 26 pt clear lane for those controls.
- Background: `#202329` (dark graphite). Text: `#E8EAF0`. Secondary text: `#9DA4B0`.
- Top: app mark (rounded square, 34 pt, accent background, white line camera icon) and two lines: "FUJI RECIPE" (bold) and "STUDIO · CONCEPT UI" (11 pt, secondary).
- Section label style: 10 pt, uppercase, letter spacing 1.3 pt, color `#858D9A`.
- Items (height about 40 pt, corner radius 9 pt, icon 18 pt wide):
  - WORKSPACE: Recipe Editor (◈), My Recipes (▤), Camera Transfer (⇄), Recipe Library (▦)
  - PREFERENCES: Camera Profiles (⌘), Settings (⚙)
- Selected item: background `#343941`, text white, icon color `#F08A6D`.
- Hover: background `#2A2E35`.
- Bottom: a single note in 10 pt, color `#6F7786`: "FUJI RECIPE STUDIO · UI CONCEPT ONLY · No camera communication is implemented" (remove this note in release builds).

Use SF Symbols where a close match exists; keep the Unicode glyphs from the mockup only if no suitable symbol exists.

---

## 3. Color, type, and spacing

### 3.1 Colors

| Token | Hex | Use |
|---|---|---|
| `bg.app` | `#F3F4F6` | Content background |
| `bg.panel` | `#FFFFFF` | Panels, toolbar |
| `bg.panelFooter` | `#FAFBFC` | Footer bars inside panels |
| `bg.sidebar` | `#202329` | Sidebar |
| `bg.sidebarSelected` | `#343941` | Selected sidebar item |
| `line` | `#E5E7EB` | Panel borders, dividers |
| `line.soft` | `#F0F1F3` | Row dividers inside panels |
| `text.primary` | `#20242B` | Main text |
| `text.secondary` | `#7B8492` | Hints, captions |
| `text.tertiary` | `#A0A6AF` | Footnotes, disabled hints |
| `accent` | `#C65B3E` | Primary buttons, sliders, selection, unsaved label |
| `accent.soft` | `#F9ECE7` | Selected pill / selected slot background |
| `accent.border` | `#E8B5A5` | Selected pill border |
| `success` | `#25845D` | Connected text |
| `success.bg` | `#F0FAF5` | Connected pill background |
| `success.border` | `#CDE9DC` | Connected pill border |
| `dot.connected` | `#40BD83` | Status dot |
| `control.bg` | `#FBFCFD` | Dropdown and text field background |
| `dark.button` | `#272C33` | Send to camera button |
| `wb.frame` | `#171B21` | WB pad background |
| `wb.frameBorder` | `#D9DDE3` | WB pad border |

Use these exact values in a color asset catalog so light and dark appearances can be added later. Version 1.0 ships light appearance only; the sidebar remains dark in both.

### 3.2 Typography
Use the system font (SF Pro) throughout. Do not use custom fonts in version 1.0.

| Role | Size | Weight |
|---|---|---|
| Screen title (toolbar) | 15 pt | Bold |
| Panel title | 13 pt | Semibold |
| Panel hint | 11 pt | Regular, secondary |
| Control label | 12 pt | Semibold |
| Control value | 11 pt | Regular, monospaced digits |
| Helper text under a section | 10 pt | Regular, secondary |
| Section label (uppercase) | 10 pt | Semibold, tracking 1 pt |
| Table header | 10 pt | Semibold, uppercase |
| Table cell | 12 pt | Regular |
| Log or footnote | 10–11 pt | Regular |
| Preview title on image | 18 pt | Bold |

Use `.monospacedDigit()` for all numeric values so they do not shift as they change.

### 3.3 Spacing and shape
- **Shared area spacing token `Spacing.area`:** 10 pt when the window is at least 1440 pt wide; 8 pt when narrower. It never depends on the open screen. It is used for the content area outer padding (all four sides), the gap between panels/cards in both directions on every screen, the sidebar top/bottom/left padding, and the toolbar horizontal padding from the toolbar left/right edges to its first/last item. See sections 2.2 and 2.3.
- Internal panel padding (header 17 pt horizontal, 11–17 pt vertical; body 15–18 pt horizontally, 10–18 pt vertically depending on panel/window height; footer 10–13 pt), row spacing inside panels, sidebar item spacing, corner radii, borders and font sizes are not changed by the token.
- Panel corner radius: 14 pt. Panel border: 1 pt `line`. Panel shadow: black at 6% opacity, 28 pt blur, 8 pt y-offset.
- Controls: corner radius 7 pt (dropdowns, text fields) and 6 pt (pills).
- Buttons: corner radius 8 pt.

---

## 4. Components

### 4.1 Panel
A rounded white container with a header and a body.
- Header: title (13 pt semibold) with an optional hint line underneath (11 pt secondary), and an optional trailing control (button or label).
- Body fills the remaining height. The body does not scroll.
- Footer (optional): `bg.panelFooter` background, top border, 10–13 pt padding.

### 4.2 Dropdown (combobox)
- Native `Picker` or `NSPopUpButton`, styled to match `control.bg` and `line` borders, full width of its column.
- Text: 12 pt. Chevron on the right.
- Disabled state: 38% opacity, not interactive.
- Options not supported by the current camera model are removed from the menu, not dimmed.

### 4.3 Slider (ruler-free)
- Native `Slider` with a 4 pt track and accent tint.
- Thumb: system default with accent color.
- Above the slider: label on the left (12 pt semibold), current value on the right (11 pt, monospaced digits, secondary).
- Bounds and step come from the parameter table (implementation spec). Step 0.5 for Highlight and Shadow, 1 for others.
- Do not draw tick marks or axis numbers in version 1.0. A ruler-style slider was tested in the mockup and rejected.
- Paired sliders (Highlight/Shadow, Monochromatic WC/MG) sit side by side in two equal columns with 14 pt gap.

### 4.4 Pill group (segmented choice)
Used only where a native segmented control would not match the mockup. In version 1.0, all discrete settings use dropdowns (section 4.2). Do not add pill groups.

### 4.5 WB Shift pad
A square 2D control drawn on a stage. Pad side length: `min(220 pt, 22% of window height)`; the pad stays square at every window size.

- **Stage:** `padSize + 44 pt` square. The pad is inset 22 pt on every side, leaving a 22 pt margin for the axis labels.
- **Frame and background:** background `wb.frame` (`#171B21`), 1 pt `wb.frameBorder` (`#D9DDE3`) border, 5 pt corner radius. Four radial gradients from the corners of the mockup CSS: teal top-left (`rgba(27,205,178,.48)`), magenta top-right (`rgba(220,75,174,.48)`), green bottom-left (`rgba(89,185,76,.46)`), orange bottom-right (`rgba(255,153,38,.52)`), each fading to transparent at about 52% of the diagonal.
- **Grid and dots:** R and B are integers from −9 to +9 on each axis. Each step is 5% of the pad width or height, so the grid has 19 × 19 = 361 dots. Value k sits at offset `50 + k × 5%` from the left (for R) and `50 − k × 5%` from the top (for B). Dots are 3 × 3 pt white squares (not circles). Draw all 361 dots once when the pad size changes.
- **Axes:** two 1 pt white axis lines at about 70% opacity through the centre of the pad.
- **Selection square:** a square exactly one grid step wide (5% of the pad size), centred on the selected dot at `(50 + r × 5%, 50 − b × 5%)`, so it surrounds that dot. Stroke: 1 pt white with a 1 pt dark outer shadow at about 55% black so it stays visible on bright gradient areas. Fill: none; the dot remains visible inside the square. Only this square moves when values change; animate its position with an ease-out under 120 ms only when Reduce Motion is off.
- **Labels:** sit outside the pad frame in the 22 pt stage margin; they are never drawn inside the pad. Top: `B`. Bottom: `Y`. Left: `C`. Right: `R`. Style: 10 pt, weight heavy (800), colour `#606976`, horizontally or vertically centred on the pad's edge midpoints (top/bottom centred on the pad's centre line, left/right centred on its horizontal centre line).
- **Interaction:** pointer down anywhere in the pad selects the nearest grid dot and starts a drag; each move updates the values; release ends the drag. Clicking anywhere inside the pad selects the nearest dot. Keyboard, when the pad has focus: arrow keys move by 1 step; Shift + arrow moves by 3 steps; values clamp at −9 and +9. See implementation spec section 8.
- **Focus ring:** a 2 pt white ring with a 2 pt accent (`#C65B3E`) outer ring.
- **Readout:** the WB Shift panel's right-column heading shows `R: +3   B: −4` beside the WB Shift title, following the sign rules in implementation spec section 8.2.
- **Accessibility:** the pad has the role of an adjustable control; VoiceOver announces the R and B values; increment and decrement actions adjust each axis.
- **Side notes:** a block of plain-text notes in 10 pt secondary below the White Balance dropdown in the right column beside the pad:
  - "Blue ↔ Yellow on the vertical axis"
  - "Cyan ↔ Red on the horizontal axis"
  - "Click any point in the pad, or use the arrow keys."
  - "Increase R: warmer, pinker · Increase B: cooler, bluer"

The static layer (background, gradients, 361 dots, axes, frame) is drawn with a `Canvas` or a custom `NSView` and redrawn only when the pad size changes. Only the selection square moves on value changes.

### 4.6 Preview card
- Rounded 10 pt image area filling the panel body width. Minimum height 200 pt; grows to fill the panel. Background is solid black (`#000000`).
- Image fitting (all modes): preserve the image's original aspect ratio and show the entire image (contain / aspect-fit), centered in the preview area with no cropping, stretching, or squashing. Empty space around the image (letterbox/pillarbox) stays solid black `#000000`. Recompute on every preview-area resize; the aspect for rendered custom photos comes from the rendered image dimensions (samples use 1.6).
- Header trailing controls: a sliding two-state capsule toggle **Live | Reference** followed by the bordered "Change photo" button. Live is selected by default. Switching mode marks the recipe dirty and persists with Save.
- **Live mode:** the selected image is rendered with the recipe approximation (film simulation, parameters, white-balance shift, grain) and fitted proportionally inside the preview area. The selected image is the recipe's custom photo when one is set; otherwise it is the chosen bundled sample. Tag, top-left: "LIVE RECIPE PREVIEW" in 10 pt uppercase, white on dark translucent rounded rectangle (6 pt radius), with a material blur. Panel hint: "Preview is illustrative · rendering may differ from camera JPEG".
- **Reference mode:** the selected image (custom photo if set, otherwise the current sample) is shown unmodified as the final result; no recipe settings or white-balance shift are applied. Tag: "REFERENCE PHOTO". Panel hint: "Reference image · shows the final result for this recipe".
- Both modes: apply a light vertical gradient overlay (top: 2% black, bottom: 28% black) for text legibility; over the black background this remains solid black. Title block, bottom-left: recipe name in 18 pt bold white, with one line of description in 11 pt white at 85% opacity. Soft text shadow.
- **Change photo (per recipe):** opens an image picker and copies the chosen image into the recipe's local image store, marking the recipe dirty. The chosen image is used in whichever mode is active, so the user can switch between live rendering and the untouched reference for the same photo.
- Below the image: when no custom photo is set, show three sample thumbnails (42×32 pt, 6 pt radius; selected has an accent border) and "Sample image 01 / 03". When a custom photo is set, replace the thumbnails with a 42×32 thumbnail of that photo, the caption "Live preview from custom photo" (Live mode) or "Reference image for this recipe" (Reference mode), and a "Use sample" small bordered button that clears the custom photo and returns to Live mode with samples.
- Carousel navigation (same interaction method and styling as the Recipe Library cards): with two or more preview images, the left and right halves of the image are click zones with wrap-around previous/next, a translucent chevron appears on the hovered side, horizontal swipe moves one image, and clickable pagination dots sit centered near the bottom on a translucent capsule. The existing preview design (tag, title block, gradient, thumbnail row) is otherwise unchanged. A single image shows no zones, arrows or dots.
- Saving persists the custom photo and mode; Reset reverts to the last saved snapshot; Duplicating a recipe copies its custom photo and mode.

### 4.7 Status pill
- Capsule, 12 pt text, 7 pt × 11 pt padding.
- Green dot (7 pt) + text, on `success.bg` with a `success.border` stroke.

### 4.8 "Not supported" marker
Shown on a control group that the current camera model does not support.
- The whole group: 38% opacity, no hit testing.
- A small outlined label at the trailing edge of the group's header: "Not supported", 9 pt, tertiary color, 1 pt `line` border, 4 pt radius, 1 pt × 5 pt padding.
- The value text is hidden.

### 4.9 Tooltip (label explanation)
- Each control label has a short explanation (from the implementation spec).
- Trigger: hover after a short delay, or keyboard focus.
- Use a custom floating bubble, not the system `.help()` tooltip, to match the mockup: dark background `#20242B`, white 11 pt text, 8 pt × 11 pt padding, 8 pt corner radius, maximum width 280 pt, soft shadow.
- Position: 8 pt below the label. Flip above when there is no room below. Keep inside the window with an 8 pt margin.
- Ignore mouse events on the bubble itself.
- Labels that can be explained do not show a dotted underline anywhere in the editor (Recipe settings and WB Shift); the help cursor over the label signals the hover tooltip, and keyboard focus still opens it.

### 4.10 Table (My Recipes)
- Native-style table, but drawn with `Table` (SwiftUI) or `NSTableView` with these columns: Name, Film Simulation, Camera, Updated, and an actions column.
- Header: 10 pt uppercase, secondary, with a 1 pt bottom border.
- Rows: 11 pt vertical padding, 12 pt text, 1 pt `line.soft` dividers.
- Actions per row: three small bordered buttons (Open, Duplicate, Delete). Delete asks for confirmation.
- Empty state: one row, secondary text "No recipes match."

### 4.11 Recipe card (Recipe Library)
- Rounded 12 pt card, 1 pt `line` border, white background, 14–16 pt padding.
- Name (14 pt bold), film simulation (11 pt secondary), model tags, footer with "Sample recipe" and an action button.
- Tag: 10 pt, 1 pt `line` border, 5 pt radius, 2 pt × 6 pt padding.
- Button: prominent "Add to My Recipes". After adding: disabled, label "Added".
- Grid: three equal columns, 14 pt gap.

### 4.12 Profile list item
- Button-style row using the same card and selection style as the camera transfer slot row (section 4.13), sized to its own content: 10 pt radius, 1 pt solid border, 3 pt gap, and a 2 pt outer selection ring.
- Selected: accent border, `accent.soft` background, 2 pt outer ring of `#F8E5DE`.
- The list keeps 2 pt padding so card borders and selection rings are never clipped at the left/right edges.
- Name (12 pt semibold) and model (10 pt secondary) stacked.
- Trailing badge "Default" for the default profile: 9 pt, success color, `success.bg` background, `success.border` stroke.

### 4.13 Camera transfer slot
- Row with a slot number (C1–C7) in accent color, bold, 30 pt wide.
- Name (12 pt semibold) and film simulation (10 pt secondary) beside it.
- Filled slot: solid 1 pt border.
- Empty slot: dashed 1 pt border, grey text, "Empty" and "No recipe yet".
- Selected: accent border, `accent.soft` background, 2 pt outer ring of `#F8E5DE`.
- Height: rows share the available height equally, 8 pt gap.

### 4.14 Settings row
- Horizontal row: label (and optional 10 pt secondary subtitle) on the left, control on the right.
- Row separator: 1 pt `line.soft`, none after the last row.
- Toggle: macOS `Toggle` with accent tint. Use the system switch rather than a custom one.

### 4.15 Buttons
| Style | Use | Appearance |
|---|---|---|
| Bordered | Secondary actions | White, 1 pt `line` border, 8 pt radius, 12 pt semibold `#3B414A` text |
| Prominent | Primary action | Accent background, white text |
| Dark | "Send to camera" | `dark.button` background, white text |
| Small bordered | Row actions in tables | 5 pt × 9 pt padding, 11 pt text |

Disabled: 40% opacity.

---

## 5. Screen designs

Every screen below applies the shared `Spacing.area` token (section 2.2) as the outer padding of its content area on all four sides and as the gap between panels/cards in both directions. Values inside panels are unchanged.

### 5.1 Recipe Editor
Layout: horizontal split. Left column: Image preview on top and WB Shift at the bottom; WB Shift is only as tall as its pad stage plus body padding, and Image preview takes all remaining column height. Right column: recipe settings, unchanged full column height.

The gap between the left and right columns and the gap between the preview and WB Shift panels are both `Spacing.area` (10 pt at windows ≥1440 pt wide, 8 pt below). The Recipe settings column is 30% narrower than the original concept layout, and the left column is wider by the same amount. Widths are computed from `available = innerWidth − gap` where `gap = Spacing.area`: `baseLeft = min(max(400, available × 0.44), 640)`, `baseRight = available − baseLeft`, then `right = baseRight × 0.70` and `left = available − right`. The camera model dropdown in the recipe settings header is 228 pt in wide columns, 186 pt when the column is 430–599 pt wide, and 158 pt below 430 pt; the hint wraps up to three lines in this panel so it is never truncated.

**Left column**
- Image Preview panel (section 4.6), taking all left-column height except the WB Shift panel and the 8/10 pt gap. Header has title "Image preview", hint "Preview is illustrative · rendering may differ from camera JPEG" in Live mode (replaced by "Reference image · shows the final result for this recipe" in Reference mode), and trailing controls: Live | Reference sliding toggle and a "Change photo" bordered button.
- WB Shift panel, content-height driven: `panelHeight = padSize + 44 pt stage margins + bodyPadding.top + bodyPadding.bottom`. Its body is two columns, vertically centered:
  1. Left column: WB Shift pad stage (section 4.5).
  2. Right column, top to bottom:
     - Heading row: title "WB Shift (R / B)" (with explanation tooltip), hint "Adjust warm/cool color", and the current values on the right, formatted as "R: +3   B: −4".
     - "White Balance" dropdown with the current value on the right of its label.
     - The explanatory notes column from section 4.5.

**Right column: Recipe settings**
- Header: title "Recipe settings", hint "Select a camera model to show supported settings", a camera model dropdown on the right, and a "•••" button (reserved for future actions).
- Body, top to bottom:
  1. Slider block, one column, in this order:
     - Highlight & Shadow (two sliders side by side)
     - Color
     - Sharpness
     - Clarity
     - High ISO NR
     - Monochromatic Color (two sliders side by side, shown only when film is ACROS or MONOCHROME)
  2. A thin divider, then a two-column grid of dropdowns (equal columns, 14 pt column gap, 10 pt when compact), in this order, reading left to right and top to bottom:
     - Row 1: Film Simulation | Dynamic Range
     - Row 2: D-Range Priority | Area Optimal D Range
     - Row 3: Color Chrome Effect | Color Chrome FX Blue
     - Row 4: Grain Effect | Grain Size
     - Row 5: Smooth Skin Effect (left column)

Each slider and dropdown has its label and current value on the same row above the control.

Panel body padding: 10–15 pt top, 16–18 pt sides, 12–18 pt bottom, depending on window height (unchanged by `Spacing.area`).

**Short windows (height ≤ 960 pt):** reduce slider row spacing to 5 pt and dropdown grid row spacing to 10 pt (11 pt on taller windows), and reduce slider and dropdown padding; never add scrolling. On windows **shorter than 860 pt**, the WB Shift panel body uses 10 pt top, 16 pt side and 12 pt bottom padding, and the WB Shift pad side length is `min(200 pt, 20% of window height)`. On taller windows the WB Shift pad keeps the section 4.5 rule `min(220 pt, 22% of window height)`. The WB Shift axis labels B / Y / C / R stay outside the pad frame at every size. If the shared spacing frees space, leave it empty rather than enlarging controls.

### 5.2 My Recipes
- One panel filling the content area inside the `Spacing.area` outer padding. Header: title "My Recipes", hint "All your recipes", and a prominent "+ New recipe" button.
- Toolbar row under the header: search field ("Search recipes"), film simulation filter dropdown ("All film simulations"), and a count label at the trailing edge ("5 recipes").
- Table (section 4.10) fills the remaining height.

### 5.3 Camera Transfer
- Two panels side by side with a `Spacing.area` gap between them, inside the `Spacing.area` outer padding. Left panel width: 300 pt (260 pt when the window is narrower than 1280 pt). Right panel fills the rest.
- Left panel: "Custom slots" header with hint "C1 – C7 on camera", and a status pill on the right showing "{n} / 7 used". Body: seven slot rows (section 4.13) filling the height.
- Right panel: header "Recipe to write to camera", hint "From Recipe Editor · only settings supported by the selected model", and a "Write to" dropdown on the right listing slots.
  - Body: two-column list of label/value rows for every parameter that will be written, in the same order as the editor. Below it, a secondary note listing any parameters skipped because the model does not support them.
  - Footer: status line (green text when successful), a tertiary note "Concept UI · no data is sent to the camera yet", and a primary button "Write to C4" or "Overwrite C4", depending on the slot state.

### 5.4 Recipe Library
- One panel inside the `Spacing.area` outer padding. Header: title "Recipe Library", hint "Sample recipes you can add to your collection".
- Toolbar: search field ("Search the library") and a film simulation filter dropdown.
- Card grid (section 4.11) fills the body, three columns with `Spacing.area` gap between cards (horizontal and vertical), scrolls never. Internal card padding is unchanged.

### 5.5 Camera Profiles
- One panel inside the `Spacing.area` outer padding. Header: title "Camera Profiles", hint "Each profile is tied to a camera model and shows which settings it supports", and a "+ New profile" bordered button.
- Body: two columns with a `Spacing.area` gap between the profile list and the detail editor.
  - Left column (300 pt): list of profile rows (section 4.12).
  - Right column: profile detail.
    - "Profile name" text field
    - "Camera model" dropdown
    - "Firmware version" text field with placeholder "Enter the version shown on the camera"
    - Two columns: "Supported" and "Not supported", each a bulleted list. Supported uses green dots; not supported uses grey dots and grey text.
    - Footer buttons, trailing aligned: "Delete profile" (bordered) and "Set as default" (prominent; disabled with label "Default profile" when already default).

### 5.6 Settings
- Four panels in a 2×2 grid inside the `Spacing.area` outer padding, equal sizes, with a `Spacing.area` gap between panels in both directions.
  1. **General:** Language (dropdown: Tiếng Việt, English), Show tooltips on hover (toggle, on), Save recipe when leaving the editor (toggle, off).
  2. **Camera:** Default camera model (dropdown), Confirm before overwriting a slot (toggle, on), Select profile automatically when connecting (toggle, on).
  3. **Preview:** Preview quality (dropdown: Fast, Accurate, with the hint "Accurate is slower"), Show grain in preview (toggle, on).
  4. **About:** Version (read-only, "Mockup v3"), Camera connection status (read-only, "No data transfer yet").
- Each row: label on the left (with a 10 pt secondary subtitle where useful), control on the right. Rows divided by `line.soft`.

---

## 6. Interaction and states

### 6.1 Camera model switch
- Changing the camera model in the editor header instantly updates:
  - Connection pill text in the toolbar.
  - The "Not supported" state of every control group.
  - Which options appear in dropdowns.
  - The Highlight & Shadow explanation text (naming differs by model).
- No confirmation dialog. Values for unsupported controls are kept in memory and are not written to the camera.

### 6.2 Film Simulation
- Changing the film simulation shows or hides the Monochromatic Color row.
- Its explanation tooltip updates to describe the selected film.

### 6.3 Unsaved changes
- Any change to a control marks the recipe as unsaved and shows "● Unsaved changes" in the toolbar.
- Save recipe clears the label.
- Reset restores the values from the last save.

### 6.4 Overwrite confirmation
- Writing to a slot that already holds a recipe asks for confirmation when the "Confirm before overwriting" setting is on. The sheet shows the slot number and the existing recipe name, with buttons "Cancel" and "Overwrite".

### 6.5 Deletions
- Deleting a recipe or profile asks for confirmation with a sheet. The primary action is destructive (red).

### 6.6 Empty and error states
- Empty table: "No recipes match."
- Empty slot: "Empty" with "No recipe yet".
- No camera connected: the status pill shows "Not connected" in secondary color with no green dot. This state is reachable only after camera support is added.

---

## 7. Keyboard, menus, and accessibility

### 7.1 Menu bar
- **File:** New Recipe (⌘N), Open… (⌘O) (reserved), Save Recipe (⌘S), Duplicate Recipe (⇧⌘D), Delete Recipe.
- **Edit:** Undo (⌘Z), Redo (⇧⌘Z), Reset Recipe (⇧⌘R).
- **View:** Show Recipe Editor (⌘1), My Recipes (⌘2), Camera Transfer (⌘3), Recipe Library (⌘4), Camera Profiles (⌘5), Settings (⌘,).
- **Camera:** Send to Camera (⇧⌘T) (switches to Camera Transfer), Write to Selected Slot (⌘↩).
- **Window:** standard macOS items.
- **Help:** standard items, and a link to the Fujifilm documentation (placeholder).

### 7.2 Keyboard
- Tab moves focus through controls in visual order (left column, then right column, top to bottom).
- WB pad: arrow keys (1 step), Shift + arrow (3 steps).
- Escape closes any sheet.
- Return confirms the default button in a sheet.

### 7.3 Accessibility
- Every control has an accessibility label equal to its visible label.
- Sliders expose their current value to VoiceOver as a number with unit-free text.
- The WB pad exposes R and B values as adjustable values.
- Unsupported controls are announced as "Not supported on {model}".
- Minimum hit target for controls: 24 × 24 pt.
- Support Increase Contrast and Reduce Transparency: panels use solid borders and no blur when these are enabled.
- Respect Reduce Motion: disable animated tooltip transitions and the pill transitions.

---

## 8. Localization

- All UI strings go into a String Catalog (`Localizable.xcstrings`).
- Base language: English. Supported languages in version 1.0: English and Vietnamese.
- Layout must accommodate Vietnamese strings, which can be about 20–30% longer. Test every screen in both languages at 1280×800 and 1440×900.
- Number and sign formats follow the locale for display, but the WB readout keeps the sign style "R: +3   B: −4".
- Film simulation and camera model names are not translated. They stay in their official English names.

---

## 9. Visual states to verify

Check each of these in screenshots before release.

1. Recipe Editor at 1920×1080 and 1440×900, default values.
2. Recipe Editor at 1280×800: controls fit without scrolling. Minor tightness is acceptable.
3. Recipe Editor with a model that lacks several features (X-T3): dimmed groups and missing options.
4. Recipe Editor with ACROS selected: Monochromatic Color appears.
5. Tooltip shown on hover for a label, and on keyboard focus.
6. WB pad at the extremes (R −9, B +9) and center.
7. Camera Transfer with one empty slot selected and with an overwrite target.
8. Each secondary screen with its default data and with an empty table or library search.
9. Light appearance with Increase Contrast enabled.
10. Vietnamese strings in every screen.

---

## 10. Assets

- App icon: rounded square in accent color (`#C65B3E`) with a simple white line camera glyph. Provide all required macOS sizes.
- Sample preview image: a licensed or generated landscape with muted greens and warm highlights. Do not ship third-party photographs without a license.
- SF Symbols used: `paintpalette` (Recipe Editor, optional), `square.stack` (My Recipes), `arrow.left.arrow.right` (Camera Transfer), `books.vertical` (Recipe Library), `camera.aperture` (Camera Profiles), `gearshape` (Settings). Confirm each symbol exists on macOS 14 before use; use the closest available alternative if not.

---

## 11. Out of scope for version 1.0

- Dark appearance.
- Real camera communication (USB or SDK).
- Image rendering that matches camera JPEG output.
- Touch Bar support.
- iCloud sync.
- iOS or iPadOS versions.
- Camera models not listed in the implementation spec (for example X-T20, X-T10, X-Pro1).
