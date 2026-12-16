import 'package:material_ui/material_ui.dart';

import 'quire_colors.dart';
import 'quire_theme.dart';

/// One Material 3 mode from a Matugen-generated palette.
///
/// The original eight roles remain required so every existing palette file
/// stays valid. The expanded roles are optional and resolve to deterministic
/// fallbacks when a legacy palette omits them.
@immutable
class MatugenScheme {
  const MatugenScheme({
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.surface,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.outlineVariant,
    required this.error,
    this._onPrimaryContainer,
    this._secondary,
    this._onSecondary,
    this._secondaryContainer,
    this._onSecondaryContainer,
    this._tertiary,
    this._onTertiary,
    this._tertiaryContainer,
    this._onTertiaryContainer,
    this._onError,
    this._errorContainer,
    this._onErrorContainer,
    this._outline,
    this._surfaceContainerLowest,
    this._surfaceContainerLow,
    this._surfaceContainer,
    this._surfaceContainerHigh,
    this._surfaceContainerHighest,
  });

  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color surface;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color outlineVariant;
  final Color error;

  final Color? _onPrimaryContainer;
  final Color? _secondary;
  final Color? _onSecondary;
  final Color? _secondaryContainer;
  final Color? _onSecondaryContainer;
  final Color? _tertiary;
  final Color? _onTertiary;
  final Color? _tertiaryContainer;
  final Color? _onTertiaryContainer;
  final Color? _onError;
  final Color? _errorContainer;
  final Color? _onErrorContainer;
  final Color? _outline;
  final Color? _surfaceContainerLowest;
  final Color? _surfaceContainerLow;
  final Color? _surfaceContainer;
  final Color? _surfaceContainerHigh;
  final Color? _surfaceContainerHighest;

  Color get onPrimaryContainer => _onPrimaryContainer ?? onPrimary;
  Color get secondary => _secondary ?? primary;
  Color get onSecondary => _onSecondary ?? onPrimary;
  Color get secondaryContainer => _secondaryContainer ?? primaryContainer;
  Color get onSecondaryContainer => _onSecondaryContainer ?? onSurface;
  Color get tertiary => _tertiary ?? primary;
  Color get onTertiary => _onTertiary ?? onPrimary;
  Color get tertiaryContainer => _tertiaryContainer ?? primaryContainer;
  Color get onTertiaryContainer => _onTertiaryContainer ?? onSurface;
  Color? get onError => _onError;
  Color get errorContainer => _errorContainer ?? error;
  Color get onErrorContainer => _onErrorContainer ?? onError ?? error;
  Color get outline => _outline ?? onSurfaceVariant;
  Color get surfaceContainerLowest => _surfaceContainerLowest ?? surface;
  Color get surfaceContainerLow => _surfaceContainerLow ?? surface;
  Color get surfaceContainer => _surfaceContainer ?? surface;
  Color get surfaceContainerHigh => _surfaceContainerHigh ?? surface;
  Color get surfaceContainerHighest => _surfaceContainerHighest ?? surface;

  /// Whether the palette supplied any of the expanded accent roles.
  bool get hasExpandedAccentRoles =>
      _onPrimaryContainer != null ||
      _secondary != null ||
      _onSecondary != null ||
      _secondaryContainer != null ||
      _onSecondaryContainer != null ||
      _tertiary != null ||
      _onTertiary != null ||
      _tertiaryContainer != null ||
      _onTertiaryContainer != null;

  /// Whether the palette supplied any of the expanded error roles.
  bool get hasExpandedErrorRoles =>
      _onError != null || _errorContainer != null || _onErrorContainer != null;

  /// Whether the palette supplied the complete surface-container family.
  ///
  /// A partial family is treated as legacy so derived raised/inset surfaces
  /// remain internally consistent instead of mixing exact and derived roles.
  bool get hasSurfaceContainerRoles =>
      _surfaceContainerLowest != null &&
      _surfaceContainerLow != null &&
      _surfaceContainer != null &&
      _surfaceContainerHigh != null &&
      _surfaceContainerHighest != null;

