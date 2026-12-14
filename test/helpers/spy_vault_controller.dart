import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:sheaf/data/settings_repository.dart';
import 'package:sheaf/data/vault_repository.dart';
import 'package:sheaf/logic/shortcut_serializer.dart';
import 'package:sheaf/logic/vault_controller.dart';
import 'package:sheaf/models/note.dart';
import 'package:sheaf/models/settings.dart';
import 'package:sheaf/models/shortcut_settings.dart';

/// Records mutations without touching disks — lets widget tests verify that
/// UI wiring calls the right controller methods despite the FakeAsync zone.
class SpyVaultController extends VaultController {
  SpyVaultController(String settingsPath, {Directory? vaultDir})
    : _vaultDir = vaultDir ?? File(settingsPath).parent,
      super(
        settings: SettingsRepository(file: File(settingsPath)),
        vaultFactory: (path) => throw UnimplementedError(),
      );

  /// Backs [repository] so widgets that build editors (Shell) can pump.
  final Directory _vaultDir;

  @override
  VaultRepository get repository => VaultRepository(root: _vaultDir);

  /// Delegates to repository so NoteInfoDialog can stat files via
  /// controller.fileOf() even when _vault is null (FakeAsync zone).
  @override
  File fileOf(String relPath) => repository.fileOf(relPath);

  final restored = <String>[];
  final emptied = <String>[];
  final deleted = <String>[];
  List<String>? deletedPermanently;
  final trashedFolders = <String>[];
  final deletedForeverFolders = <String>[];
  final themes = <ThemeSetting>[];
  final worlds = <String>[];
  String themeWorld = 'quire';
  double editorFontSize = 16.0;
  double zoom = 1.0;
  bool showWindowControls = true;
  final windowControlToggles = <bool>[];
  bool pinnedExpanded = true;
  final pinnedExpandedToggles = <bool>[];
  NewNotePicker newNotePicker = NewNotePicker.builtin;
  final newNotePickers = <NewNotePicker>[];
  bool normalModeEnabled = true;
  final normalModeEnabledCalls = <bool>[];
  bool markdownModeEnabled = true;
  final markdownModeEnabledCalls = <bool>[];
  bool showPreviewTags = true;
  final showPreviewTagsCalls = <bool>[];
  final createdNoteCalls = <({String title, String? folder})>[];

  /// Records every [duplicateNote] call so parent widget tests can observe it.
  final duplicated = <String>[];

  /// When set, [duplicateNote] returns this note instead of fabricating one.
  Note? duplicateResult;
  final openedVaults = <String>[];
  List<TrashEntry> entries = const [];
  List<Note> fakeNotes = const [];
  List<FolderNode> fakeFolders = const [];
  ThemeSetting theme = ThemeSetting.system;
  @override
  String vaultPath = '/old/vault';
  Map<String, String> shortcutOverrides = {};
  final shortcutCalls = <String>[];

  @override
  List<Note> get notes => List.unmodifiable(fakeNotes);

  @override
  List<FolderNode> get folders => List.unmodifiable(fakeFolders);

  @override
  Iterable<Note> get visibleNotes => fakeNotes;

  @override
  Map<String, int> get tagCounts => const {};

  @override
  Future<List<TrashEntry>> trash() async => entries;

  @override
  Future<void> restoreFromTrash(String trashedName) async {
    restored.add(trashedName);
    entries = [
      for (final e in entries)
        if (e.trashedName != trashedName) e,
    ];
  }

  @override
  Future<void> emptyTrashItem(String trashedName) async {
    emptied.add(trashedName);
    entries = [
      for (final e in entries)
        if (e.trashedName != trashedName) e,
    ];
  }

  @override
  Future<void> trashNote(String relPath) async {
    deleted.add(relPath);
    fakeNotes = [
      for (final n in fakeNotes)
        if (n.path != relPath) n,
    ];
  }

  @override
  Future<void> deleteNote(String relPath) async {
    deletedPermanently ??= [];
    deletedPermanently!.add(relPath);
    fakeNotes = [
      for (final n in fakeNotes)
        if (n.path != relPath) n,
    ];
  }

  @override
  Future<void> deleteFolder(String relPath) async {
    trashedFolders.add(relPath);
    fakeFolders = [
      for (final f in fakeFolders)
        if (f.relPath != relPath && !f.relPath.startsWith('$relPath/')) f,
    ];
    fakeNotes = [
      for (final n in fakeNotes)
        if (!n.path.startsWith('$relPath/')) n,
    ];
  }

  @override
  Future<void> deleteFolderForever(String relPath) async {
    deletedForeverFolders.add(relPath);
    fakeFolders = [
      for (final f in fakeFolders)
        if (f.relPath != relPath && !f.relPath.startsWith('$relPath/')) f,
    ];
    fakeNotes = [
      for (final n in fakeNotes)
        if (!n.path.startsWith('$relPath/')) n,
    ];
  }

  @override
  AppSettings get settings => AppSettings(
    vaultPath: vaultPath,
    theme: theme,
    themeWorld: themeWorld,
    editorFontSize: editorFontSize,
    zoomFactor: zoom,
    showWindowControls: showWindowControls,
    pinnedExpanded: pinnedExpanded,
    newNotePicker: newNotePicker,
    normalModeEnabled: normalModeEnabled,
    markdownModeEnabled: markdownModeEnabled,
    showPreviewTags: showPreviewTags,
    shortcutOverrides: Map.unmodifiable(shortcutOverrides),
  );

  @override
  Future<void> setTheme(ThemeSetting value) async {
    final resolved = themeWorld == 'matugen' ? ThemeSetting.system : value;
    themes.add(resolved);
    theme = resolved;
    notifyListeners();
  }

