import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../logic/search_controller.dart';
import '../../logic/vault_controller.dart';
import '../../models/note.dart';
import '../common/context_menus.dart';
import '../common/corner_toast.dart';
import '../common/widgets/hover_scrollbar.dart';
import '../common/widgets/loading_overlay.dart';
import '../dialogs/confirm_delete.dart';
import '../dialogs/note_info.dart';
import '../dialogs/widgets/folder_picker.dart';
import 'widgets/empty_state.dart';
import 'widgets/note_row.dart';
import 'widgets/scope_chip.dart';

/// The note list pane: filter field, day-grouped compact rows, full keyboard
/// navigation (arrows move selection, Enter opens, Esc dismisses, Ctrl+F
/// focuses the filter).
class ListPane extends StatefulWidget {
  const ListPane({super.key, required this.controller, this.onCreateNote, this.onMoveNote});

  final VaultController controller;

  /// Hook for the compose action; wired to the shared shell handler.
  final Future<Note?> Function()? onCreateNote;

  /// Flush-aware move handler wired by the shell. The shell flushes the
  /// editor's current note (if it is the one being moved) BEFORE the
  /// repository move, so a pending autosave can never recreate the old path.
  /// When null, ListPane falls back to [VaultController.moveNote] directly
  /// (standalone panes with no open editor).
  final Future<void> Function(String relPath, String destFolder)? onMoveNote;

  @override
  State<ListPane> createState() => _ListPaneState();
}

