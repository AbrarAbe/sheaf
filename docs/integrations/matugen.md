# Matugen runtime theme

Sheaf can derive its Quire-compatible theme from your wallpaper using
[Matugen](https://github.com/InioX/matugen), the Material You color generator.
Matugen reads a wallpaper image, produces a Material 3 light/dark palette, and
writes it to a JSON file Sheaf watches at runtime. Sheaf never invokes the
Matugen CLI itself — Matugen does the work, Sheaf just picks up the result.

## Why

Matugen themes the whole app from one source image, so the accent, surfaces,
and text adapt to your wallpaper instead of Sheaf's fixed Quire, Graphite, and
Sepia worlds. It is optional: without a valid palette, the Matugen world falls
back to Quire and the app still starts cleanly.

## Prerequisites

- Matugen installed (`matugen --version`). See the
  [Matugen getting-started guide](https://iniox.github.io/docs/matugen/getting-started/).
- A wallpaper image to derive the palette from.
- The Sheaf template at `assets/matugen/sheaf.json` (ships with the app).

## In-app setup

Open **Settings → Appearance** and select **Matugen**. The choice shows one
of three statuses:

- **Ready** — Sheaf found a valid generated palette.
- **Not configured** — `~/.config/sheaf/sheaf.json` does not exist yet.
- **Invalid palette** — the file exists but does not match the contract.

When setup is incomplete, the Appearance page shows a setup card. **Copy setup
commands** copies a script that installs the bundled template and prints the
`config.toml` block. Run the script, add the printed block to your Matugen
config, generate a palette, then return to Sheaf and choose **Recheck**.
Sheaf never edits your existing Matugen configuration automatically.

## Manual setup

If you prefer to configure the files yourself, copy Sheaf's Matugen template
into Matugen's templates directory:

```bash
mkdir -p ~/.config/matugen/templates
cp assets/matugen/sheaf.json ~/.config/matugen/templates/sheaf.json
```

The template expands the compact contract Sheaf parses — a root object with a
`light` and a `dark` Material 3 role map. Each role reads
`colors.<role>.<mode>.hex`, e.g. `{{ colors.primary.light.hex }}`, so a single
run emits both modes.

## 2. Register the template in Matugen's config

Add a `[templates.sheaf]` entry to `~/.config/matugen/config.toml`:

```toml
[templates.sheaf]
input_path = '~/.config/matugen/templates/sheaf.json'
output_path = '~/.config/sheaf/sheaf.json'
```

- `input_path` — the template you copied in step 1.
- `output_path` — where Matugen writes the generated palette. This is the file
  Sheaf reads (matching the service default `~/.config/sheaf/sheaf.json`).

## 3. Generate the palette

Run Matugen on your wallpaper:

```bash
matugen image /path/to/wallpaper.jpg
```

This regenerates `~/.config/sheaf/sheaf.json`. Sheaf detects the file change
and applies the new palette live. To skip the scheme/mode prompt, pass
`--type scheme-smart --mode smart`:

```bash
matugen image /path/to/wallpaper.jpg --type scheme-smart --mode smart
```

## 4. Select Matugen in Sheaf

Open **Settings → Appearance → Theme world** and choose **Matugen**. The picker
persists the choice. Before a valid palette exists, Matugen resolves to Quire
without changing the stored world id — it is a fallback, not an error.

## Contract

Sheaf expects the generated file to be a root JSON object with a `light` and a
`dark` map, each mapping Material 3 roles to a `#RRGGBB` (or `#AARRGGBB`) hex
string.

The original eight roles remain required:

`primary`, `on_primary`, `primary_container`, `surface`, `on_surface`,
`on_surface_variant`, `outline_variant`, `error`

The bundled template also emits these optional expanded roles:

- Primary: `on_primary_container`
- Secondary: `secondary`, `on_secondary`, `secondary_container`,
  `on_secondary_container`
- Tertiary: `tertiary`, `on_tertiary`, `tertiary_container`,
  `on_tertiary_container`
- Error: `on_error`, `error_container`, `on_error_container`
- Surfaces and outlines: `outline`, `surface_container_lowest`,
  `surface_container_low`, `surface_container`, `surface_container_high`,
  `surface_container_highest`

New palettes therefore expose distinct primary, secondary, and tertiary
accents in Sheaf's Material `ColorScheme`. Existing palette files that contain
only the original eight roles remain valid: Sheaf derives the missing roles from
the primary palette and keeps the previous Matugen appearance.

A missing, malformed, incomplete, or transiently unreadable file keeps the last
valid palette and never surfaces a startup error.

### Updating an existing installation

After upgrading Sheaf, copy the bundled template again and regenerate the
palette to receive the secondary and tertiary roles:

```bash
cp assets/matugen/sheaf.json ~/.config/matugen/templates/sheaf.json
matugen image /path/to/wallpaper.jpg --type scheme-smart --mode smart
```

Regeneration is optional for compatibility; an existing eight-role palette
continues to work unchanged.

## Reverting

Select any built-in world (Quire, Graphite, or Sepia) in Appearance to stop
using the Matugen palette. Matugen keeps watching the file, but it only applies
while Matugen is the selected world.
