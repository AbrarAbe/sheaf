# Implementation Plan: Sheaf v0.3.8 — "explicit"

A five-task interaction bundle derived from `docs/spec.md` v0.3.8. It makes
destructive actions explicit, adds practical file operations, reorganizes
Settings into category pages, and fixes the nested-empty-list preview bug.
Each task lands as its own Conventional Commit behind `flutter analyze` +
`flutter test`.

Branch: `feature/v0.3.8` (bundle — several related behaviors reviewed as one
release unit).

Estimated scope: **L** (cross-cutting UI and vault behavior across several
subsystems).

## Baseline

- Branch at planning time: `main`, commit `df0a391`.
- `flutter test` on 2026-12-06: **453 tests passed**, no failures or skips.
  The run printed two non-fatal `get language error:Null check operator used
  on a null value` messages while loading
  `test/ui/editor/markdown_preview_test.dart`; the suite still ended with
  `All tests passed!`.
- Pre-existing and out of scope: `pubspec.lock` was already modified before
  planning (`test_api` 0.7.14→0.7.15, `vector_math` 2.4.3→2.4.4). Do not
  include it in a v0.3.8 task commit.
- GitNexus index: commit `df0a391`, 1,970 nodes / 4,553 edges / 163 flows.
  The system runner is read-only, so use the writable npx runner documented
  below and re-index before the pre-commit graph check.

## Decisions confirmed by the user

- Directory actions are separate context-menu actions: `Trash` and permanent
  `Delete`. No new visible hover buttons are required in v0.3.8.
- Permanent directory deletion requires a destructive, irreversible warning.
- `Duplicate` and `Copy path` are note-context-menu actions in v0.3.8.
- `Copy path` copies the note's **absolute filesystem path** to the
  clipboard; it does not write a file.
- Settings uses a left category sidebar at all widths.
- The bullet bug is in Preview: a parent bullet disappears when followed by
  an empty indented sub-bullet.

## Overview

- **Explicit directory destruction.** The directory context menu now mirrors
  the note list's two-stage vocabulary: recoverable `Trash` versus permanent
  `Delete`. The permanent path bypasses `.trash` and requires an irreversible
  confirmation.
- **Useful note actions.** A note can be duplicated beside the original, or
  its absolute path can be copied for use in a terminal, editor, or file
  picker.
- **Navigable Settings.** Appearance, Notes, Vault, and Keyboard Shortcuts
  become separate pages selected from a persistent left sidebar.
- **Reliable nested-list preview.** The current Markdown parser drops a
  parent's text when an empty indented child marker follows it. The fix is
  applied at the rendering boundary without changing the note source.

## Architecture Decisions

- **Keep `deleteFolder` as the trash operation.** Its current name is
  misleading, but changing an existing public method would create avoidable
  compatibility churn. Add an explicit
  `VaultRepository.deleteFolderForever(relPath)` and
  `VaultController.deleteFolderForever(relPath)` for the permanent path;
  route the existing `deleteFolder` call to the `Trash` menu action. A future
  rename may use GitNexus `rename`, not find-and-replace.
- **Permanent directory deletion is direct and explicit.** The new repository
  method recursively removes the directory and does not create a `.trash`
  entry. It also removes pins whose paths are inside the deleted directory,
  preventing stale metadata.
- **Duplicate is a sibling note.** The repository reads the source body,
  creates a new `.md` file in the same directory, and uses the existing
  uniqueness convention (`name.md`, then `name-2.md`, `name-3.md`, …). The
  duplicate inherits the body but not the pin. The original file and pin are
  untouched.
- **Copy path is a UI/clipboard concern.** The UI resolves the owning vault's
  absolute path and calls `Clipboard.setData`; no repository/controller API
  is added for it.
- **Settings category state is local.** `_SettingsDialog` becomes stateful
  and holds the selected category in memory only. The public
  `showSettingsDialog(context, controller, {pickFolder})` signature and both
  shell call sites remain stable. No `AppSettings` field or persisted-schema
  migration is introduced.
