# Anomaly Aces Theme Generator

An editor plugin (**Theme Gen**) for Godot 4 that turns Figma-exported SVG assets, fonts, and `metadata.json` into production-ready, portable Godot `Theme` packages with live interactive previewing and one-click export to external game projects.

---

## Features

### 1. Theme Parts Builder & Override Management
- **Full Control & Theme Type Variation Support**: Configure overrides for any built-in Godot `Control` class (using Godot's native Node Picker) or create custom **Theme Type Variations** (e.g., `BackButton` extending `Button`, `BeginningStatsTabBar` extending `TabBar`, `InfoBackgroundPanelContainer` extending `PanelContainer`).
- **All Theme Property Categories**: Manage `Colors`, `Constants`, `Fonts`, `Font Sizes`, `Icons`, and `StyleBoxes`, with property dropdowns automatically filtered to valid properties for the selected control's base class (including `Button` `focus`, `font`, `font_size`, and `TabBar` `tab_separation`).
- **Configured Theme Overrides Tree**: Browse, select, create (**New Override**), edit (**Add / Update Override**), clone (**Duplicate Override**), and remove (**Delete Override**) overrides cleanly without resetting unsaved form state.
- **Automatic State Fallbacks & Geometry Alignment**:
  - `Button` and `Button`-based variations automatically inherit `focus` and `pressed` from `hover` (when unset) and `hover_pressed` from `pressed`, preventing unstyled runtime focus/click states.
  - Button state styleboxes (`hover`, `pressed`, `disabled`, `focus`) automatically align their `content_margin_*` to the `normal` state; `TabBar` states align to `tab_unselected`/`tab_selected`; `HSlider` grabber fill aligns to slider track `expand_margin_*`.
  - `TabBar` variations using `h_separation` automatically bridge to `tab_separation` when `tab_separation` is not explicitly configured.

### 2. Figma Metadata & SVG Asset Pipeline
- **Opt-In Metadata Builder**: Check **Build from Metadata** on any `StyleBox` or `Icon` override to compile an SVG + Figma `metadata.json` entry directly into a Godot `.tres` resource.
- **Smart `StyleBoxFlat` vs. `StyleBoxTexture` Routing**:
  - Simple uniform-stroke/fill pills and rounded rectangles (such as regular/disabled buttons and panel backgrounds) automatically generate resolution-independent **`StyleBoxFlat`** resources using SVG corner radius (`rx` or `min(width, height) / 2`), `corner_detail = 12`, stroke width/color, fill color, and Figma `DROP_SHADOW` neon glow.
  - Whole-word token matching (splitting on `_`, `-`, spaces, `.`, and camelCase) accurately routes custom shapes, tabs, arrows, sliders, toggles, and icons to **`StyleBoxTexture`** without false-matching names like `Info_Background.svg`.
  - **Automatic Button Icon Extraction**: Buttons containing both a background container `<rect>` and vector icon paths automatically extract a clean `*_icon.svg` and bind it to `icons.icon` with untinted pure-white icon color defaults.
- **Alpha Transparency & Figma Multiply Blending**:
  - Extracts and preserves both group-level (`<g opacity="...">`) and shape-level (`fill-opacity`) alpha transparency from Figma SVGs.
  - Detects Figma `mix-blend-mode: multiply` layers and approximates their darkened dark-UI appearance in Godot's normal alpha-blended `StyleBoxFlat` while preserving alpha opacity.
- **Multi-Filter SVG Baking (Glows, Drop Shadows, Inner Shadows)**:
  - Detects SVGs with `<filter>` definitions (such as `feGaussianBlur`, inner shadows, and `color-dodge` glows) that Godot's ThorVG rasterizer cannot render natively.
  - Bakes filtered SVGs via **Inkscape CLI** (with Python `resvg_py` fallback) to `*_Composited.png` and embeds the resulting `ImageTexture` directly inside the `.tres` resource so effects render identically in Godot with zero external PNG dependency.
  - Calculates `StyleBoxTexture` `expand_margin_*` automatically from Figma shadow bounds and offsets so glows draw outside control boundaries without shrinking or stretching the base shape.
  - Cleans unsupported SVG filter attributes on non-baked vector assets and auto-reimports SVGs as `DPITexture`.
- **Non-Destructive StyleBox Regeneration**:
  - Rebuilding an existing `.tres` preserves manual non-zero 9-slice `texture_margin_*` and `expand_margin_*` adjustments, prevents downgrading a manual `StyleBoxFlat` conversion back to `StyleBoxTexture`, and keeps existing `[gd_resource uid="uid://..."]` headers intact.

### 3. Live Theme Preview
- **Real-Time Grouped Rendering**: Previews all configured controls grouped by base engine class and variation, automatically sized to 1:1 Figma design dimensions from `metadata.json`.
- **Interactive State Testing**: Hover normal buttons to preview hover styles, click `TabBar` tabs to test selected/unselected states, and interact with inputs and sliders directly inside the editor.
- **Transparency Grid Toggle**: Enable **Transparency Grid** in the preview toolbar to show a DPI-scaled dark checkerboard backdrop behind all controls so semi-transparent panels and glow edges are immediately visible.
- **Resolution & Scale Presets**: Preview at **Match Window**, **Match Screen**, common target resolutions (`4K`, `2K`, `1080p`, `900p`, `720p`), fixed percentages (`25%`–`200%`), or a custom scale percentage.
- **Layout & Typography Controls**: Customize **Columns**, **Item Width** (`0` = automatic Figma dimensions), **Font Size**, and **Spacing** (automatically padded to prevent shadow/glow overlap).
- **In-Place Preview Text Editing**: Double-click any preview button, text input, or label to edit its sample text inline (enter `default` or `reset` to restore). Custom preview text persists automatically in `config.json`.
- **Resizable Workspace & Live Status Bar**: Switch split ratios (`20%`, `50%`, `80%`, `100%`) or drag the divider freely, with a persistent status bar below the preview reporting progress (`⏳`) and completion (`✓`).

### 4. Portable Packaging & External Project Export
- **Self-Contained Relative Theme Packages**: Clicking **Generate Godot Theme** compiles the `.tres` theme and packages all referenced `ResourceFiles/`, `Images/`, `Fonts/` (preserving nested font subdirectories such as `Fonts/Inter/static/`), `Metadata/`, and `config.json` with **relative paths** (zero hardcoded `res://addons/...` references).
- **Safe, Idempotent Re-Exports & UID Preservation**:
  - Strips `[ext_resource]` UIDs inside packaged files to prevent cross-project UID conflicts while preserving `[gd_resource uid="uid://..."]` headers on the theme and its `ResourceFiles/*.tres` so downstream Godot projects keep stable references.
  - Skips unnecessary file rewrites when margins already match, making repeated exports idempotent.
- **Standalone Preview Scene**: Automatically exports `theme_preview.tscn` styled with the packaged theme so it can be opened standalone or inspected in any project.
- **Round-Trippable Configurations**: Use **Import Theme Configuration...** to load any exported theme's `config.json` and automatically re-base its paths relative to that folder.
- **One-Click External Project Export**:
  - Set an **External Project Folder** anywhere on your filesystem (`ACCESS_FILESYSTEM`) in **Export Settings** (saved per theme in `config.json`).
  - Click **Copy Theme to External Project** — or check **Auto-copy on Generate** — to recursively copy the entire packaged theme folder directly into another Godot project while automatically **skipping `.import` files** and **preserving destination `[gd_resource uid="uid://..."]` headers**.

---

---

## Game Layout & Container Sizing Requirements for Exported Buttons

When instantiating themed buttons inside Godot layout containers (`HBoxContainer`, `VBoxContainer`, `GridContainer`), Godot sets child container sizing to **`Fill`** (`SIZE_FILL`) by default. Depending on the **StyleBox attributes** of the exported button, leaving sizing as `Fill` may cause the button to distort or visibly jump in size on state transitions.

> [!IMPORTANT]
> Any button that uses **`StyleBoxTexture` with state-dependent expand margins** (such as drop shadow glows in `hover` or `pressed` states) or **fixed aspect ratio artwork** must have its Container Sizing set to **`Shrink Center`** (`size_flags_vertical = 4`).

### Button Attribute Classification Matrix

| Button StyleBox Attributes | Typical Component Types | Required `size_flags_vertical` | Required `size_flags_horizontal` | `custom_minimum_size` Requirement | Behavior If Left as Default `Fill` |
| :--- | :--- | :---: | :---: | :---: | :--- |
| **`StyleBoxTexture` with state expand margins**<br>• `hover`/`pressed` has `expand_margin > 0` (glow/shadow)<br>• `normal` has `expand_margin = 0`<br>• `texture_margin = 0` (non-9-slice) | Icon-only buttons, circular arrows, increment/decrement steppers, badges | **`Shrink Center`** (`4`) | **`Shrink Center`** (`4`) | **Required**: Set equal to native design dimensions ($W \times H$) | **Visible size jumping on hover**: If the parent container is taller than the button, normal state stretches 1:1 with the container rect, but hover dilutes stretching across the extra expand margin area, causing the inner shape to abruptly shrink or shift on hover. |
| **`StyleBoxTexture` with fixed aspect ratio**<br>• Custom SVG/raster artwork<br>• `texture_margin = 0` (non-9-slice)<br>• Fixed graphic proportions | Split capsule toggle halves, circular buttons, custom glyph buttons | **`Shrink Center`** (`4`) | **`Shrink Center`** (`4`) or fixed ratio | **Required**: Set height to native design height ($H$) | **Aspect ratio distortion**: Fixed-aspect graphics stretch into ovals or distorted rectangles when container dimensions exceed design proportions. |
| **`StyleBoxFlat`**<br>• Native vector fills and borders<br>• Engine-rendered shadows (`shadow_size`)<br>• Procedural corner radii | Standard pill/rectangle buttons, text buttons, dialog action buttons | `Shrink Center` (`4`) or `Fill` (`1`) | `Fill` (`1`) or `Expand / Fill` (`3`) | Minimum height/width to fit text and padding | **Safe to stretch**: Godot renders borders and corner radii procedurally; drop shadows expand outside the rect without affecting inner content proportions. |
| **`StyleBoxTexture` with 9-Slice**<br>• `texture_margin > 0` (configured 9-patch)<br>• Identical expand margins across all states | Stretchable textured buttons, custom frames, window titlebars | `Shrink Center` (`4`) or `Fill` (`1`) | `Fill` (`1`) or `Expand / Fill` (`3`) | Minimum size $\ge$ combined texture margins | **Safe to stretch**: 9-slice corners retain native scale while center and edges stretch uniformly. |

### Identifying Buttons That Require `Shrink Center`

Inspect the button's exported `.tres` StyleBox files or configuration:
1. **Does the button use `StyleBoxTexture`?**
2. **Does the `hover` or `pressed` StyleBox define `expand_margin_*` while `normal` does not?**
3. **Is the button an icon or fixed-aspect shape without 9-slice margins?**

If **yes** to any of these, the button **must** use `Shrink Center` in game layout containers:

```ini
# In .tscn scene files:
custom_minimum_size = Vector2(design_width, design_height)
size_flags_vertical = 4
size_flags_horizontal = 4
```

### How to Apply in the Godot Editor

1. Select the button node in your scene tree.
2. In the **Inspector**, expand **Control -> Layout -> Container Sizing**.
3. Under **Vertical**, change from `Fill` to **`Shrink Center`**.
4. If the button has a fixed width or 1:1 aspect ratio, set **Horizontal** to **`Shrink Center`** as well.
5. Set **Custom Minimum Size** to the button's native design dimensions ($W \times H$).

---

## Getting Started

### Prerequisites
- **Godot 4.x** (developed and verified on Godot 4.8).
- **Optional — Inkscape** (recommended for baking complex Figma multi-filter SVGs such as inner shadows and `color-dodge` glows; auto-detected on standard Windows/macOS/Linux install paths, with Python `resvg_py` as fallback).
- **Anomaly Aces Addon Dependencies** (when working in this full plugin workspace):
  - `anomalyAcesAddonManager` manages companion utilities (`anomalyAcesLog`, `anomalyAcesTable`, `anomalyAcesUtil`).
  - If those gitignored dependency folders are not yet installed, follow the bootstrap instructions inside `addons/anomalyAcesAddonManager/INSTALL.md`.

### Enabling the Plugin
1. Open the project in the Godot Editor.
2. Go to **Project → Project Settings → Plugins**.
3. Enable **Ace Theme Generator** (and companion Anomaly Aces addons if present).
4. Click the **Theme Gen** tab in Godot's main top toolbar.

---

## Typical Workflow
1. **Configure Export Settings**: Set your **Images Folder**, **Fonts Folder**, **Metadata File** (`metadata.json`), and **Output Theme File** (e.g., `res://.../Themes/MyTheme/MyTheme.tres`). Optionally set an **External Project Folder** for your game project.
2. **Build Theme Parts**:
   - Select a **Control Type** (and optionally check **Custom Type** to create a variation).
   - Pick a **Property Type** and **Property Name**, then assign a value or check **Build from Metadata** to generate a `StyleBox` / `Icon` directly from a Figma SVG.
   - Click **Add / Update Override** and inspect the result immediately in the **Live Theme Preview** (toggle **Transparency Grid** to inspect translucent assets).
3. **Export & Sync to Your Game**:
   - Click **Generate Godot Theme** to build the portable theme package and `theme_preview.tscn`.
   - Click **Copy Theme to External Project** (or enable **Auto-copy on Generate**) to push the updated theme straight into your game project without overwriting its `.import` files or existing resource UIDs.

---

## Addon Architecture (`addons/anomalyAcesThemeGenerator/`)

| File | Responsibility |
| --- | --- |
| `anomalyAcesThemeGenerator.gd` | `EditorPlugin` entry point registering the **Theme Gen** main-screen view. |
| `Scenes/AceThemeGenerator/AceThemeGenerator.gd` | Main UI controller, scaling, checkerboard backdrop, external export controls, and status bar. |
| `Scenes/AceThemeGenerator/Scripts/ThemeConfig.gd` | `config.json` persistence, migration, synchronization, and theme config import. |
| `Scenes/AceThemeGenerator/Scripts/ThemePartsManager.gd` | CRUD operations on `theme_parts`, property discovery, and Parts Builder UI bindings. |
| `Scenes/AceThemeGenerator/Scripts/StyleboxBuilder.gd` | Figma metadata + SVG parser, `StyleBoxFlat` / `StyleBoxTexture` generation, icon extraction, and manual override/UID preservation. |
| `Scenes/AceThemeGenerator/Scripts/SvgUtils.gd` | SVG filter cleaning, opacity & multiply blend-mode extraction, `DPITexture` reimport, and Inkscape/`resvg_py` filter baking. |
| `Scenes/AceThemeGenerator/Scripts/ThemeBuilder.gd` | Compiles `theme_parts` and variations into a native Godot `Theme` resource with state fallbacks and margin alignment. |
| `Scenes/AceThemeGenerator/Scripts/ThemePreview.gd` | Live preview instantiation, Figma dimension sizing, interactive state preview, scaling, and inline text editing. |
| `Scenes/AceThemeGenerator/Scripts/ThemeExporter.gd` | Self-contained relative-path packaging, UID preservation, standalone `theme_preview.tscn` export, and external project directory sync. |
| `Scenes/AceThemeGenerator/Scripts/DialogUtils.gd` | Resource (`res://`) and filesystem (`ACCESS_FILESYSTEM`) browse dialogs and warning popups. |
