# Implementation Plan: Sheaf v0.3.9 — "clear"

A nine-task release bundle covering preview alignment, file-manager-style note
operations, stale-editor cleanup, editor/preview preferences, find selection,
immediate list-continuation scrolling, expanded Matugen roles, and stable
left-to-right shell layout across window sizes. Each requested behavior is one
checkbox group and one Conventional Commit.

Branch: `feature/v0.3.9` (bundle — several related editor and vault behaviors
reviewed as one release unit).

Estimated scope: **L** (cross-cutting UI, settings, and vault behavior across
several subsystems).

## Baseline

- Planning commit: `35960a7` (`main`, clean working tree).
- `flutter test` on 2026-12-14: **506 tests passed**, no failures or skips.
- GitNexus index: commit `35960a7`, current and analyzer provenance matches the
  installed runner (`gitnexus` 1.6.10).
- Required graph impact results:
  - `AppSettings`: **CRITICAL** — 32 direct dependents, 52 indirect, 11 flows.
  - `VaultController`: **CRITICAL** — 39 direct dependents, 11 indirect, 5 flows.
  - `EditorController`: **HIGH** — 9 direct dependents, 7 indirect, 3 flows.
  - `ListPane`: **HIGH** — 12 direct dependents, 5 indirect, 2 flows.
  - `EditorPane`: **MEDIUM** — 7 direct dependents, 5 indirect.
  - `MarkdownPreview`: **MEDIUM** — 7 direct dependents, 3 indirect.
  - `ModeSwitch`: **LOW** — 2 direct dependents, 4 indirect.
- Because of the CRITICAL/HIGH results, implementation uses additive APIs,
  focused tests first, and no broad refactor. The user must explicitly approve
  the graph-gate go/no-go before agents edit the affected shared symbols.

## Confirmed product decisions

- Copy/Paste/Move are in-memory vault-note operations, not OS file clipboard
  operations and not text-selection operations.
- Copy stages a note snapshot in memory. Paste creates a new note in the
  current directory scope (vault root when no directory is selected). Move
  opens the existing folder tree picker and relocates the note to the chosen
  directory.
- Normal and Markdown mode availability are independent toggles. Both may be
  disabled; Preview remains available as the fallback.
- "Hide tags in preview" hides inline `#tags` from rendered Preview content.
  The note source and editor tag chip bar are unchanged; code keeps literal tag
  text.
- Opening Find with a selected word makes that exact occurrence the current
  match. Opening Find without a selection makes the first match current.

## Architecture decisions

- **Settings remain the source of truth.** Add persisted booleans for Normal
  mode, Markdown mode, and preview tag visibility to `AppSettings`. Missing
  legacy JSON keys load as enabled/visible, preserving current behavior.
- **Mode availability is enforced in both UI and controller.** `ModeSwitch`
  hides disabled modes; `EditorController` receives the allowed-mode set so
  `Ctrl+Shift+M` cannot enter a disabled mode and an active disabled mode falls
  back to Preview. This avoids a UI-only restriction.
- **Preview transformations do not mutate note source.** Extend the pure
  preview-input layer to hide inline tags outside fenced/inline code. The
  preview renderer receives a visibility flag and transforms only its input.
- **External deletion invalidates selection before it can be flushed back.**
  `VaultController.refresh()` reconciles `selectedNote` against the rescan;
  when the path disappears, it clears the selection. The shell closes a missing
  current file without saving, preventing autosave from recreating it.
- **Moving an open note is a coordinated path change.** A move preserves body
  and pin state, updates the pin path, and updates the selected note/editor to
  the new path without writing the old path again.
- **The note clipboard is in-memory and session-scoped.** It stores the source
  note snapshot needed to paste, never pin state, and is not persisted.
- **Find match selection is pure where possible.** Extend `find_controller.dart`
  to choose a preferred match offset; the editor pane passes the current
  selection when opening Find.
- **List continuation uses the existing viewport helpers.** After the text and
  selection update, a post-frame callback reveals the caret/new line using the
  edit scroll controller, matching the existing last-line Enter behavior.

## Tasks

Each task = one checkbox group = one commit. Agents implement but do not commit;
the parent reviews, verifies, ticks, and commits each task in order.

### Task 1 — Center the Preview task-list checkbox

- [x] Replace the bare custom checkbox icon with an alignment wrapper that
      matches the first text line's vertical center and stays horizontally
      centered in the marker column.
