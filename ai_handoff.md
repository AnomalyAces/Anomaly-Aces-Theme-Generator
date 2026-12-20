# AI Handoff - Anomaly Aces Theme Generator

This file contains the complete context, architectural choices, constraints, and current status of the Godot Theme Generator addon. It is designed to help another AI coding agent resume development on this repository on any machine.

*Last Updated: 2026-12-20*

---

## 1. Project Context & Purpose
The project is a Godot 4.x editor plugin/addon called **Anomaly Aces Theme Generator** (**Theme Gen**) located in `addons/anomalyAcesThemeGenerator/`.
* **Input**: Figma metadata files (`metadata.json`), local SVG image assets, local fonts, and Theme Parts Builder configurations (`config.json`).
* **Output**: A portable, self-contained native Godot `Theme` resource (`.tres` or `.theme`) with relative paths, bundled `ResourceFiles/`, `Images/`, `Fonts/`, `Metadata/`, `config.json`, an exported `theme_preview.tscn` standalone preview scene, and optional direct sync to an external Godot project folder.

### Environment & Workspace Paths (Current Machine)
* **Active Godot Project Repo (`C:`)**: `C:\Users\Jerek\Documents\Anomaly Aces\Anomaly Aces Plugins\Anomaly-Aces-Theme-Generator` — this is the copy actively opened in Godot and holds the full `CoTO` working theme (65 `.tres` files, 23 variations, `Fonts/Inter/static/`).
* **Git / Workspace Repo (`D:`)**: `D:\Anomaly Aces Files\Anomaly Aces Projects\Godot Plugins\Anomaly-Aces-Theme-Generator` — always keep plugin scripts and docs synced across **both** `C:` and `D:`.
* **Downstream Game Project (`CoTO`)**: `C:\Users\Jerek\Documents\Anomaly Aces\chronicles-of-the-origin\Godot\Clients\4.8\Desktop\Theme\CoTO\CoTO.tres`
* **Godot 4.8 Headless Console**: `C:\Users\Jerek\Desktop\Development Software\Godot\Godot_v4.8-stable_win64_console.exe`
* **Inkscape CLI (SVG Filter Baker)**: `C:\Program Files\Inkscape\bin\inkscape.com` (Python 3.14 on this machine does not have `resvg_py` installed; Inkscape CLI is the primary baker).

---

## 2. Completed Work & Architecture

### A. Modular Refactoring of Monolithic Controller
* Refactored the monolithic 3,187-line `AceThemeGenerator.gd` into an **Orchestrator + RefCounted Composition Architecture** with **8 dedicated helper scripts** in `addons/anomalyAcesThemeGenerator/Scenes/AceThemeGenerator/Scripts/`:
  - `DialogUtils.gd`: Resource (`res://`) and OS filesystem (`ACCESS_FILESYSTEM`) picker dialogs & warning popups.
  - `StyleboxBuilder.gd`: Figma metadata-driven `StyleBoxFlat` & `StyleBoxTexture` compilation, icon extraction, and override/UID preservation.
  - `SvgUtils.gd`: SVG scanning, filter cleaning, opacity/multiply extraction, `DPITexture` reimporting, and Inkscape/`resvg_py` filter baking.
  - `ThemeBuilder.gd`: Native Godot `Theme` assembly in memory, button focus/pressed fallbacks, and margin alignment.
  - `ThemeConfig.gd`: `config.json` load, save, migration, directory creation, sync, and JSON import with relative path re-basing.
  - `ThemeExporter.gd`: Native `.tres` saving, portable relative-path packaging, UID preservation, standalone `theme_preview.tscn` export, and external project directory sync.
  - `ThemePartsManager.gd`: Theme parts CRUD, Parts Tree rendering, filtered property discovery, and deduplication.
  - `ThemePreview.gd`: Live preview grid generation, control family grouping, state freezing, Figma dimension sizing, scaling, and inline text editing.

