import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sheaf/app.dart';
import 'package:sheaf/data/settings_repository.dart';
import 'package:sheaf/data/vault_repository.dart';
import 'package:sheaf/logic/matugen_theme_service.dart';
import 'package:sheaf/logic/vault_controller.dart';
import 'package:sheaf/models/settings.dart';
import 'package:sheaf/ui/dialogs/welcome_screen.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sheaf_app_test');
  });

  tearDown(() async => tempDir.delete(recursive: true));

  VaultController makeController() => VaultController(
    settings: SettingsRepository(file: File('${tempDir.path}/settings.json')),
    vaultFactory: (path) => VaultRepository(root: Directory(path)),
  );

  testWidgets('with no vault set, shows the welcome screen', (tester) async {
    final controller = makeController();
    addTearDown(controller.dispose);
    // Real file I/O must run outside the test FakeAsync zone.
    await tester.runAsync(controller.initialize);

    await tester.pumpWidget(SheafApp(controller: controller));
    await tester.pump();

    expect(find.text('Sheaf'), findsOneWidget);
    expect(find.text('Choose folder…'), findsOneWidget);
  });

  testWidgets('opening a vault swaps to the shell', (tester) async {
    final vaultDir = Directory('${tempDir.path}/vault')..createSync();
    final controller = makeController();
    addTearDown(controller.dispose);
    await tester.runAsync(controller.initialize);

    await tester.pumpWidget(SheafApp(controller: controller));
    await tester.pump();
    await tester.runAsync(() => controller.openVault(vaultDir.path));
    await tester.pump();

    expect(find.byType(WelcomeScreen), findsNothing);
  });

  testWidgets('applies the persisted zoom as the inherited text scaler', (tester) async {
    final controller = makeController();
    addTearDown(controller.dispose);
    await tester.runAsync(() async {
      controller.initialize;
      await controller.setZoom(1.5);
    });

    late TextScaler observed;
    await tester.pumpWidget(
      SheafApp(
        controller: controller,
        // Probe sits under MaterialApp's navigator, i.e. inside the builder's
        // MediaQuery override — exactly where user surfaces live.
        homeOverride: Builder(
          builder: (context) {
            observed = MediaQuery.textScalerOf(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pump();

    expect(observed, TextScaler.linear(1.5));
  });

  testWidgets('selected Matugen world applies and reloads the generated palette', (tester) async {
    final controller = makeController();
    addTearDown(controller.dispose);
    await tester.runAsync(() async {
      await controller.initialize();
      await controller.setThemeWorld('matugen');
      await controller.setTheme(ThemeSetting.light);
      expect(controller.settings.theme, ThemeSetting.system);
    });

    final service = MatugenThemeService(filePath: '${tempDir.path}/matugen.json');
    addTearDown(service.dispose);
    await tester.runAsync(() async {
      await File('${tempDir.path}/matugen.json').writeAsString(_matugenJson('#2F4BD7'));
      await service.load();
    });

    late Color observedPrimary;
    await tester.pumpWidget(
      SheafApp(
        controller: controller,
        matugenTheme: service,
        homeOverride: Builder(
          builder: (context) {
            observedPrimary = Theme.of(context).colorScheme.primary;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pump();

    expect(observedPrimary, const Color(0xFF2F4BD7));

    await tester.runAsync(() async {
      await File('${tempDir.path}/matugen.json').writeAsString(_matugenJson('#7A4E22'));
      await service.load();
    });
    await tester.pump();

    expect(observedPrimary, const Color(0xFF7A4E22));
  });
}

String _matugenJson(String primary) =>
    '''
{
  "light": {
    "primary": "$primary",
    "on_primary": "#FFFFFF",
    "primary_container": "#E3E9FF",
    "surface": "#F3F4F7",
    "on_surface": "#191C24",
    "on_surface_variant": "#565D6E",
    "outline_variant": "#D8DDE6",
    "error": "#B02A30"
  },
  "dark": {
    "primary": "$primary",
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