- **Settings sections are separate public widgets.** Appearance, Notes,
  Vault, and Keyboard Shortcuts each live in their own file under
  `lib/ui/dialogs/widgets/`; the navigation shell remains in
  `lib/ui/dialogs/settings_dialog.dart`. The sidebar uses the app's existing
  `Entry` visual pattern but gets a settings-specific public widget file.
- **The Preview fix is a renderer-input compatibility transform.** The
  Markdown 7.3.1 AST drops the parent text for an empty nested list item:
  `- Parent text` + `  - ` parses to a parent `<li>` containing only the
  nested `<ul>`. The fix inserts an invisible zero-width space (U+200B) into
  empty list markers in the **preview input only**. The note buffer and file
  on disk remain byte-for-byte unchanged. The transform must skip fenced code
  blocks and inline code.
- **No new dependencies.** The Preview fix uses the already-installed
  `markdown` package behavior and existing project utilities.

## Tasks

Each task = one checkbox group = one commit. All tasks are on
`feature/v0.3.8`.

### Task 1 — Separate directory Trash and permanent Delete

- [x] Add `VaultRepository.deleteFolderForever(String relPath)` that removes
      the directory recursively, creates no trash entry, and clears pins for
      paths beneath the deleted directory.
- [x] Add `VaultController.deleteFolderForever(String relPath)` that routes
      to the owning repository, clears a selected scope equal to or beneath
      the deleted path, refreshes the vault, and leaves the existing
      `deleteFolder` trash path intact.
- [x] Change the directory context menu to expose separate `Trash` and
      `Delete` entries. `Trash` keeps the existing recoverable behavior;
      `Delete` is destructive and uses `delete_forever` semantics.
- [x] `Trash` keeps the existing folder-to-trash confirmation and is
      recoverable from the Trash view. `Delete` shows a separate confirmation
      that names the directory, states that all contents are permanently
      removed, and states that the action cannot be undone.
- [x] Both actions run behind the existing loading overlay. Permanent delete
      shows a completed-action toast but no Undo action; trash may show an
      Undo toast only if the current note-list restoration pattern can be
      reused without changing its public API (otherwise Trash remains
      recoverable through the Trash view).
- [x] `analyze_files`/`flutter analyze` clean; `flutter test` green relative
      to the 453-test baseline.
- **Acceptance criteria:**
  - [x] The directory context menu contains distinct `Trash` and `Delete`
        entries.
  - [x] `Trash` creates one recoverable folder trash entry and can be
        restored with its contents.
  - [x] `Delete` removes the directory recursively, creates no trash entry,
        and cannot be restored.
  - [x] Cancelling either confirmation performs no filesystem mutation.
  - [x] Permanent deletion clears stale pins under the deleted directory.
  - [x] A selected folder equal to or beneath the deleted directory returns
        to the all-notes scope.
- **Verification (TDD: yes):**
  - [x] `dart-add-unit-test` — repository tests for permanent recursive
        deletion, no trash entry, and pin cleanup.
  - [x] `dart-add-unit-test` — controller test for scope reset and refresh.
  - [x] `flutter-add-widget-test` — directory menu labels and both
        confirmation paths.
- **Files likely touched:**
  - `lib/data/vault_repository.dart`
  - `lib/logic/vault_controller.dart`
  - `lib/ui/sidebar/widgets/folder_row.dart`
  - `test/data/vault_repository_test.dart`
  - `test/logic/vault_controller_test.dart`
  - `test/ui/sidebar/folder_row_test.dart`
  - `test/helpers/spy_vault_controller.dart`
- **Impact / risk:** `VaultRepository` upstream impact is MEDIUM (22 impacted);
  `VaultController` is HIGH (20 impacted) and `VaultController.deleteFolder`
  is UNKNOWN in the graph, so its real callers must be confirmed by text
  search before editing. This is a HIGH-risk task: obtain explicit go/no-go
  before implementation, as required by the project graph gate.