- [x] Keep the fix local to `MarkdownPreview`; do not alter Markdown source or
      editor-mode task checkboxes.
- [x] Add a geometry-based widget regression test comparing the checkbox center
      with the first line of task text, plus checked and unchecked coverage.
- [x] `analyze_files`/`flutter analyze` clean; targeted preview tests pass;
      `flutter test` green relative to the 506-test baseline.
- **Acceptance criteria:**
  - [x] Checked and unchecked task icons are centered in the marker column.
  - [x] The icon is vertically aligned with the first line of its item text.
  - [x] No preview paragraph or list spacing changes.
- **Verification (TDD: yes):**
  - [x] `flutter-add-widget-test` — geometry assertions for both states.
- **Files likely touched:**
  - `lib/ui/editor/markdown_preview.dart`
  - `test/ui/editor/markdown_preview_test.dart`
- **Impact / risk:** `MarkdownPreview` is MEDIUM with 7 direct dependents. The
  change is renderer-local and does not alter its public constructor.
- **Dependencies:** None.
- **Estimated scope:** S.

### Task 2 — Add Copy, Paste, and Move note operations

- [x] Add an in-memory, session-scoped note clipboard to the vault controller;
      it stores the copied note snapshot and never pin state.
- [x] Add a repository operation that creates a unique pasted note in a target
      directory with the source body/title semantics and no pin.
- [x] Add a repository operation that moves a note to a chosen directory while
      preserving content and migrating pin state to the new path.
- [x] Add `Copy` to the note context menu, `Paste` to the note-list/folder
      context surface, and `Move…` to the note context menu with the existing
      directory-tree picker.
- [x] Move the open note coherently: update selection and editor path without
      recreating the old path or losing the body.
- [x] Document the session-scoped clipboard semantics in
      `docs/adr/0012-note-clipboard-and-move.md`.
- [x] `analyze_files`/`flutter analyze` clean; targeted repository/controller/
      widget tests pass; `flutter test` green relative to baseline.
- **Acceptance criteria:**
  - [x] Copy stages one note; repeated copies replace the staged snapshot.
  - [x] Paste creates exactly one uniquely named note in the current scope and
        does not copy pin state.
  - [x] Move relocates the same note, preserves body and pin state, and updates
        the open editor to the new path.
  - [x] Moving to a directory with a same-named note never overwrites it.
  - [x] Copy/Paste/Move do not alter the system clipboard.
- **Verification (TDD: yes):**
  - [x] `dart-add-unit-test` — repository paste/move, uniqueness, pin migration.
  - [x] `dart-add-unit-test` — controller clipboard and refresh behavior.
  - [x] `flutter-add-widget-test` — context-menu actions and move picker.
- **Files likely touched:**
  - `lib/data/vault_repository.dart`
  - `lib/logic/vault_controller.dart`
  - `lib/ui/note_list/widgets/note_row.dart`
  - `lib/ui/note_list/list_pane.dart`
  - `lib/ui/shell/shell.dart`
  - `lib/ui/dialogs/widgets/folder_picker.dart` (new, if extracted)
  - `lib/logic/editor_controller.dart`
  - `docs/adr/0012-note-clipboard-and-move.md`
  - relevant data/logic/UI tests and `test/helpers/spy_vault_controller.dart`
- **Impact / risk:** `VaultController` is CRITICAL and `EditorController` is
  HIGH. Use additive APIs; no existing signature changes unless a coordinated
  path-move API is proven necessary by tests.
- **Dependencies:** Coordinate the open-note path transition with Task 3's
  missing-file close behavior; implement Task 3's close primitive first or in
  the same integration wave.
- **Estimated scope:** L.

### Task 3 — Close and refresh the editor when the open note is deleted

- [x] Reconcile `selectedNote` after every vault rescan. If its path is no
      longer present, clear the stale selection.
- [x] Detect deletion of the open note's containing directory through the same
      rescan, because the note path disappears with the directory.
- [x] Close the editor when the current file is missing **without flushing or
      writing**, so a deleted note is not recreated by autosave/close.
- [x] Preserve normal close/switch behavior for notes that still exist.
- [x] Retarget the vault selection when the open note is renamed from the
      editor, so the next vault refresh does not mistake the old path for an
      external deletion and close the editor.
