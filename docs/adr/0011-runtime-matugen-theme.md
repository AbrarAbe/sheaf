# ADR 0011: Runtime Matugen theme through a generated JSON contract

- Status: accepted
- Date: 2026-12-06
- Related spec story: 74

## Context

Matugen generates Material 3 light/dark palettes from a wallpaper or source
color and writes them through user-configured templates. It is an external
Linux tool, not a Flutter runtime dependency.

The theme registry in `lib/theme/worlds.dart` historically contained only
curated, hand-tuned worlds. A runtime-generated palette cannot live in that
static registry without coupling it to global mutable state.

## Decision

Add a `Matugen` theme world backed by a separate `MatugenThemeService`.

- Sheaf reads `~/.config/sheaf/sheaf.json`.
- The file uses a compact contract with `light` and `dark` role maps containing
  `primary`, `on_primary`, `primary_container`, `surface`, `on_surface`,
  `on_surface_variant`, `outline_variant`, and `error`.
- Colors accept `#RRGGBB` and `#AARRGGBB`.
- The service retains the last valid palette. Missing, malformed, incomplete,
  or transiently unreadable files never fail app startup.
- The service watches the containing directory, which handles Matugen's
  atomic write-and-replace workflow.
- `SheafApp` listens to the service. When `matugen` is the selected world, a
  valid palette supplies both light and dark themes; without one, the world
  resolves to Quire while preserving the persisted world id.
- Sheaf maps the palette through the existing `buildTokens` theme path so
  typography, component themes, and `QuireColors` remain consistent.
- Sheaf does not invoke Matugen or select a wallpaper/source color.
- Appearance reports `Ready`, `Not configured`, or `Invalid palette` beside
  the Matugen chip. An incomplete setup shows a card with **Copy setup
  commands** and **Recheck**. The copied script installs the bundled template
  and prints the TOML block; it does not modify the user's existing
  `config.toml` automatically. Theme choices are compact cards with
  three-swatch accent/surface/text previews; runtime status uses a semantic
  colored dot.

## Consequences

Users can keep Sheaf synchronized with a Matugen-managed wallpaper theme by
regenerating `~/.config/sheaf/sheaf.json`. The palette is not bundled and
Matugen remains optional. The explicit JSON contract is stable, testable, and
can later be extended with additional optional Material 3 roles without
coupling Sheaf to Matugen's full diagnostic JSON output.
