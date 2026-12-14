// Contract under test — lib/logic/matugen_theme_service.dart (implemented by
// the parent task concurrently with this test slice):
//
//   class MatugenThemeService extends ChangeNotifier {
//   /// [filePath] defaults to ~/.config/sheaf/sheaf.json when omitted.
//     MatugenThemeService({String? filePath});
//
//     /// The last valid palette, or null before a valid file is read.
//     MatugenPalette? get palette;
//
//     /// Reads [filePath], parses it, and replaces [palette] when the file is
//     /// a valid contract. Missing, malformed, incomplete, or unreadable files
//     /// keep the last valid palette and never throw. Notifies listeners when
//     /// [palette] changes. Called at startup and by the file watcher.
//     Future<void> load();
//   }
//
// The service is the app-facing seam: SheafApp listens for a valid palette and
// rebuilds the selected theme. Tests drive `load()` directly rather than the
// OS file watcher, which is platform-specific and not deterministically
// testable in a unit test.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sheaf/logic/matugen_theme_service.dart';

const _valid = '''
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

/// A valid contract whose light primary differs from [_valid], so a test can
/// assert the palette actually changed.
const _validRewritten = '''
{
  "light": {
    "primary": "#7A4E22",
    "on_primary": "#FFFFFF",
    "primary_container": "#F4D9C2",
    "surface": "#F6F0E4",
    "on_surface": "#3B3428",
    "on_surface_variant": "#6E6350",
    "outline_variant": "#DED2BC",
    "error": "#B02A30"
  },
  "dark": {
    "primary": "#D9A05B",
    "on_primary": "#201407",
    "primary_container": "#4A3315",
    "surface": "#171310",
    "on_surface": "#EDE3D2",
    "on_surface_variant": "#B3A58D",
    "outline_variant": "#352C22",
    "error": "#FFC2BE"
  }
}
''';

void main() {
  late Directory tempDir;
  late File paletteFile;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sheaf_matugen_test');
    paletteFile = File('${tempDir.path}/sheaf.json');
  });

  tearDown(() async => tempDir.delete(recursive: true));

  MatugenThemeService makeService({String? filePath}) =>
      MatugenThemeService(filePath: filePath ?? paletteFile.path);

  Future<void> writeFile(String contents) => paletteFile.writeAsString(contents);

  test('missing file yields no palette and does not throw', () async {
    final service = makeService();
    addTearDown(service.dispose);

    await service.load();

    expect(service.palette, isNull);
  });

  test('reads a valid file into the palette', () async {
    await writeFile(_valid);
    final service = makeService();
    addTearDown(service.dispose);

    await service.load();

    expect(service.palette, isNotNull);
    expect(service.palette!.light.primary, const Color(0xFF2F4BD7));
    expect(service.palette!.dark.primary, const Color(0xFF93A8F0));
  });

  test('malformed JSON keeps the last valid palette', () async {
    await writeFile(_valid);
    final service = makeService();
    addTearDown(service.dispose);
    await service.load();
    final original = service.palette;

    await writeFile('{ not valid json');
    await service.load();

    expect(service.palette, same(original));
  });

  test('an incomplete rewrite (missing role) keeps the last valid palette', () async {
    await writeFile(_valid);
    final service = makeService();
    addTearDown(service.dispose);
    await service.load();
    final original = service.palette;

    final incomplete = jsonDecode(_valid) as Map<String, dynamic>;
    (incomplete['light'] as Map<String, dynamic>).remove('primary');
    await writeFile(const JsonEncoder.withIndent('  ').convert(incomplete));
    await service.load();

    expect(service.palette, same(original));
  });

  test('an invalid rewrite does not throw and keeps the last valid palette', () async {
    await writeFile(_valid);
    final service = makeService();
    addTearDown(service.dispose);
    await service.load();
    final original = service.palette;

    await writeFile('{"light": {"primary": "#not-a-color"}}');
    await service.load();

    expect(service.palette, same(original));
  });

  test('a valid rewrite replaces the palette', () async {
    await writeFile(_valid);
    final service = makeService();
    addTearDown(service.dispose);
    await service.load();
    expect(service.palette!.light.primary, const Color(0xFF2F4BD7));

    await writeFile(_validRewritten);
    await service.load();

    expect(service.palette, isNotNull);
    expect(service.palette!.light.primary, const Color(0xFF7A4E22));
    expect(service.palette!.dark.primary, const Color(0xFFD9A05B));
  });

  test('notifies listeners when the palette or status changes', () async {
    await writeFile(_valid);
    final service = makeService();
    addTearDown(service.dispose);
    var notifications = 0;
    service.addListener(() => notifications++);

    await service.load();
    expect(notifications, 1, reason: 'first valid read notifies');

    await writeFile('{ invalid');
    await service.load();
    expect(notifications, 2, reason: 'invalid status must notify the setup card');

    await writeFile(_validRewritten);
    await service.load();
    expect(notifications, 3, reason: 'valid rewrite notifies');
  });

  test('an empty service file is treated as unreadable, not a crash', () async {
    await writeFile(_valid);
    final service = makeService();
    addTearDown(service.dispose);
    await service.load();

    await writeFile('');
    await service.load();

    expect(service.palette, isNotNull, reason: 'keeps last valid palette on empty file');
  });
}