- [x] Add watcher-driven tests for deleting the open note and deleting its
      parent directory.
- [x] `analyze_files`/`flutter analyze` clean; targeted controller/shell tests
      pass; `flutter test` green relative to baseline.
- **Acceptance criteria:**
  - [x] External deletion of the open note clears selection and closes editor.
  - [x] External deletion of the containing directory does the same.
  - [x] The deleted file does not reappear after close, autosave, or refresh.
  - [x] Existing notes remain editable and selectable after unrelated refreshes.
  - [x] Renaming the open note in the editor keeps it selected and open on the
        new path after the next vault refresh.
- **Verification (TDD: yes):**
  - [x] `dart-add-unit-test` — controller selection reconciliation.
  - [x] `flutter-add-widget-test` — editor closes and file stays deleted.
  - [x] `flutter-add-widget-test` — title rename survives a vault refresh.
- **Files likely touched:**
  - `lib/logic/vault_controller.dart`
  - `lib/logic/editor_controller.dart`
  - `lib/ui/shell/shell.dart`
  - `test/logic/vault_controller_test.dart`
  - `test/ui/shell_test.dart`
  - `test/ui/editor/editor_pane_test.dart`
- **Impact / risk:** `VaultController` CRITICAL; `EditorController` HIGH. The
  change must be additive and covered by both direct and watcher-driven tests.
- **Dependencies:** None; coordinate with Task 2's move transition.
- **Estimated scope:** M.

### Task 4 — Add independent Normal/Markdown mode settings

- [x] Add persisted `normalModeEnabled` and `markdownModeEnabled` settings;
      legacy/missing JSON values default to enabled.
- [x] Add controller setters that save and notify, and update equality/hash
      behavior for the new fields.
- [x] Add two independent switches in the Notes settings page.
- [x] Standardize the mode labels as **Enable Normal mode** and **Enable
      Markdown mode**; both switches remain on by default.
- [x] Hide disabled modes from `ModeSwitch` and exclude them from mode cycling.
- [x] If the active mode is disabled, switch immediately to Preview (the only
      always-enabled mode), including when both editable modes are disabled.
- [x] Add model, controller, widget, and shortcut-cycle tests.
- [x] `analyze_files`/`flutter analyze` clean; targeted settings/editor tests
      pass; `flutter test` green relative to baseline.
- **Acceptance criteria:**
  - [x] Normal and Markdown can be disabled independently and persist.
  - [x] Disabled modes are absent from the mode switch and cannot be reached
        with `Ctrl+Shift+M`.
  - [x] Disabling the active mode leaves the editor in an enabled mode.
  - [x] Both editable modes may be disabled; Preview remains usable.
  - [x] The Notes settings labels read **Enable Normal mode** and **Enable
        Markdown mode**, with both switches on by default.
- **Verification (TDD: yes):**
  - [x] `dart-add-unit-test` — settings serialization/defaults/equality.
  - [x] `dart-add-unit-test` — controller persistence and notification.
  - [x] `flutter-add-widget-test` — settings switches and mode-switch filtering.
- **Files likely touched:**
  - `lib/models/settings.dart`
  - `lib/logic/vault_controller.dart`
  - `lib/logic/editor_controller.dart`
  - `lib/ui/dialogs/widgets/notes_settings.dart`
  - `lib/ui/editor/widgets/mode_switch.dart`
  - `lib/ui/editor/editor_pane.dart`
  - `lib/ui/shell/shell.dart`
  - relevant settings/controller/editor/shell tests
- **Impact / risk:** `AppSettings` CRITICAL, `VaultController` CRITICAL,
  `EditorController` HIGH. Add fields/defaults without changing existing JSON
  keys or unrelated equality behavior.
- **Dependencies:** Task 3 should establish the editor mode-update seam first.
- **Estimated scope:** L.

### Task 5 — Add a Preview tag-visibility setting

- [x] Add a persisted preview-tag visibility setting, defaulting to visible.
- [x] Extend the pure preview-input transform to remove inline `#tags` when
      hidden while preserving fenced code and inline code literally.
- [x] Pass the setting from Settings through the editor to `MarkdownPreview`.
- [x] Standardize the visibility label as **Show inline tags in preview**; the
      switch remains on by default.
- [x] Keep the editor tag chip bar and note source unchanged.
- [x] Add settings, transform, and preview widget tests.
- [x] `analyze_files`/`flutter analyze` clean; targeted settings/preview tests
      pass; `flutter test` green relative to baseline.