### B. Ground Truth SVG Aspect Ratio, Component Sizing & Preview UX
* **Figma Metadata Suffix Stripping**: Fuzzy suffix stripping (`_regular`, `_hover`, `_pressed`, `_disabled`, `_normal`) and word matching in `ThemePreview._lookup_metadata_dimensions()`.
* **Texture Size Ground Truth**: Prioritizes `StyleBoxTexture.texture.get_size()` minus `expand_margin` padding in `resolve_design_dimensions()` to prevent aspect-ratio stretching.
* **Control Type Family Grouping**: Groups controls by base engine class (`BUTTON CONTROLS`, `HSLIDER CONTROLS`, etc.), base class first and variations alphabetically.
* **Resizable Settings Panel & Scale Presets**: Full 0%–100% `HSplitContainer` dragging, `Settings Size` presets (`20%`, `50%`, `80%`, `100%`), resolution/percentage `Scale` presets (`Match Window`, `Match Screen`, 4K/2K/1080p/900p/720p, 25%–200%, Custom), and in-place double-click text editing.
* **Persistent Status Bar**: Moved to the bottom of `RightPanel` below `PreviewArea` (always visible), with loading (`⏳` + busy cursor) and completion (`✓`) states wired across override actions, StyleBox builds, preview updates, and theme exports.

### C. Alpha Transparency, Multiply Blending & Multi-Filter SVG Baking (2026-12-20)
* **SVG Alpha & Multiply Blend Preservation (`SvgUtils.gd`, `StyleboxBuilder.gd`)**:
  - Added `extract_svg_opacity()`, `has_svg_filters()`, `has_multiply_blend_mode()`, `restore_svg_filters_in_memory()`, `_find_inkscape_executable()`, and `bake_filtered_svg_to_png()` (Inkscape CLI `--export-area-drawing`, with `resvg_py` fallback).
  - Updated `clean_svg_filters()` to normalize `<g opacity="X" style="mix-blend-mode:Y"><rect .../></g>` into `<rect ... fill-opacity="X" data-blend-mode="Y"/>`.
  - `_build_stylebox_flat()` applies a `0.16` dark-UI multiply approximation factor to RGB channels when `has_multiply_blend_mode()` is true (keeping alpha intact), so Figma's `Info_Background.svg` (`#003B47` @ `0.68` multiply) renders as `Color(0, 0.037, 0.0445, 0.68)` matching the Figma design.
  - Fixed `has_existing_fill` regex in `_build_stylebox_texture()` so `<svg ... fill="none">` no longer injects opaque `figma_bg_inject` rects behind `<path>` SVGs.
  - Multi-filter SVGs (such as `Title_1-Star.svg`, `Title_2-Star.svg`, `Title_3-Star.svg`) bake to `*_Composited.png` and embed the `ImageTexture` directly inside `.tres` (zero external PNG dependency).
  - Merged 29 missing Figma entries (`Info_Background.svg`, `Title_1/2/3-Star.svg`, etc.) into `working/Themes/CoTO/Metadata/metadata.json` (94 total entries).

### D. Button StyleBox Parity, Universal Focus State, Font Support & Safe Re-Export (2026-12-20)
* **Whole-Word Keyword Matching & Pill `StyleBoxFlat` Detection (`StyleboxBuilder.gd`)**:
  - Added `_extract_filename_tokens()` (splitting `_`, `-`, spaces, `.`, and camelCase) so icon keywords like `"back"` match `BackButton`/`back_arrow` without false-matching `"Info_Background.svg"` or `"Stats_Progress_Bar_Background.svg"`.
  - Added `_is_simple_rounded_rect_or_pill_svg()` so single-contour uniform-stroke/fill pill and rounded-rect SVGs (`Button_-_Regular.svg`, `Button_-_Disabled.svg`, `Info_Background.svg`) generate `StyleBoxFlat` (`corner_radius = min(w, h) / 2`, `corner_detail = 12`, transparent `bg_color`, matching stroke color).
