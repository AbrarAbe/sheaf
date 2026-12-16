import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:sheaf/data/settings_repository.dart';
import 'package:sheaf/data/vault_repository.dart';
import 'package:sheaf/logic/shortcut_serializer.dart';
import 'package:sheaf/logic/theme_setting_x.dart';
import 'package:sheaf/logic/zoom.dart';
import 'package:sheaf/models/note.dart';
import 'package:sheaf/models/settings.dart';
import 'package:sheaf/models/shortcut_settings.dart';
import 'package:watcher/watcher.dart';

/// App-wide state: which vault is open, what's in it, and user settings.
class VaultController extends ChangeNotifier {
  VaultController({required SettingsRepository settings, required this._vaultFactory})
    : _settingsRepo = settings;

  final SettingsRepository _settingsRepo;
  final VaultRepository Function(String path) _vaultFactory;

  AppSettings _settings = const AppSettings();
  VaultRepository? _vault;
  StreamSubscription<WatchEvent>? _watchSub;
  Timer? _refreshDebounce;
  String? _renamingSelectedPath;
  bool _disposed = false;
  List<Note> _notes = [];
  Set<String> _pinned = {};
  List<FolderNode> _folders = [];

  /// Currently scoped folder, or null for the all-notes view.
  String? selectedFolder;
  String? selectedTag;

  /// Selected note object (full body already parsed) and its path.
  Note? selectedNote;
  String? get selectedNotePath => selectedNote?.path;

  /// Session-scoped in-memory clipboard for file-manager-style Copy/Paste.
  /// Not persisted, never touches the system clipboard, and does not carry
  /// pin state — a pasted note always starts unpinned.
  Note? _clipboard;

  /// The staged copy, or null when the clipboard is empty.
  Note? get clipboard => _clipboard;
  bool get hasClipboard => _clipboard != null;


  AppSettings get settings => _settings;
  List<Note> get notes => List.unmodifiable(_notes);
  List<FolderNode> get folders => List.unmodifiable(_folders);
  bool get hasVault => _vault != null;
  String get vaultPath => _vault?.root.path ?? '';

  /// Direct repository access for panes that own their controllers
  /// (the editor). Only valid while [hasVault].
  VaultRepository get repository {
    final vault = _vault;
    if (vault == null) throw StateError('No vault open');
    return vault;
  }

  /// Returns a [File] for the given vault-relative [relPath], for stat access.
  File fileOf(String relPath) => _requireVault().fileOf(relPath);

  /// Notes passing the active folder + tag filters, pinned notes floated to
  /// the top (recency order preserved within each group — spec story 13).
  Iterable<Note> get visibleNotes {
    final filtered = _notes.where((n) {
      if (selectedFolder != null && !n.path.startsWith('$selectedFolder/')) {
        return false;
      }
      if (selectedTag != null && !n.tags.contains(selectedTag)) return false;
      return true;
    });
    // _notes is newest-first; a stable partition keeps that order inside
    // each group.
    return [
      ...filtered.where((n) => _pinned.contains(n.path)),
      ...filtered.where((n) => !_pinned.contains(n.path)),
    ];
  }

  /// Vault-relative paths of the currently pinned notes.
  Set<String> get pinnedPaths => Set.unmodifiable(_pinned);

  bool isPinned(String relPath) => _pinned.contains(relPath);

