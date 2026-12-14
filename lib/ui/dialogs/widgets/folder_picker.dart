import 'package:material_ui/material_ui.dart';
import 'package:sheaf/data/vault_repository.dart';

/// Shows a folder-tree picker and returns the chosen vault-relative folder
/// ('' = vault root) on confirm, or null when cancelled.
///
/// [initial] seeds the dropdown selection; [title] labels the dialog so a
/// caller can distinguish "Move to" from other pickers.
Future<String?> showFolderPicker(
  BuildContext context, {
  required String title,
  required List<FolderNode> folders,
  String? initial,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => FolderPickerDialog(title: title, folders: folders, initial: initial ?? ''),
  );
}

/// Modal folder-tree picker used by file-manager-style actions (e.g. Move).
/// One folder choice per invocation; the caller decides what the chosen
/// folder means.
class FolderPickerDialog extends StatefulWidget {
  const FolderPickerDialog({
    super.key,
    required this.title,
    required this.folders,
    this.initial = '',
  });

  final String title;
  final List<FolderNode> folders;
  final String initial;

  @override
  State<FolderPickerDialog> createState() => _FolderPickerDialogState();
}

class _FolderPickerDialogState extends State<FolderPickerDialog> {
  late String _folder = widget.initial;

  Iterable<(String, int)> _flatten() sync* {
    for (final node in widget.folders) {
      yield* _flattenNode(node, 0);
    }
  }

  Iterable<(String, int)> _flattenNode(FolderNode node, int depth) sync* {
    yield (node.relPath, depth);
    for (final child in node.children) {
      yield* _flattenNode(child, depth + 1);
    }
  }

  void _confirm() => Navigator.of(context).pop(_folder);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = _flatten().toList();
    final menuItemStyle = MenuItemButton.styleFrom(
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      textStyle: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurface),
    );

    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) => DropdownMenu<String>(
                width: constraints.maxWidth,
                initialSelection: _folder,
                requestFocusOnTap: false,
                enableFilter: false,
                enableSearch: false,
                label: const Text('Folder'),
                onSelected: (value) => setState(() => _folder = value ?? ''),
                dropdownMenuEntries: [
                  DropdownMenuEntry<String>(value: '', label: 'Vault root', style: menuItemStyle),
                  for (final entry in entries)
                    DropdownMenuEntry<String>(
                      value: entry.$1,
                      label: entry.$1,
                      style: menuItemStyle,
                      labelWidget: Row(
                        children: [
                          SizedBox(width: entry.$2 * 8.0),
                          Expanded(
                            child: Text(entry.$1, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(enabledMouseCursor: SystemMouseCursors.click),
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(enabledMouseCursor: SystemMouseCursors.click),
          onPressed: _confirm,
          child: const Text('Move'),
        ),
      ],
    );
  }
}