- **Dependencies:** None.
- **Estimated scope:** M.

### Task 2 — Duplicate a note from the context menu

- [x] Add `VaultRepository.duplicateNote(String relPath)` that reads the
      source note, creates a unique sibling `.md` file in the same directory
      with identical body content, and returns the new note.
- [x] Add `VaultController.duplicateNote(String relPath)` that routes to the
      owning repository, refreshes the vault, and returns the duplicate.
- [x] Add `Duplicate` to the note context menu, placed before the destructive
      actions and near the non-destructive file operations.
- [x] The duplicate is not pinned; the original note and its pin state are
      unchanged. A success toast identifies the duplicate.
- [x] `analyze_files`/`flutter analyze` clean; `flutter test` green relative
      to the baseline.
- **Acceptance criteria:**
  - [x] `Duplicate` appears in the note context menu and creates exactly one
        sibling note.
  - [x] The duplicate body equals the source body.
  - [x] Filename uniqueness follows the existing convention when the source
        name already exists.
  - [x] The duplicate is unpinned and the original remains pinned if it was.
  - [x] The duplicate appears after refresh; the original file is unchanged.
- **Verification (TDD: yes):**
  - [x] `dart-add-unit-test` — repository duplicate body, same-directory
        placement, unique filename, and unpinned state.
  - [x] `dart-add-unit-test` — controller refresh/return behavior.
  - [x] `flutter-add-widget-test` — menu entry invokes duplicate once and
        reports success.
- **Files likely touched:**
  - `lib/data/vault_repository.dart`
  - `lib/logic/vault_controller.dart`
  - `lib/ui/note_list/widgets/note_row.dart`
  - `lib/ui/note_list/list_pane.dart`
  - `test/data/vault_repository_test.dart`
  - `test/logic/vault_controller_test.dart`
  - `test/ui/note_list/note_row_test.dart` or
        `test/ui/note_list/context_menu_test.dart`
  - `test/helpers/spy_vault_controller.dart`
- **Impact / risk:** `VaultRepository` MEDIUM and `VaultController` HIGH as in
  Task 1; `NoteRow` and `ListPane` upstream impact are LOW. Additive APIs are
  preferred to changing existing signatures. Obtain explicit go/no-go before
  implementation.
- **Dependencies:** None.
- **Estimated scope:** M.

### Task 3 — Copy a note's absolute path

- [x] Add `Copy path` to the note context menu beside `Duplicate`.
- [x] Resolve the selected note's owning-vault absolute path, copy it via
      `Clipboard.setData`, and show a confirmation toast.
- [x] Copying a path must not create, rename, or write any vault file.
- [x] `analyze_files`/`flutter analyze` clean; `flutter test` green relative
      to the baseline.
- **Acceptance criteria:**
  - [x] `Copy path` appears in the note context menu.
  - [x] The clipboard receives the note's absolute filesystem path, including
        its `.md` filename.
  - [x] No repository or controller mutation occurs.
  - [x] A confirmation toast is shown after a successful copy.
- **Verification (TDD: yes for the clipboard seam):**
  - [x] `flutter-add-widget-test` — mock the platform clipboard channel and
        assert the exact absolute path copied.
  - [x] Existing editor clipboard test pattern in
        `test/ui/editor/editor_pane_test.dart` is reused.
- **Files likely touched:**
  - `lib/ui/note_list/widgets/note_row.dart`
  - `lib/ui/note_list/list_pane.dart`
  - `test/ui/note_list/context_menu_test.dart`
- **Impact / risk:** `NoteRow` and `ListPane` upstream impact are LOW; this is
  UI-only and does not alter vault APIs.
- **Dependencies:** None; may land after Task 2 for a coherent context-menu
  commit, but the write scopes are otherwise independent.
- **Estimated scope:** S.

### Task 4 — Settings category sidebar and section extraction

- [x] Convert the settings dialog shell to stateful UI with a local selected
      category; default to `Appearance`.
