import 'package:material_ui/material_ui.dart';

import '../../../logic/vault_controller.dart';
import '../../../models/shortcut_settings.dart';
import 'shortcut_row.dart';

/// Keyboard Shortcuts settings page: rebindable actions and Reset all.
///
/// Category heading and scrolling are supplied by the settings shell; this
/// widget renders only the page body.
class KeyboardShortcutsSettings extends StatelessWidget {
  const KeyboardShortcutsSettings({super.key, required this.controller});

  final VaultController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final overrides = controller.settings.shortcutOverrides;
        final visible = ShortcutAction.values
            .where((a) => a != ShortcutAction.continueList)
            .toList();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final action in visible)
              ShortcutRow(action: action, overrides: overrides, controller: controller),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                style: TextButton.styleFrom(enabledMouseCursor: SystemMouseCursors.click),
                key: const Key('reset-all-shortcuts'),
                onPressed: overrides.isEmpty ? null : () => controller.resetAllShortcuts(),
                child: const Text('Reset all'),
              ),
            ),
          ],
        );
      },
    );
  }
}
