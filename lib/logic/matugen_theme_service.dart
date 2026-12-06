import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../theme/matugen_theme.dart';

/// User-facing availability of the optional Matugen palette.
enum MatugenThemeStatus { notConfigured, invalidPalette, ready }

/// Loads and watches the optional Matugen palette used by Sheaf.
class MatugenThemeService extends ChangeNotifier {
  MatugenThemeService({String? filePath}) : _file = File(filePath ?? defaultFilePath);

  /// Canonical palette output path shared by Sheaf and Matugen.
  static final String defaultFilePath =
      '${Platform.environment['HOME'] ?? ''}/.config/sheaf/sheaf.json';

  final File _file;
  StreamSubscription<FileSystemEvent>? _watchSubscription;
  Timer? _reloadDebounce;
  MatugenPalette? _palette;
  MatugenThemeStatus _status = MatugenThemeStatus.notConfigured;

  /// The last valid palette, or null before a valid file is read.
  MatugenPalette? get palette => _palette;

  /// Whether Matugen is not configured, has an invalid palette, or is ready.
  MatugenThemeStatus get status => _status;

  /// The JSON file watched for Matugen output.
  String get filePath => _file.path;

  /// Loads the palette and starts watching the containing directory.
  ///
  /// Watching the directory rather than the file handles Matugen's atomic
  /// write-and-replace workflow: a file-only watcher can stop seeing updates
  /// after the inode changes.
  Future<void> initialize() async {
    await load();
    await _startWatching();
  }

  /// Reads the file, parses it, and replaces [palette] when valid.
  ///
  /// Missing, malformed, incomplete, or unreadable files keep the last valid
  /// palette and never throw. Listeners are notified only when the palette
  /// changes.
  Future<void> load() async {
    MatugenPalette? next;
    var nextStatus = MatugenThemeStatus.notConfigured;
    try {
      final raw = await _file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        nextStatus = MatugenThemeStatus.invalidPalette;
      } else {
        try {
          next = MatugenPalette.fromJson(
            decoded.map((key, value) => MapEntry(key.toString(), value)),
          );
          nextStatus = MatugenThemeStatus.ready;
        } on FormatException {
          nextStatus = MatugenThemeStatus.invalidPalette;
        }
      }
    } on FileSystemException {
      nextStatus = MatugenThemeStatus.notConfigured;
    } on FormatException {
      nextStatus = MatugenThemeStatus.invalidPalette;
    } on TypeError {
      nextStatus = MatugenThemeStatus.invalidPalette;
    }

    final paletteChanged = next != null && next != _palette;
    final statusChanged = nextStatus != _status;
    if (paletteChanged) _palette = next;
    if (statusChanged) _status = nextStatus;
    if (paletteChanged || statusChanged) notifyListeners();
  }

  /// Reloads the palette and begins watching if the Matugen directory now
  /// exists. Used by the in-app setup card's Recheck action.
  Future<void> recheck() async {
    await load();
    await _startWatching();
  }

  Future<void> _startWatching() async {
    if (_watchSubscription != null) return;
    final directory = _file.parent;
    if (!await directory.exists()) return;

    try {
      _watchSubscription = directory.watch(events: FileSystemEvent.all).listen((event) {
        if (event.path != _file.path) return;
        _reloadDebounce?.cancel();
        _reloadDebounce = Timer(const Duration(milliseconds: 80), load);
      }, onError: (_) {});
    } on FileSystemException {
      // Watching is an enhancement. The palette still loads at startup.
    }
  }

  @override
  void dispose() {
    _reloadDebounce?.cancel();
    _watchSubscription?.cancel();
    super.dispose();
  }
}
