import 'package:material_ui/material_ui.dart';

import '../../../logic/vault_controller.dart';
import '../../../models/settings.dart';

/// Notes settings page: which surface creates a new note.
///
/// Category heading and scrolling are supplied by the settings shell; this
/// widget renders only the page body.
class NotesSettings extends StatelessWidget {
  const NotesSettings({super.key, required this.controller});

  final VaultController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              key: const Key('new-note-picker-switch'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('Use system picker for new notes', style: theme.textTheme.bodySmall),
              value: controller.settings.newNotePicker == NewNotePicker.system,
              onChanged: (value) => controller.setNewNotePicker(
                value ? NewNotePicker.system : NewNotePicker.builtin,
              ),
            ),
            SwitchListTile(
              key: const Key('normal-mode-enabled-switch'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('Normal editing mode available', style: theme.textTheme.bodySmall),
              value: controller.settings.normalModeEnabled,
              onChanged: controller.setNormalModeEnabled,
            ),
            SwitchListTile(
              key: const Key('markdown-mode-enabled-switch'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('Markdown editing mode available', style: theme.textTheme.bodySmall),
              value: controller.settings.markdownModeEnabled,
              onChanged: controller.setMarkdownModeEnabled,
            ),
            SwitchListTile(
              key: const Key('preview-tags-switch'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('Show inline tags in preview', style: theme.textTheme.bodySmall),
              value: controller.settings.showPreviewTags,
              onChanged: controller.setShowPreviewTags,
            ),
          ],
        );
      },
    );
  }
}