  @override
  bool operator ==(Object other) =>
      other is MatugenScheme &&
      other.primary == primary &&
      other.onPrimary == onPrimary &&
      other.primaryContainer == primaryContainer &&
      other.surface == surface &&
      other.onSurface == onSurface &&
      other.onSurfaceVariant == onSurfaceVariant &&
      other.outlineVariant == outlineVariant &&
      other.error == error &&
      other.onPrimaryContainer == onPrimaryContainer &&
      other.secondary == secondary &&
      other.onSecondary == onSecondary &&
      other.secondaryContainer == secondaryContainer &&
      other.onSecondaryContainer == onSecondaryContainer &&
      other.tertiary == tertiary &&
      other.onTertiary == onTertiary &&
      other.tertiaryContainer == tertiaryContainer &&
      other.onTertiaryContainer == onTertiaryContainer &&
      other.onError == onError &&
      other.errorContainer == errorContainer &&
      other.onErrorContainer == onErrorContainer &&
      other.outline == outline &&
      other.surfaceContainerLowest == surfaceContainerLowest &&
      other.surfaceContainerLow == surfaceContainerLow &&
      other.surfaceContainer == surfaceContainer &&
      other.surfaceContainerHigh == surfaceContainerHigh &&
      other.surfaceContainerHighest == surfaceContainerHighest &&
      other.hasExpandedAccentRoles == hasExpandedAccentRoles &&
      other.hasExpandedErrorRoles == hasExpandedErrorRoles &&
      other.hasSurfaceContainerRoles == hasSurfaceContainerRoles;

  @override
  int get hashCode => Object.hashAll([
    primary,
    onPrimary,
    primaryContainer,
    surface,
    onSurface,
    onSurfaceVariant,
    outlineVariant,
    error,
    onPrimaryContainer,
    secondary,
    onSecondary,
    secondaryContainer,
    onSecondaryContainer,
    tertiary,
    onTertiary,
    tertiaryContainer,
    onTertiaryContainer,
    onError,
    errorContainer,
    onErrorContainer,
    outline,
    surfaceContainerLowest,
    surfaceContainerLow,
    surfaceContainer,
    surfaceContainerHigh,
    surfaceContainerHighest,
    hasExpandedAccentRoles,
    hasExpandedErrorRoles,
    hasSurfaceContainerRoles,
  ]);
}

/// A complete light/dark palette generated by Matugen.
@immutable
class MatugenPalette {
  const MatugenPalette({required this.light, required this.dark});

  final MatugenScheme light;
  final MatugenScheme dark;

