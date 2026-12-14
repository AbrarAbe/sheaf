import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sheaf/data/vault_repository.dart';

void main() {
  late Directory tempDir;
  late VaultRepository vault;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sheaf_vault_test');
    vault = VaultRepository(root: tempDir);
  });

  tearDown(() async => tempDir.delete(recursive: true));

  group('notes', () {
    test('createNote writes a unique md file and returns its note', () async {
      final note = await vault.createNote(title: 'Meeting notes');
      expect(note.path, 'Meeting notes.md');
      expect(vault.fileOf(note.path).existsSync(), isTrue);

      final second = await vault.createNote(title: 'Meeting notes');
      expect(second.path, 'Meeting notes-2.md');
    });

    test('createNote creates missing parent folders', () async {
      final note = await vault.createNote(title: 'plan', folder: 'work/q3');
      expect(note.path, 'work/q3/plan.md');
      expect(vault.fileOf('work/q3/plan.md').existsSync(), isTrue);
    });

    test('listNotes parses titles and tags and skips dot dirs', () async {
      await vault.createNote(title: 'Tagged', body: '#real #parent/child\nbody text');
      await vault.writeNote('.trash/leftover.md', '# Should not appear');
      await vault.writeNote('scratch.txt', 'not a note');

      final notes = await vault.listNotes();
      final tagged = notes.singleWhere((n) => n.title == 'Tagged');
      expect(tagged.tags, ['real', 'parent/child']);
      expect(notes.where((n) => n.title == 'Should not appear'), isEmpty);
      expect(tagged.updatedAt, isNotNull);
    });

    test('writeNote round-trips body content', () async {
      final note = await vault.createNote(title: 'Draft');
      const body = '# Draft\n\nEdited **content** here.';
      await vault.writeNote(note.path, body);
      final reread = await vault.readNote(note.path);
      expect(reread.body, body);
      expect(reread.title, 'Draft');
    });

    test('readNote title is the filename stem (heading does not override)', () async {
      await vault.createNote(title: 'Stem', body: '# Real Title\n');
      final note = await vault.readNote('Stem.md');
      expect(note.title, 'Stem');
    });

    test('renameNote moves the file and keeps content', () async {
      final note = await vault.createNote(title: 'Old', body: '# Old\ncontent');
      final newPath = await vault.renameNote(note.path, 'New Name');

      expect(newPath, 'New Name.md');
      expect(vault.fileOf('Old.md').existsSync(), isFalse);
      expect((await vault.readNote(newPath)).body, contains('content'));
    });
  });

  group('trashNote', () {
    test('trash moves file to .trash and records origin', () async {
      final note = await vault.createNote(title: 'Doomed', folder: 'a/b');
      await vault.trashNote(note.path);

      expect(vault.fileOf('a/b/Doomed.md').existsSync(), isFalse);
      final trash = await vault.listTrash();
      expect(trash.single.originalPath, 'a/b/Doomed.md');
      expect(trash.single.isFolder, isFalse);
    });

    test('restoreNote returns the file to its original folder', () async {
      final note = await vault.createNote(title: 'Back', folder: 'keep');
      await vault.trashNote(note.path);
      final entry = (await vault.listTrash()).single;

      await vault.restore(entry.trashedName);

      expect(vault.fileOf('keep/Back.md').existsSync(), isTrue);
      expect(await vault.listTrash(), isEmpty);
    });

    test('deleting two same-named notes does not collide', () async {
      final first = await vault.createNote(title: 'Twin', folder: 'one');
      final second = await vault.createNote(title: 'Twin', folder: 'two');
      await vault.trashNote(first.path);
      await vault.trashNote(second.path);

      final entries = await vault.listTrash();
      expect(entries.map((e) => e.originalPath).toSet(), {'one/Twin.md', 'two/Twin.md'});
      expect(entries.map((e) => e.trashedName).toSet().length, 2);
    });

    test('deleteForever removes the file and its index entry', () async {
      final note = await vault.createNote(title: 'Goner');
      await vault.trashNote(note.path);
      final entry = (await vault.listTrash()).single;

      await vault.deleteForever(entry.trashedName);

      expect(File('${tempDir.path}/.trash/${entry.trashedName}').existsSync(), isFalse);
      expect(await vault.listTrash(), isEmpty);

      // Trashing another note afterwards must not resurrect stale entries.
      final other = await vault.createNote(title: 'Next');
      await vault.trashNote(other.path);
      expect((await vault.listTrash()).single.originalPath, 'Next.md');
    });
  });

  group('deleteNote (permanent)', () {
    test('permanently deletes the file without creating a trash entry', () async {
      final note = await vault.createNote(title: 'Goner');
      final path = note.path;

      await vault.deleteNote(path);

      expect(vault.fileOf(path).existsSync(), isFalse);
      expect(await vault.listTrash(), isEmpty);
    });

    test('drops the pin record on permanent delete', () async {
      final note = await vault.createNote(title: 'Pinned');
      await vault.setPinned(note.path, true);

      await vault.deleteNote(note.path);
      expect(await vault.pinnedPaths(), isEmpty);
    });
  });

  group('duplicateNote', () {
    test('creates a sibling in the same directory with identical body bytes', () async {
      const body = '# Draft\n\nKeep **this** exactly.\nwith a trailing newline\n';
      final source = await vault.createNote(title: 'Draft', folder: 'work', body: body);

      final dup = await vault.duplicateNote(source.path);

      // Same directory, unique sibling name (existing convention).
      expect(dup.path, 'work/Draft-2.md');
      expect(dup.path, isNot(source.path));
      // The sibling exists on disk and the source is left untouched.
      expect(vault.fileOf(dup.path).existsSync(), isTrue);
      expect(vault.fileOf(source.path).existsSync(), isTrue);
      // Body matches byte-for-byte and string-for-string.
      expect(vault.fileOf(dup.path).readAsBytesSync(), vault.fileOf(source.path).readAsBytesSync());
      expect(dup.body, body);
      expect((await vault.readNote(source.path)).body, body);
    });

    test('increments original-2, original-3 when the sibling name is taken', () async {
      final source = await vault.createNote(title: 'Plan', body: 'first body');
      // A pre-existing sibling already holds the -2 name.
      await vault.writeNote('Plan-2.md', 'already here');

      final first = await vault.duplicateNote(source.path);
      expect(first.path, 'Plan-3.md');
      expect(first.body, 'first body');

      final second = await vault.duplicateNote(source.path);
      expect(second.path, 'Plan-4.md');
      expect(second.body, 'first body');
    });

    test('duplicate is unpinned and the original keeps its pin', () async {
      final source = await vault.createNote(title: 'Pinned', body: 'body');
      await vault.setPinned(source.path, true);

      final dup = await vault.duplicateNote(source.path);

      final pins = await vault.pinnedPaths();
      // Original pin is unchanged; the duplicate never became pinned.
      expect(pins, {source.path});
      expect(pins.contains(dup.path), isFalse);
    });
  });

  group('folders', () {
    test('folderTree lists nested folders only', () async {
      await vault.createFolder('work');
      await vault.createFolder('work/q3');
      await vault.createFolder('personal');
      await vault.createNote(title: 'loose');

      final tree = await vault.folderTree();
      final names = tree.map((f) => f.name).toSet();
      expect(names, {'work', 'personal'});
      final work = tree.singleWhere((f) => f.name == 'work');
      expect(work.children.single.name, 'q3');
      expect(work.children.single.relPath, 'work/q3');
    });

    test('renameFolder renames on disk including children', () async {
      await vault.createFolder('old/inner');
      await vault.renameFolder('old', 'renamed');
      expect(Directory('${tempDir.path}/renamed/inner').existsSync(), isTrue);
      expect(Directory('${tempDir.path}/old').existsSync(), isFalse);
    });

    test('deleteFolder trashes contents for restore', () async {
      await vault.createFolder('proj');
      await vault.createNote(title: 'Inside', folder: 'proj');

      await vault.deleteFolder('proj');

      expect(Directory('${tempDir.path}/proj').existsSync(), isFalse);
      expect(await vault.listNotes(), isEmpty);
      // The whole folder went to trash; restoring brings every note back.
      final entry = (await vault.listTrash()).single;
      expect(entry.isFolder, isTrue);
      expect(entry.originalPath, 'proj');
      await vault.restore(entry.trashedName);
      expect(vault.fileOf('proj/Inside.md').existsSync(), isTrue);
    });

    test('deleteFolderForever recursively deletes without a trash entry', () async {
      await vault.createFolder('proj/sub');
      await vault.createNote(title: 'A', folder: 'proj');
      await vault.createNote(title: 'B', folder: 'proj/sub');

      await vault.deleteFolderForever('proj');

      expect(Directory('${tempDir.path}/proj').existsSync(), isFalse);
      expect(await vault.listNotes(), isEmpty);
      expect(await vault.listTrash(), isEmpty);
    });

    test('deleteFolderForever removes pins beneath the directory', () async {
      await vault.createFolder('proj/sub');
      final inside = await vault.createNote(title: 'Inside', folder: 'proj');
      final nested = await vault.createNote(title: 'Nested', folder: 'proj/sub');
      final keep = await vault.createNote(title: 'Keep');
      await vault.setPinned(inside.path, true);
      await vault.setPinned(nested.path, true);
      await vault.setPinned(keep.path, true);

      await vault.deleteFolderForever('proj');

      expect(await vault.pinnedPaths(), {keep.path});
    });
  });

  group('attachments', () {
    test('importAttachment copies into .attachments/ with dedupe', () async {
      final src = File('${tempDir.path}/_src/upload.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);

      final rel1 = await vault.importAttachment(src);
      final rel2 = await vault.importAttachment(src);

      expect(rel1, '.attachments/upload.png');
      expect(rel2, '.attachments/upload-2.png');
      expect(vault.fileOf(rel1).readAsBytesSync(), [1, 2, 3]);
    });

    test('renames legacy attachments/ to .attachments/ on construction', () async {
      // Simulate an older vault that has attachments/ but no .attachments/.
      final legacy = Directory('${tempDir.path}/attachments')..createSync();
      File('${legacy.path}/old.png').writeAsBytesSync([9, 9, 9]);

      final migrated = VaultRepository(root: tempDir);

      expect(Directory('${tempDir.path}/.attachments').existsSync(), isTrue);
      expect(Directory('${tempDir.path}/attachments').existsSync(), isFalse);
      expect(migrated.fileOf('.attachments/old.png').readAsBytesSync(), [9, 9, 9]);
    });

    test('does not overwrite an existing .attachments/ directory', () async {
      // If .attachments/ already exists, the migration is a no-op: the
      // legacy attachments/ directory stays where it was (its contents
      // are NOT merged into .attachments/ — that would clobber fresh
      // files).
      final legacy = Directory('${tempDir.path}/attachments')..createSync();
      File('${legacy.path}/legacy.png').writeAsBytesSync([1]);

      final current = Directory('${tempDir.path}/.attachments')..createSync();
      File('${current.path}/fresh.png').writeAsBytesSync([2]);

      final repo = VaultRepository(root: tempDir);

      expect(repo.fileOf('.attachments/fresh.png').existsSync(), isTrue);
      // Legacy content stays put — not merged, not deleted.
      expect(File('${tempDir.path}/attachments/legacy.png').existsSync(), isTrue);
      expect(Directory('${tempDir.path}/attachments').existsSync(), isTrue);
      // New imports still go into .attachments/ (the current directory).
      final src = File('${tempDir.path}/_src/new.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync([3]);
      final rel = await repo.importAttachment(src);
      expect(rel, '.attachments/new.png');
      expect(repo.fileOf(rel).readAsBytesSync(), [3]);
    });
  });

  group('slugify', () {
    test('strips filesystem-hostile characters', () {
      expect(slugify('a/b: c*d?'), 'ab cd');
      expect(slugify('  trimmed  '), 'trimmed');
      expect(slugify(''), 'untitled');
    });
  });

  group('pins (.sheaf/meta.json, spec story 13)', () {
    test('pins and unpins a note, persisting across instances', () async {
      final note = await vault.createNote(title: 'Keep', folder: 'work');

      await vault.setPinned(note.path, true);
      expect(await vault.pinnedPaths(), {note.path});

      // A fresh repository over the same vault sees the pin.
      final other = VaultRepository(root: vault.root);
      expect(await other.pinnedPaths(), {note.path});

      await vault.setPinned(note.path, false);
      expect(await vault.pinnedPaths(), isEmpty);
    });

    test('pinning twice is idempotent', () async {
      final note = await vault.createNote(title: 'Twice');
      await vault.setPinned(note.path, true);
      await vault.setPinned(note.path, true);
      expect(await vault.pinnedPaths().then((s) => s.length), 1);
    });

    test('renaming a note moves its pin', () async {
      final note = await vault.createNote(title: 'Old Name');
      await vault.setPinned(note.path, true);

      final newPath = await vault.renameNote(note.path, 'New Name');
      expect(await vault.pinnedPaths(), {newPath});
    });

    test('deleting a note drops its pin record', () async {
      final note = await vault.createNote(title: 'Doomed');
      await vault.setPinned(note.path, true);

      await vault.deleteNote(note.path);
      expect(await vault.pinnedPaths(), isEmpty);
    });

    test('a corrupt meta file recovers to empty', () async {
      final note = await vault.createNote(title: 'C');
      final meta = File('${vault.root.path}/.sheaf/meta.json');
      await meta.parent.create(recursive: true);
      await meta.writeAsString('{not json');

      expect(await vault.pinnedPaths(), isEmpty);

      // And the vault still accepts new pins afterwards.
      await vault.setPinned(note.path, true);
      expect(await vault.pinnedPaths(), {note.path});
    });

    test('meta.json lives in .sheaf and never lists as a note', () async {
      await vault.createNote(title: 'Visible');
      final some = await vault.createNote(title: 'Some');
      await vault.setPinned(some.path, true);

      final names = (await vault.listNotes()).map((n) => n.fileName).toSet();
      expect(names.any((f) => f.contains('meta')), isFalse);
    });
  });

  group('pasteNote (Task 2 — session clipboard)', () {
    test('writes a unique copy into the dest folder and preserves body/title', () async {
      const body = '# Draft\n\nPasted **body** here.\n';
      final source = await vault.createNote(title: 'Draft', folder: 'work', body: body);

      final pasted = await vault.pasteNote(source, destFolder: 'archive');

      expect(pasted.path, 'archive/Draft.md');
      expect(pasted.body, body);
      expect(pasted.title, 'Draft');
      expect(vault.fileOf(pasted.path).existsSync(), isTrue);
      // The source is left untouched.
      expect(vault.fileOf(source.path).readAsStringSync(), body);
    });

    test('pastes into vault root when destFolder is empty', () async {
      final source = await vault.createNote(title: 'Loose', folder: 'sub', body: 'loose body');

      final pasted = await vault.pasteNote(source, destFolder: '');

      expect(pasted.path, 'Loose.md');
      expect(vault.fileOf('Loose.md').existsSync(), isTrue);
      expect(pasted.body, 'loose body');
      expect(vault.fileOf(source.path).existsSync(), isTrue);
    });

    test('dedupes names when a same-named note already exists in dest', () async {
      await vault.createNote(title: 'Plan', folder: 'dest', body: 'existing');
      final source = await vault.createNote(title: 'Plan', body: 'copy me');

      final pasted = await vault.pasteNote(source, destFolder: 'dest');

      expect(pasted.path, 'dest/Plan-2.md');
      expect(pasted.body, 'copy me');
      expect((await vault.readNote('dest/Plan.md')).body, 'existing');
    });

    test('never copies pin state from the source', () async {
      final source = await vault.createNote(title: 'Pinned', body: 'body');
      await vault.setPinned(source.path, true);

      final pasted = await vault.pasteNote(source, destFolder: '');

      final pins = await vault.pinnedPaths();
      expect(pins, {source.path});
      expect(pins.contains(pasted.path), isFalse);
    });
  });

  group('moveNote (Task 2)', () {
    test('relocates the file and preserves body and pin', () async {
      final source = await vault.createNote(title: 'Doc', folder: 'src', body: '# Doc\ncontent');
      await vault.setPinned(source.path, true);

      final newPath = await vault.moveNote(source.path, 'dst');

      expect(newPath, 'dst/Doc.md');
      expect(vault.fileOf('src/Doc.md').existsSync(), isFalse);
      expect(vault.fileOf('dst/Doc.md').existsSync(), isTrue);
      expect((await vault.readNote(newPath)).body, contains('content'));
      // The pin record follows the file.
      expect(await vault.pinnedPaths(), {newPath});
    });

    test('moves to vault root when destFolder is empty', () async {
      final source = await vault.createNote(title: 'Rooty', folder: 'sub', body: 'x');

      final newPath = await vault.moveNote(source.path, '');

      expect(newPath, 'Rooty.md');
      expect(vault.fileOf('sub/Rooty.md').existsSync(), isFalse);
      expect(vault.fileOf('Rooty.md').existsSync(), isTrue);
    });

    test('never overwrites a same-named file in the destination', () async {
      await vault.createNote(title: 'Doc', folder: 'dst', body: 'existing');
      final source = await vault.createNote(title: 'Doc', folder: 'src', body: 'moving');

      final newPath = await vault.moveNote(source.path, 'dst');

      expect(newPath, 'dst/Doc-2.md');
      expect((await vault.readNote('dst/Doc.md')).body, 'existing');
      expect((await vault.readNote('dst/Doc-2.md')).body, 'moving');
    });

    test('same-directory move is a no-op returning the same path', () async {
      final source = await vault.createNote(title: 'Stay', folder: 'here', body: 'x');

      final newPath = await vault.moveNote(source.path, 'here');

      expect(newPath, source.path);
      expect(vault.fileOf(source.path).existsSync(), isTrue);
      expect(vault.fileOf('here/Stay-2.md').existsSync(), isFalse);
    });

    test('throws when the source does not exist', () async {
      await expectLater(vault.moveNote('ghost.md', ''), throwsA(isA<FileSystemException>()));
    });
  });
}