- **Acceptance criteria:**
  - [x] When visible, inline tags render in Preview as before.
  - [x] When hidden, inline tags are absent from rendered Preview text.
  - [x] Tags in inline code and fenced code remain visible.
  - [x] The stored note body and editor tag chip bar remain unchanged.
  - [x] The Notes settings label reads **Show inline tags in preview**, with the
        switch on by default.
- **Verification (TDD: yes):**
  - [x] `dart-add-unit-test` — preview transform code/fence behavior.
  - [x] `flutter-add-widget-test` — setting toggles rendered output.
- **Files likely touched:**
  - `lib/models/settings.dart`
  - `lib/logic/vault_controller.dart`
  - `lib/logic/markdown_preview_input.dart`
  - `lib/ui/editor/markdown_preview.dart`
  - `lib/ui/editor/editor_pane.dart`
  - `lib/ui/dialogs/widgets/notes_settings.dart`
  - relevant settings/logic/editor tests
- **Impact / risk:** `AppSettings` and `VaultController` CRITICAL;
  `MarkdownPreview` MEDIUM. Keep the transform pure and the note buffer
  immutable.
- **Dependencies:** Task 4 establishes the shared settings/UI pattern.
- **Estimated scope:** M.

### Task 6 — Start Find from the selected word

- [x] Add pure find logic that chooses the match at a preferred selection
      offset when present, otherwise the first match.
- [x] When Find opens with a selected word, prefill the query and make that
      exact occurrence the current highlighted match.
- [x] Keep the selected occurrence visibly highlighted while the Find field
      owns keyboard focus; Flutter's native selection paint otherwise turns
      off when the editor loses focus.
- [x] When Find opens without a selection, highlight the first result.
- [x] Preserve current behavior when the query changes or the user navigates
      matches.
- [x] Add unit tests for preferred/fallback match selection and a widget test
      for opening Find from a word selection.
- [x] `analyze_files`/`flutter analyze` clean; targeted find/editor tests pass;
      `flutter test` green relative to baseline.
- **Acceptance criteria:**
  - [x] A selected word is prefilled and its exact occurrence is highlighted.
  - [x] The selected occurrence remains visibly highlighted after Find takes
        keyboard focus, while the counter still identifies it as current.
  - [x] With no selection, the first result is highlighted.
  - [x] The counter reflects the actual current match.
  - [x] Query edits and Enter/Shift+Enter navigation remain correct.
- **Verification (TDD: yes):**
  - [x] `dart-add-unit-test` — preferred-match selection.
  - [x] `flutter-add-widget-test` — selected-word and no-selection flows.
- **Files likely touched:**
  - `lib/logic/find_controller.dart`
  - `lib/ui/editor/editor_pane.dart`
  - `test/logic/find_controller_test.dart`
  - `test/ui/editor/editor_pane_test.dart`
- **Impact / risk:** `EditorPane` MEDIUM. The pure helper is additive.
- **Dependencies:** None.
- **Estimated scope:** M.

### Task 7 — Scroll immediately after list continuation

- [x] After Enter continues a list item, schedule a post-frame viewport update
      that reveals the new line/caret before the next character is typed.
- [x] Handle both ordinary list markers and task-list markers.
- [x] Do not regress smart list exit, numeric marker continuation, indentation,
      or the existing plain-newline last-line behavior.
- [x] Add a widget regression test that asserts the scroll offset changes after
      Enter without typing another character.
- [x] `analyze_files`/`flutter analyze` clean; targeted editor tests pass;
      `flutter test` green relative to baseline.
- **Acceptance criteria:**
  - [x] The newly continued list line is visible immediately after Enter.
  - [x] The view does not wait for another character to scroll.
  - [x] List continuation/exit semantics are unchanged.
- **Verification (TDD: yes):**
  - [x] `flutter-add-widget-test` — immediate scroll-offset assertion.
  - [x] Existing `list_continuation_test.dart` remains green.
- **Files likely touched:**
  - `lib/ui/editor/editor_pane.dart`
  - `test/ui/editor/editor_pane_test.dart`
- **Impact / risk:** `EditorPane` MEDIUM. Reuse the existing post-frame scroll
  path instead of adding a second scroll controller.
- **Dependencies:** None.
- **Estimated scope:** S.

