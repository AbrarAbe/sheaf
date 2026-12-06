import 'package:material_ui/material_ui.dart';

import '../../../models/settings.dart';
import '../../../theme/quire_theme.dart';

/// A compact segmented selector for the System / Light / Dark theme mode.
class ThemeModeSelector extends StatelessWidget {
  const ThemeModeSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.systemOnly = false,
  });

  final ThemeSetting value;
  final ValueChanged<ThemeSetting> onChanged;

  /// When true, only System is available (used by the Matugen world).
  final bool systemOnly;

  @override
  Widget build(BuildContext context) {
    return RadioGroup<ThemeSetting>(
      groupValue: value,
      onChanged: (selected) {
        if (selected != null) onChanged(selected);
      },
      child: Container(
        key: const Key('theme-mode-selector'),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(QuireRadius.m),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Row(
          children: [
            for (final setting in ThemeSetting.values)
              Expanded(
                child: _ThemeModeSegment(
                  setting: setting,
                  selected: setting == value,
                  enabled: !systemOnly || setting == ThemeSetting.system,
                  onTap: () => onChanged(setting),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ThemeModeSegment extends StatelessWidget {
  const _ThemeModeSegment({
    required this.setting,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final ThemeSetting setting;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  IconData get _icon => switch (setting) {
    ThemeSetting.system => Icons.brightness_auto_outlined,
    ThemeSetting.light => Icons.light_mode_outlined,
    ThemeSetting.dark => Icons.dark_mode_outlined,
  };

  String get _label => switch (setting) {
    ThemeSetting.system => 'System',
    ThemeSetting.light => 'Light',
    ThemeSetting.dark => 'Dark',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = !enabled
        ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.38)
        : selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;

    return Semantics(
      key: Key('theme-mode-semantics-${setting.name}'),
      button: true,
      selected: selected,
      enabled: enabled,
      label: '$_label theme mode',
      child: Material(
        color: selected ? theme.colorScheme.surfaceContainerLowest : Colors.transparent,
        borderRadius: BorderRadius.circular(QuireRadius.s),
        child: InkWell(
          key: Key('theme-mode-${setting.name}'),
          mouseCursor: SystemMouseCursors.click,
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(QuireRadius.s),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_icon, size: 17, color: foreground),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    _label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: foreground,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
