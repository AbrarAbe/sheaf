import 'package:animated_toggle_switch/animated_toggle_switch.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/settings.dart';
import '../../../theme/quire_theme.dart';

/// An animated rolling selector for the System / Light / Dark theme mode.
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

  static const _values = [ThemeSetting.system, ThemeSetting.light, ThemeSetting.dark];

  static IconData _icon(ThemeSetting setting) => switch (setting) {
    ThemeSetting.system => Icons.brightness_auto_outlined,
    ThemeSetting.light => Icons.light_mode_outlined,
    ThemeSetting.dark => Icons.dark_mode_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final values = systemOnly ? const [ThemeSetting.system] : _values;
    final current = values.contains(value) ? value : ThemeSetting.system;

    return Semantics(
      key: const Key('theme-mode-selector'),
      label: 'Theme mode',
      child: AnimatedToggleSwitch<ThemeSetting>.rolling(
        key: const Key('theme-mode-switch'),
        current: current,
        values: values,
        onChanged: systemOnly
            ? null
            : (selected) {
                onChanged(selected);
              },
        iconBuilder: (setting, foreground) => Icon(
          key: Key('theme-mode-icon-${setting.name}'),
          _icon(setting),
          size: 19,
          color: foreground ? theme.colorScheme.onPrimary : theme.colorScheme.onSurfaceVariant,
        ),
        height: 44,
        indicatorSize: const Size.fromWidth(92),
        borderWidth: 1,
        animationDuration: const Duration(milliseconds: 320),
        animationCurve: Curves.easeOutCubic,
        inactiveOpacity: 0.72,
        loading: false,
        style: ToggleStyle(
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
          indicatorColor: theme.colorScheme.primary,
          borderColor: theme.colorScheme.outlineVariant,
          borderRadius: BorderRadius.circular(QuireRadius.m),
          indicatorBorderRadius: BorderRadius.circular(QuireRadius.m - 1),
        ),
      ),
    );
  }
}