  @override
  Future<void> setThemeWorld(String id) async {
    worlds.add(id);
    themeWorld = id;
    if (id == 'matugen') theme = ThemeSetting.system;
    notifyListeners();
  }

  @override
  Future<void> setEditorFontSize(double size) async {
    editorFontSize = size;
  }

  @override
  Future<void> setZoom(double factor) async {
    zoom = factor;
  }

  @override
  Future<void> setShowWindowControls(bool value) async {
    windowControlToggles.add(value);
    showWindowControls = value;
  }

  @override
  Future<void> setPinnedExpanded(bool value) async {
    pinnedExpandedToggles.add(value);
    pinnedExpanded = value;
    notifyListeners();
  }

  @override
  Future<void> setNewNotePicker(NewNotePicker picker) async {
    newNotePickers.add(picker);
    newNotePicker = picker;
    notifyListeners();
  }

  @override
  Future<void> setNormalModeEnabled(bool value) async {
    normalModeEnabledCalls.add(value);
    normalModeEnabled = value;
    notifyListeners();
  }

  @override
  Future<void> setMarkdownModeEnabled(bool value) async {
    markdownModeEnabledCalls.add(value);
    markdownModeEnabled = value;
    notifyListeners();
  }

  @override
  Future<void> setShowPreviewTags(bool value) async {
    showPreviewTagsCalls.add(value);
    showPreviewTags = value;
    notifyListeners();
  }

  @override
  Future<void> setShortcutOverride(ShortcutAction action, SingleActivator? activator) async {
    final serialized = activator == null ? null : serializeActivator(activator);
    shortcutCalls.add('${action.name}:${serialized ?? "reset"}');
    if (serialized == null) {
      shortcutOverrides.remove(action.name);
    } else {
      shortcutOverrides[action.name] = serialized;
    }
    notifyListeners();
  }

  @override
  Future<void> resetAllShortcuts() async {
    shortcutOverrides.clear();
    notifyListeners();
  }

  @override
  Future<Note> createNote({required String title, String? body, String? folder}) async {
    createdNoteCalls.add((title: title, folder: folder));
    final rel = (folder == null || folder.isEmpty) ? '$title.md' : '$folder/$title.md';
    return Note(path: rel, title: title, body: body ?? '');
  }

  @override
  Future<Note> duplicateNote(String relPath) async {
    duplicated.add(relPath);
    final result = duplicateResult ?? _fabricateDuplicate(relPath);
    // Mirrors the real refresh: the duplicate becomes visible in the list.
    fakeNotes = [...fakeNotes, result];
    return result;
  }

  /// Records every [copyNote] call so widget tests can observe it.
  final copied = <String>[];

  /// Records every [pasteNote] call (the staged source's path).
  final pasted = <String>[];

  /// Records every [moveNote] call.
  final moved = <({String path, String destFolder})>[];

  /// When set, [pasteNote] returns this note instead of fabricating one.
  Note? pasteResult;

  @override
  void copyNote(Note note) {
    copied.add(note.path);
    super.copyNote(note);
  }

  @override
  Future<Note?> pasteNote() async {
    final staged = clipboard;
    if (staged == null) return null;
    pasted.add(staged.path);
    final result = pasteResult ?? _fabricatePaste(staged);
    fakeNotes = [...fakeNotes, result];
    return result;
  }

  @override
  Future<String> moveNote(String relPath, String destFolder) async {
    moved.add((path: relPath, destFolder: destFolder));
    Note? source;
    for (final n in fakeNotes) {
      if (n.path == relPath) source = n;
    }
    final prefix = destFolder.isEmpty ? '' : '$destFolder/';
    final candidate = '$prefix${relPath.split('/').last}';
    final movedNote = Note(
      path: candidate,
      title: source?.title ?? candidate,
      body: source?.body ?? '',
    );
    fakeNotes = [
      for (final n in fakeNotes)
        if (n.path != relPath) n,
      movedNote,
    ];
    return candidate;
  }

  /// Builds the note the real repository would produce on paste, based on the
  /// staged source and the current [fakeNotes].
  Note _fabricatePaste(Note source) {
    final dest = selectedFolder ?? '';
    final prefix = dest.isEmpty ? '' : '$dest/';
    final base = source.title.isEmpty ? 'Untitled' : source.title;
    var n = 2;
    var candidate = '$prefix$base.md';
    while (fakeNotes.any((note) => note.path == candidate)) {
      candidate = '$prefix$base-${n++}.md';
    }
    return Note(path: candidate, title: source.title, body: source.body);
  }

  /// Builds the sibling the real repository would produce, based on the source
  /// already in [fakeNotes] (falling back to an empty body when absent).
  Note _fabricateDuplicate(String relPath) {
    final slash = relPath.lastIndexOf('/');
    final dir = slash == -1 ? '' : relPath.substring(0, slash + 1);
    final name = slash == -1 ? relPath : relPath.substring(slash + 1);
    final base = name.endsWith('.md') ? name.substring(0, name.length - 3) : name;

    Note? source;
    for (final n in fakeNotes) {
      if (n.path == relPath) source = n;
    }

    var n = 2;
    var candidate = '$dir$base-$n.md';
    while (fakeNotes.any((note) => note.path == candidate)) {
      n++;
      candidate = '$dir$base-$n.md';
    }
    return Note(path: candidate, title: source?.title ?? base, body: source?.body ?? '');
  }

  @override
  Future<void> openVault(String path) async {
    openedVaults.add(path);
    vaultPath = path;
  }
}
