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
          ],
        );
      },
    );
  }
}
