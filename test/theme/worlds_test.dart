import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sheaf/theme/quire_colors.dart';
import 'package:sheaf/theme/worlds.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('theme world registry', () {
    test('ships the built-in worlds plus the runtime Matugen world', () {
      expect(themeWorlds.map((w) => w.id), containsAll(['quire', 'graphite', 'sepia', 'matugen']));
    });

    test('every world builds distinct light and dark themes', () {
      for (final world in themeWorlds) {
        final light = world.light();
        final dark = world.dark();

        expect(light.brightness, Brightness.light, reason: '${world.id} light');
        expect(dark.brightness, Brightness.dark, reason: '${world.id} dark');
        expect(
          light.colorScheme.surface,
          isNot(dark.colorScheme.surface),
          reason: '${world.id} modes must differ',
        );
        expect(light.extensions[QuireColors], isNotNull, reason: '${world.id} carries tokens');
      }
    });

    test('built-in worlds are visually distinct from each other', () {
      final builtIns = themeWorlds.where((world) => world.id != 'matugen');
      final surfaces = {for (final w in builtIns) w.id: w.light().colorScheme.surface};
      expect(surfaces.values.toSet().length, builtIns.length);
    });

    test('unknown ids fall back to Quire', () {
      expect(worldById('nonexistent').id, 'quire');
      expect(worldById('graphite').id, 'graphite');
      expect(worldById('matugen').id, 'matugen');
    });

    test('labels are user-facing strings', () {
      for (final w in themeWorlds) {
        expect(w.label.trim(), isNotEmpty);
      }
    });
  });
}
