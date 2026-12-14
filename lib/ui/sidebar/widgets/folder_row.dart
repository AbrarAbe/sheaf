import 'package:material_ui/material_ui.dart';

import '../../../data/vault_repository.dart' show FolderNode;
import '../../../logic/vault_controller.dart';
import '../../../models/note.dart';
import '../../common/context_menus.dart';
import '../../common/corner_toast.dart';
import '../../common/widgets/loading_overlay.dart';
import '../../dialogs/confirm_delete.dart';
import 'hover_row.dart';
import 'text_prompt.dart';

/// A folder tree row that renders recursively with indent and
/// expand/collapse chevron. Stateless before v0.3.1 — now Stateful
/// so each subtree remembers expanded state in-memory.
class FolderRow extends StatefulWidget {
  const FolderRow({
    super.key,
    required this.controller,
    required this.node,
    this.depth = 0,
    this.expandVersion = 0,
    this.expandValue = false,
    this.onCreateNote,
  });

  final VaultController controller;
  final FolderNode node;
  final int depth;
  final int expandVersion;
  final bool expandValue;
  final Future<Note?> Function()? onCreateNote;

  @override
  State<FolderRow> createState() => _FolderRowState();
}

class _FolderRowState extends State<FolderRow> {
  bool _expanded = false;
  // Last selection value this row observed. The controller is a single shared,
  // mutable object, so `oldWidget.controller.selectedFolder` in
  // didUpdateWidget already holds the NEW value and cannot reveal a
  // transition — we track it here instead.
  String? _prevSelected;

  @override
  void initState() {
    super.initState();
    _prevSelected = widget.controller.selectedFolder;
  }

  @override
  void didUpdateWidget(covariant FolderRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expandVersion != oldWidget.expandVersion) {
      _expanded = widget.expandValue;
    }
    // Auto-expand a collapsed folder when it becomes the selected folder,
    // so its subfolders are revealed. Only triggers on a selection transition
    // (not on every rebuild), so a manually collapsed selected folder stays
    // collapsed until re-selected.
    final isSelected = widget.controller.selectedFolder == widget.node.relPath;
    final wasSelected = _prevSelected == widget.node.relPath;
    if (isSelected && !wasSelected && widget.node.children.isNotEmpty && !_expanded) {
      _expanded = true;
    }
    _prevSelected = widget.controller.selectedFolder;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final node = widget.node;
    final depth = widget.depth;
    final isSelected = controller.selectedFolder == node.relPath;
    final hasChildren = node.children.isNotEmpty;

    return Column(
      spacing: 2,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(left: depth * 16.0),
          child: Row(
            children: [
              if (hasChildren)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    mouseCursor: SystemMouseCursors.click,
                    borderRadius: BorderRadius.circular(4),
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: AnimatedRotation(
                        turns: _expanded ? 0.25 : 0,
                        duration: const Duration(milliseconds: 150),
                        child: Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                )
              else
                const SizedBox(width: 26),
              Expanded(
                child: QuireContextMenuRegion(
                  menu: quireMenu([
                    menuItem(
                      'New note inside',
                      value: 'new-note-inside',
                      icon: Icons.note_add_outlined,
                      enabled: widget.onCreateNote != null,
                    ),
                    menuItem(
                      'New folder inside',
                      value: 'new-inside',
                      icon: Icons.create_new_folder_outlined,
                    ),
                    menuItem('Rename', value: 'rename', icon: Icons.drive_file_rename_outline),
                    menuDivider,
                    menuItem(
                      'Trash',
                      value: 'trash',
                      icon: Icons.delete_outline,
                      shortcut: deleteActivator,
                    ),
                    menuItem(
                      'Delete',
                      value: 'delete',
                      icon: Icons.delete_forever_outlined,
                      destructive: true,
                    ),
                  ]),
                  onItemSelected: (value) async {
                    switch (value) {
                      case 'new-note-inside':
                        controller.selectFolder(node.relPath);
                        if (hasChildren && !_expanded && mounted) {
                          setState(() => _expanded = true);
                        }
                        await widget.onCreateNote?.call();
                      case 'new-inside':
                        await _promptAndCreate(context);
                      case 'rename':
                        await _promptAndRename(context);
                      case 'trash':
                        final confirmed = await showConfirmDeleteDialog(
                          context,
                          title: 'Move folder to trash?',
                          message:
                              'Entire folder "${node.name}" and ALL its contents (subdirectories, notes, files)\nwill be moved to trash.',
                          confirmLabel: 'Move folder to trash',
                        );
                        if (!confirmed || !context.mounted) return;
                        await showLoadingOverlay(context, controller.deleteFolder(node.relPath));
                      case 'delete':
                        final deleteConfirmed = await showConfirmDeleteDialog(
                          context,
                          title: 'Delete folder permanently?',
                          message:
                              'Entire folder "${node.name}" and ALL its contents (subdirectories, notes, files)\nwill be permanently deleted. This action cannot be undone.',
                          confirmLabel: 'Delete permanently',
                          confirmIcon: Icons.delete_forever_outlined,
                        );
                        if (!deleteConfirmed || !context.mounted) return;
                        await showLoadingOverlay(
                          context,
                          controller.deleteFolderForever(node.relPath),
                        );
                        if (!context.mounted) return;
                        CornerToast.show(
                          context,
                          message: 'Deleted "${node.name}"',
                          icon: Icons.delete_forever_outlined,
                        );
                    }
                  },
                  child: HoverRow(
                    selected: isSelected,
                    onTap: () {
                      controller.selectFolder(node.relPath);
                      // Reveal subfolders when selecting a collapsed folder.
                      if (hasChildren && !_expanded) {
                        setState(() => _expanded = true);
                      }
                    },
                    icon: isSelected ? Icons.folder_rounded : Icons.folder_outlined,
                    label: node.name,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_expanded && hasChildren)
          Column(
            children: [
              for (final child in node.children)
                FolderRow(
                  key: ValueKey(child.relPath),
                  controller: controller,
                  node: child,
                  depth: depth + 1,
                  expandVersion: widget.expandVersion,
                  expandValue: widget.expandValue,
                  onCreateNote: widget.onCreateNote,
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _promptAndCreate(BuildContext context) async {
    final name = await textPrompt(context, title: 'New folder inside "${widget.node.name}"');
    if (name != null && name.trim().isNotEmpty) {
      await widget.controller.createFolderAt(widget.node.relPath, name.trim());
    }
  }

  Future<void> _promptAndRename(BuildContext context) async {
    final name = await textPrompt(context, title: 'Rename folder', initial: widget.node.name);
    if (name != null && name.trim().isNotEmpty && name.trim() != widget.node.name) {
      await widget.controller.renameFolder(widget.node.relPath, name.trim());
    }
  }
}