### Task 8 — Expand Matugen to secondary and tertiary roles

- [x] Extend `assets/matugen/sheaf.json` so generated light/dark palettes emit
      the Material 3 primary, secondary, tertiary, error, surface, container,
      and outline roles supported by Sheaf's theme mapper.
- [x] Extend `MatugenScheme` and `MatugenPalette.fromJson` with the new roles.
      Keep the original eight roles required for compatibility; treat every
      added role as optional and derive a deterministic fallback when absent.
- [x] Extend `buildTokens` so all built-in worlds retain their current
      appearance while Matugen can provide distinct `secondary`,
      `secondaryContainer`, `tertiary`, and `tertiaryContainer` values.
- [x] Map Matugen surfaces to `surfaceContainerLowest` through
      `surfaceContainerHighest` when supplied, while preserving the current
      derived raised/inset surfaces for legacy palettes.
- [x] Update the Matugen integration documentation with the expanded contract
      and a regeneration note for existing installations.
- [x] Add tests for full-role parsing, legacy-palette fallback, and exact
      secondary/tertiary/surface mapping into `ColorScheme`.
- [x] `analyze_files`/`flutter analyze` clean; targeted theme/service tests pass;
      `flutter test` green relative to the committed v0.3.9 baseline.
- **Acceptance criteria:**
  - [x] A newly generated Matugen palette exposes distinct secondary and
        tertiary accents and containers in `ThemeData.colorScheme`.
  - [x] Existing eight-role palette files still load and preserve the current
        Matugen appearance.
  - [x] Missing optional roles never make an otherwise valid palette invalid.
  - [x] Built-in Quire, Graphite, and Sepia worlds are visually unchanged.
  - [x] The bundled template uses official Matugen role names and
        `colors.<role>.<mode>.hex` syntax.
- **Verification (TDD: yes):**
  - [x] `dart-add-unit-test` — expanded palette parsing and fallback behavior.
  - [x] `flutter-add-widget-test` — exact `ColorScheme` role mapping.
- **Files likely touched:**
  - `assets/matugen/sheaf.json`
  - `lib/theme/matugen_theme.dart`
  - `lib/theme/quire_theme.dart`
  - `test/theme/matugen_theme_test.dart`
  - `test/logic/matugen_theme_service_test.dart`
  - `docs/integrations/matugen.md`
- **Impact / risk:** `buildTokens` is HIGH because every theme world calls it.
  All new parameters remain optional and default to the current primary-based
  mapping. `MatugenScheme` is confined to the Matugen adapter. The template
  contract grows additively and legacy palettes remain valid.
- **Dependencies:** None.
- **Estimated scope:** M.

### Task 9 — Keep the shell sidebar left and inside the window

- [x] Reproduce the layout regression with widget tests before changing the
      shell implementation.
- [x] Keep the structural pane order left-to-right — sidebar, note list, then
      editor — even when an ambient `Directionality` is right-to-left.
- [x] Open the stack-tier sidebar drawer from the left edge and keep every
      visible pane within the available viewport bounds at narrow widths.
- [x] Paint the stack-tier drawer with an opaque themed surface and absorb
      pointer input so the underlying list cannot be seen or clicked through.
- [x] Preserve the existing tier breakpoints, per-tier sidebar visibility,
      drag-divider behavior, focus mode, and stack-drawer interactions.
- [x] Update the living spec with the corrected shell-layout contract.
- [x] `analyze_files`/`flutter analyze` clean; targeted shell tests pass; and
      `flutter test` is green relative to the recorded 590-test baseline with no
      new failures or skips.
- **Acceptance criteria:**
  - [x] Under an ambient right-to-left `Directionality`, the sidebar's left edge
        is before the note list's left edge, and the note list's left edge is
        before the editor's left edge.
  - [x] At a narrow viewport, the stack drawer begins at the left edge and no
        visible pane or drawer extends beyond the app viewport boundary.
  - [x] The stack drawer is visually opaque and prevents pointer input from
        reaching the list underneath it.
  - [x] The existing expanded, full, and stack-tier behavior remains intact.
- **Verification (TDD: yes):**
  - [x] `flutter-add-widget-test` — ambient RTL pane ordering and narrow
        viewport containment.
  - [x] `flutter-add-widget-test` — opaque drawer surface and click-through
        prevention.