* **Universal Button `focus` State + `Button` Fonts (`ThemePartsManager.gd`, `ThemeBuilder.gd`, `ThemePreview.gd`)**:
  - `ThemePartsManager._get_theme_property_names()` guarantees `focus`, `font`, and `font_size` slots for `Button` and `Button`-based variations (plus `tab_separation` for `TabBar`).
  - `ThemeBuilder.build_theme()` clears `_owner._preview._pass_sb_cache` before building (fresh disk loads while sharing `ExtResource` IDs for shared `.tres` paths), automatically falls back `focus` -> `hover` and `pressed` -> `hover` on all `Button` / `Button` variations, and aligns `focus` content margins alongside `hover`/`pressed`/`disabled`.
  - `ThemePreview.get_configured_states()` omits redundant `(Focus)` preview cards on buttons when `focus` uses the exact same stylebox as `hover`.
  - Updated `CoTO` working theme (`C:` and `D:`): `normal_button.tres` and `disabled_button.tres` upgraded to `StyleBoxFlat` pills (`corner_radius = 30`, `corner_detail = 12`, `border_width = 2`, `content_margin = 6/4`), `Button` configured with `Fonts/Inter/static/Inter_18pt-Medium.ttf` at size `18`, and all 11 button controls on `C:` (8 on `D:`) configured with explicit `focus` matching `hover`.
* **Non-Destructive Re-Export, Nested Font Paths & UID Preservation (`StyleboxBuilder.gd`, `ThemeExporter.gd`)**:
  - **Fixed critical clobber bug in `ThemeExporter.gd`**: Source StyleBox resolution now prefers `old_sb_path` (`working/Themes/CoTO/ResourceFiles/...`) BEFORE legacy `working/ResourceFiles/` fallback so stale files never overwrite theme styleboxes on export.
  - Preserves nested font subdirectories (e.g., `Fonts/Inter/static/Inter_18pt-Medium.ttf`) instead of flattening fonts into `Fonts/`.
  - Rebuilding/re-exporting preserves manual non-zero `texture_margin_*` (9-slice), `expand_margin_*`, and manual `StyleBoxFlat` conversions (never downgrades `StyleBoxFlat` back to `StyleBoxTexture`).
  - Strips `uid="uid://..."` ONLY on `[ext_resource ...]` lines (preventing cross-project conflicts) while preserving `[gd_resource uid="uid://..."]` headers on `CoTO.tres` and `ResourceFiles/*.tres`. Does NOT copy `.import` files.
  - Margin alignment helpers (`_align_*_margins_on_disk()`) deduplicate shared file paths and skip saving when margins already match (idempotent re-exports).

### E. Live Preview Transparency Grid & External Project Export (2026-12-20)
* **Transparency Grid Toggle (`AceThemeGenerator.gd`, `ThemeConfig.gd`)**:
  - Added **Transparency Grid** checkbox in `PreviewHeaderBox` controlling a DPI-scaled dark checkerboard `TextureRect` (`#282E36` / `#485260`, child index `0` of `PreviewArea`, `EXPAND_IGNORE_SIZE` + `STRETCH_TILE`), persisted as `preview_checkerboard` in `config.json`.
* **External Project Export (`AceThemeGenerator.gd`, `DialogUtils.gd`, `ThemeConfig.gd`, `ThemeExporter.gd`)**:
  - Added **External Project Folder** + **Browse...** (`DialogUtils.browse_filesystem_dir()` using `ACCESS_FILESYSTEM`), **Auto-copy on Generate** checkbox, and **Copy Theme to External Project** button inside **Export Settings**, persisted as `external_export_dir` and `auto_copy_external` in `config.json`.
  - `ThemeExporter.copy_theme_to_external_dir()` recursively copies the packaged theme folder to any external directory on disk while skipping `.import`/`.tmp` files and preserving destination `[gd_resource uid="uid://..."]` headers.
  - Pre-configured `C:`'s `CoTO` `config.json` with the CoTO game folder and copied + verified the updated `CoTO` theme in the game project (`11/11` button focus states, `StyleBoxFlat` pills, `Inter_18pt-Medium.ttf`, and dark multiply-matched `InfoBackgroundPanelContainer`).

