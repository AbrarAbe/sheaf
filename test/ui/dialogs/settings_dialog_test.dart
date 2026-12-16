import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sheaf/logic/matugen_theme_service.dart';
import 'package:sheaf/models/settings.dart';
import 'package:sheaf/ui/dialogs/settings_dialog.dart';

import '../../helpers/spy_vault_controller.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sheaf_settings_ui_test');
  });

  tearDown(() async => tempDir.delete(recursive: true));

  Future<SpyVaultController> pumpSettings(
    WidgetTester tester, {
    Future<String?> Function()? pickFolder,
    MatugenThemeService? matugenTheme,
  }) async {
    final controller = SpyVaultController('${tempDir.path}/settings.json');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showSettingsDialog(
                  context,
                  controller,
                  pickFolder: pickFolder,
                  matugenTheme: matugenTheme,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return controller;
  }

  Future<void> openCategory(WidgetTester tester, SettingsCategory category) async {
    await tester.tap(find.byKey(Key('settings-category-${category.name}')));
    await tester.pumpAndSettle();
  }

  testWidgets('shows category navigation and the appearance page by default', (tester) async {
    await pumpSettings(tester);

    expect(find.text('Settings'), findsOneWidget);
    for (final category in SettingsCategory.values) {
      expect(find.text(category.label), findsOneWidget);
    }
    expect(find.byKey(const Key('theme-mode-icon-system')), findsWidgets);
    expect(find.byKey(const Key('theme-mode-icon-light')), findsWidgets);
    expect(find.byKey(const Key('theme-mode-icon-dark')), findsWidgets);
    expect(find.text('/old/vault'), findsNothing);
  });

  testWidgets('Matugen status and setup card guide an unconfigured user', (tester) async {
    final service = MatugenThemeService(filePath: '${tempDir.path}/matugen/sheaf.json');
    addTearDown(service.dispose);

    final controller = await pumpSettings(tester, matugenTheme: service);
    expect(find.text('Not configured'), findsOneWidget);
    expect(find.byKey(const Key('matugen-setup-card')), findsNothing);

    await tester.tap(find.byKey(const Key('world-matugen')));
    await tester.pumpAndSettle();

    expect(controller.settings.themeWorld, 'matugen');
    expect(find.byKey(const Key('matugen-setup-card')), findsOneWidget);
    expect(find.text('Matugen setup required'), findsOneWidget);
    expect(find.byKey(const Key('matugen-copy-setup')), findsOneWidget);
    expect(find.byKey(const Key('matugen-recheck')), findsOneWidget);
  });

  testWidgets('Copy setup commands includes the template and TOML block', (tester) async {
    Object? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'Clipboard.setData') {
        copied = call.arguments['text'];
      }
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final service = MatugenThemeService(filePath: '${tempDir.path}/matugen/sheaf.json');
    addTearDown(service.dispose);
    await pumpSettings(tester, matugenTheme: service);
    await tester.tap(find.byKey(const Key('world-matugen')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('matugen-copy-setup')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('matugen-copy-setup')));
    await tester.pumpAndSettle();

    expect(copied, contains('~/.config/matugen/templates/sheaf.json'));
    expect(copied, contains("output_path = '~/.config/sheaf/sheaf.json'"));
    expect(copied, contains('[templates.sheaf]'));
    expect(copied, contains('matugen image /path/to/wallpaper.jpg'));
  });

  testWidgets('Recheck discovers a generated Matugen palette', (tester) async {
    final service = MatugenThemeService(filePath: '${tempDir.path}/matugen/sheaf.json');
    addTearDown(service.dispose);
    await pumpSettings(tester, matugenTheme: service);
    await tester.tap(find.byKey(const Key('world-matugen')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('matugen-setup-card')), findsOneWidget);

    await tester.runAsync(() async {
      await Directory('${tempDir.path}/matugen').create(recursive: true);
      await File('${tempDir.path}/matugen/sheaf.json').writeAsString(_validMatugenJson);
    });
    await tester.ensureVisible(find.byKey(const Key('matugen-recheck')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('matugen-recheck')));
      final deadline = DateTime.now().add(const Duration(seconds: 2));
      while (service.status != MatugenThemeStatus.ready &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();

    expect(service.status, MatugenThemeStatus.ready);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.byKey(const Key('world-status-matugen')), findsOneWidget);
    expect(find.byKey(const Key('matugen-setup-card')), findsNothing);
    final matugenPrimary = tester.widget<ColoredBox>(
      find.byKey(const Key('world-preview-matugen-0')),
    );
    expect(matugenPrimary.color, const Color(0xFF2F4BD7));
  });

  testWidgets('choosing Light calls setTheme', (tester) async {
    final controller = await pumpSettings(tester);

    expect(find.byKey(const Key('theme-mode-selector')), findsOneWidget);
    expect(find.byKey(const Key('theme-mode-switch')), findsOneWidget);
    expect(find.byKey(const Key('theme-mode-icon-system')), findsWidgets);
    expect(find.byKey(const Key('theme-mode-icon-light')), findsWidgets);
    expect(find.byKey(const Key('theme-mode-icon-dark')), findsWidgets);

    await tester.tap(find.byKey(const Key('theme-mode-icon-light')).first);
    await tester.pumpAndSettle();

    expect(controller.themes.last, ThemeSetting.light);
  });

  testWidgets('Matugen disables light and dark theme modes', (tester) async {
    final controller = await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('world-matugen')));
    await tester.pumpAndSettle();

    expect(controller.settings.themeWorld, 'matugen');
    expect(controller.settings.theme, ThemeSetting.system);
    expect(find.byKey(const Key('theme-mode-icon-system')), findsWidgets);
    expect(find.byKey(const Key('theme-mode-icon-light')), findsNothing);
    expect(find.byKey(const Key('theme-mode-icon-dark')), findsNothing);
    expect(controller.settings.theme, ThemeSetting.system);
  });

  testWidgets('world picker lists the launch set and persists selection', (tester) async {
    final controller = await pumpSettings(tester);

    expect(find.text('Quire'), findsOneWidget);
    expect(find.text('Graphite'), findsOneWidget);
    expect(find.text('Sepia'), findsOneWidget);
    expect(find.text('Matugen'), findsOneWidget);
    for (final world in ['quire', 'graphite', 'sepia', 'matugen']) {
      expect(find.byKey(Key('world-preview-$world-0')), findsOneWidget);
      expect(find.byKey(Key('world-preview-$world-1')), findsOneWidget);
      expect(find.byKey(Key('world-preview-$world-2')), findsOneWidget);
    }

    // Unselected cards still render their real palette image.
    final graphitePrimary = tester.widget<ColoredBox>(
      find.byKey(const Key('world-preview-graphite-0')),
    );
    expect(graphitePrimary.color, const Color(0xFF3E4C59));
    final graphiteSurface = tester.widget<ColoredBox>(
      find.byKey(const Key('world-preview-graphite-1')),
    );
    expect(graphiteSurface.color, const Color(0xFFF4F5F6));
    for (var index = 0; index < 3; index++) {
      final swatch = find.byKey(Key('world-preview-graphite-$index'));
      expect(tester.getSize(swatch).height, greaterThan(56));
    }

    final cardHeights = [
      for (final world in ['quire', 'graphite', 'sepia', 'matugen'])
        tester.getSize(find.byKey(Key('world-$world'))).height,
    ];
    expect(cardHeights.toSet(), hasLength(1));

    await tester.tap(find.text('Graphite'));
    await tester.pump();

    expect(controller.settings.themeWorld, 'graphite');
    expect(controller.worlds, ['graphite']);
  });

  group('type settings (story 16 / task 14)', () {
    testWidgets('type size slider persists the editor base size', (tester) async {
      final controller = await pumpSettings(tester);
      expect(controller.settings.editorFontSize, 16.0);

      // Drag the slider right; any change lands inside the documented range.
      await tester.ensureVisible(find.byKey(const Key('type-size-slider')));
      await tester.pumpAndSettle();
      await tester.drag(find.byKey(const Key('type-size-slider')), const Offset(60, 0));
      await tester.pump();

      final size = controller.settings.editorFontSize;
      expect(size, greaterThan(16.0));
      expect(size, lessThanOrEqualTo(24.0));
    });

    testWidgets('zoom stepper steps and resets', (tester) async {
      final controller = await pumpSettings(tester);

      await tester.ensureVisible(find.byKey(const Key('zoom-in')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('zoom-in')));
      await tester.pump();
      expect(controller.settings.zoomFactor, closeTo(1.1, 1e-9));

      await tester.ensureVisible(find.byKey(const Key('zoom-reset')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('zoom-reset')));
      await tester.pump();
      expect(controller.settings.zoomFactor, 1.0);
    });
  });

  testWidgets('window controls switch records the hide choice', (tester) async {
    // Tall viewport so the lower Appearance controls are hittable.
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = await pumpSettings(tester);
    expect(controller.settings.showWindowControls, isTrue);

    await tester.ensureVisible(find.byKey(const Key('window-controls-switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('window-controls-switch')));
    await tester.pump();

    expect(controller.windowControlToggles, [false]);
    expect(controller.settings.showWindowControls, isFalse);
  });

  testWidgets('new note picker switch records the choice', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = await pumpSettings(tester);
    await openCategory(tester, SettingsCategory.notes);
    expect(controller.settings.newNotePicker, NewNotePicker.builtin);

    await tester.tap(find.byKey(const Key('new-note-picker-switch')));
    await tester.pump();

    expect(controller.newNotePickers, [NewNotePicker.system]);
    expect(controller.settings.newNotePicker, NewNotePicker.system);
  });

  testWidgets('Change vault delegates to the controller with picked path', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = await pumpSettings(tester, pickFolder: () async => '/new/vault');
    await openCategory(tester, SettingsCategory.vault);

    expect(find.text('/old/vault'), findsOneWidget);
    await tester.tap(find.text('Change vault…'));
    await tester.pump();

    expect(controller.openedVaults, ['/new/vault']);
  });

  testWidgets('category pages show only their own controls', (tester) async {
    await pumpSettings(tester);

    await openCategory(tester, SettingsCategory.vault);
    expect(find.text('/old/vault'), findsOneWidget);
    expect(find.byKey(const Key('type-size-slider')), findsNothing);
    expect(find.byKey(const Key('new-note-picker-switch')), findsNothing);

    await openCategory(tester, SettingsCategory.keyboardShortcuts);
    expect(find.byKey(const Key('reset-all-shortcuts')), findsOneWidget);
    expect(find.text('/old/vault'), findsNothing);
    expect(find.byKey(const Key('type-size-slider')), findsNothing);
  });

  testWidgets('narrow settings use a horizontal category bar', (tester) async {
    tester.view.physicalSize = const Size(600, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpSettings(tester);

    final content = find.byKey(const Key('settings-dialog-content'));
    final contentSize = tester.getSize(content);
    expect(contentSize.width, lessThanOrEqualTo(552));
    expect(contentSize.height, lessThanOrEqualTo(460));
    expect(contentSize.height, greaterThan(340));

    expect(find.byKey(const Key('settings-navigation-horizontal')), findsOneWidget);
    expect(find.byKey(const Key('settings-navigation-vertical')), findsNothing);
    expect(find.byKey(const Key('settings-category-appearance')), findsOneWidget);
    expect(find.byKey(const Key('settings-category-notes')), findsOneWidget);
    expect(find.byKey(const Key('settings-category-vault')), findsOneWidget);
    expect(find.byKey(const Key('settings-category-keyboardShortcuts')), findsOneWidget);

    await openCategory(tester, SettingsCategory.vault);
    expect(find.text('/old/vault'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await openCategory(tester, SettingsCategory.keyboardShortcuts);
    expect(find.byKey(const Key('reset-all-shortcuts')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('short settings viewport stays within the available height', (tester) async {
    tester.view.physicalSize = const Size(600, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpSettings(tester);

    final contentSize = tester.getSize(find.byKey(const Key('settings-dialog-content')));
    expect(contentSize.height, lessThanOrEqualTo(160));
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide settings use a vertical sidebar and stay compact', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpSettings(tester);

    final contentSize = tester.getSize(find.byKey(const Key('settings-dialog-content')));
    expect(contentSize.width, lessThanOrEqualTo(860));
    expect(contentSize.height, lessThanOrEqualTo(520));
    expect(contentSize.width, greaterThan(720));
    expect(contentSize.height, greaterThan(340));
    expect(find.byKey(const Key('settings-navigation-vertical')), findsOneWidget);
    expect(find.byKey(const Key('settings-navigation-horizontal')), findsNothing);

    final appearance = tester.getTopLeft(find.byKey(const Key('settings-category-appearance')));
    final notes = tester.getTopLeft(find.byKey(const Key('settings-category-notes')));
    final appearanceHeight = tester
        .getSize(find.byKey(const Key('settings-category-appearance')))
        .height;
    expect(notes.dy - appearance.dy - appearanceHeight, closeTo(5, 0.01));
  });

  testWidgets('notes feature switches use consistent labels and default on', (tester) async {
    await pumpSettings(tester);
    await openCategory(tester, SettingsCategory.notes);

    expect(find.text('Enable Normal mode'), findsOneWidget);
    expect(find.text('Enable Markdown mode'), findsOneWidget);
    expect(find.text('Show inline tags in preview'), findsOneWidget);

    final normalSwitch = tester.widget<SwitchListTile>(
      find.byKey(const Key('normal-mode-enabled-switch')),
    );
    final markdownSwitch = tester.widget<SwitchListTile>(
      find.byKey(const Key('markdown-mode-enabled-switch')),
    );
    final previewTagsSwitch = tester.widget<SwitchListTile>(
      find.byKey(const Key('preview-tags-switch')),
    );
    expect(normalSwitch.value, isTrue);
    expect(markdownSwitch.value, isTrue);
    expect(previewTagsSwitch.value, isTrue);
  });

  testWidgets('normal mode enabled switch records the choice', (tester) async {
    final controller = await pumpSettings(tester);
    await openCategory(tester, SettingsCategory.notes);
    await tester.ensureVisible(find.byKey(const Key('normal-mode-enabled-switch')));
    await tester.tap(find.byKey(const Key('normal-mode-enabled-switch')));
    await tester.pump();
    expect(controller.normalModeEnabledCalls, [false]);
  });

  testWidgets('markdown mode enabled switch records the choice', (tester) async {
    final controller = await pumpSettings(tester);
    await openCategory(tester, SettingsCategory.notes);
    await tester.ensureVisible(find.byKey(const Key('markdown-mode-enabled-switch')));
    await tester.tap(find.byKey(const Key('markdown-mode-enabled-switch')));
    await tester.pump();
    expect(controller.markdownModeEnabledCalls, [false]);
  });

  testWidgets('preview tags switch records the choice', (tester) async {
    final controller = await pumpSettings(tester);
    await openCategory(tester, SettingsCategory.notes);
    await tester.ensureVisible(find.byKey(const Key('preview-tags-switch')));
    await tester.tap(find.byKey(const Key('preview-tags-switch')));
    await tester.pump();
    expect(controller.showPreviewTagsCalls, [false]);
  });
}

const String _validMatugenJson = '''
{
  "light": {
    "primary": "#2F4BD7",
    "on_primary": "#FFFFFF",
    "primary_container": "#E3E9FF",
    "surface": "#F3F4F7",
    "on_surface": "#191C24",
    "on_surface_variant": "#565D6E",
    "outline_variant": "#D8DDE6",
    "error": "#B02A30"
  },
  "dark": {
    "primary": "#93A8F0",
    "on_primary": "#10131F",
    "primary_container": "#2E3A6E",
    "surface": "#131110",
    "on_surface": "#ECE7DC",
    "on_surface_variant": "#A69F8F",
    "outline_variant": "#33302A",
    "error": "#FFC2BE"
  }
}
''';