- [x] Add a persistent left sidebar with `Appearance`, `Notes`, `Vault`, and
      `Keyboard Shortcuts`. It remains visible at every width.
- [x] Extract the four category bodies into separate public widget files
      under `lib/ui/dialogs/widgets/`:
      `appearance_settings.dart`, `notes_settings.dart`,
      `vault_settings.dart`, and `keyboard_shortcuts_settings.dart`.
- [x] Add the settings navigation entry as its own public widget file under
      the same widgets directory, following the existing `Entry` visual
      language without coupling settings to sidebar-specific behavior.
- [x] Keep `showSettingsDialog(context, controller, {pickFolder})` and its
      behavior stable. The injectable `pickFolder` seam continues to be used
      by the Vault page.
- [x] Selecting a category shows only that category's page. Category
      selection is not persisted.
- [x] Update existing settings widget tests to navigate to the relevant
      category before asserting that category's controls.
- [x] `analyze_files`/`flutter analyze` clean; `flutter test` green relative
      to the baseline.
- **Acceptance criteria:**
  - [x] The dialog shows four sidebar categories in a stable order.
  - [x] `Appearance` is selected initially and shows theme, type size, zoom,
        and window-control settings.
  - [x] `Notes`, `Vault`, and `Keyboard Shortcuts` each show only their own
        controls.
  - [x] The sidebar is present in both wide and narrow viewport tests.
  - [x] Existing setting changes still persist through the same controller
        setters.
  - [x] No `AppSettings` JSON field is added or migrated.
- **Verification (TDD: no for pure layout; behavior-first widget tests):**
  - [x] `flutter-add-widget-test` — category navigation, content isolation,
        narrow-width sidebar, and existing persistence scenarios.
- **Files likely touched:**
  - `lib/ui/dialogs/settings_dialog.dart`
  - `lib/ui/dialogs/widgets/appearance_settings.dart` (new)
  - `lib/ui/dialogs/widgets/notes_settings.dart` (new)
  - `lib/ui/dialogs/widgets/vault_settings.dart` (new)
  - `lib/ui/dialogs/widgets/keyboard_shortcuts_settings.dart` (new)
  - `lib/ui/dialogs/widgets/settings_navigation_entry.dart` (new)
  - `test/ui/dialogs/settings_dialog_test.dart`
- **Impact / risk:** `showSettingsDialog` upstream impact is LOW (one direct
  shell call path). `VaultController` is HIGH as a shared dependency, but
  Task 4 does not change its signatures or setters.
- **Dependencies:** None.
- **Estimated scope:** L.

### Task 5 — Preserve parent text beside an empty nested list item

- [x] Add a pure preview-input compatibility transform that detects empty
      Markdown list-marker lines and inserts an invisible U+200B character
      into the marker line before parsing.
- [x] Apply the transform only to the string passed to the preview generator;
      never to the editor buffer, autosave payload, or file on disk.
- [x] Skip fenced code blocks and inline code when transforming.
- [x] Preserve normal nested-list rendering, task lists, ordered lists,
      and the existing hanging-indent behavior.
- [x] Add a regression test for `- Parent text` followed by `  - ` that
      asserts the parent text remains visible in Preview.
- [x] `analyze_files`/`flutter analyze` clean; `flutter test` green relative
      to the baseline.
- **Acceptance criteria:**
  - [x] Preview renders the parent bullet text when followed by an empty
        indented sub-bullet.
  - [x] The empty child marker remains visually empty.
  - [x] The note file/buffer is unchanged by viewing Preview.
  - [x] Non-empty nested lists render exactly as before.
  - [x] List markers inside fenced code blocks are not transformed.
- **Verification (TDD: yes):**
  - [x] `dart-add-unit-test` — pure transform cases (empty nested marker,
        non-empty marker, fenced code, inline code).
  - [x] `flutter-add-widget-test` — Preview shows the parent text for the
        reproduced input.
