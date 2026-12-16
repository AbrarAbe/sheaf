import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sheaf/data/settings_repository.dart';
import 'package:sheaf/data/vault_repository.dart';
import 'package:sheaf/logic/vault_controller.dart';
import 'package:sheaf/models/settings.dart';

void main() {
  late Directory tempDir;
  late File settingsFile;
  late Directory vaultDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sheaf_vaultctl_test');
    settingsFile = File('${tempDir.path}/settings.json');
    vaultDir = Directory('${tempDir.path}/vault')..createSync();
  });

  tearDown(() async => tempDir.delete(recursive: true));

  VaultController makeController() => VaultController(
    settings: SettingsRepository(file: settingsFile),
    vaultFactory: (path) => VaultRepository(root: Directory(path)),
  );

  test('starts with no vault when none was chosen before', () async {
    final controller = makeController();
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.hasVault, isFalse);
    expect(controller.notes, isEmpty);
  });

  test('openVault scans notes and folders and persists the choice', () async {
    await Directory('${vaultDir.path}/work').create();
    await File('${vaultDir.path}/work/plan.md').writeAsString('# Plan\n#urgent');
    await File('${vaultDir.path}/loose.md').writeAsString('plain');

    final controller = makeController();
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.openVault(vaultDir.path);

    expect(controller.hasVault, isTrue);
    expect(controller.vaultPath, vaultDir.path);
    expect(controller.notes.map((n) => n.title), containsAll(['plan', 'loose']));
    expect(controller.folders.single.name, 'work');
  });

  test('initialize reopens a previously saved vault', () async {
    final first = makeController();
    addTearDown(first.dispose);
    await first.initialize();
    await first.openVault(vaultDir.path);
    await first.createNote(title: 'Persisted');

    final second = makeController();
    addTearDown(second.dispose);
    await second.initialize();

    expect(second.hasVault, isTrue);
    expect(second.notes.single.title, 'Persisted');
  });

  test('openVault falls back to no-vault when the path vanished', () async {
    final ghost = '${tempDir.path}/ghost'.toString();
    final controller = makeController();
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.openVault(ghost);

    expect(controller.hasVault, isTrue); // opened even though empty/new
    // Now simulate the folder disappearing between sessions.
    await Directory(ghost).delete(recursive: true);
    final next = makeController();
    addTearDown(next.dispose);
    await next.initialize();
    expect(next.hasVault, isFalse);
  });

  test('createNote adds to the visible list', () async {
    final controller = makeController();
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.openVault(vaultDir.path);

    await controller.createNote(title: 'Fresh');

    expect(controller.notes.single.title, 'Fresh');
  });

  test('trashNote removes it from the list', () async {
    final controller = makeController();
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.openVault(vaultDir.path);
    final note = await controller.createNote(title: 'Gone');

    await controller.trashNote(note.path);

    expect(controller.notes, isEmpty);
  });

  test('refresh picks up external changes and rescans tags', () async {
    final controller = makeController();
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.openVault(vaultDir.path);
    final note = await controller.createNote(title: 'Tagged');

    await File('${controller.vaultPath}/${note.path}').writeAsString('now #tagged');
    await controller.refresh();

    expect(controller.notes.single.tags, ['tagged']);
  });

  test('directory watcher auto-refreshes on external edits', () async {
    final controller = makeController();
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.openVault(vaultDir.path);
    final note = await controller.createNote(title: 'Watched');
    expect(controller.notes.single.body, '');

    // External edit — no manual refresh call.
    await File('${controller.vaultPath}/${note.path}').writeAsString('# Watched\nexternal edit');

    // Watcher debounce is 300 ms; poll up to 3 s.
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (controller.notes.single.body.contains('external edit')) break;
    }
    expect(controller.notes.single.body, contains('external edit'));
  }, timeout: const Timeout(Duration(seconds: 10)));

  test('theme setting persists through the controller', () async {
    final controller = makeController();
    addTearDown(controller.dispose);
    await controller.initialize();

    await controller.setTheme(ThemeSetting.dark);
    expect(controller.settings.theme, ThemeSetting.dark);

    final reloaded = makeController();
    addTearDown(reloaded.dispose);
    await reloaded.initialize();
    expect(reloaded.settings.theme, ThemeSetting.dark);
  });

  test('Matugen forces system mode and rejects manual light or dark', () async {
    final controller = makeController();
    addTearDown(controller.dispose);
    await controller.initialize();

    await controller.setThemeWorld('matugen');
    expect(controller.settings.theme, ThemeSetting.system);

    await controller.setTheme(ThemeSetting.dark);
    expect(controller.settings.theme, ThemeSetting.system);

    await controller.cycleTheme();
    expect(controller.settings.theme, ThemeSetting.system);
  });

  test('built-in worlds keep normal light and dark selection', () async {
    final controller = makeController();
    addTearDown(controller.dispose);
    await controller.initialize();

    await controller.setThemeWorld('graphite');
    await controller.setTheme(ThemeSetting.dark);
    expect(controller.settings.theme, ThemeSetting.dark);
  });

  test('new note picker setting persists through the controller', () async {
    final controller = makeController();
    addTearDown(controller.dispose);
    await controller.initialize();

    var notifications = 0;
    controller.addListener(() => notifications++);

    await controller.setNewNotePicker(NewNotePicker.system);
    expect(controller.settings.newNotePicker, NewNotePicker.system);
    expect(notifications, 1);

    final before = notifications;
    await controller.setNewNotePicker(NewNotePicker.system);
    expect(notifications, before);

    final reloaded = makeController();
    addTearDown(reloaded.dispose);
    await reloaded.initialize();
    expect(reloaded.settings.newNotePicker, NewNotePicker.system);
  });

  test('normal and markdown mode settings persist through the controller', () async {
    final controller = makeController();
    addTearDown(controller.dispose);
    await controller.initialize();

    await controller.setNormalModeEnabled(false);
    await controller.setMarkdownModeEnabled(false);
    expect(controller.settings.normalModeEnabled, isFalse);
    expect(controller.settings.markdownModeEnabled, isFalse);

    final reloaded = makeController();
    addTearDown(reloaded.dispose);
    await reloaded.initialize();
    expect(reloaded.settings.normalModeEnabled, isFalse);
    expect(reloaded.settings.markdownModeEnabled, isFalse);
  });

  test('show preview tags setting persists through the controller', () async {
    final controller = makeController();
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.setShowPreviewTags(false);
    expect(controller.settings.showPreviewTags, isFalse);

    final reloaded = makeController();
    addTearDown(reloaded.dispose);
    await reloaded.initialize();
    expect(reloaded.settings.showPreviewTags, isFalse);
  });

  group('selection and filtering', () {
    test('null folder shows every note, picking one scopes it', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);

      await controller.createNote(title: 'Root');
      await controller.createNote(title: 'Nested', folder: 'work');
      expect(controller.visibleNotes.length, 2);

      controller.selectFolder('work');
      expect(controller.visibleNotes.single.title, 'Nested');

      controller.selectFolder(null);
      expect(controller.visibleNotes.length, 2);
    });

    test('tag selection filters and counts are aggregated', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);

      await controller.createNote(title: 'A', body: '#x #y');
      await controller.createNote(title: 'B', body: 'also #y');

      expect(controller.tagCounts['y'], 2);
      expect(controller.tagCounts['x'], 1);

      controller.selectTag('x');
      expect(controller.visibleNotes.single.title, 'A');
      expect(controller.selectedTag, 'x');

      controller.selectTag(null);
      expect(controller.visibleNotes.length, 2);
    });

    test('renameFolder rescans and keeps scoped selection coherent', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      await controller.createNote(title: 'P', folder: 'proj');
      controller.selectFolder('proj');
      expect(controller.visibleNotes.length, 1);

      await controller.renameFolder('proj', 'project-x');
      expect(controller.folders.map((f) => f.name), ['project-x']);
      // Old path no longer exists; fall back to all-notes.
      expect(controller.selectedFolder, isNull);
    });

    test('createFolderAt places folders exactly where asked, not in selection', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      await controller.createFolder('existing');

      // User has 'existing' selected but hits the root "+" button.
      controller.selectFolder('existing');
      await controller.createFolderAt('', 'fresh');

      expect(controller.folders.map((f) => f.name).toSet(), {'existing', 'fresh'});
      expect(
        controller.folders.singleWhere((f) => f.name == 'existing').children,
        isEmpty,
        reason: 'root creation must not nest inside the selected folder',
      );
    });

    test('deleteFolder trashes contents', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      await controller.createFolder('temp');
      await controller.createNote(title: 'T', folder: 'temp');

      await controller.deleteFolder('temp');

      expect(controller.folders, isEmpty);
      expect(controller.notes, isEmpty);
      expect((await controller.trash()).single.isFolder, isTrue);
    });

    test('deleteFolderForever clears scope and refreshes', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      await controller.createFolder('proj/sub');
      await controller.createNote(title: 'N', folder: 'proj/sub');
      controller.selectFolder('proj/sub');

      await controller.deleteFolderForever('proj');

      expect(controller.selectedFolder, isNull);
      expect(controller.folders, isEmpty);
      expect(controller.notes, isEmpty);
      expect(await controller.trash(), isEmpty);
    });
  });

  group('pinning (spec story 13)', () {
    test('togglePin persists and reports state', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final note = await controller.createNote(title: 'Pinned One');

      expect(controller.isPinned(note.path), isFalse);
      await controller.togglePin(note.path);
      expect(controller.isPinned(note.path), isTrue);

      // Fresh controller over the same vault sees the pin.
      final other = makeController();
      addTearDown(other.dispose);
      await other.initialize();
      await other.openVault(vaultDir.path);
      expect(other.isPinned(note.path), isTrue);
    });

    test('visibleNotes lists pinned notes first, recency within groups', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);

      final a = await controller.createNote(title: 'A');
      final b = await controller.createNote(title: 'B');
      await controller.createNote(title: 'C');
      // Newest-first baseline: C, B, A.

      await controller.togglePin(a.path); // oldest note pinned → floats up
      final order = controller.visibleNotes.map((n) => n.title).toList();
      expect(order, ['A', 'C', 'B']);

      await controller.togglePin(b.path); // second pin keeps recency order
      expect(controller.visibleNotes.map((n) => n.title).toList(), ['B', 'A', 'C']);

      await controller.togglePin(b.path);
      // Unpin B: only A stays pinned; unpinned group returns to C, B, A.
      expect(controller.visibleNotes.map((n) => n.title).toList(), ['A', 'C', 'B']);
    });

    test('deleting a pinned note clears its pin', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final note = await controller.createNote(title: 'Temp');
      await controller.togglePin(note.path);

      await controller.trashNote(note.path);
      expect(controller.isPinned(note.path), isFalse);
    });
  });

  group('fileOf (Task 7)', () {
    test('delegates to repository and returns absolute file', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final note = await controller.createNote(title: 'Stat Me');

      final file = controller.fileOf(note.path);
      expect(file.path, endsWith(note.path));
      expect(file.existsSync(), isTrue);
      expect(file.statSync().type, FileSystemEntityType.file);
    });

    test('throws StateError when no vault is open', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();

      expect(() => controller.fileOf('ghost.md'), throwsStateError);
      expect(() => controller.repository, throwsStateError);
    });

    test('rejects absolute or traversal paths via repository', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);

      expect(() => controller.fileOf('/absolute.md'), throwsArgumentError);
      expect(() => controller.fileOf('../escape.md'), throwsArgumentError);
    });
  });

  group('duplicateNote (Task 2)', () {
    test('delegates to the repository, refreshes, and returns the duplicate', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      const body = '# Draft\n\nBody text.';
      final source = await controller.createNote(title: 'Draft', folder: 'work', body: body);

      final dup = await controller.duplicateNote(source.path);

      // Delegated to the repo: same directory, unique sibling name, same body.
      expect(dup.path, 'work/Draft-2.md');
      expect(dup.body, body);
      expect(dup.path, isNot(source.path));
      // Refresh surfaced the duplicate alongside the unchanged original.
      final paths = controller.notes.map((n) => n.path).toList();
      expect(paths, containsAll([source.path, dup.path]));
      expect(controller.notes.singleWhere((n) => n.path == dup.path).body, body);
    });

    test('duplicate of a pinned note is unpinned; original stays pinned', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final source = await controller.createNote(title: 'Pinned', body: 'body');
      await controller.togglePin(source.path);
      expect(controller.isPinned(source.path), isTrue);

      final dup = await controller.duplicateNote(source.path);

      expect(controller.isPinned(source.path), isTrue);
      expect(controller.isPinned(dup.path), isFalse);
      expect(controller.pinnedPaths, {source.path});
    });

    test('throws StateError when no vault is open', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();

      await expectLater(controller.duplicateNote('ghost.md'), throwsStateError);
    });
  });

  group('refresh resilience (vault vanishes mid-life)', () {
    test('refresh is a no-op when the vault folder no longer exists', () async {
      final dir = Directory('${tempDir.path}/gone')..createSync();
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(dir.path);
      await controller.createNote(title: 'N');
      expect(controller.notes.single.title, 'N');

      await dir.delete(recursive: true);

      // Must not throw and must leave the last-good list untouched.
      await expectLater(controller.refresh(), completes);
      expect(controller.notes.single.title, 'N');
    });

    test('refresh tolerates the vault being removed mid-scan', () async {
      // Enough entries that the recursive listing spans several awaits, so a
      // delete landing a tick after refresh() starts hits the listing rather
      // than the pre-flight existsSync guard — the exact race that surfaced
      // as an uncaught PathNotFoundException under parallel test runs.
      final dir = Directory('${tempDir.path}/mid')..createSync();
      Future<void> pop() async {
        for (var i = 0; i < 300; i++) {
          File('${dir.path}/n${i.toString().padLeft(4, '0')}.md').writeAsStringSync('x');
        }
      }

      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await pop();
      await controller.openVault(dir.path);
      expect(controller.notes.length, 300);

      // 25 attempts pump the race hard; any one must not throw or hang.
      for (var attempt = 0; attempt < 25; attempt++) {
        final f = controller.refresh();
        await Future<void>.delayed(const Duration(milliseconds: 1));
        dir.deleteSync(recursive: true);
        await expectLater(f, completes).then((_) {});
        dir.createSync();
        await pop();
      }
    });
  });

  group('refresh clears stale selection (Task 3)', () {
    test('external deletion of the open note clears the selection', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final note = await controller.createNote(title: 'Doomed', body: 'body');
      controller.selectNote(note);
      expect(controller.selectedNote?.path, note.path);

      File('${vaultDir.path}/${note.path}').deleteSync();
      await controller.refresh();

      expect(controller.selectedNote, isNull);
      expect(controller.notes.map((n) => n.path), isNot(contains(note.path)));
    });

    test('deleting the containing directory clears the selection', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final note = await controller.createNote(title: 'Nested', folder: 'proj', body: 'b');
      controller.selectNote(note);
      expect(controller.selectedNote?.path, note.path);

      Directory('${vaultDir.path}/proj').deleteSync(recursive: true);
      await controller.refresh();

      expect(controller.selectedNote, isNull);
      expect(controller.notes.map((n) => n.path), isNot(contains(note.path)));
    });

    test('renaming the selected note retargets it before refresh (Task 3)', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final note = await controller.createNote(title: 'Before', body: 'body');
      controller.selectNote(note);

      final renamed = await controller.renameNote(note.path, 'After');
      await controller.refresh();

      expect(renamed.path, 'After.md');
      expect(controller.selectedNotePath, 'After.md');
      expect(controller.notes.map((n) => n.path), contains('After.md'));
      expect(controller.notes.map((n) => n.path), isNot(contains('Before.md')));
    });

    test('an unrelated refresh leaves the selection intact', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final note = await controller.createNote(title: 'Stays', body: 'b');
      controller.selectNote(note);

      await controller.createNote(title: 'Other', body: 'o');
      await controller.refresh();

      expect(controller.selectedNote?.path, note.path);
      expect(controller.notes.map((n) => n.path), contains(note.path));
    });
  });

  group('moveNote (Task 2)', () {
    test('updates the selected note path to the new path', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final source = await controller.createNote(title: 'Doc', folder: 'src', body: '# Doc\nbody');
      await controller.createFolder('dst');
      controller.selectNote(source);
      expect(controller.selectedNote?.path, source.path);

      final newPath = await controller.moveNote(source.path, 'dst');

      expect(newPath, 'dst/Doc.md');
      expect(controller.selectedNote?.path, 'dst/Doc.md');
      expect(controller.notes.map((n) => n.path), contains('dst/Doc.md'));
    });

    test('preserves pin state when the selected note moves', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final source = await controller.createNote(title: 'PinnedMove', body: 'b');
      await controller.togglePin(source.path);
      await controller.createFolder('dst');
      controller.selectNote(source);

      final newPath = await controller.moveNote(source.path, 'dst');

      expect(controller.isPinned(newPath), isTrue);
      expect(controller.isPinned(source.path), isFalse);
    });

    test('throws StateError when no vault is open', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();

      await expectLater(controller.moveNote('ghost.md', ''), throwsStateError);
    });
  });

  group('clipboard copy/paste (Task 2 — session clipboard)', () {
    test('starts with no clipboard', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);

      expect(controller.hasClipboard, isFalse);
      expect(controller.clipboard, isNull);
      expect(await controller.pasteNote(), isNull);
    });

    test('copy stages the note; repeated copy replaces it', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final first = await controller.createNote(title: 'First', body: 'one');
      final second = await controller.createNote(title: 'Second', body: 'two');

      controller.copyNote(first);
      expect(controller.hasClipboard, isTrue);
      expect(controller.clipboard?.path, first.path);

      controller.copyNote(second); // repeated copy replaces
      expect(controller.clipboard?.path, second.path);
    });

    test('pasteNote creates one unique copy in the selected folder scope', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final source = await controller.createNote(title: 'Clip', folder: 'work', body: 'body');
      await controller.createFolder('archive');
      controller.selectFolder('archive');
      controller.copyNote(source);

      final pasted = await controller.pasteNote();

      expect(pasted, isNotNull);
      expect(pasted!.path, 'archive/Clip.md');
      expect(pasted.body, 'body');
      // Refreshed list contains the new note in the scoped folder.
      expect(controller.notes.map((n) => n.path), contains('archive/Clip.md'));
    });

    test('pasteNote targets the vault root when no folder is selected', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final source = await controller.createNote(title: 'Loose', folder: 'sub', body: 'x');
      controller.copyNote(source);

      final pasted = await controller.pasteNote();

      expect(pasted!.path, 'Loose.md');
      expect(controller.notes.map((n) => n.path), contains('Loose.md'));
    });

    test('pasteNote does not clear the clipboard (repeatable)', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final source = await controller.createNote(title: 'Many', folder: 'work', body: 'b');
      controller.copyNote(source);

      final first = await controller.pasteNote();
      final second = await controller.pasteNote();

      expect(first!.path, isNot(second!.path));
      expect(controller.hasClipboard, isTrue);
      expect(controller.clipboard?.path, source.path);
    });

    test('a pasted note is unpinned even when the source is pinned', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final source = await controller.createNote(title: 'PinnedClip', body: 'b');
      await controller.togglePin(source.path);
      controller.copyNote(source);

      final pasted = await controller.pasteNote();

      expect(controller.isPinned(source.path), isTrue);
      expect(controller.isPinned(pasted!.path), isFalse);
    });

    test('clearClipboard empties the staged note', () async {
      final controller = makeController();
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openVault(vaultDir.path);
      final note = await controller.createNote(title: 'C', body: 'b');
      controller.copyNote(note);

      controller.clearClipboard();

      expect(controller.hasClipboard, isFalse);
    });
  });

}