### F. Documentation Updates (2026-12-20)
* Rewrote `README.md` at repo root and added `addons/anomalyAcesThemeGenerator/README.md` (synced across `C:` and `D:`) covering all current features, workflow, Inkscape baking prerequisite, and script architecture.

---

## 3. Key Godot 4.x Constraints & Gotchas

* **@export_file Syntax**: Godot 4.x requires separate arguments for multiple extensions (`@export_file("*.tres", "*.theme")`).
* **Popup Node Dialog Type-Safety**: `EditorInterface.popup_create_dialog()` requires `blocklist` strictly typed as `Array[StringName]`.
* **StyleBox Expand Margin vs. Shadow Size Padding**: Subtract `expand_margin` from raw texture sizes in preview sizing so inner body dimensions remain exact.
* **UID Stripping Scope**: Strip `uid="uid://..."` ONLY on `[ext_resource ...]` lines in packaged files — never strip `[gd_resource uid="uid://..."]` headers, and never copy `.import` files between folders/projects.
* **Startup SpinBox Signal Recursion (Known Minor Quirk)**: `ThemeConfig.load_config()` sets `preview_*_spin.value` before `_owner._config_loaded = true`, which triggers `save_config()` -> `ensure_config_loaded()` -> `load_config()` ~3–4 times during init. Safe to optimize later by using `set_value_no_signal()` inside `load_config()`.
* **Uncommitted Changes on `D:`**: Today's script and documentation edits on `D:` are verified and in sync with `C:` but have not yet been committed to git (leave committing to the user unless asked).

---

## 4. File Map & Locations
* **Main Generator Orchestrator**: [AceThemeGenerator.gd](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/Scenes/AceThemeGenerator/AceThemeGenerator.gd)
* **Generator UI Scene**: [AceThemeGenerator.tscn](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/Scenes/AceThemeGenerator/AceThemeGenerator.tscn)
* **Helper Scripts Directory**: [Scripts/](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/Scenes/AceThemeGenerator/Scripts)
  - [DialogUtils.gd](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/Scenes/AceThemeGenerator/Scripts/DialogUtils.gd)
  - [StyleboxBuilder.gd](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/Scenes/AceThemeGenerator/Scripts/StyleboxBuilder.gd)
  - [SvgUtils.gd](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/Scenes/AceThemeGenerator/Scripts/SvgUtils.gd)
  - [ThemeBuilder.gd](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/Scenes/AceThemeGenerator/Scripts/ThemeBuilder.gd)
  - [ThemeConfig.gd](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/Scenes/AceThemeGenerator/Scripts/ThemeConfig.gd)
  - [ThemeExporter.gd](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/Scenes/AceThemeGenerator/Scripts/ThemeExporter.gd)
  - [ThemePartsManager.gd](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/Scenes/AceThemeGenerator/Scripts/ThemePartsManager.gd)
  - [ThemePreview.gd](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/Scenes/AceThemeGenerator/Scripts/ThemePreview.gd)
* **Documentation**:
  - [README.md](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/README.md) & [addons/anomalyAcesThemeGenerator/README.md](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/README.md)
  - [USER_GUIDE.md](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/USER_GUIDE.md)
  - [DEVELOPER_GUIDE.md](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/DEVELOPER_GUIDE.md)
* **Internal State config**: [config.json](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/working/config.json)
* **Plugin Manifest**: [plugin.cfg](file:///d:/Anomaly%20Aces%20Files/Anomaly%20Aces%20Projects/Godot%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesThemeGenerator/plugin.cfg)

---

## 5. Potential Next Steps
* Optimize `ThemeConfig.load_config()` spinbox updates to use `set_value_no_signal()` to eliminate the 3–4× redundant startup `load_config()` recursion.
* Update `USER_GUIDE.md` and `DEVELOPER_GUIDE.md` if needed to match the newly added Transparency Grid, External Project Export, Inkscape filter baking, and safe re-export behaviors documented in `README.md`.
* Extend `theme_preview.tscn` with composite sample layouts (e.g., settings panels or character select menus) and optional Figma layout/padding parsing.
