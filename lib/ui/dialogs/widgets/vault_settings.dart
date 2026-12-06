import 'package:material_ui/material_ui.dart';

import '../../../logic/vault_controller.dart';

/// Vault settings page: current vault path and the Change vault action.
///
/// Category heading and scrolling are supplied by the settings shell; this
/// widget renders only the page body. [pickFolder] is injectable for tests;
/// production opens the native chooser.
class VaultSettings extends StatelessWidget {
  const VaultSettings({
    super.key,
    required this.controller,
    required this.pickFolder,
  });

  final VaultController controller;
  final Future<String?> Function() pickFolder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final pathStyle = TextStyle(
          fontFamily: 'monospace',
          fontSize: 12,
          color: theme.colorScheme.onSurfaceVariant,
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    controller.vaultPath,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: pathStyle,
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(enabledMouseCursor: SystemMouseCursors.click),
                  onPressed: () async {
                    final picked = await pickFolder();
                    if (picked != null) await controller.openVault(picked);
                  },
                  child: const Text('Change vault…'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
