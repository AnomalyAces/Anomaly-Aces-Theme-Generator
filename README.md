# Anomaly Aces Theme Generator

Given a collection of assets and a JSON file with metadata, this project creates a Godot Theme that is ready for import in the game engine.

## Features

- **Metadata-Based StyleBox Builder**: Auto-compiles SVG assets and Figma shadow/blur effects into native Godot `StyleBoxFlat` or `StyleBoxTexture` resources.
- **Live Preview Panel**: Real-time rendering of compiled theme elements inside Godot. Features customizable columns and dynamic item width settings (including automatic 1:1 Figma design dimension matching).
- **Configurable Preview Font Sizes**: Includes a `Font Size` SpinBox in the preview header to scale preview text and group title headers dynamically.
- **In-Place Text Editing**: Double-click on any preview button, line edit, or label to type custom strings directly on top of the elements, persisting your text choices automatically.
- **DPI Layout & Text Clipping**: Integrates editor theme inheritance for high-DPI scaling and text clipping (`clip_text`) on constrained elements to prevent text-stretching.
- **SVG Filter Stripping**: Strips unsupported Figma `<filter>` attributes on import to bypass Godot's ThorVG rendering limitations, preserving custom shapes (like circles and arrow cutouts).
- **Automatic Expand Margins**: Matches Figma drop shadow boundaries to `StyleBoxTexture` expand margins, drawing glows outside the borders without shrinking or stretching the core shapes.
- **Self-Contained Theme Packaging**: Generating/compiling a theme automatically copies and packages the theme file along with all referenced styleboxes, SVG textures, `.import` configs, and fonts to subfolders relative to the output path, rewriting all `res://` paths in-place.
- **Standalone Preview Scene Export**: Automatically exports a standalone `theme_preview.tscn` styled with your packaged theme, ready to be opened in Godot or loaded in the default Theme Editor preview pane.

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

### Prerequisites & Dependencies Installation

This project depends on the **Anomaly Aces Addon Manager** and its companion utilities (`anomalyAcesLog`, `anomalyAcesTable`, `anomalyAcesUtil`). Because these dependency folders are gitignored in this repository, you must install them before enabling the plugins in Godot.

To install the dependencies:
1. Ensure the `anomalyAcesAddonManager` folder is placed inside your `addons/` directory.
2. Follow the bootstrap and installation instructions inside [INSTALL.md](file:///c:/Users/Jerek/Documents/Anomaly%20Aces/Anomaly%20Aces%20Plugins/Anomaly-Aces-Theme-Generator/addons/anomalyAcesAddonManager/INSTALL.md) of the `anomalyAcesAddonManager` folder to download and install all companion addon dependencies automatically.

The dependencies managed by the addon manager are:
- `anomalyAcesLog`: Logger utility for Anomaly Aces projects.
- `anomalyAcesTable`: Table data structure and presentation utilities.
- `anomalyAcesUtil`: Common utilities and helpers.

> [!NOTE]
> In the near future, you will be able to install and update the **Anomaly Aces Addon Manager** directly from the **Godot Asset Library / Store**.

### Enabling the Addons

To use these tools:
1. Open the project in the Godot Editor.
2. Navigate to **Project -> Project Settings -> Plugins**.
3. Toggle the **Enable** checkbox for **Ace Theme Generator** and any of the **Anomaly Aces** addons you wish to use.