class _ListPaneState extends State<ListPane> {
  final _listFocus = FocusNode();
  final _rowKeys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _listFocus.requestFocus();
  }

  @override
  void dispose() {
    _listFocus.dispose();
    super.dispose();
  }

  /// Notes in current display order (scope-filtered, newest-first).
  List<Note> get _orderedNotes => widget.controller.visibleNotes.toList();

  /// Trash [note] after confirming, then offers an undo toast backed by trash.
  Future<void> _onTrash(Note note) async {
    final confirmed = await showConfirmDeleteDialog(
      context,
      title: 'Move to trash?',
      message: 'Are you sure you want to move "${note.title}" to trash?',
      confirmLabel: 'Move to trash',
    );
    if (!confirmed || !mounted) return;

    final controller = widget.controller;
    await showLoadingOverlay(context, controller.trashNote(note.path));
    if (!mounted) return;
    final entries = await controller.trash();
    if (!mounted || entries.isEmpty) return;
    // The entry we just created is the last one in the list.
    final entry = entries.last;
    CornerToast.show(
      context,
      message: 'Trashed "${note.title}"',
      actionLabel: 'Undo',
      icon: Icons.delete_outline_rounded,
      onAction: () => controller.restoreFromTrash(entry.trashedName),
    );
  }

  /// Creates a sibling copy of [note] and confirms the result with a toast.
  Future<void> _onDuplicate(Note note) async {
    final duplicate = await showLoadingOverlay(context, widget.controller.duplicateNote(note.path));
    if (!mounted) return;
    CornerToast.show(
      context,
      message: 'Duplicated "${duplicate.title}"',
      icon: Icons.copy_all_outlined,
    );
  }

  /// Stages [note] in the session clipboard (file-manager Copy).
  void _onCopy(Note note) {
    widget.controller.copyNote(note);
    CornerToast.show(context, message: 'Copied "${note.title}"', icon: Icons.content_copy_outlined);
  }

  /// Shows the folder picker and moves [note] into the chosen folder.
  Future<void> _onMove(Note note) async {
    final folder = await showFolderPicker(
      context,
      title: 'Move to folder',
      folders: widget.controller.folders,
      initial: widget.controller.selectedFolder,
    );
    if (folder == null || !mounted) return;
    final move =
        widget.onMoveNote ??
        (relPath, destFolder) => widget.controller.moveNote(relPath, destFolder);
    await showLoadingOverlay(context, move(note.path, folder));
    if (!mounted) return;
    CornerToast.show(
      context,
      message: 'Moved "${note.title}"',
      icon: Icons.drive_file_move_outlined,
    );
  }

  /// Pastes the staged clipboard note into the current folder scope.
  Future<void> _onPaste() async {
    final pasted = await showLoadingOverlay(context, widget.controller.pasteNote());
    if (!mounted || pasted == null) return;
    CornerToast.show(
      context,
      message: 'Pasted "${pasted.title}"',
      icon: Icons.content_paste_outlined,
    );
  }

  /// Copies [note]'s absolute filesystem path to the clipboard.
  Future<void> _onCopyPath(Note note) async {
    final absolutePath = widget.controller.fileOf(note.path).path;
    await Clipboard.setData(ClipboardData(text: absolutePath));
    if (!mounted) return;
    CornerToast.show(
      context,
      message: 'Copied path to clipboard',
      icon: Icons.content_copy_outlined,
    );
  }

  /// Permanently deletes [note] after a confirmation dialog.
  Future<void> _onDelete(Note note) async {
    final confirmed = await showConfirmDeleteDialog(
      context,
      title: 'Delete permanently?',
      message: 'This action cannot be undone.\n"${note.title}" will be permanently deleted.',
      confirmLabel: 'Delete permanently',
    );
    if (!confirmed || !mounted) return;

    await showLoadingOverlay(context, widget.controller.deleteNote(note.path));
    if (!mounted) return;
    CornerToast.show(
      context,
      message: 'Deleted "${note.title}"',
      icon: Icons.delete_outline_rounded,
    );
  }

  /// Shows a non-modal note info dialog with metadata.
  void _showNoteInfo(Note note) {
    showDialog(
      context: context,
      builder: (_) => NoteInfoDialog(controller: widget.controller, note: note),
    );
  }

  ContextMenu<Object?> get _scaffoldMenu {
    final controller = widget.controller;
    return quireMenu([
      menuItem('New note', value: 'new-note', icon: Icons.note_add_outlined),
      menuItem(
        'Paste',
        value: 'paste',
        icon: Icons.content_paste_outlined,
        enabled: controller.hasClipboard,
      ),
    ]);
  }

  /// Arrow-key navigation over the visible list; clamps at both ends.
  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final notes = _orderedNotes;
    if (notes.isEmpty) return KeyEventResult.ignored;

    final currentPath = widget.controller.selectedNotePath;
    var index = notes.indexWhere((n) => n.path == currentPath);

    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        index = (index + 1).clamp(0, notes.length - 1);
      case LogicalKeyboardKey.arrowUp:
        index = index <= 0 ? 0 : index - 1;
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        index = index < 0 ? 0 : index;
      default:
        return KeyEventResult.ignored;
    }

    widget.controller.selectNote(notes[index]);
    _revealRow(notes[index].path);
    return KeyEventResult.handled;
  }

  void _revealRow(String path) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final keyContext = _rowKeys[path]?.currentContext;
      if (keyContext != null) Scrollable.ensureVisible(keyContext);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Focus(
      focusNode: _listFocus,
      autofocus: true,
      onKeyEvent: _onKeyEvent,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) => QuireContextMenuRegion(
          menu: _scaffoldMenu,
          onItemSelected: (value) {
            if (value == 'new-note') widget.onCreateNote?.call();
            if (value == 'paste') _onPaste();
          },
          child: Container(
            color: theme.colorScheme.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Toolbar: scope chips + New note (feedback F13 — vault-wide
                // search moved to the Ctrl+K palette).
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: ListenableBuilder(
                          listenable: widget.controller,
                          builder: (context, _) => _scopeChips(theme),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: widget.onCreateNote == null
                            ? null
                            : () => widget.onCreateNote!(),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('New note'),
                        style: FilledButton.styleFrom(
                          enabledMouseCursor: SystemMouseCursors.click,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          textStyle: GoogleFonts.hankenGrotesk(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
                Expanded(child: _buildList(theme)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Removable scope indicators; a dim caption when the vault is unscoped.
  Widget _scopeChips(ThemeData theme) {
    final controller = widget.controller;
    final folder = controller.selectedFolder;
    final tag = controller.selectedTag;
    if (folder == null && tag == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          'All notes',
          style: GoogleFonts.splineSansMono(
            fontSize: 11,
            letterSpacing: 0.5,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .7),
          ),
        ),
      );
    }
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (folder != null)
          ScopeChip(
            key: const Key('scope-chip-folder'),
            icon: Icons.folder_outlined,
            label: 'in $folder',
            onClear: () => controller.selectFolder(null),
          ),
        if (tag != null)
          ScopeChip(
            key: const Key('scope-chip-tag'),
            icon: Icons.sell_outlined,
            label: '#$tag',
            onClear: () => controller.selectTag(null),
          ),
      ],
    );
  }

  Widget _buildList(ThemeData theme) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final sorted = controller.visibleNotes.toList();

        if (sorted.isEmpty) {
          return EmptyState(onCreate: widget.onCreateNote);
        }

        // Pinned notes float above everything as their own section (story 13);
        // the rest keeps its day-grouping, newest-first.
        final pinned = sorted.where((n) => controller.isPinned(n.path)).toList();
        final rest = sorted.where((n) => !controller.isPinned(n.path)).toList();

        final blocks = <Widget>[];
        if (pinned.isNotEmpty) {
          blocks.add(_pinnedHeader(theme, controller.settings.pinnedExpanded, pinned.length));
          if (controller.settings.pinnedExpanded) {
            for (final note in pinned) {
              blocks.add(_rowFor(controller, note));
            }
          }
        }

        // Group into consecutive day buckets (list is already newest-first).
        final groups = <String, List<Note>>{};
        String? lastLabel;
        for (final n in rest) {
          final label = dayLabel(n.updatedAt ?? DateTime.now());
          if (label != lastLabel) groups[label] = [];
          groups[label]!.add(n);
          lastLabel = label;
        }
        for (final entry in groups.entries) {
          blocks.add(_eyebrow(theme, entry.key.toUpperCase()));
          for (final note in entry.value) {
            blocks.add(_rowFor(controller, note));
          }
        }

        return HoverScrollbar(child: ListView(children: blocks));
      },
    );
  }

  Padding _pinnedHeader(ThemeData theme, bool expanded, int count) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
    child: Row(
      children: [
        Text(
          'PINNED',
          style: GoogleFonts.splineSansMono(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.9,
            height: 16 / 11,
            color: theme.colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: 6),
        Container(
          key: const Key('pinned-count'),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            // Grey and quiet while expanded (the rows are already visible);
            // takes a primary tint while collapsed to hint at hidden pins.
            color: expanded
                ? theme.colorScheme.onSurface.withValues(alpha: 0.06)
                : theme.colorScheme.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: GoogleFonts.splineSansMono(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.4,
              height: 16 / 11,
              color: expanded ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.primary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const Spacer(),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: IconButton(
            key: const Key('pinned-toggle'),
            tooltip: expanded ? 'Collapse pinned' : 'Expand pinned',
            mouseCursor: SystemMouseCursors.click,
            iconSize: 16,
            onPressed: () => widget.controller.setPinnedExpanded(!expanded),
            icon: AnimatedRotation(
              turns: expanded ? 0.25 : 0,
              duration: const Duration(milliseconds: 150),
              child: Icon(Icons.chevron_right, size: 16, color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ),
      ],
    ),
  );

  Padding _eyebrow(ThemeData theme, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
    child: Text(
      text,
      style: GoogleFonts.splineSansMono(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.9,
        height: 16 / 11,
        color: theme.colorScheme.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );

  Padding _rowFor(VaultController controller, Note note) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
    child: NoteRow(
      key: _rowKeys.putIfAbsent(note.path, GlobalKey.new),
      note: note,
      selected: controller.selectedNotePath == note.path,
      pinned: controller.isPinned(note.path),
      onTap: () => controller.selectNote(note),
      onTogglePin: () => controller.togglePin(note.path),
      onTrash: () => _onTrash(note),
      onDelete: () => _onDelete(note),
      onDuplicate: () => _onDuplicate(note),
      onCopy: () => _onCopy(note),
      onMove: () => _onMove(note),
      onCopyPath: () => _onCopyPath(note),
      onInfoTap: () => _showNoteInfo(note),
      showDirectory: controller.selectedFolder == null && controller.selectedTag == null,
    ),
  );
}
