import 'package:material_ui/material_ui.dart';

import '../../../logic/vault_controller.dart';
import '../../../logic/zoom.dart';
import '../../../models/settings.dart';
import '../../../theme/quire_theme.dart';
import '../../../theme/worlds.dart';

/// Appearance settings page: theme world, theme mode, editor type size,
/// zoom, and window-controls toggle.
///
/// Category heading and scrolling are supplied by the settings shell; this
/// widget renders only the page body.
class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key, required this.controller});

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
            Wrap(
              spacing: QuireSpace.s,
              runSpacing: QuireSpace.xs,
              children: [
                for (final world in themeWorlds)
                  ChoiceChip(
                    key: Key('world-${world.id}'),
                    label: Text(world.label),
                    selected: controller.settings.themeWorld == world.id,
                    onSelected: (_) => controller.setThemeWorld(world.id),
                  ),
              ],
            ),
            const SizedBox(height: QuireSpace.s),
            RadioGroup<ThemeSetting>(
              groupValue: controller.settings.theme,
              onChanged: (value) {
                if (value != null) controller.setTheme(value);
              },
              child: Column(
                children: [
                  for (final setting in ThemeSetting.values)
                    RadioListTile<ThemeSetting>(
                      dense: true,
                      title: Text(switch (setting) {
                        ThemeSetting.system => 'System',
                        ThemeSetting.light => 'Light',
                        ThemeSetting.dark => 'Dark',
                      }),
                      value: setting,
                    ),
                ],
              ),
            ),
            const SizedBox(height: QuireSpace.s),
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final size = controller.settings.editorFontSize;
                return Row(
                  children: [
                    SizedBox(
                      width: 72,
                      child: Text('Type size', style: theme.textTheme.bodySmall),
                    ),
                    Expanded(
                      child: Slider(
                        key: const Key('type-size-slider'),
                        value: size,
                        min: 12,
                        max: 24,
                        divisions: 12,
                        label: '${size.round()} px',
                        onChanged: controller.setEditorFontSize,
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${size.round()} px',
                        textAlign: TextAlign.end,
                        style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                      ),
                    ),
                  ],
                );
              },
            ),
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final percent = (controller.settings.zoomFactor * 100).round();
                return Row(
                  children: [
                    SizedBox(width: 72, child: Text('Zoom', style: theme.textTheme.bodySmall)),
                    IconButton(
                      mouseCursor: SystemMouseCursors.click,
                      key: const Key('zoom-out'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => controller.setZoom(
                        stepZoom(controller.settings.zoomFactor, up: false),
                      ),
                      icon: const Icon(Icons.remove_circle_outline, size: 18),
                    ),
                    SizedBox(
                      width: 52,
                      child: Text(
                        '$percent%',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                      ),
                    ),
                    IconButton(
                      mouseCursor: SystemMouseCursors.click,
                      key: const Key('zoom-in'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => controller.setZoom(
                        stepZoom(controller.settings.zoomFactor, up: true),
                      ),
                      icon: const Icon(Icons.add_circle_outline, size: 18),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(enabledMouseCursor: SystemMouseCursors.click),
                      key: const Key('zoom-reset'),
                      onPressed: () => controller.setZoom(1.0),
                      child: const Text('Reset'),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: QuireSpace.s),
            SwitchListTile(
              key: const Key('window-controls-switch'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('Show window controls', style: theme.textTheme.bodySmall),
              value: controller.settings.showWindowControls,
              onChanged: (value) => controller.setShowWindowControls(value),
            ),
          ],
        );
      },
    );
  }
}
