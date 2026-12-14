import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sheaf/models/note.dart';
import 'package:sheaf/ui/common/corner_toast.dart';
import 'package:sheaf/ui/note_list/list_pane.dart';

import '../../helpers/spy_vault_controller.dart';

Note _note(String title) =>
    Note(path: '$title.md', title: title, body: '$title body', updatedAt: null);

void main() {
  tearDown(CornerToast.reset);

  Future<SpyVaultController> pumpList(WidgetTester tester) async {
    final controller = SpyVaultController('/tmp/sheaf_spy_settings.json');
    addTearDown(controller.dispose);
    controller.fakeNotes = [_note('Alpha'), _note('Beta')];

    // Create the files on disk so NoteInfoDialog can stat them.
    for (final n in controller.fakeNotes) {
      controller.fileOf(n.path).createSync(recursive: true);
      controller.fileOf(n.path).writeAsStringSync('${n.title} body');
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ListPane(controller: controller)),
      ),
    );
    await tester.pump();
    return controller;
  }

  group('NoteRow context menu (Task 5)', () {
    testWidgets('Info entry appears alongside Trash/Delete', (tester) async {
      await pumpList(tester);

      await tester.tap(find.text('Alpha'), buttons: kSecondaryButton, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.text('Info'), findsOneWidget);
      expect(find.text('Duplicate'), findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Move'), findsOneWidget);
      expect(find.text('Copy path'), findsOneWidget);
      expect(find.text('Trash'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.byIcon(Icons.info_outline), findsOneWidget);
      expect(find.byIcon(Icons.copy_all_outlined), findsOneWidget);
      // Copy + Copy path both use the content-copy glyph.
      expect(find.byIcon(Icons.content_copy_outlined), findsNWidgets(2));
      expect(find.byIcon(Icons.drive_file_move_outlined), findsOneWidget);
    });

    testWidgets('tapping Duplicate creates one sibling note', (tester) async {
      final controller = await pumpList(tester);

      await tester.tap(find.text('Alpha'), buttons: kSecondaryButton, warnIfMissed: false);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Duplicate'));
      await tester.pumpAndSettle();

      expect(controller.duplicated, ['Alpha.md']);
      expect(find.text('Duplicated "Alpha"'), findsOneWidget);
    });

    testWidgets('tapping Copy stages the note in the session clipboard', (tester) async {
      final controller = await pumpList(tester);

      await tester.tap(find.text('Alpha'), buttons: kSecondaryButton, warnIfMissed: false);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();

      expect(controller.copied, ['Alpha.md']);
      expect(controller.hasClipboard, isTrue);
      expect(controller.clipboard?.path, 'Alpha.md');
      expect(find.text('Copied "Alpha"'), findsOneWidget);
    });

    testWidgets('tapping Move opens the folder picker and moves on confirm', (tester) async {
      final controller = await pumpList(tester);

      await tester.tap(find.text('Alpha'), buttons: kSecondaryButton, warnIfMissed: false);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Move'));
      await tester.pumpAndSettle();

      // The folder picker dialog is open, labelled for the move action.
      expect(find.text('Move to folder'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Move'), findsOneWidget);

      // Confirm with the default destination (vault root — no scope set).
      await tester.tap(find.widgetWithText(FilledButton, 'Move'));
      await tester.pumpAndSettle();

      expect(controller.moved, [(path: 'Alpha.md', destFolder: '')]);
      expect(find.text('Moved "Alpha"'), findsOneWidget);
    });

    testWidgets('tapping Copy path copies the absolute file path', (tester) async {
      Object? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        if (call.method == 'Clipboard.setData') {
          copied = call.arguments['text'];
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final controller = await pumpList(tester);
      await tester.tap(find.text('Alpha'), buttons: kSecondaryButton, warnIfMissed: false);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Copy path'));
      await tester.pumpAndSettle();

      expect(copied, controller.fileOf('Alpha.md').path);
      expect(find.text('Copied path to clipboard'), findsOneWidget);
      expect(controller.duplicated, isEmpty);
      expect(controller.deletedPermanently, isNull);
    });

    testWidgets('tapping Info opens NoteInfoDialog', (tester) async {
      await pumpList(tester);

      await tester.tap(find.text('Alpha'), buttons: kSecondaryButton, warnIfMissed: false);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Info'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Note Info'), findsOneWidget);
      // Task 9 dropped the Filename and Created rows; Path + Size remain.
      expect(find.text('Filename'), findsNothing);
      expect(find.text('Path'), findsOneWidget);
      expect(find.text('Size'), findsOneWidget);
      expect(find.text('Modified'), findsOneWidget);
      // Modified (the only timestamp row) includes the time
      expect(find.textContaining(' at '), findsAtLeastNWidgets(1));
    });

    testWidgets('Info dialog can be dismissed via Close', (tester) async {
      await pumpList(tester);

      await tester.tap(find.text('Alpha'), buttons: kSecondaryButton, warnIfMissed: false);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Info'));
      await tester.pumpAndSettle();

      expect(find.text('Note Info'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(find.text('Note Info'), findsNothing);
    });
  });
}
