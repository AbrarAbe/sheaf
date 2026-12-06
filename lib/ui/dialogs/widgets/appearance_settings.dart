import 'package:material_ui/material_ui.dart';

import '../../../logic/matugen_theme_service.dart';
import '../../../logic/vault_controller.dart';
import '../../../logic/zoom.dart';
import '../../../models/settings.dart';
import '../../../theme/quire_theme.dart';
import '../../../theme/worlds.dart';
import 'matugen_setup_card.dart';
import 'theme_world_chip.dart';

/// Appearance settings page: theme world, theme mode, editor type size,
/// zoom, and window-controls toggle.
///
/// Category heading and scrolling are supplied by the settings shell; this
/// widget renders only the page body.
class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key, required this.controller, this.matugenTheme});

  final VaultController controller;
  final MatugenThemeService? matugenTheme;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, ?matugenTheme]),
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
                  ThemeWorldChip(
                    world: world,
                    selected: controller.settings.themeWorld == world.id,
                    previewColors: _previewColors(world, context),
                    status: world.id == 'matugen' ? _matugenStatus(matugenTheme?.status) : null,
                    onSelected: () => controller.setThemeWorld(world.id),
                  ),
              ],
            ),
            if (controller.settings.themeWorld == 'matugen' &&
                matugenTheme != null &&
                matugenTheme!.status != MatugenThemeStatus.ready) ...[
              const SizedBox(height: QuireSpace.m),
              MatugenSetupCard(service: matugenTheme!, onRecheck: matugenTheme!.recheck),
            ],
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
                    SizedBox(width: 72, child: Text('Type size', style: theme.textTheme.bodySmall)),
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
                      onPressed: () =>
                          controller.setZoom(stepZoom(controller.settings.zoomFactor, up: false)),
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
                      onPressed: () =>
                          controller.setZoom(stepZoom(controller.settings.zoomFactor, up: true)),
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

  ThemeWorldStatus? _matugenStatus(MatugenThemeStatus? status) => switch (status) {
    MatugenThemeStatus.ready => ThemeWorldStatus.ready,
    MatugenThemeStatus.invalidPalette => ThemeWorldStatus.invalidPalette,
    MatugenThemeStatus.notConfigured || null => ThemeWorldStatus.notConfigured,
  };

  List<Color> _previewColors(ThemeWorld world, BuildContext context) {
    if (world.id == 'matugen') {
      final palette = matugenTheme?.palette;
      if (palette != null) {
        final scheme = switch (controller.settings.theme) {
          ThemeSetting.light => palette.light,
          ThemeSetting.dark => palette.dark,
          ThemeSetting.system =>
            MediaQuery.platformBrightnessOf(context) == Brightness.dark
                ? palette.dark
                : palette.light,
        };
        return [scheme.primary, scheme.surface, scheme.onSurface];
      }
      final theme = Theme.of(context);
      return [
        theme.colorScheme.outlineVariant,
        theme.colorScheme.surfaceContainerHighest,
        theme.colorScheme.onSurfaceVariant,
      ];
    }

    final data = switch (controller.settings.theme) {
      ThemeSetting.light => world.light(),
      ThemeSetting.dark => world.dark(),
      ThemeSetting.system =>
        MediaQuery.platformBrightnessOf(context) == Brightness.dark ? world.dark() : world.light(),
    };
    final scheme = data.colorScheme;
    return [scheme.primary, scheme.surface, scheme.onSurface];
  }
}
