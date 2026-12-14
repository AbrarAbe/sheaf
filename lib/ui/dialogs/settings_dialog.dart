import 'package:material_ui/material_ui.dart';

import '../../logic/matugen_theme_service.dart';
import '../../logic/vault_controller.dart';
import 'welcome_screen.dart';
import 'widgets/appearance_settings.dart';
import 'widgets/keyboard_shortcuts_settings.dart';
import 'widgets/notes_settings.dart';
import 'widgets/settings_navigation_entry.dart';
import 'widgets/vault_settings.dart';

/// The categories available in the Settings sidebar.
enum SettingsCategory { appearance, notes, vault, keyboardShortcuts }

extension SettingsCategoryLabel on SettingsCategory {
  String get label => switch (this) {
    SettingsCategory.appearance => 'Appearance',
    SettingsCategory.notes => 'Notes',
    SettingsCategory.vault => 'Vault',
    SettingsCategory.keyboardShortcuts => 'Keyboard Shortcuts',
  };
}

/// App settings: theme selection and vault location.
///
/// [pickFolder] is injectable for tests; production opens the native chooser.
Future<void> showSettingsDialog(
  BuildContext context,
  VaultController controller, {
  Future<String?> Function()? pickFolder,
  MatugenThemeService? matugenTheme,
}) {
  return showDialog(
    context: context,
    builder: (_) => _SettingsDialog(
      controller: controller,
      pickFolder: pickFolder ?? WelcomeScreen.defaultPickFolder,
      matugenTheme: matugenTheme,
    ),
  );
}

class _SettingsDialog extends StatefulWidget {
  const _SettingsDialog({required this.controller, required this.pickFolder, this.matugenTheme});

  final VaultController controller;
  final Future<String?> Function() pickFolder;
  final MatugenThemeService? matugenTheme;

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  SettingsCategory _category = SettingsCategory.appearance;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final useVerticalNavigation = media.size.width >= 680;
    final availableWidth = media.size.width - media.padding.horizontal - 48;
    final availableHeight = media.size.height - media.padding.vertical - 240;
    final maxWidth = useVerticalNavigation ? 860.0 : 680.0;
    final maxHeight = useVerticalNavigation ? 520.0 : 460.0;
    final dialogWidth = availableWidth.clamp(280.0, maxWidth).toDouble();
    final dialogHeight = availableHeight.clamp(140.0, maxHeight).toDouble();

    final categories = [
      for (final category in SettingsCategory.values)
        SettingsNavigationEntry(
          key: Key('settings-category-${category.name}'),
          label: category.label,
          selected: category == _category,
          onTap: () => setState(() => _category = category),
        ),
    ];

    final page = LayoutBuilder(
      builder: (context, constraints) {
        final contentWidth = constraints.maxWidth < 280 ? 280.0 : constraints.maxWidth;
        return SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: contentWidth,
              child: switch (_category) {
                SettingsCategory.appearance => AppearanceSettings(
                  controller: widget.controller,
                  matugenTheme: widget.matugenTheme,
                ),
                SettingsCategory.notes => NotesSettings(controller: widget.controller),
                SettingsCategory.vault => VaultSettings(
                  controller: widget.controller,
                  pickFolder: widget.pickFolder,
                ),
                SettingsCategory.keyboardShortcuts => KeyboardShortcutsSettings(
                  controller: widget.controller,
                ),
              },
            ),
          ),
        );
      },
    );

    return AlertDialog(
      title: const Text('Settings'),
      content: SizedBox(
        key: const Key('settings-dialog-content'),
        width: dialogWidth,
        height: dialogHeight,
        child: useVerticalNavigation
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    key: const Key('settings-navigation-vertical'),
                    width: 144,
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        for (var index = 0; index < categories.length; index++) ...[
                          categories[index],
                          if (index < categories.length - 1) const SizedBox(height: 5),
                        ],
                      ],
                    ),
                  ),
                  const VerticalDivider(width: 16),
                  Expanded(child: page),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    key: const Key('settings-navigation-horizontal'),
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.zero,
                      children: [
                        for (final category in categories)
                          Padding(padding: const EdgeInsets.only(right: 4), child: category),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Divider(height: 1),
                  const SizedBox(height: 8),
                  Expanded(child: page),
                ],
              ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(enabledMouseCursor: SystemMouseCursors.click),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
