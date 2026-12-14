# ADR 0012: Session-scoped note clipboard and move semantics (v0.3.9)

- Status: accepted
- Date: 2026-12-14
- Related task: v0.3.9 Tasks 2 & 3 (note Copy/Paste/Move + editor close-on-delete)

## Context

Sheaf has a **Duplicate** action and a **Copy path** action. Duplicate creates a
sibling copy in the same directory; Copy path writes the note's path to the OS
clipboard. Neither gives the user a file-manager-style **Copy → navigate → Paste**
flow, where a note can be copied once and pasted into a different folder (or the
vault root) without retyping or re-deriving the path.

A separate need arises around deletion. When the open note's file — or the
directory that contains it — is removed (externally, or by deleting the folder in
the sidebar), the editor keeps showing a stale note and the next autosave or
close can **recreate the deleted file**. Deleting a note must be final: the editor
must close without writing.

## Decision

### Session-scoped clipboard (Task 2)

- A note **Copy** stages a snapshot of the note **in memory**, scoped to the
  current app session. It is **not persisted** across restarts and does **not**
  copy pin state. Repeated Copy replaces the staged note (single-slot clipboard).
- **Paste** creates exactly **one** uniquely named note in the current selected
  folder scope, or the vault root when unscoped. It preserves the body/title
  semantics and does **not** copy pin state. The pasted note is always unpinned.
- The clipboard lives on `VaultController` as `clipboard`/`hasClipboard` and is
  managed through `copyNote`/`clearClipboard`/`pasteNote`. It does **not** use
  the system clipboard and is distinct from the existing Duplicate and Copy-path
  actions.
- **Move** relocates the note to a chosen directory using the existing
  folder-tree picker pattern. It preserves body and pin state, updates the
  selected note/editor to the new path, and never overwrites a same-named file
  (a unique sibling name is chosen instead). It never recreates the old path.
- The folder picker is a small public widget (`FolderPickerDialog` +
  `showFolderPicker`) under `lib/ui/dialogs/widgets/folder_picker.dart`, one
  widget per file, following the existing dialog pattern.

### Editor close-on-delete (Task 3)

- After a vault rescan, if `selectedNote.path` no longer exists, the stale
  selection is cleared.
- Deleting the containing directory naturally removes the note path and must do
  the same.
- When the current file is missing, the editor closes **without flushing or
  writing**, so a deleted note is not recreated by autosave or close.
- Normal close/switch behavior for existing notes is unchanged.

## Consequences

- Copy/Paste/Move are session-scoped, additive controller APIs; no existing
  behavior changes.
- Paste never overwrites: unique naming is applied against the destination
  directory.
- Move is a relocation, not a copy — the source path is not recreated.
- Deleted notes stay deleted: the editor's close path distinguishes a genuine
  deletion (file absent → `closeWithoutFlush`) from a normal switch (file
  present → `close`, which may flush).
- The clipboard is intentionally not persisted; closing the app clears it.