- **Files likely touched:**
  - `lib/ui/shell/shell.dart`
  - `test/ui/shell_test.dart`
  - `docs/spec.md`
- **Impact / risk:** `Shell` is HIGH risk (7 direct dependents, 3 affected
  flows); `tierForWidth` is LOW risk (2 direct dependents). The user explicitly
  approved the `Shell` edit. The fix is deliberately constrained to structural
  layout direction and viewport containment.
- **Dependencies:** None.
- **Branch / bundle:** `feature/v0.3.9`; Task 9 belongs to the existing v0.3.9
  release bundle but remains a separate task and Conventional Commit.
- **Estimated scope:** S.

## Delegation waves and write ownership

The parent owns the branch, integration, tests, graph gates, plan ticking,
commits, and push. Subagents do not commit.

### Wave 1 — independent implementation slices

1. **Preview renderer agent** — Tasks 1 and 5's pure transform only.
   Write scope: `lib/ui/editor/markdown_preview.dart`,
   `lib/logic/markdown_preview_input.dart`, their tests. It may add an optional
   renderer parameter but must not wire persisted settings.
2. **Vault lifecycle agent** — Tasks 2 and 3.
   Write scope: `lib/data/vault_repository.dart`,
   `lib/logic/vault_controller.dart`, `lib/logic/editor_controller.dart`,
   `lib/ui/shell/shell.dart`, `lib/ui/note_list/list_pane.dart`,
   `lib/ui/note_list/widgets/note_row.dart`, related tests/spy, and ADR 0012.
3. **Editor interactions agent** — Tasks 6 and 7.
   Write scope: `lib/logic/find_controller.dart`,
   `lib/ui/editor/editor_pane.dart`, `test/logic/find_controller_test.dart`,
   `test/ui/editor/editor_pane_test.dart`.

The vault agent and editor-interactions agent both need `editor_pane.dart` only
if an integration seam proves necessary. The parent must serialize any such
overlap rather than allowing concurrent writes; otherwise the scopes above are
disjoint.

### Wave 2 — settings integration

4. **Settings/editor agent** — Tasks 4 and the settings wiring portion of
   Task 5, after Wave 1 APIs settle.
   Write scope: `lib/models/settings.dart`, `lib/logic/vault_controller.dart`,
   `lib/logic/editor_controller.dart`, `lib/ui/dialogs/widgets/notes_settings.dart`,
   `lib/ui/editor/widgets/mode_switch.dart`, `lib/ui/editor/editor_pane.dart`,
   `lib/ui/shell/shell.dart`, and related tests.

### Wave 3 — parent integration and review

- Reconcile the Wave 1 and Wave 2 diffs; resolve any shared-file conflicts.
- Run targeted tests after each merged slice, then `analyze_files` and the full
  `flutter test` suite.
- Re-index GitNexus, run `detect_changes(scope: all)`, and review affected
  processes before each commit.
- Review the complete diff for scope, migration, and stale-selection hazards.

## Checkpoints

- [x] After Wave 1: targeted tests pass; no concurrent-edit conflicts remain.
- [x] After Wave 2: all seven behaviors are implemented and targeted tests pass.
- [x] After Wave 3: `analyze_files` clean; full `flutter test` green relative
      to 506 tests, with no new skips; hot reload succeeds if an app is running.
- [x] Final graph change analysis is clean (not partial/truncated), all plan
      boxes are ticked, and each task has its own Conventional Commit.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| CRITICAL settings/controller blast radius | Cross-app regressions | Additive fields/defaults, serialization tests, focused widget tests, full suite |
| Deleted file recreated during close/autosave | Data resurrection | Missing-file close path that never flushes; watcher + direct regression tests |
| Move recreates old path or loses body | Data loss/duplicate note | Coordinated editor path transition, move-before-selection update, content assertions |
| Mode restrictions apply only to buttons | Hidden shortcut path still enters disabled mode | Allowed-mode set enforced by `EditorController`, tested through `Ctrl+Shift+M` |
| Preview tag removal corrupts code/headings | Content loss in rendered view | Pure transform with inline/fenced-code and heading tests; source remains untouched |
| Find highlight starts at first textual match | Wrong occurrence appears selected | Preferred selection offset helper with exact-match unit/widget tests |
| Checkbox alignment becomes pixel-brittle | Flaky tests | Assert relative centers/tolerances, not exact device pixels |