  /// Parses the compact contract emitted by `assets/matugen/sheaf.json`.
  ///
  /// The original eight roles are required. Expanded roles are optional, so
  /// palettes generated by older Sheaf versions remain valid. A present role
  /// must still contain a valid `#RRGGBB` / `#AARRGGBB` color.
  factory MatugenPalette.fromJson(Map<String, dynamic> json) {
    return MatugenPalette(
      light: _schemeFromJson(json['light'], 'light'),
      dark: _schemeFromJson(json['dark'], 'dark'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MatugenPalette && other.light == light && other.dark == dark;

  @override
  int get hashCode => Object.hash(light, dark);
}

MatugenScheme _schemeFromJson(Object? value, String mode) {
  if (value is! Map) {
    throw FormatException('Matugen palette mode "$mode" must be an object');
  }
  final roles = value.map((key, value) => MapEntry(key.toString(), value));

  Color role(String name) {
    final raw = roles[name];
    if (raw is! String) {
      throw FormatException('Matugen palette mode "$mode" is missing "$name"');
    }
    return _parseHexColor(raw, mode: mode, role: name);
  }

  Color? optionalRole(String name) {
    final raw = roles[name];
    if (raw == null) return null;
    if (raw is! String) {
      throw FormatException(
        'Matugen palette role "$mode.$name" must be a string',
      );
    }
    return _parseHexColor(raw, mode: mode, role: name);
  }

  return MatugenScheme(
    primary: role('primary'),
    onPrimary: role('on_primary'),
    primaryContainer: role('primary_container'),
    surface: role('surface'),
    onSurface: role('on_surface'),
    onSurfaceVariant: role('on_surface_variant'),
    outlineVariant: role('outline_variant'),
    error: role('error'),
    onPrimaryContainer: optionalRole('on_primary_container'),
    secondary: optionalRole('secondary'),
    onSecondary: optionalRole('on_secondary'),
    secondaryContainer: optionalRole('secondary_container'),
    onSecondaryContainer: optionalRole('on_secondary_container'),
    tertiary: optionalRole('tertiary'),
    onTertiary: optionalRole('on_tertiary'),
    tertiaryContainer: optionalRole('tertiary_container'),
    onTertiaryContainer: optionalRole('on_tertiary_container'),
    onError: optionalRole('on_error'),
    errorContainer: optionalRole('error_container'),
    onErrorContainer: optionalRole('on_error_container'),
    outline: optionalRole('outline'),
    surfaceContainerLowest: optionalRole('surface_container_lowest'),
    surfaceContainerLow: optionalRole('surface_container_low'),
    surfaceContainer: optionalRole('surface_container'),
    surfaceContainerHigh: optionalRole('surface_container_high'),
    surfaceContainerHighest: optionalRole('surface_container_highest'),
  );
}

Color _parseHexColor(String raw, {required String mode, required String role}) {
  if (!raw.startsWith('#')) {
    throw FormatException(
      'Matugen palette role "$mode.$role" has invalid hex color "$raw"',
    );
  }
  final hex = raw.substring(1);
  if (hex.length != 6 && hex.length != 8) {
    throw FormatException(
      'Matugen palette role "$mode.$role" has invalid hex color "$raw"',
    );
  }
  final value = int.tryParse(hex, radix: 16);
  if (value == null) {
    throw FormatException(
      'Matugen palette role "$mode.$role" has invalid hex color "$raw"',
    );
  }
  return Color(hex.length == 6 ? 0xFF000000 | value : value);
}

/// Builds Sheaf's light theme from a Matugen palette.
ThemeData buildMatugenLight(MatugenPalette palette) =>
    _buildMatugenTheme(palette.light, Brightness.light);

/// Builds Sheaf's dark theme from a Matugen palette.
ThemeData buildMatugenDark(MatugenPalette palette) =>
    _buildMatugenTheme(palette.dark, Brightness.dark);

ThemeData _buildMatugenTheme(MatugenScheme scheme, Brightness brightness) {
  final isLight = brightness == Brightness.light;
  final hasSurfaceRoles = scheme.hasSurfaceContainerRoles;
  final raised = hasSurfaceRoles
      ? scheme.surfaceContainerHigh
      : Color.lerp(scheme.surface, scheme.primaryContainer, 0.38)!;
  final inset = hasSurfaceRoles
      ? scheme.surfaceContainerHighest
      : Color.lerp(scheme.surface, scheme.primaryContainer, 0.58)!;
  final card = hasSurfaceRoles ? scheme.surfaceContainerLowest : scheme.surface;
  final containerLow = hasSurfaceRoles ? scheme.surfaceContainerLow : raised;
  final containerHighest = hasSurfaceRoles
      ? scheme.surfaceContainerHighest
      : inset;
  final surfaceContainer = hasSurfaceRoles ? scheme.surfaceContainer : null;
  final base = isLight ? quireColorsLight : quireColorsDark;

  return buildTokens(
    brightness: brightness,
    surface: scheme.surface,
    card: card,
    raised: raised,
    inset: inset,
    containerLow: containerLow,
    containerHighest: containerHighest,
    surfaceContainer: surfaceContainer,
    onSurface: scheme.onSurface,
    onSurfaceVariant: scheme.onSurfaceVariant,
    outline: scheme.outline,
    outlineVariant: scheme.outlineVariant,
    primary: scheme.primary,
    onPrimary: scheme.onPrimary,
    primaryContainer: scheme.hasExpandedAccentRoles
        ? scheme.primaryContainer
        : null,
    onPrimaryContainer: scheme.hasExpandedAccentRoles
        ? scheme.onPrimaryContainer
        : null,
    secondary: scheme.hasExpandedAccentRoles ? scheme.secondary : null,
    onSecondary: scheme.hasExpandedAccentRoles ? scheme.onSecondary : null,
    secondaryContainer: scheme.secondaryContainer,
    onSecondaryContainer: scheme.hasExpandedAccentRoles
        ? scheme.onSecondaryContainer
        : null,
    tertiary: scheme.hasExpandedAccentRoles ? scheme.tertiary : null,
    onTertiary: scheme.hasExpandedAccentRoles ? scheme.onTertiary : null,
    tertiaryContainer: scheme.hasExpandedAccentRoles
        ? scheme.tertiaryContainer
        : null,
    onTertiaryContainer: scheme.hasExpandedAccentRoles
        ? scheme.onTertiaryContainer
        : null,
    error: scheme.error,
    onError: scheme.onError,
    errorContainer: scheme.hasExpandedErrorRoles ? scheme.errorContainer : null,
    onErrorContainer: scheme.hasExpandedErrorRoles
        ? scheme.onErrorContainer
        : null,
    focusColor: scheme.primary,
    selection: scheme.primary.withValues(alpha: isLight ? 0.22 : 0.26),
    extensions: [
      base.copyWith(
        focusRing: scheme.primary,
        textTertiary: scheme.onSurfaceVariant.withValues(alpha: 0.72),
        inkPressed: scheme.primaryContainer,
      ),
    ],
  );
}