- **Files likely touched:**
  - `lib/ui/editor/markdown_preview.dart`
  - `lib/ui/editor/widgets/` or `lib/logic/` (new pure transform helper,
        according to existing project layering)
  - `test/ui/editor/markdown_preview_test.dart`
  - new focused unit test for the transform
- **Impact / risk:** `MarkdownPreview` upstream impact is LOW (five impacted,
  exact). `HighlightingController` is LOW (five impacted, exact) but is not
  the failing boundary: the reproduction loses the parent text in the
  Markdown 7.3.1 AST before widget rendering. The fix is therefore scoped to
  the preview input boundary, not the live editor highlighter.
- **Dependencies:** None.
- **Estimated scope:** S.

### Task 6 — Optional runtime Matugen theme

- [x] Add a pure Matugen palette parser for a documented JSON contract with
      `light` and `dark` Material 3 role maps. Required roles are `primary`,
      `on_primary`, `primary_container`, `surface`, `on_surface`,
      `on_surface_variant`, `outline_variant`, and `error`; hex colors may
      use `#RRGGBB` or `#AARRGGBB`.
- [x] Add a `MatugenThemeService` that reads
      `~/.config/sheaf/sheaf.json`, exposes the last valid palette, and
      watches the file for Matugen regeneration. Missing, malformed,
      incomplete, or transiently unreadable files keep the last valid palette
      and never throw into app startup.
- [x] Add `Matugen` to the Appearance theme-world picker with stable id
      `matugen`. Selecting it uses the service palette; before a valid
      palette exists it resolves to Quire without changing the persisted
      world id.
- [x] Map the Matugen roles into Sheaf's existing `buildTokens` theme path so
      typography, component themes, and `QuireColors` remain consistent.
      Derived roles use the palette's surface containers, primary container,
      outline, and alpha washes; no hardcoded Matugen colors live outside
      `lib/theme`.
- [x] Make `SheafApp` listen to the Matugen service and rebuild the selected
      light/dark theme when a valid palette is reloaded. Theme changes remain
      instant with no animation.
- [x] Ship a Matugen JSON template plus concise Linux setup documentation
      so a user can generate `~/.config/sheaf/sheaf.json` from Matugen.
      Sheaf does not invoke the Matugen CLI.
- [x] Bundle the template as a Flutter asset and surface setup guidance in
      Appearance: show `Ready`, `Not configured`, or `Invalid palette` beside
      the Matugen chip; show a setup card when it is not ready; provide
      **Copy setup commands** and **Recheck** actions. Copying installs the
      template and prints the TOML block without editing the user's existing
      Matugen configuration automatically.
- [x] Present every theme world as a compact selectable card with a
      three-swatch accent/surface/text preview. Built-in worlds preview their
      effective light/dark colors; Matugen previews the generated palette when
      available and neutral placeholder swatches otherwise. Show runtime
      status uses a semantic colored dot beside the Matugen card. Theme-card
      footers size to their content while the palette image absorbs the
      difference, so runtime status never changes the card's overall height.
- [x] `analyze_files`/`flutter analyze` clean; `flutter test` green relative
      to the baseline.
- **Acceptance criteria:**
  - [x] `Matugen` appears in the Appearance theme picker and persists as the
        selected world id.
  - [x] A valid generated palette controls the primary, surface, text,
        outline, and error colors in both light and dark modes.
  - [x] A missing or invalid palette falls back to Quire without a startup
        error.
  - [x] A later invalid rewrite keeps the last valid palette.
  - [x] A valid regenerated palette updates the running app live.
  - [x] The existing Quire, Graphite, and Sepia worlds are unchanged.
  - [x] Appearance identifies an unavailable Matugen palette and provides
        in-app setup commands plus an immediate recheck action.
  - [x] Theme choices show three-color palette previews and a selected-card
        treatment; Matugen status uses a semantic indicator.
  - [x] All theme cards have identical heights regardless of runtime status.
