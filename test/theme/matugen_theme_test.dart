// Contract under test — lib/theme/matugen_theme.dart (implemented by the
// parent task concurrently with this test slice):
//
//   class MatugenScheme {
//     const MatugenScheme({
//       required this.primary,
//       required this.onPrimary,
//       required this.primaryContainer,
//       required this.surface,
//       required this.onSurface,
//       required this.onSurfaceVariant,
//       required this.outlineVariant,
//       required this.error,
//     });
//     final Color primary;
//     final Color onPrimary;
//     final Color primaryContainer;
//     final Color surface;
//     final Color onSurface;
//     final Color onSurfaceVariant;
//     final Color outlineVariant;
//     final Color error;
//   }
//
//   class MatugenPalette {
//     const MatugenPalette({required this.light, required this.dark});
//     final MatugenScheme light;
//     final MatugenScheme dark;
//
//     /// Parses the compact contract:
//     ///   { "light": { role: "#RRGGBB" | "#AARRGGBB", ... },
//     ///     "dark":  { role: "#RRGGBB" | "#AARRGGBB", ... } }
//     /// Required roles are primary, on_primary, primary_container, surface,
//     /// on_surface, on_surface_variant, outline_variant, and error.
//     /// Throws [FormatException] for a malformed shape, a missing role, or an
//     /// invalid hex color.
//     factory MatugenPalette.fromJson(Map<String, dynamic> json);
//   }
//
// Every value below is the exact parse result the contract specifies; the
// parent implementation must satisfy these without reordering or renaming.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sheaf/theme/matugen_theme.dart';

Map<String, dynamic> _validContract() => {
  'light': {
    'primary': '#2F4BD7',
    'on_primary': '#FFFFFF',
    'primary_container': '#E3E9FF',
    'surface': '#F3F4F7',
    'on_surface': '#191C24',
    'on_surface_variant': '#565D6E',
    'outline_variant': '#D8DDE6',
    'error': '#B02A30',
  },
  'dark': {
    'primary': '#93A8F0',
    'on_primary': '#10131F',
    'primary_container': '#2E3A6E',
    'surface': '#131110',
    'on_surface': '#ECE7DC',
    'on_surface_variant': '#A69F8F',
    'outline_variant': '#33302A',
    'error': '#FFC2BE',
  },
};

void main() {
  group('MatugenPalette.fromJson', () {
    test('parses a valid light/dark contract into both schemes', () {
      final palette = MatugenPalette.fromJson(_validContract());

      expect(palette.light.primary, const Color(0xFF2F4BD7));
      expect(palette.light.onPrimary, const Color(0xFFFFFFFF));
      expect(palette.light.primaryContainer, const Color(0xFFE3E9FF));
      expect(palette.light.surface, const Color(0xFFF3F4F7));
      expect(palette.light.onSurface, const Color(0xFF191C24));
      expect(palette.light.onSurfaceVariant, const Color(0xFF565D6E));
      expect(palette.light.outlineVariant, const Color(0xFFD8DDE6));
      expect(palette.light.error, const Color(0xFFB02A30));

      expect(palette.dark.primary, const Color(0xFF93A8F0));
      expect(palette.dark.onPrimary, const Color(0xFF10131F));
      expect(palette.dark.primaryContainer, const Color(0xFF2E3A6E));
      expect(palette.dark.surface, const Color(0xFF131110));
      expect(palette.dark.onSurface, const Color(0xFFECE7DC));
      expect(palette.dark.onSurfaceVariant, const Color(0xFFA69F8F));
      expect(palette.dark.outlineVariant, const Color(0xFF33302A));
      expect(palette.dark.error, const Color(0xFFFFC2BE));
    });

    test('accepts #AARRGGBB and keeps the alpha channel', () {
      final contract = _validContract();
      (contract['light'] as Map<String, dynamic>)['primary'] = '#802F4BD7';
      (contract['dark'] as Map<String, dynamic>)['surface'] = '#80FFC2BE';

      final palette = MatugenPalette.fromJson(contract);

      expect(palette.light.primary, const Color(0x802F4BD7));
      expect(palette.dark.surface, const Color(0x80FFC2BE));
    });

    test('accepts lowercase hex digits', () {
      final contract = _validContract();
      (contract['light'] as Map<String, dynamic>)['error'] = '#b02a30';

      final palette = MatugenPalette.fromJson(contract);

      expect(palette.light.error, const Color(0xFFB02A30));
    });

    test('throws FormatException when the root is not a map of modes', () {
      expect(() => MatugenPalette.fromJson({'light': 'nope'}), throwsFormatException);
      expect(() => MatugenPalette.fromJson(<String, dynamic>{}), throwsFormatException);
      expect(() => MatugenPalette.fromJson({'light': 7, 'dark': 8}), throwsFormatException);
    });

    test('throws FormatException when a mode section is missing', () {
      expect(
        () => MatugenPalette.fromJson({'light': _validContract()['light']}),
        throwsFormatException,
      );
      expect(
        () => MatugenPalette.fromJson({'dark': _validContract()['dark']}),
        throwsFormatException,
      );
    });

    test('throws FormatException when a required role is missing', () {
      for (final role in [
        'primary',
        'on_primary',
        'primary_container',
        'surface',
        'on_surface',
        'on_surface_variant',
        'outline_variant',
        'error',
      ]) {
        final contract = _validContract();
        (contract['light'] as Map<String, dynamic>).remove(role);
        expect(
          () => MatugenPalette.fromJson(contract),
          throwsFormatException,
          reason: 'light missing $role',
        );

        final darkContract = _validContract();
        (darkContract['dark'] as Map<String, dynamic>).remove(role);
        expect(
          () => MatugenPalette.fromJson(darkContract),
          throwsFormatException,
          reason: 'dark missing $role',
        );
      }
    });

    test('throws FormatException on invalid hex values', () {
      for (final bad in ['', '2F4BD7', '#GGGGGG', '#12345', '#1234567', 'blue']) {
        final contract = _validContract();
        (contract['light'] as Map<String, dynamic>)['primary'] = bad;
        expect(
          () => MatugenPalette.fromJson(contract),
          throwsFormatException,
          reason: 'invalid hex "$bad"',
        );
      }
    });

    test('throws FormatException on non-string color values', () {
      final contract = <String, dynamic>{..._validContract()};
      contract['light'] = <String, dynamic>{
        ...(contract['light'] as Map<String, dynamic>),
        'error': 42,
      };
      expect(() => MatugenPalette.fromJson(contract), throwsFormatException);
    });
  });
}