  /// Tag → note count across the whole vault (sidebar list).
  Map<String, int> get tagCounts {
    final counts = <String, int>{};
    for (final note in _notes) {
      for (final tag in note.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    return counts;
  }

  void selectFolder(String? relPath) {
    if (selectedFolder == relPath) return;
    selectedFolder = relPath;
    notifyListeners();
  }

  void selectTag(String? tag) {
    if (selectedTag == tag) return;
    selectedTag = tag;
    notifyListeners();
  }

  void selectNote(Note? note) {
    if (selectedNote?.path == note?.path) return;
    selectedNote = note;
    notifyListeners();
  }

  /// Loads persisted settings and reopens the last vault if it still exists.
  Future<void> initialize() async {
    _settings = await _settingsRepo.load();
    final path = _settings.vaultPath;
    if (path != null) {
      if (Directory(path).existsSync()) {
        await _open(path);
      } else {
        // The folder vanished since last session; forget the stale path.
        _settings = _settings.copyWith(vaultPath: null);
        await _settingsRepo.save(_settings);
      }
    }
    notifyListeners();
  }

  /// Opens (creating if needed) a vault folder and persists the choice.
  Future<void> openVault(String path) async {
    await Directory(path).create(recursive: true);
    await _open(Directory(path).absolute.path);
    notifyListeners();
  }

  Future<void> setTheme(ThemeSetting theme) async {
    // Matugen provides one wallpaper-derived palette for both appearances;
    // forcing light or dark would pair mismatched scheme halves. Keep it on
    // System until a built-in world is selected.
    final resolved = _settings.themeWorld == 'matugen' ? ThemeSetting.system : theme;
    if (resolved == _settings.theme) return;
    _settings = _settings.copyWith(theme: resolved);
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  Future<void> cycleTheme() => setTheme(nextThemeSetting(_settings.theme));

  /// Persists the app-wide view zoom (spec story 11). Out-of-range input is
  /// clamped here so corrupt callers cannot poison the stored value.
  Future<void> setZoom(double factor) async {
    final clamped = clampZoom(factor);
    if (clamped == _settings.zoomFactor) return;
    _settings = _settings.copyWith(zoomFactor: clamped);
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  /// Persists the editor's opening surface (spec story 12).
  Future<void> setEditorMode(EditorMode mode) async {
    if (mode == _settings.editorMode) return;
    _settings = _settings.copyWith(editorMode: mode);
    await _settingsRepo.save(_settings);
  }

  /// Persists the selected theme world id (spec story 16). Unknown ids are
  /// tolerated at read time — resolution falls back to Quire.
  Future<void> setThemeWorld(String id) async {
    if (id == _settings.themeWorld) return;
    _settings = _settings.copyWith(
      themeWorld: id,
      theme: id == 'matugen' ? ThemeSetting.system : _settings.theme,
    );
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  /// Persists the editor body base size, clamped to 12–24 (story 16).
  Future<void> setEditorFontSize(double size) async {
    final clamped = size.clamp(12.0, 24.0).toDouble();
    if (clamped == _settings.editorFontSize) return;
    _settings = _settings.copyWith(editorFontSize: clamped);
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  /// Persists whether the header shows the traffic-light window controls
  /// (v0.3 feedback round 5).
  Future<void> setShowWindowControls(bool value) async {
    if (value == _settings.showWindowControls) return;
    _settings = _settings.copyWith(showWindowControls: value);
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  /// Persists whether the PINNED section of the note list is expanded (v0.3.7).
  Future<void> setPinnedExpanded(bool value) async {
    if (value == _settings.pinnedExpanded) return;
    _settings = _settings.copyWith(pinnedExpanded: value);
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  /// Persists which surface creates a new note (v0.3.6).
  Future<void> setNewNotePicker(NewNotePicker picker) async {
    if (picker == _settings.newNotePicker) return;
    _settings = _settings.copyWith(newNotePicker: picker);
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  /// Persists whether the Normal (word-like) editor mode is available (v0.3.9).
  Future<void> setNormalModeEnabled(bool value) async {
    if (value == _settings.normalModeEnabled) return;
    _settings = _settings.copyWith(normalModeEnabled: value);
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  /// Persists whether the Markdown (raw source) editor mode is available (v0.3.9).
  Future<void> setMarkdownModeEnabled(bool value) async {
    if (value == _settings.markdownModeEnabled) return;
    _settings = _settings.copyWith(markdownModeEnabled: value);
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  /// Persists whether rendered Preview shows inline `#tags` (v0.3.9).
  Future<void> setShowPreviewTags(bool value) async {
    if (value == _settings.showPreviewTags) return;
    _settings = _settings.copyWith(showPreviewTags: value);
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  /// Persists per-tier sidebar visibility (spec story 15 / task 10).
  Future<void> setSidebarVisibility(WindowTier tier, bool visible) async {
    final next = switch (tier) {
      WindowTier.expanded => _settings.copyWith(sidebarExpanded: visible),
      WindowTier.full => _settings.copyWith(sidebarFull: visible),
      WindowTier.stack => _settings.copyWith(sidebarStack: visible),
    };
    if (next == _settings) return;
    _settings = next;
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  /// Persists a single shortcut override. Pass `null` to reset to default.
  Future<void> setShortcutOverride(ShortcutAction action, SingleActivator? activator) async {
    final current = _settings.shortcutOverrides[action.name];
    final serialized = activator == null ? null : serializeActivator(activator);
    if (current == serialized) return;
    final nextMap = Map<String, String>.from(_settings.shortcutOverrides);
    if (serialized == null) {
      nextMap.remove(action.name);
    } else {
      nextMap[action.name] = serialized;
    }
    _settings = _settings.copyWith(shortcutOverrides: nextMap);
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  /// Clears all shortcut overrides.
  Future<void> resetAllShortcuts() async {
    if (_settings.shortcutOverrides.isEmpty) return;
    _settings = _settings.copyWith(shortcutOverrides: {});
    await _settingsRepo.save(_settings);
    notifyListeners();
  }

  /// Returns the effective activator for [action].
  SingleActivator shortcutFor(ShortcutAction action) =>
      activatorFor(action, _settings.shortcutOverrides);

  Future<Note> createNote({required String title, String? body, String? folder}) async {
    final note = await _requireVault().createNote(
      title: title,
      body: body,
      folder: folder ?? selectedFolder,
    );
    await refresh();
    return note;
  }

  /// Renames a note and, when it is the current selection, retargets the
  /// selection to the new path before any watcher refresh can reconcile the
  /// old path as deleted.
  ///
  /// The returned note is the freshly-read renamed note. This method does not
  /// notify listeners; callers update their local caches first and then call
  /// [refresh] so the shell observes one consistent rename transition.
  Future<Note> renameNote(String relPath, String newTitle) async {
    final isSelected = selectedNote?.path == relPath;
    if (isSelected) _renamingSelectedPath = relPath;
    try {
      final newPath = await _requireVault().renameNote(relPath, newTitle);
      final renamed = await _requireVault().readNote(newPath);
      if (isSelected && selectedNote?.path == relPath) {
        selectedNote = renamed;
      }
      return renamed;
    } finally {
      if (isSelected && _renamingSelectedPath == relPath) {
        _renamingSelectedPath = null;
      }
    }
  }

  Future<void> trashNote(String relPath) async {
    await _requireVault().trashNote(relPath);
    if (selectedNote?.path == relPath) selectedNote = null;
    await refresh();
  }

  /// Permanently deletes a note file without sending it to trash.
  Future<void> deleteNote(String relPath) async {
    await _requireVault().deleteNote(relPath);
    if (selectedNote?.path == relPath) selectedNote = null;
    await refresh();
  }

  /// Creates a sibling copy of [relPath], refreshes the vault, and returns
  /// the duplicate. The duplicate starts unpinned.
  Future<Note> duplicateNote(String relPath) async {
    final duplicate = await _requireVault().duplicateNote(relPath);
    await refresh();
    return duplicate;
  }

  /// Stages [note] in the session-scoped clipboard. A repeated copy replaces
  /// the previously staged note. Does not touch the system clipboard or any
  /// pin state.
  void copyNote(Note note) {
    _clipboard = note;
    notifyListeners();
  }

  /// Clears the staged copy. No-op when the clipboard is already empty.
  void clearClipboard() {
    if (_clipboard == null) return;
    _clipboard = null;
    notifyListeners();
  }

  /// Pastes the staged copy into the current folder scope (or vault root when
  /// unscoped), creating exactly one uniquely named note. The clipboard is
  /// NOT cleared — repeated pastes make further unique copies. Returns the
  /// new note, or null when nothing is staged. The paste is always unpinned.
  Future<Note?> pasteNote() async {
    final staged = _clipboard;
    if (staged == null) return null;
    final dest = selectedFolder ?? '';
    final pasted = await _requireVault().pasteNote(staged, destFolder: dest);
    await refresh();
    return pasted;
  }

  /// Moves [relPath] into [destFolder], preserving body and pin, then refreshes.
  /// If the moved note is the current selection, the editor is retargeted to
  /// the new path. Returns the new vault-relative path.
  Future<String> moveNote(String relPath, String destFolder) async {
    final newPath = await _requireVault().moveNote(relPath, destFolder);
    if (selectedNote?.path == relPath) {
      selectedNote = await _requireVault().readNote(newPath);
    }
    await refresh();
    return newPath;
  }

  Future<void> createFolder(String name) async {
    final base = selectedFolder;
    final rel = base == null || base.isEmpty ? name : '$base/$name';
    await _requireVault().createFolder(rel);
    await refresh();
  }

  /// Creates [name] inside [parent] ('' = vault root), independent of the
  /// current selection so sidebar actions never nest unintentionally.
  Future<void> createFolderAt(String parent, String name) async {
    final rel = parent.isEmpty ? name : '$parent/$name';
    await _requireVault().createFolder(rel);
    await refresh();
  }

  Future<void> renameFolder(String relPath, String newName) async {
    await _requireVault().renameFolder(relPath, newName);
    if (selectedFolder == relPath || selectedFolder?.startsWith('$relPath/') == true) {
      // The scoped path no longer exists; fall back to all notes.
      selectedFolder = null;
    }
    await refresh();
  }

  Future<void> deleteFolder(String relPath) async {
    await _requireVault().deleteFolder(relPath);
    if (selectedFolder == relPath || selectedFolder?.startsWith('$relPath/') == true) {
      selectedFolder = null;
    }
    await refresh();
  }

  /// Permanently deletes [relPath] and its contents without creating a
  /// recoverable trash entry.
  Future<void> deleteFolderForever(String relPath) async {
    await _requireVault().deleteFolderForever(relPath);
    if (selectedFolder == relPath || selectedFolder?.startsWith('$relPath/') == true) {
      selectedFolder = null;
    }
    await refresh();
  }

  /// Trash entries, for the sidebar trash view.
  Future<List<TrashEntry>> trash() => _requireVault().listTrash();

  Future<void> restoreFromTrash(String trashedName) async {
    await _requireVault().restore(trashedName);
    await refresh();
  }

  Future<void> emptyTrashItem(String trashedName) async {
    await _requireVault().deleteForever(trashedName);
    await refresh();
  }

  /// Rescans the vault from disk. No-op when disposed or vault vanished.
  Future<void> refresh() async {
    final vault = _vault;
    if (_disposed || vault == null || !vault.root.existsSync()) return;
    // The folder can vanish between the existsSync guard above and the reads
    // below (external delete, drive eject, or teardown deleting the temp
    // vault under a still-active watcher). Treat that mid-scan loss the same
    // as the documented no-op instead of surfacing an uncaught error.
    List<Note> notes;
    List<FolderNode> folders;
    try {
      notes = await vault.listNotes();
      folders = await vault.folderTree();
    } on FileSystemException {
      return;
    }
    // Dispose may land while the rescan above was in flight.
    if (_disposed) return;
    _notes = notes;
    _folders = folders;
    _pinned = await vault.pinnedPaths();
    if (_disposed) return;
    // A stale selection points at a note that no longer exists on disk (the
    // file or its containing directory was deleted externally). Clear it so
    // the editor closes rather than autosaving a deleted note back into life.
    if (selectedNote != null &&
        selectedNote!.path != _renamingSelectedPath &&
        !notes.any((n) => n.path == selectedNote!.path)) {
      selectedNote = null;
    }
    notifyListeners();
  }

  /// Flips the pin state of [relPath] and persists it to `.sheaf/meta.json`.
  Future<void> togglePin(String relPath) async {
    final target = !_pinned.contains(relPath);
    await _requireVault().setPinned(relPath, target);
    if (target) {
      _pinned.add(relPath);
    } else {
      _pinned.remove(relPath);
    }
    notifyListeners();
  }

  Future<void> _open(String absolutePath) async {
    _vault = _vaultFactory(absolutePath);
    _settings = _settings.copyWith(vaultPath: absolutePath);
    await _settingsRepo.save(_settings);
    selectedFolder = null;
    selectedTag = null;
    selectedNote = null;
    await refresh();
    _startWatching(absolutePath);
  }

  /// Rescans whenever anything inside the vault changes — internal edits
  /// (autosave, renames) and external editors alike.
  void _startWatching(String absolutePath) {
    _watchSub?.cancel();
    final subscription = Watcher(absolutePath).events.listen(_onWatchEvent);
    _watchSub = subscription;
  }

  void _onWatchEvent(WatchEvent event) {
    if (_disposed) return;
    // Debounce bursts (a single save can emit several events).
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 300), () {
      if (_vault == null || _disposed) return;
      unawaited(refresh());
    });
  }

  VaultRepository _requireVault() {
    final vault = _vault;
    if (vault == null) throw StateError('No vault open');
    return vault;
  }

  @override
  void dispose() {
    _disposed = true;
    _watchSub?.cancel();
    _refreshDebounce?.cancel();
    super.dispose();
  }
}