- **Verification (TDD: yes):**
  - [x] `dart-add-unit-test` — JSON parsing, color formats, missing roles,
        malformed JSON, and service fallback/reload behavior.
  - `flutter-add-widget-test` — Matugen appears in Appearance, a selected
        Matugen world applies the generated colors, and setup status/actions
        guide an unconfigured user.
- **Files likely touched:**
  - `lib/theme/matugen_theme.dart` (new)
  - `lib/logic/matugen_theme_service.dart` (new)
  - `lib/theme/worlds.dart`
  - `lib/app.dart`
  - `lib/main.dart`
  - `lib/ui/dialogs/widgets/appearance_settings.dart`
  - `assets/matugen/sheaf.json` (new template)
  - `docs/integrations/matugen.md` (new setup guide)
  - `test/theme/matugen_theme_test.dart` (new)
  - `test/logic/matugen_theme_service_test.dart` (new)
  - `test/ui/dialogs/settings_dialog_test.dart`
- **Impact / risk:** `ThemeWorld` and `SheafApp` upstream impact are LOW.
  `buildTokens` is HIGH because six existing theme builders call it, but
  Task 6 calls it unchanged and adds no argument or behavior changes.
  `VaultController` is HIGH but is not edited; the Matugen service remains a
  separate app-level dependency. No persisted settings schema changes are
  needed because `themeWorld` already stores a stable string id.
- **Dependencies:** None.
- **Estimated scope:** M.

### Task 7 — Icon segmented theme-mode selector

- [x] Replace the Appearance System/Light/Dark radio list with a compact
      three-segment selector using system, sun, and moon icons.
- [x] Give the selected segment a raised surface, accent icon, and stronger
      label; keep unselected segments quiet and visually balanced.
- [x] Preserve radio semantics, keyboard/accessibility behavior, the persisted
      `ThemeSetting`, and `Ctrl+Shift+L` cycling.
- [x] `analyze_files`/`flutter analyze` clean; `flutter test` green relative
      to the baseline.
- **Acceptance criteria:**
  - [x] System, Light, and Dark are presented as one segmented control with
        distinct icons.
  - [x] The selected mode is visually distinct and updates immediately.
  - [x] Selecting a mode persists through the existing controller setter.
  - [x] The underlying `ThemeSetting` schema and shortcut behavior are
        unchanged.
- **Verification (TDD: no for pure layout; behavior-first widget tests):**
  - [x] `flutter-add-widget-test` — icons, selected segment, and persistence.
- **Files likely touched:**
  - `lib/ui/dialogs/widgets/theme_mode_selector.dart` (new)
  - `lib/ui/dialogs/widgets/appearance_settings.dart`
  - `test/ui/dialogs/settings_dialog_test.dart`
- **Impact / risk:** `AppearanceSettings` is CRITICAL because it participates
  in the central theme/settings build path. The revision is UI-only and leaves
  `ThemeSetting`, `toThemeMode`, controller setters, and persisted JSON
  unchanged.
- **Dependencies:** Task 6.
- **Estimated scope:** S.

### Task 8 — Larger Settings dialog and Matugen System-only mode

- [x] Increase the responsive Settings content surface to approximately
      `860×520` in wide mode and `680×460` in narrow mode, while clamping to
      short and narrow viewports.
- [x] When Matugen is selected, persist System mode and disable the Light and
      Dark segments in the segmented mode selector.
- [x] Enforce the same rule centrally in `VaultController`: manual light/dark
      changes and `Ctrl+Shift+L` cycling remain on System while Matugen is
      selected; built-in worlds keep normal three-mode behavior.
- [x] Resolve Matugen defensively with `ThemeMode.system` in `SheafApp`, so
      older saved settings cannot force a mismatched appearance.
- [x] `analyze_files`/`flutter analyze` clean; `flutter test` green relative
      to the baseline.
- **Acceptance criteria:**
  - [x] Wide and narrow Settings surfaces are visibly larger and remain within
        their viewport.
  - [x] Matugen selection persists System mode.
  - [x] Light and Dark cannot be selected while Matugen is active.
  - [x] Theme-cycle shortcut cannot leave Matugen in Light or Dark.
  - [x] Built-in worlds retain System/Light/Dark selection.
