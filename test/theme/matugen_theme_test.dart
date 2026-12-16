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
import 'package:google_fonts/google_fonts.dart';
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

Map<String, dynamic> _expandedContract() => {
  'light': {
    ...(_validContract()['light'] as Map<String, dynamic>),
    'on_primary_container': '#0D2468',
    'secondary': '#5A5D72',
    'on_secondary': '#FFFFFF',
    'secondary_container': '#DFE1F9',
    'on_secondary_container': '#171A2C',
    'tertiary': '#76546F',
    'on_tertiary': '#FFFFFF',
    'tertiary_container': '#FFD7F3',
    'on_tertiary_container': '#2D122A',
    'on_error': '#FFFFFF',
    'error_container': '#FFDAD6',
    'on_error_container': '#410002',
    'outline': '#74777F',
    'surface_container_lowest': '#FFFFFF',
    'surface_container_low': '#F7F8FC',
    'surface_container': '#F1F2F7',
    'surface_container_high': '#EBECF2',
    'surface_container_highest': '#E5E6EC',
  },
  'dark': {
    ...(_validContract()['dark'] as Map<String, dynamic>),
    'on_primary_container': '#DDE1FF',
    'secondary': '#C2C5DD',
    'on_secondary': '#2B2F42',
    'secondary_container': '#414659',
    'on_secondary_container': '#DFE1F9',
    'tertiary': '#E5B8D8',
    'on_tertiary': '#44263D',
    'tertiary_container': '#5D3B55',
    'on_tertiary_container': '#FFD7F3',
    'on_error': '#690005',
    'error_container': '#93000A',
    'on_error_container': '#FFDAD6',
    'outline': '#8E9099',
    'surface_container_lowest': '#0E0F13',
    'surface_container_low': '#191C20',
    'surface_container': '#1D2024',
    'surface_container_high': '#272A2F',
    'surface_container_highest': '#32353A',
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  group('expanded Material 3 roles', () {
    test(
      'parses secondary, tertiary, error, outline, and surface-container roles',
      () {
        final palette = MatugenPalette.fromJson(_expandedContract());

        expect(palette.light.secondary, const Color(0xFF5A5D72));
        expect(palette.light.onSecondaryContainer, const Color(0xFF171A2C));
        expect(palette.light.tertiary, const Color(0xFF76546F));
        expect(palette.light.tertiaryContainer, const Color(0xFFFFD7F3));
        expect(palette.light.onErrorContainer, const Color(0xFF410002));
        expect(palette.light.outline, const Color(0xFF74777F));
        expect(palette.light.surfaceContainerLowest, const Color(0xFFFFFFFF));
        expect(palette.light.surfaceContainerHighest, const Color(0xFFE5E6EC));
      },
    );

    test('maps expanded roles into the generated Material ColorScheme', () {
      final palette = MatugenPalette.fromJson(_expandedContract());
      final scheme = buildMatugenLight(palette).colorScheme;

      expect(scheme.secondary, const Color(0xFF5A5D72));
      expect(scheme.onSecondary, const Color(0xFFFFFFFF));
      expect(scheme.secondaryContainer, const Color(0xFFDFE1F9));
      expect(scheme.onSecondaryContainer, const Color(0xFF171A2C));
      expect(scheme.tertiary, const Color(0xFF76546F));
      expect(scheme.onTertiary, const Color(0xFFFFFFFF));
      expect(scheme.tertiaryContainer, const Color(0xFFFFD7F3));
      expect(scheme.onTertiaryContainer, const Color(0xFF2D122A));
      expect(scheme.errorContainer, const Color(0xFFFFDAD6));
      expect(scheme.onErrorContainer, const Color(0xFF410002));
      expect(scheme.outline, const Color(0xFF74777F));
      expect(scheme.surfaceContainerLowest, const Color(0xFFFFFFFF));
      expect(scheme.surfaceContainerLow, const Color(0xFFF7F8FC));
      expect(scheme.surfaceContainer, const Color(0xFFF1F2F7));
      expect(scheme.surfaceContainerHigh, const Color(0xFFEBECF2));
      expect(scheme.surfaceContainerHighest, const Color(0xFFE5E6EC));
    });

    test(
      'a partial surface-container family uses the legacy derived surfaces',
      () {
        final contract = _expandedContract();
        (contract['light'] as Map<String, dynamic>).remove('surface_container');
        final palette = MatugenPalette.fromJson(contract);

        expect(palette.light.hasSurfaceContainerRoles, isFalse);
        final scheme = buildMatugenLight(palette).colorScheme;
        expect(scheme.surfaceContainerLowest, palette.light.surface);
        expect(scheme.surfaceContainerHigh, isNot(palette.light.surface));
      },
    );

    test(
      'legacy eight-role palettes preserve the current primary-based fallback',
      () {
        final palette = MatugenPalette.fromJson(_validContract());
        final scheme = buildMatugenLight(palette).colorScheme;

        expect(scheme.secondary, palette.light.primary);
        expect(scheme.onSecondary, palette.light.onPrimary);
        expect(scheme.secondaryContainer, palette.light.primaryContainer);
        expect(scheme.tertiary, palette.light.primary);
        expect(scheme.tertiaryContainer, palette.light.primaryContainer);
        expect(scheme.primaryContainer, palette.light.primary);
        expect(scheme.onPrimaryContainer, palette.light.onPrimary);
        expect(scheme.errorContainer, palette.light.error);
        expect(scheme.surfaceContainerLowest, palette.light.surface);
        expect(scheme.surfaceContainerHigh, isNot(palette.light.surface));
      },
    );
  });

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


    test('throws FormatException when an expanded optional role is not a string', () {
      final contract = _expandedContract();
      (contract['light'] as Map<String, dynamic>)['secondary'] = 42;

      expect(() => MatugenPalette.fromJson(contract), throwsFormatException);
    });

    test('throws FormatException when an expanded optional role has invalid hex', () {
      final contract = _expandedContract();
      (contract['dark'] as Map<String, dynamic>)['tertiary_container'] = '#not-a-color';

      expect(() => MatugenPalette.fromJson(contract), throwsFormatException);
    });
  });
}