- **Verification (TDD: yes):**
  - [x] `dart-add-unit-test` — controller enforcement and built-in behavior.
  - [x] `flutter-add-widget-test` — dialog size, disabled mode segments, and
        app-level System resolution.
- **Files likely touched:**
  - `lib/ui/dialogs/settings_dialog.dart`
  - `lib/ui/dialogs/widgets/appearance_settings.dart`
  - `lib/ui/dialogs/widgets/theme_mode_selector.dart`
  - `lib/logic/vault_controller.dart`
  - `lib/app.dart`
  - `test/logic/vault_controller_test.dart`
  - `test/ui/dialogs/settings_dialog_test.dart`
  - `test/ui/app_test.dart`
- **Impact / risk:** `VaultController` is HIGH (24 direct dependents), so the
  controller change requires explicit approval. The enforcement is narrowly
  scoped to the `matugen` world id and leaves built-in behavior and the
  persisted schema unchanged.
- **Dependencies:** Tasks 6 and 7.
- **Estimated scope:** M.

## Graph and branch gates

- Before editing each task's symbols, run upstream impact with the writable
  runner:
  `node /home/abrar/.npm/_npx/e46929201c1128dd/node_modules/gitnexus/dist/cli/index.js impact "<symbol>" --direction upstream --repo .`
- HIGH/CRITICAL results require an explicit user go/no-go before editing.
  `VaultController` is already HIGH; Task 1 and Task 2 therefore begin with
  that gate. UNKNOWN results require text-search confirmation.
- After symbol-changing edits, re-index:
  `node /home/abrar/.npm/_npx/e46929201c1128dd/node_modules/gitnexus/dist/cli/index.js analyze --index-only`
- Before each commit, run a complete graph change check with the same runner:
  `detect-changes --scope all --repo .` (or the MCP equivalent). A partial or
  truncated result is not a clean check.
- Create/switch to `feature/v0.3.8` before the first product task. Do not
  commit the pre-existing `pubspec.lock` change with a v0.3.8 task.

## Definition of done (per task)

- [ ] Task acceptance criteria are met and every task checkbox is ticked.
- [ ] `docs/spec.md` remains accurate; an ADR is added if the implementation
      chooses a non-obvious compromise for the Markdown compatibility fix or
      settings navigation.
- [ ] `analyze_files` or `flutter analyze` is clean.
- [ ] `flutter test` is green relative to the 453-test baseline, with no new
      failures or skips.
- [ ] Changes are hot-reloaded if a Flutter app is running.
- [ ] Upstream impact was checked before editing and graph changes were
      checked before committing.
- [ ] One Conventional Commit per task on `feature/v0.3.8`; no unrelated
      files included.

## Verification summary

- `flutter analyze`
- `flutter test` (baseline: 453 passing)
- Focused suites:
  - `flutter test test/data/vault_repository_test.dart`
  - `flutter test test/logic/vault_controller_test.dart`
  - `flutter test test/ui/sidebar/folder_row_test.dart`
  - `flutter test test/ui/note_list/`
  - `flutter test test/ui/dialogs/settings_dialog_test.dart`
  - `flutter test test/ui/editor/markdown_preview_test.dart`
  - `flutter test test/theme/matugen_theme_test.dart`
  - `flutter test test/logic/matugen_theme_service_test.dart`
- Manual Linux smoke:
  - Directory menu: Trash restores the directory; permanent Delete cannot be
    restored and warns clearly.
  - Note menu: Duplicate creates a sibling; Copy path pastes the correct
    absolute path into a terminal.
  - Settings: every category is reachable at narrow and wide widths.
  - Preview: parent bullet remains visible above an empty nested sub-bullet.
  - Matugen: generate `~/.config/sheaf/sheaf.json`, select Matugen, verify
    light/dark colors, regenerate it, and verify the running app updates.
