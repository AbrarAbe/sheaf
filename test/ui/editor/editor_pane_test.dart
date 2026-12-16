import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sheaf/data/settings_repository.dart';
import 'package:sheaf/data/vault_repository.dart';
import 'package:sheaf/logic/editor_controller.dart';
import 'package:sheaf/logic/formatting.dart';
import 'package:sheaf/logic/vault_controller.dart';
import 'package:sheaf/models/settings.dart';
import 'package:sheaf/ui/editor/editor_pane.dart';
import 'package:sheaf/ui/editor/markdown_preview.dart';
import 'package:sheaf/ui/editor/widgets/find_match_highlight.dart';
import 'package:sheaf/ui/editor/widgets/go_to_top_fab.dart';
import 'package:sheaf/ui/editor/widgets/tag_chip_bar.dart';

/// Widget tests must route every real-I/O call through [real] because
/// unwrapped awaits deadlock inside the tester's FakeAsync zone.
void main() {
  // Hermetic font handling (matches theme tests): resolve to plain family
  // names instead of hitting fonts.gstatic.com mid-test.
  GoogleFonts.config.allowRuntimeFetching = false;
  late Directory tempDir;
  late VaultController vaultController;
  late EditorController editorController;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sheaf_editor_ui_test');
    final repo = VaultRepository(root: Directory('${tempDir.path}/vault'));
    vaultController = VaultController(
      settings: SettingsRepository(file: File('${tempDir.path}/settings.json')),
      vaultFactory: (path) => VaultRepository(root: Directory(path)),
    );
    // Plain awaits are safe here: setUp runs outside the FakeAsync zone.
    await vaultController.initialize();
    await vaultController.openVault('${tempDir.path}/vault');
    editorController = EditorController(vault: repo);
  });

  tearDown(() async {
    editorController.dispose();
    vaultController.dispose();
    await tempDir.delete(recursive: true);
  });

  Future<T> real<T>(Future<T> Function() action, WidgetTester tester) async =>
      (await tester.runAsync(action)) as T;

  Future<void> pumpEditor(WidgetTester tester, {Future<String> Function(File)? importImage}) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EditorPane(
            controller: editorController,
            importImage: importImage,
            vaultController: vaultController,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('shows placeholder when nothing is open', (tester) async {
    await pumpEditor(tester);

    expect(find.text('Select a note'), findsOneWidget);
  });

  testWidgets('opening a note shows title/body', (tester) async {
    final note = await real(() => vaultController.createNote(title: 'Draft'), tester);
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);

    expect(find.widgetWithText(TextField, 'Draft'), findsOneWidget);
    expect(find.widgetWithText(TextField, ''), findsOneWidget); // empty body
  });

  testWidgets('opening a note auto-focuses the body for immediate typing', (tester) async {
    final note = await real(
      () => vaultController.createNote(title: 'Focus', body: 'hello world'),
      tester,
    );
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);
    await tester.pump(); // flush the post-frame focus request

    final editable = tester.state<EditableTextState>(
      find.descendant(
        of: find.byKey(const Key('editor-body')),
        matching: find.byType(EditableText),
      ),
    );
    expect(
      editable.widget.focusNode.hasFocus,
      isTrue,
      reason: 'opening a note should place the caret in the body so typing starts immediately',
    );
  });

  testWidgets('committing the title on blur renames the note without Enter (Task 2)', (
    tester,
  ) async {
    final note = await real(() => vaultController.createNote(title: 'Draft', body: ''), tester);
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);

    final titleFinder = find.widgetWithText(TextField, 'Draft');
    await tester.enterText(titleFinder, 'Renamed');
    await tester.pump();
    expect(File('${tempDir.path}/vault/${note.path}').existsSync(), isTrue);

    // Clicking away from the title commits the rename — no Enter needed.
    await tester.showKeyboard(find.byKey(const Key('editor-body')));
    await tester.pump();
    await real(editorController.flush, tester);
    await tester.pump();

    expect(File('${tempDir.path}/vault/Renamed.md').existsSync(), isTrue);
    expect(File('${tempDir.path}/vault/${note.path}').existsSync(), isFalse);
  });

  testWidgets('title rename retargets the vault selection before refresh (Task 3)', (tester) async {
    final note = await real(
      () => vaultController.createNote(title: 'Before', body: 'kept body'),
      tester,
    );
    vaultController.selectNote(note);
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);

    expect(vaultController.selectedNotePath, 'Before.md');

    final titleFinder = find.widgetWithText(TextField, 'Before');
    final titleField = tester.widget<TextField>(titleFinder);
    await tester.enterText(titleFinder, 'After');
    await tester.pump();

    await real(() async {
      titleField.onSubmitted?.call('After');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await vaultController.refresh();
    }, tester);
    await tester.pump();
    await tester.pump();

    expect(File('${tempDir.path}/vault/After.md').existsSync(), isTrue);
    expect(vaultController.selectedNotePath, 'After.md');
    expect(editorController.current?.path, 'After.md');
    expect(find.widgetWithText(TextField, 'After'), findsOneWidget);
    expect(find.byKey(const Key('editor-body')), findsOneWidget);
  });

  testWidgets('opening another note while editing the title commits the rename', (tester) async {
    final noteA = await real(() => vaultController.createNote(title: 'First'), tester);
    final noteB = await real(() => vaultController.createNote(title: 'Second'), tester);
    await real(() => editorController.open(noteA), tester);
    await pumpEditor(tester);
    await tester.pump();

    final titleFinder = find.widgetWithText(TextField, 'First');
    await tester.enterText(titleFinder, 'Renamed');
    await tester.pump();

    // Unfocusing the title via a note switch commits before the note reloads.
    await real(() async {
      await editorController.open(noteB);
      await editorController.flush();
    }, tester);
    await tester.pump();

    final names = Directory('${tempDir.path}/vault')
        .listSync()
        .map((e) => e.path.split('/').last)
        .toList();
    expect(names, contains('Renamed.md'));
    expect(names, contains('Second.md'));
    expect(names.contains('First.md'), isFalse, reason: 'stale name must not survive');
  });

  testWidgets('unchanged or empty title on blur reverts without renaming (Task 2)', (tester) async {
    final note = await real(() => vaultController.createNote(title: 'Kept'), tester);
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);

    final titleFinder = find.widgetWithText(TextField, 'Kept');
    await tester.enterText(titleFinder, '');
    await tester.showKeyboard(find.byKey(const Key('editor-body')));
    await tester.pump();
    await real(editorController.flush, tester);
    await tester.pump();

    expect(
      titleFinder.evaluate().length,
      1,
      reason: 'field must hold the original title after an empty blur commit',
    );
    expect(
      tester.widget<TextField>(titleFinder).controller!.text,
      'Kept',
      reason: 'empty edit reverts to the loaded note title',
    );
    expect(File('${tempDir.path}/vault/Kept.md').existsSync(), isTrue);
    expect(File('${tempDir.path}/vault/.md').existsSync(), isFalse);
  });

  testWidgets('caret stays after a trailing space in a heading followed by lines (Task 6)', (
    tester,
  ) async {
    final note = await real(() => vaultController.createNote(title: 'H', body: ''), tester);
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);
    // Normal mode = highlighting on.

    // The bug only manifests when there are lines below the heading: a styled
    // trailing space at a line end collapses the caret onto the last word.
    await tester.enterText(find.byKey(const Key('editor-body')), '# Heading \nnext line');
    await tester.pump();
    final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
    field.controller!.selection = const TextSelection.collapsed(offset: 10); // after the space
    await tester.pump();

    final editable = tester.state<EditableTextState>(
      find.descendant(
        of: find.byKey(const Key('editor-body')),
        matching: find.byType(EditableText),
      ),
    );
    final re = editable.renderEditable;
    final caretAfterSpace = re.getLocalRectForCaret(const TextPosition(offset: 10)).left;
    final caretAfterWord = re.getLocalRectForCaret(const TextPosition(offset: 9)).left;
    expect(
      caretAfterSpace,
      greaterThan(caretAfterWord),
      reason: 'a trailing space at the end of a heading line must keep width so the caret sits after it',
    );
    await real(editorController.flush, tester);
  });

  testWidgets('remember and restore caret position across note switches (Task 7)', (tester) async {
    final noteA = await real(
      () => vaultController.createNote(
        title: 'A',
        body: 'line one\nline two\nline three\nline four\nline five',
      ),
      tester,
    );
    final noteB = await real(() => vaultController.createNote(title: 'B', body: 'short'), tester);
    await real(() => editorController.open(noteA), tester);
    await pumpEditor(tester);

    // Move the caret somewhere inside note A (line three, offset 20).
    final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
    field.controller!.selection = const TextSelection.collapsed(offset: 20);
    await tester.pump();

    // Leave note A, then return to it.
    await real(() => editorController.open(noteB), tester);
    await tester.pump();
    await real(() => editorController.open(noteA), tester);
    await tester.pump();

    // The caret was remembered for A and restored on return.
    expect(editorController.lastCaretFor(noteA.path), 20);
    final restored = tester.widget<TextField>(find.byKey(const Key('editor-body')));
    expect(restored.controller!.selection.baseOffset, 20);
    await real(editorController.flush, tester);
  });

  testWidgets('first load after a fresh pane mount places the caret at the top (spec story 44)', (
    tester,
  ) async {
    // A long document whose caret would otherwise default to the end.
    final longBody = List.generate(200, (i) => 'line $i').join('\n');
    final noteA = await real(
      () => vaultController.createNote(title: 'Long', body: longBody),
      tester,
    );
    final noteB = await real(() => vaultController.createNote(title: 'Short'), tester);
    await real(() => editorController.open(noteA), tester);
    await pumpEditor(tester);

    // Move the caret into the middle of note A.
    var field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
    field.controller!.selection = const TextSelection.collapsed(offset: 500);
    await tester.pump();
    await real(() => editorController.flush(), tester);

    // Switch away and back — the caret should be restored to 500 (mid-session).
    await real(() => editorController.open(noteB), tester);
    await tester.pump();
    await real(() => editorController.open(noteA), tester);
    await tester.pump();
    field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
    expect(field.controller!.selection.baseOffset, 500, reason: 'mid-session restore still works');

    // Now simulate an app restart: dispose the pane (which clears the
    // controller state) and rebuild a fresh EditorPane. The caret should
    // NOT come back to 500 — it should be at 0 (top of the note).
    await tester.pumpWidget(Container());
    // Pump one more frame to let the dispose listener finish.
    await tester.pump();
    await real(() => editorController.open(noteA), tester);
    await pumpEditor(tester);
    field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
    expect(
      field.controller!.selection.baseOffset,
      0,
      reason: 'caret resets to the top after a fresh pane mount',
    );
  });

  testWidgets('typing marks the note dirty; flush persists to disk', (tester) async {
    final note = await real(() => vaultController.createNote(title: 'Draft'), tester);
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);

    await tester.enterText(find.byType(TextField).last, '# Draft\nhello world');
    await tester.pump();
    // Debounce timing itself is covered by editor_controller_test.
    expect(find.textContaining('unsaved'), findsOneWidget);

    await real(editorController.flush, tester);
    await tester.pump();

    final onDisk = File('${tempDir.path}/vault/${note.path}').readAsStringSync();
    expect(onDisk, '# Draft\nhello world');
    expect(find.textContaining('saved'), findsOneWidget);
  });

  testWidgets('title and body fields render without fill background', (tester) async {
    final note = await real(() => vaultController.createNote(title: 'Clean'), tester);
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);

    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields.length, 2); // title + body
    for (final field in fields) {
      expect(
        field.decoration?.filled,
        isFalse,
        reason: 'editor prose sits on the card, not in a well',
      );
    }
  });

  testWidgets('body prose column spans the pane width (unbounded)', (tester) async {
    final note = await real(
      () => vaultController.createNote(title: 'Prose', body: 'a short line'),
      tester,
    );
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);

    final editableState = tester.state<EditableTextState>(
      find.descendant(
        of: find.byKey(const Key('editor-body')),
        matching: find.byType(EditableText),
      ),
    );
    final editableWidth = editableState.renderEditable.size.width;
    final paneWidth = tester.getSize(find.byType(EditorPane)).width;

    // v0.3.1 Task 3/5: no capped reading measure — the column fills the pane
    // and the scrollbar gutter lives inside the content padding. Word-local
    // highlight comes from tight selection boxes (asserted by the next test).
    expect(
      editableWidth,
      greaterThan(paneWidth * 0.9),
      reason: 'body prose column is unbounded and fills the pane',
    );
  });

  testWidgets('body field uses tight selection boxes so multi-line highlight hugs text', (
    tester,
  ) async {
    final note = await real(() => vaultController.createNote(title: 'Tight'), tester);
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);

    final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
    expect(
      field.selectionWidthStyle,
      ui.BoxWidthStyle.tight,
      reason:
          'non-web default is BoxWidthStyle.max, which pads each selected '
          'line out to the widest line in the paragraph',
    );
  });

  testWidgets('tag chips render from body tags', (tester) async {
    final note = await real(
      () => vaultController.createNote(title: 'Tagged', body: '#work #q3\nbody'),
      tester,
    );
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);

    expect(find.text('#work'), findsOneWidget);
    expect(find.text('#q3'), findsOneWidget);
  });

  testWidgets('tag chip scrolls preview to tag (v0.3.5 Task 5)', (tester) async {
    // In Preview the body TextField is unmounted, so the editable-mode
    // selection+focus path is a no-op. Tapping a chip must instead scroll
    // the preview toward the rendered tag text.
    final before = 'aaa\n\n' * 200;
    final after = 'bbb\n\n' * 50;
    final body = '$before#work\n\n$after';
    final note = await real(() => vaultController.createNote(title: 'Tagged', body: body), tester);
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);

    await tester.tap(find.byKey(const Key('mode-preview')));
    await tester.pumpAndSettle();

    // Find the preview's scrollable viewport (inside MarkdownPreview).
    final previewScrollable = find.descendant(
      of: find.byType(MarkdownPreview),
      matching: find.byType(Scrollable),
    );
    expect(previewScrollable, findsOneWidget);
    final scrollableState = tester.state<ScrollableState>(previewScrollable);
    final position = scrollableState.position;
    final initialOffset = position.pixels;

    // Tap the chip's InkWell directly (inside TagChipBar) to ensure the
    // onTap callback is triggered.
    final chipFinder = find.descendant(of: find.byType(TagChipBar), matching: find.byType(InkWell));
    expect(chipFinder, findsOneWidget);
    await tester.tap(chipFinder);
    await tester.pumpAndSettle();

    expect(
      position.pixels,
      greaterThan(initialOffset),
      reason: 'tapping a tag chip in Preview must scroll the preview',
    );
  });

  testWidgets('preview toggle swaps body field for rendered markdown', (tester) async {
    final note = await real(
      () => vaultController.createNote(title: 'Doc', body: '# Rendered Heading\nbody'),
      tester,
    );
    await real(() => editorController.open(note), tester);
    await pumpEditor(tester);

    expect(find.byKey(const Key('editor-body')), findsOneWidget);

    await tester.tap(find.byKey(const Key('mode-preview')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('editor-body')), findsNothing);
    expect(find.byType(MarkdownPreview), findsOneWidget);
    expect(find.text('Rendered Heading', findRichText: true), findsWidgets);
  });

  testWidgets('image picker button is hidden (round 6 deferral)', (tester) async {
    await pumpEditor(tester);

    expect(find.byTooltip('Insert image'), findsNothing);
    expect(find.byIcon(Icons.image_outlined), findsNothing);
  });

  group('body edit menu (round 6 F21)', () {
    /// Runs [body] with a desktop platform override restored before the test
    /// ends (the binding checks debug invariants right after the body).
    Future<void> onDesktop(Future<void> Function() body) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        await body();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }

    Future<void> openMenuAtSelection(WidgetTester tester, TextSelection selection) async {
      final note = await real(() => vaultController.createNote(title: 'Menu'), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      // Known body so selections below are valid.
      await tester.enterText(find.byKey(const Key('editor-body')), 'hello world');
      editorController.updateBody('hello world');
      await tester.pump();

      final state = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      state.widget.controller.selection = selection;
      await tester.pump();

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('editor-body'))),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pump();
      await gesture.up();
      await tester.pump(); // builder schedules the Quire route
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('secondary tap opens the Quire-styled edit menu', (tester) async {
      await onDesktop(() async {
        await openMenuAtSelection(tester, const TextSelection(baseOffset: 6, extentOffset: 11));

        for (final label in ['Cut', 'Copy', 'Paste', 'Select all']) {
          expect(find.text(label), findsOneWidget, reason: label);
        }

        // The builder re-fires whenever the field rebuilds (clipboard status,
        // highlighting ticks); the menu must never stack a second copy.
        final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
        final editableState = tester.state<EditableTextState>(
          find.descendant(
            of: find.byKey(const Key('editor-body')),
            matching: find.byType(EditableText),
          ),
        );
        field.contextMenuBuilder!(
          tester.element(find.byKey(const Key('editor-body'))),
          editableState,
        );
        await tester.pump();
        await tester.pump();

        expect(find.text('Select all'), findsOneWidget);

        // Quire typography on our component, not stock Material chrome.
        final label = tester.widget<Text>(find.text('Copy'));
        expect(label.style?.fontSize, 13);
        expect(label.style?.fontWeight, FontWeight.w500);

        await tester.runAsync(editorController.flush); // settle autosave
      });
    });

    testWidgets('secondary tap moves caret to tapped position (caret-accurate right-click)', (
      tester,
    ) async {
      await onDesktop(() async {
        final note = await real(
          () => vaultController.createNote(title: 'Caret', body: 'hello world'),
          tester,
        );
        await real(() => editorController.open(note), tester);
        await pumpEditor(tester);
        await tester.pump();

        // Start with a collapsed caret so the tap must reposition it.
        final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
        field.controller!.value = TextEditingValue(
          text: field.controller!.text,
          selection: const TextSelection.collapsed(offset: 0),
        );
        await tester.pump();

        final editable = tester.state<EditableTextState>(
          find.descendant(
            of: find.byKey(const Key('editor-body')),
            matching: find.byType(EditableText),
          ),
        );
        final re = editable.renderEditable;
        const targetOffset = 6;
        final caretRect = re.getLocalRectForCaret(const TextPosition(offset: targetOffset));
        final tapPosition = re.localToGlobal(caretRect.centerLeft + const Offset(2, 0));

        final gesture = await tester.startGesture(
          tapPosition,
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryButton,
        );
        await tester.pump();
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Menu still opens; caret now at the tapped character.
        expect(field.controller!.selection.isCollapsed, isTrue);
        expect(field.controller!.selection.baseOffset, targetOffset);

        await tester.runAsync(editorController.flush);
      });
    });

    testWidgets(
      'secondary tap preserves an active selection when tapped inside it (caret-accurate right-click)',
      (tester) async {
        await onDesktop(() async {
          final note = await real(
            () => vaultController.createNote(title: 'Sel', body: 'hello world'),
            tester,
          );
          await real(() => editorController.open(note), tester);
          await pumpEditor(tester);
          await tester.pump();

          final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
          field.controller!.value = TextEditingValue(
            text: field.controller!.text,
            selection: const TextSelection(baseOffset: 6, extentOffset: 11),
          );
          await tester.pump();

          final editable = tester.state<EditableTextState>(
            find.descendant(
              of: find.byKey(const Key('editor-body')),
              matching: find.byType(EditableText),
            ),
          );
          final re = editable.renderEditable;
          const inside = 8;
          final caretRect = re.getLocalRectForCaret(const TextPosition(offset: inside));
          final tapPosition = re.localToGlobal(caretRect.centerLeft + const Offset(2, 0));

          final gesture = await tester.startGesture(
            tapPosition,
            kind: PointerDeviceKind.mouse,
            buttons: kSecondaryButton,
          );
          await tester.pump();
          await gesture.up();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));

          expect(field.controller!.selection.baseOffset, 6);
          expect(field.controller!.selection.extentOffset, 11);

          await tester.runAsync(editorController.flush);
        });
      },
    );

    testWidgets('Copy puts the selection on the clipboard', (tester) async {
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

      await onDesktop(() async {
        await openMenuAtSelection(tester, const TextSelection(baseOffset: 6, extentOffset: 11));
        await tester.tap(find.text('Copy'));
        await tester.pump();

        expect(copied, 'world');
        await tester.runAsync(editorController.flush); // settle autosave
      });
    });

    testWidgets('Paste replaces the selection from the clipboard', (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async =>
            call.method == 'Clipboard.getData' ? <String, dynamic>{'text': 'there'} : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      await onDesktop(() async {
        await openMenuAtSelection(tester, const TextSelection(baseOffset: 0, extentOffset: 11));
        await tester.tap(find.text('Paste'));
        await tester.pump();

        expect(editorController.body, 'there');
        await tester.runAsync(editorController.flush); // settle autosave
      });
    });
  });

  group('find in note (spec story 14)', () {
    Future<void> openBody(WidgetTester tester, String body) async {
      final note = await real(() => vaultController.createNote(title: 'F', body: body), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);
    }

    void invokeOpen(WidgetTester tester) {
      final ctx = tester.element(find.byKey(const Key('editor-body')));
      Actions.invoke(ctx, const OpenFindIntent());
    }

    testWidgets('Ctrl+F opens the bar and counts matches live', (tester) async {
      await openBody(tester, 'one two one');
      invokeOpen(tester);
      await tester.pump();

      expect(find.byKey(const Key('find-bar')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('find-field')), 'one');
      await tester.pump();
      expect(find.text('1/2'), findsOneWidget);
    });

    testWidgets('opening find with a selected word keeps that occurrence highlighted (Task 6)', (
      tester,
    ) async {
      await openBody(tester, 'one two one');

      // Select the second "one" (offsets 8-11) — a later occurrence.
      final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
      field.controller!.selection = const TextSelection(baseOffset: 8, extentOffset: 11);
      await tester.pump();

      invokeOpen(tester);
      await tester.pump();
      await tester.pump();

      // Prefilled with the selected word and the selected occurrence is current.
      expect(find.byKey(const Key('find-field')), findsOneWidget);
      expect(find.text('2/2'), findsOneWidget);
      final after = tester.widget<TextField>(find.byKey(const Key('editor-body')));
      expect(after.controller!.selection.baseOffset, 8, reason: 'selected occurrence is current');

      final findEditable = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('find-field')),
          matching: find.byType(EditableText),
        ),
      );
      expect(findEditable.widget.focusNode.hasFocus, isTrue);

      final bodyEditable = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      final matchPainter = bodyEditable.renderEditable.painter;
      expect(matchPainter, isA<FindMatchHighlightPainter>());
      expect(
        (matchPainter! as FindMatchHighlightPainter).range,
        const TextRange(start: 8, end: 11),
        reason: 'the exact selected occurrence must stay visibly highlighted while Find has focus',
      );
    });

    testWidgets('Enter walks matches and wraps around', (tester) async {
      await openBody(tester, 'one two one');
      invokeOpen(tester);
      await tester.pump();
      await tester.enterText(find.byKey(const Key('find-field')), 'one');
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.text('2/2'), findsOneWidget);

      final bodyEditable = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      expect(bodyEditable.widget.focusNode.hasFocus, isTrue);
      expect(bodyEditable.renderEditable.painter, isNot(isA<FindMatchHighlightPainter>()));

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.text('1/2'), findsOneWidget);
    });

    testWidgets('no matches shows a friendly zero count', (tester) async {
      await openBody(tester, 'nothing here');
      invokeOpen(tester);
      await tester.pump();
      await tester.enterText(find.byKey(const Key('find-field')), 'zzz');
      await tester.pump();
      expect(find.text('0/0'), findsOneWidget);
    });

    testWidgets('close button dismisses the bar', (tester) async {
      await openBody(tester, 'some text');
      invokeOpen(tester);
      await tester.pump();

      await tester.tap(find.byKey(const Key('find-close')));
      await tester.pump();
      expect(find.byKey(const Key('find-bar')), findsNothing);
    });
  });

  group('find in note - preview mode (v0.3.5 Task 6)', () {
    Future<void> openInPreview(WidgetTester tester, String body) async {
      final note = await real(() => vaultController.createNote(title: 'F', body: body), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);
      await tester.tap(find.byKey(const Key('mode-preview')));
      await tester.pumpAndSettle();
    }

    BuildContext previewCtx(WidgetTester tester) {
      return tester.element(find.byType(MarkdownPreview));
    }

    testWidgets('counts matches and scrolls on Enter', (tester) async {
      final pad200 = 'pad\n\n' * 200;
      final pad50 = 'pad\n\n' * 50;
      final body = '${pad200}hello there\n\n${pad50}hello again\n\n${pad50}hello last';
      await openInPreview(tester, body);

      // Get the preview scroll offset before find.
      final scrollable = find.descendant(
        of: find.byType(MarkdownPreview),
        matching: find.byType(Scrollable),
      );
      expect(scrollable, findsOneWidget);
      final position = tester.state<ScrollableState>(scrollable).position;
      final offsetBefore = position.pixels;

      // Open find bar via Actions.invoke on the preview context.
      Actions.invoke(previewCtx(tester), const OpenFindIntent());
      await tester.pump();
      expect(find.byKey(const Key('find-bar')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('find-field')), 'hello');
      await tester.pump();
      expect(find.text('1/3'), findsOneWidget);

      // Enter advances to the 2nd match and scrolls.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.text('2/3'), findsOneWidget);
      expect(position.pixels, greaterThan(offsetBefore));
    });

    testWidgets('no matches shows zero count', (tester) async {
      await openInPreview(tester, 'nothing here');
      Actions.invoke(previewCtx(tester), const OpenFindIntent());
      await tester.pump();
      await tester.enterText(find.byKey(const Key('find-field')), 'zzz');
      await tester.pump();
      expect(find.text('0/0'), findsOneWidget);
    });

    testWidgets('Esc closes the find bar', (tester) async {
      await openInPreview(tester, 'some text');
      Actions.invoke(previewCtx(tester), const OpenFindIntent());
      await tester.pump();
      await tester.enterText(find.byKey(const Key('find-field')), 'some');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byKey(const Key('find-bar')), findsNothing);
    });

    testWidgets('Ctrl+F opens find bar in preview mode', (tester) async {
      await openInPreview(tester, 'hello world hello');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(find.byKey(const Key('find-bar')), findsOneWidget);
    });
  });

  group('list continuation (spec story 15)', () {
    testWidgets('Enter continues a dash list', (tester) async {
      final note = await real(() => vaultController.createNote(title: 'L', body: '- item'), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      await tester.enterText(find.byKey(const Key('editor-body')), '- item');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(editorController.body, '- item\n- ');
      await real(editorController.flush, tester);
    });

    testWidgets('Enter on prose inserts a plain newline', (tester) async {
      final note = await real(() => vaultController.createNote(title: 'P', body: ''), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      await tester.enterText(find.byKey(const Key('editor-body')), 'prose line');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(editorController.body, 'prose line\n');
      await real(editorController.flush, tester);
    });
  });

  group('auto-scroll on last-line Enter (spec story 43)', () {
    String longBody() => List.generate(80, (i) => 'paragraph line number $i').join('\n');

    // The body TextField scrolls on _bodyScroll; read its live position.
    ScrollPosition bodyPosition(WidgetTester tester) {
      final scrollable = find
          .descendant(of: find.byKey(const Key('editor-body')), matching: find.byType(Scrollable))
          .first;
      return tester.state<ScrollableState>(scrollable).position;
    }

    testWidgets('Enter at the very end reveals the new blank line', (tester) async {
      final note = await real(() => vaultController.createNote(title: 'Scroll', body: ''), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      // enterText leaves the caret on the last line of a long, overflowing body.
      await tester.enterText(find.byKey(const Key('editor-body')), longBody());
      await tester.pump();

      final maxBefore = bodyPosition(tester).maxScrollExtent;
      expect(maxBefore, greaterThan(0), reason: 'long body should overflow the editor');

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();

      expect(editorController.body, '${longBody()}\n');
      // Viewport jumped to the bottom so the new line is visible immediately.
      expect(bodyPosition(tester).pixels, greaterThan(maxBefore));
      await real(editorController.flush, tester);
    });

    testWidgets('Enter mid-document does NOT auto-scroll', (tester) async {
      final note = await real(() => vaultController.createNote(title: 'Mid', body: ''), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      await tester.enterText(find.byKey(const Key('editor-body')), longBody());
      await tester.pump();
      // Move the caret into the middle of the document, away from the end.
      final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
      field.controller!.selection = TextSelection.collapsed(offset: 5);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();

      expect(bodyPosition(tester).pixels, 0, reason: 'caret is mid-document, keep the offset');
      await real(editorController.flush, tester);
    });

    testWidgets('list continuation at the end scrolls to reveal the new line (Task 7)', (
      tester,
    ) async {
      final note = await real(() => vaultController.createNote(title: 'List', body: ''), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      // Long body whose last line is a list item, caret on that last item.
      final body = '${List.generate(40, (i) => 'line $i').join('\n')}\n- final item';
      await tester.enterText(find.byKey(const Key('editor-body')), body);
      await tester.pump();

      final maxBefore = bodyPosition(tester).maxScrollExtent;
      expect(maxBefore, greaterThan(0), reason: 'long body should overflow the editor');

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();

      // The list was continued (a marker line was appended) and the viewport
      // jumped to reveal the new line before the next character is typed.
      expect(editorController.body.length, greaterThan(body.length));
      expect(bodyPosition(tester).pixels, greaterThan(maxBefore));
      await real(editorController.flush, tester);
    });

    testWidgets('task-list continuation at the end scrolls to reveal (Task 7)', (tester) async {
      final note = await real(() => vaultController.createNote(title: 'Task', body: ''), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      final body = '${List.generate(40, (i) => 'line $i').join('\n')}\n- [x] done task';
      await tester.enterText(find.byKey(const Key('editor-body')), body);
      await tester.pump();

      final maxBefore = bodyPosition(tester).maxScrollExtent;
      expect(maxBefore, greaterThan(0), reason: 'long body should overflow the editor');

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();

      // Continued with an unchecked task marker and scrolled to reveal it.
      expect(editorController.body, contains('\n- [ ] '));
      expect(bodyPosition(tester).pixels, greaterThan(maxBefore));
      await real(editorController.flush, tester);
    });

    testWidgets('list continuation mid-document reveals the new line (story 83)', (tester) async {
      final note = await real(() => vaultController.createNote(title: 'MidList', body: ''), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      // 40-line body; line 35 (index 34) is a list item, with lines below it so
      // the continued marker line is NOT at the end of the document.
      final body = List.generate(40, (i) => i == 34 ? '- item 35' : 'line ${i + 1}').join('\n');
      await tester.enterText(find.byKey(const Key('editor-body')), body);
      await tester.pump();

      final pos = bodyPosition(tester);
      final viewportHeight = pos.viewportDimension;
      expect(viewportHeight, greaterThan(0));
      expect(pos.maxScrollExtent, greaterThan(0), reason: 'long body should overflow the editor');

      // Park the caret at the end of the list item (end of line index 34).
      final caretOffset = body.indexOf('- item 35') + '- item 35'.length;
      final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
      field.controller!.selection = TextSelection.collapsed(offset: caretOffset);
      await tester.pump();

      EditableTextState editable() => tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );

      // Scroll so the caret's line bottom sits exactly at the viewport bottom:
      // the continued line (one line below) is then off-screen. This makes the
      // test a true regression test — without the fix the continued caret stays
      // below the viewport.
      var re = editable().renderEditable;
      var caretRect = re.getLocalRectForCaret(TextPosition(offset: caretOffset));
      final caretAbsBottom = caretRect.bottom + pos.pixels;
      pos.jumpTo((caretAbsBottom - viewportHeight).clamp(pos.minScrollExtent, pos.maxScrollExtent));
      await tester.pump();

      // Sanity: the caret line's bottom really is at the viewport bottom now,
      // so the one-line-below continuation is off-screen before Enter.
      re = editable().renderEditable;
      caretRect = re.getLocalRectForCaret(TextPosition(offset: caretOffset));
      expect(
        (caretRect.bottom - viewportHeight).abs(),
        lessThan(viewportHeight * 0.1),
        reason: 'caret line should sit at the bottom edge before Enter',
      );
      expect(pos.pixels, greaterThan(0), reason: 'test must actually scroll down');

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();

      // The list was continued: a new marker line exists below the list item.
      expect(editorController.body.length, greaterThan(body.length));
      expect(editorController.body, contains('\n- item 35\n- '));

      // The new caret (on the continued marker line) is fully visible without
      // another character being typed.
      final newCaret = tester
          .widget<TextField>(find.byKey(const Key('editor-body')))
          .controller!
          .selection
          .baseOffset;
      re = editable().renderEditable;
      final newCaretRect = re.getLocalRectForCaret(TextPosition(offset: newCaret));
      expect(
        newCaretRect.top,
        greaterThanOrEqualTo(0),
        reason: 'continued caret should not be above the viewport',
      );
      expect(
        newCaretRect.bottom,
        lessThanOrEqualTo(viewportHeight),
        reason: 'continued caret should be visible within the viewport after Enter',
      );
      await real(editorController.flush, tester);
    });
  });

  group('formatting keys (spec story 10)', () {
    Future<void> openNormal(WidgetTester tester, {String body = 'hello world'}) async {
      final note = await real(() => vaultController.createNote(title: 'Fmt', body: body), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);
    }

    void selectAll(WidgetTester tester) {
      final state = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      state.widget.controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: state.widget.controller.text.length,
      );
    }

    TextSelection currentSelection(WidgetTester tester) {
      final state = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      return state.widget.controller.selection;
    }

    testWidgets('Ctrl+B wraps selection in bold markers', (tester) async {
      await openNormal(tester);
      selectAll(tester);
      await tester.pump();

      final ctx = tester.element(find.byKey(const Key('editor-body')));
      Actions.invoke(ctx, const FormatIntent(FormatKind.bold));
      await tester.pump();

      expect(editorController.body, '**hello world**');
      await real(editorController.flush, tester);
    });

    testWidgets('repeating the wrap on wrapped text unwraps', (tester) async {
      await openNormal(tester, body: '**bold**');
      selectAll(tester);
      await tester.pump();

      final ctx = tester.element(find.byKey(const Key('editor-body')));
      Actions.invoke(ctx, const FormatIntent(FormatKind.bold));
      await tester.pump();

      expect(editorController.body, 'bold');
      await real(editorController.flush, tester);
    });

    testWidgets('F20: select-all toggle rounds trip without right-shrink drift', (tester) async {
      await openNormal(tester, body: 'steady');

      for (var i = 0; i < 2; i++) {
        selectAll(tester);
        await tester.pump();
        Actions.invoke(
          tester.element(find.byKey(const Key('editor-body'))),
          const FormatIntent(FormatKind.bold),
        );
        await tester.pump();
        expect(editorController.body, '**steady**', reason: 'wrap $i');

        selectAll(tester);
        await tester.pump();
        Actions.invoke(
          tester.element(find.byKey(const Key('editor-body'))),
          const FormatIntent(FormatKind.bold),
        );
        await tester.pump();
        expect(editorController.body, 'steady', reason: 'unwrap $i');
        expect(
          currentSelection(tester),
          const TextSelection(baseOffset: 0, extentOffset: 6),
          reason: 'selection restored after cycle $i',
        );
      }
      await real(editorController.flush, tester);
    });

    testWidgets('italic and underline use their own markers', (tester) async {
      await openNormal(tester, body: 'word');
      selectAll(tester);
      await tester.pump();
      final ctx = tester.element(find.byKey(const Key('editor-body')));

      Actions.invoke(ctx, const FormatIntent(FormatKind.italic));
      expect(editorController.body, '*word*');

      // Unwrap italic, then underline the same span.
      selectAll(tester);
      Actions.invoke(ctx, const FormatIntent(FormatKind.italic));
      selectAll(tester);
      Actions.invoke(ctx, const FormatIntent(FormatKind.underline));
      await tester.pump();
      expect(editorController.body, '<u>word</u>');
      await real(editorController.flush, tester);
    });

    testWidgets('F25: italic triple-press cycles italic/plain without bolding', (tester) async {
      await openNormal(tester);

      // Natural flow: type a word (caret rests at its end, ON the word),
      // then keep hammering Ctrl+I without touching the mouse.
      await tester.enterText(find.byKey(const Key('editor-body')), 'word');
      await tester.pump();
      final ctx = tester.element(find.byKey(const Key('editor-body')));

      Actions.invoke(ctx, const FormatIntent(FormatKind.italic));
      await tester.pump();
      expect(editorController.body, '*word*', reason: 'P1 wraps italic');

      Actions.invoke(ctx, const FormatIntent(FormatKind.italic));
      await tester.pump();
      expect(editorController.body, 'word', reason: 'P2 unwraps — never bolds');

      Actions.invoke(ctx, const FormatIntent(FormatKind.italic));
      await tester.pump();
      expect(editorController.body, '*word*', reason: 'P3 re-wraps italic');

      // Caret parked at line start (Home) sits before the leading marker;
      // pressing again must unwrap/toggle, never splice a nested pair that
      // renders as bold.
      final state = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      state.widget.controller.selection = const TextSelection.collapsed(offset: 0);
      await tester.pump();

      Actions.invoke(ctx, const FormatIntent(FormatKind.italic));
      await tester.pump();
      expect(editorController.body, isNot(contains('***')), reason: 'no nested splices');
      await real(editorController.flush, tester);
    });

    testWidgets('formatting keys work in markdown mode too (feedback F2)', (tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'Raw', body: 'plain'),
        tester,
      );
      await real(() => editorController.open(note), tester);
      editorController.setMode(EditorMode.markdown);
      await pumpEditor(tester);

      selectAll(tester);
      await tester.pump();
      final ctx = tester.element(find.byKey(const Key('editor-body')));
      Actions.invoke(ctx, const FormatIntent(FormatKind.bold));
      await tester.pump();

      expect(editorController.body, '**plain**');
      await real(editorController.flush, tester);
    });

    testWidgets('F10: Ctrl+U with bare caret on a word underlines that word', (tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'U', body: 'plain word here'),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      // enterText leaves the caret at the end, sitting on 'here'.
      await tester.enterText(find.byKey(const Key('editor-body')), 'plain word here');
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(editorController.body, 'plain word <u>here</u>');
      await real(editorController.flush, tester);
    });

    testWidgets('F10: Ctrl+B mid-word bolds the whole word instead of splitting', (tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'B', body: 'plain word'),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      // Caret inside 'word' (offset 7), nothing selected.
      final state = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      state.widget.controller.selection = const TextSelection.collapsed(offset: 7);
      await tester.pump();

      final ctx = tester.element(find.byKey(const Key('editor-body')));
      Actions.invoke(ctx, const FormatIntent(FormatKind.bold));
      await tester.pump();

      expect(editorController.body, 'plain **word**');
      await real(editorController.flush, tester);
    });

    testWidgets('Ctrl+U untoggles from a bare caret inside the span (feedback round 3)', (
      tester,
    ) async {
      final note = await real(
        () => vaultController.createNote(title: 'U2', body: '<u>under</u> rest'),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      final state = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      state.widget.controller.selection = const TextSelection.collapsed(offset: 6);
      state.widget.focusNode.requestFocus();
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(editorController.body, 'under rest');
      await real(editorController.flush, tester);
    });
  });

  group('feedback round 1', () {
    testWidgets('F3: rendered output hugs the top of the pane', (tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'Top', body: '# Topline\n\nshort body'),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);
      await tester.tap(find.byKey(const Key('mode-preview')));
      await tester.pumpAndSettle();

      final heading = find
          .descendant(
            of: find.byType(MarkdownPreview),
            matching: find.text('Topline', findRichText: true),
          )
          .first;
      final box = tester.renderObject<RenderBox>(heading);
      // Vertically centered output would sit near ~350 px in this harness.
      expect(box.localToGlobal(Offset.zero).dy, lessThan(120));
    });

    testWidgets('F4a: Normal mode renders bold live; markers hidden untouched', (tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'HL', body: '**loud** word'),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      // The caret starts at offset 0, so the bold markers at 0-2 are
      // touched and rendered dimmed. To exercise the "untouched" rule we
      // move the caret past the markers first.
      final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
      field.controller!.selection = const TextSelection.collapsed(offset: 12);
      await tester.pump();

      final spans = _bodySpans(tester);
      expect(
        spans.any(
          (ts) => (ts.text ?? '').contains('loud') && ts.style?.fontWeight == FontWeight.w700,
        ),
        isTrue,
        reason: 'inner bold text should carry a bold style',
      );
      final markers = spans.where((ts) => ts.text == '**').toList();
      expect(markers, isNotEmpty);
      expect(
        markers.every((ts) => ts.style?.fontSize == 0),
        isTrue,
        reason: 'untouched markers render zero-width (hidden)',
      );
    });

    testWidgets('F5: touching a span reveals its dimmed markers', (tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'HL', body: '**loud** word'),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      final state = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      state.widget.controller.selection = const TextSelection.collapsed(offset: 5);
      await tester.pump();

      final markers = _bodySpans(tester).where((ts) => ts.text == '**').toList();
      expect(markers, isNotEmpty);
      expect(markers.every((ts) => (ts.style?.fontSize ?? 0) > 0), isTrue);
      expect(markers.every((ts) => (ts.style?.color?.a ?? 1) < 1), isTrue);
    });

    testWidgets('F5b: heading hashes hide until the line is touched', (tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'H', body: '# Top\nnext'),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      List<TextSpan> hashSpans() => _bodySpans(tester).where((ts) => ts.text == '#').toList();
      // The caret starts at offset 0 (on the heading line), so hashes are
      // dimmed. Move the caret to the second line to exercise the "hidden"
      // state.
      final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
      field.controller!.selection = const TextSelection.collapsed(offset: 8);
      await tester.pump();
      expect(hashSpans().every((ts) => ts.style?.fontSize == 0), isTrue);

      // Move back onto the heading line: hashes reappear dimmed.
      field.controller!.selection = const TextSelection.collapsed(offset: 3);
      await tester.pump();
      expect(hashSpans().every((ts) => (ts.style?.fontSize ?? 0) > 0), isTrue);
    });

    testWidgets('F6: Ctrl+D selects the word at the caret', (tester) async {
      final note = await real(() => vaultController.createNote(title: 'W', body: ''), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      // enterText focuses the field and leaves the caret at the end.
      await tester.enterText(find.byKey(const Key('editor-body')), 'foo bar baz');
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      final sel = editorController.current != null ? _bodySelection(tester) : null;
      expect(sel?.baseOffset, 8);
      expect(sel?.extentOffset, 11);
      await real(editorController.flush, tester);
    });

    testWidgets('F4b: Markdown mode shows unstyled source', (tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'HM', body: '**loud** word'),
        tester,
      );
      await real(() => editorController.open(note), tester);
      editorController.setMode(EditorMode.markdown);
      await pumpEditor(tester);

      final spans = _bodySpans(tester);
      expect(
        spans.any(
          (ts) => (ts.text ?? '').contains('loud') && ts.style?.fontWeight == FontWeight.w700,
        ),
        isFalse,
      );
    });
  });

  group('editor modes (spec story 12)', () {
    Future<void> openAndPump(WidgetTester tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'Modes', body: '# Modes\nbody text'),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);
    }

    testWidgets('normal mode edits with proportional type by default', (tester) async {
      await openAndPump(tester);

      expect(find.byKey(const Key('editor-body')), findsOneWidget);
      final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
      expect(field.style?.fontFamily, isNot(contains('Spline Sans Mono')));
    });

    testWidgets('markdown segment switches to monospace source', (tester) async {
      await openAndPump(tester);

      await tester.tap(find.byKey(const Key('mode-markdown')));
      await tester.pump();

      expect(editorController.mode, EditorMode.markdown);
      final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
      expect(field.style?.fontFamily, contains('SplineSansMono'));
      // Still editable in markdown mode.
      await tester.enterText(find.byKey(const Key('editor-body')), 'raw');
      expect(editorController.body, 'raw');
      await real(editorController.flush, tester);
    });

    testWidgets('preview segment swaps to rendered output', (tester) async {
      await openAndPump(tester);

      await tester.tap(find.byKey(const Key('mode-preview')));
      await tester.pump();

      expect(editorController.mode, EditorMode.preview);
      expect(find.byKey(const Key('editor-body')), findsNothing);
      expect(find.byType(MarkdownPreview), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MarkdownPreview),
          matching: find.text('Modes', findRichText: true),
        ),
        findsOneWidget,
      );
    });

    testWidgets('mode survives reopening the pane via controller state', (tester) async {
      await openAndPump(tester);
      await tester.tap(find.byKey(const Key('mode-preview')));
      await tester.pump();

      // A brand-new pane reading the same controller opens in preview too.
      await pumpEditor(tester);
      expect(editorController.mode, EditorMode.preview);
    });
    group('find and tag bars container (focus mode)', () {
      testWidgets('find bar uses container in focus mode', (tester) async {
        await openAndPump(tester);
        expect(find.byKey(const Key('find-bar')), findsNothing);
        final ctx = tester.element(find.byKey(const Key('editor-body')));
        Actions.invoke(ctx, const OpenFindIntent());
        await tester.pump();
        expect(find.byKey(const Key('find-bar')), findsOneWidget);
        final container = tester.widget<Container>(find.byKey(const Key('find-bar')));
        expect(container.decoration, isA<BoxDecoration>());
      });

      testWidgets('tag bar only built when tags non-empty', (tester) async {
        final note = await real(
          () => vaultController.createNote(title: 'T', body: 'hello #tag'),
          tester,
        );
        await real(() => editorController.open(note), tester);
        await pumpEditor(tester);
        expect(find.text('#tag'), findsOneWidget);
        expect(find.byType(TagChipBar), findsOneWidget);
      });
    });
  });

  group('undo history across modes (spec story 50)', () {
    Future<void> openAndPump(WidgetTester tester, {String body = 'start'}) async {
      final note = await real(() => vaultController.createNote(title: 'Mode', body: body), tester);
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);
    }

    testWidgets('undo survives a Normal → Preview → Normal round-trip', (tester) async {
      await openAndPump(tester);
      await tester.enterText(find.byKey(const Key('editor-body')), 'start!');
      await tester.pump();
      expect(editorController.body, 'start!');
      expect(editorController.currentHistory!.canUndo, isTrue);

      // Switch to Preview (unmounts the body TextField).
      editorController.setMode(EditorMode.preview);
      await tester.pumpAndSettle();
      expect(editorController.mode, EditorMode.preview);
      expect(find.byKey(const Key('editor-body')), findsNothing);

      // Switch back to Normal (remounts the body TextField).
      editorController.setMode(EditorMode.normal);
      await tester.pumpAndSettle();
      expect(editorController.mode, EditorMode.normal);
      expect(find.byKey(const Key('editor-body')), findsOneWidget);

      // The undo history is intact — undo returns to 'start', redo to 'start!'.
      final undone = editorController.undoCurrent();
      expect(undone, isNotNull);
      expect(undone!.text, 'start');
      expect(editorController.body, 'start');
      final redone = editorController.redoCurrent();
      expect(redone, isNotNull);
      expect(redone!.text, 'start!');
      expect(editorController.body, 'start!');
      await real(editorController.flush, tester);
    });

    testWidgets('undo on a note never traverses into another note\'s history', (tester) async {
      final a = await real(() => vaultController.createNote(title: 'A', body: 'a'), tester);
      final b = await real(() => vaultController.createNote(title: 'B', body: 'b'), tester);
      await real(() => editorController.open(a), tester);
      await pumpEditor(tester);
      await tester.pump(const Duration(milliseconds: 900));
      await tester.enterText(find.byKey(const Key('editor-body')), 'a-edit');
      await tester.pump();
      expect(editorController.currentHistory!.canUndo, isTrue);

      // Switch to B — B has a seeded baseline but no edits yet.
      await real(() => editorController.open(b), tester);
      await tester.pump();
      expect(editorController.currentHistory!.canUndo, isFalse);

      // Cycle B through modes (Preview → Markdown → Normal).
      editorController.setMode(EditorMode.preview);
      await tester.pumpAndSettle();
      editorController.setMode(EditorMode.markdown);
      await tester.pumpAndSettle();
      editorController.setMode(EditorMode.normal);
      await tester.pumpAndSettle();

      // Return to A — its history is still intact and undo is scoped to A.
      await real(() => editorController.open(a), tester);
      await tester.pumpAndSettle();
      final undone = editorController.undoCurrent();
      expect(undone, isNotNull);
      expect(undone!.text, 'a');
      expect(editorController.body, 'a');
      await real(editorController.flush, tester);
    });
  });

  group('preview scroll cache per note (spec story 51)', () {
    String longBody() => List.generate(200, (i) => 'paragraph number $i').join('\n\n');

    ScrollPosition previewPosition(WidgetTester tester) {
      return tester
          .state<ScrollableState>(
            find.descendant(of: find.byType(Scrollbar), matching: find.byType(Scrollable)).first,
          )
          .position;
    }

    testWidgets('preview scroll survives a Normal → Preview → Normal round-trip', (tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'Preview', body: longBody()),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      editorController.setMode(EditorMode.preview);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      final pos = previewPosition(tester);
      expect(pos.maxScrollExtent, greaterThan(0));

      const target = 32.0;
      pos.jumpTo(target);
      await tester.pump();
      expect(pos.pixels, closeTo(target, 0.5));

      editorController.setMode(EditorMode.normal);
      await tester.pumpAndSettle();
      editorController.setMode(EditorMode.preview);
      await tester.pumpAndSettle();

      expect(previewPosition(tester).pixels, closeTo(target, 1.0));
    });

    testWidgets('preview scroll cache is per-note, not shared', (tester) async {
      final a = await real(() => vaultController.createNote(title: 'A', body: longBody()), tester);
      final b = await real(() => vaultController.createNote(title: 'B', body: longBody()), tester);
      await real(() => editorController.open(a), tester);
      await pumpEditor(tester);

      editorController.setMode(EditorMode.preview);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      final posA = previewPosition(tester);
      expect(posA.maxScrollExtent, greaterThan(0));
      posA.jumpTo(64.0);
      await tester.pump();

      await real(() => editorController.open(b), tester);
      await tester.pumpAndSettle();
      editorController.setMode(EditorMode.preview);
      await tester.pumpAndSettle();
      expect(previewPosition(tester).pixels, closeTo(0, 1.0));
    });
  });

  group('edit scroll cache per note (spec story 52)', () {
    String longBody() => List.generate(200, (i) => 'paragraph number $i').join('\n\n');

    ScrollPosition editPosition(WidgetTester tester) {
      final finder = find.descendant(
        of: find.byKey(const Key('editor-body')),
        matching: find.byType(Scrollable),
      );
      expect(finder, findsOneWidget);
      return tester.state<ScrollableState>(finder).position;
    }

    testWidgets('edit caret survives a Normal → Preview → Normal round-trip', (tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'Edit', body: longBody()),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
      final bodyCtrl = field.controller!;
      final caretOffset = bodyCtrl.text.length ~/ 2;
      bodyCtrl.value = TextEditingValue(
        text: bodyCtrl.text,
        selection: TextSelection.collapsed(offset: caretOffset),
      );
      await tester.pump();

      editorController.setMode(EditorMode.preview);
      await tester.pumpAndSettle();
      editorController.setMode(EditorMode.normal);
      await tester.pumpAndSettle();

      expect(bodyCtrl.selection.start, caretOffset);
      expect(editPosition(tester).pixels, greaterThan(0));
    });

    testWidgets('edit caret cache is per-note, not shared', (tester) async {
      final a = await real(() => vaultController.createNote(title: 'A', body: longBody()), tester);
      final b = await real(() => vaultController.createNote(title: 'B', body: longBody()), tester);
      await real(() => editorController.open(a), tester);
      await pumpEditor(tester);

      final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
      field.controller!.selection = const TextSelection.collapsed(offset: 200);
      await tester.pump();

      await real(() => editorController.open(b), tester);
      await tester.pump();
      await tester.pumpAndSettle();

      final fieldB = tester.widget<TextField>(find.byKey(const Key('editor-body')));
      expect(fieldB.controller!.selection.start, 0);
    });

    testWidgets('edit caret is centered in viewport after a mode switch', (tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'Center', body: longBody()),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      final field = tester.widget<TextField>(find.byKey(const Key('editor-body')));
      final bodyCtrl = field.controller!;
      // Place caret mid-document.
      final caretOffset = bodyCtrl.text.length ~/ 2;
      bodyCtrl.value = TextEditingValue(
        text: bodyCtrl.text,
        selection: TextSelection.collapsed(offset: caretOffset),
      );
      await tester.pump();

      // Switch to preview and back — triggers showCaretOnScreen animation.
      editorController.setMode(EditorMode.preview);
      await tester.pumpAndSettle();
      editorController.setMode(EditorMode.normal);

      await tester.pumpAndSettle();

      // The caret offset should be preserved.
      expect(bodyCtrl.selection.start, caretOffset);

      final pos = editPosition(tester);
      final viewportHeight = pos.viewportDimension;
      // The scroll offset should not be at the top (caret is mid-document).
      expect(pos.pixels, greaterThan(0));

      final editable = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      final re = editable.renderEditable;
      final caretRect = re.getLocalRectForCaret(TextPosition(offset: caretOffset));
      final caretCenter = caretRect.top + caretRect.height / 2;
      expect((caretCenter - viewportHeight / 2).abs(), lessThan(viewportHeight / 2));
    });
  });

  group('GoToTopFab appears in preview (spec story 54)', () {
    String longBody() => List.generate(200, (i) => 'paragraph number $i').join('\n\n');

    testWidgets('FAB appears past threshold, tap returns to top', (tester) async {
      final note = await real(
        () => vaultController.createNote(title: 'Fab', body: longBody()),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);
      editorController.setMode(EditorMode.preview);
      await tester.pumpAndSettle();

      // Scroll past the 50px threshold via the shared _bodyScroll.
      final sc = tester
          .state<ScrollableState>(
            find.descendant(of: find.byType(Scrollbar), matching: find.byType(Scrollable)).first,
          )
          .position;
      sc.jumpTo(120.0);
      await tester.pump();

      // Pump enough frames for the fade-in animation to complete.
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      final fabFinder = find.byType(GoToTopFab);
      expect(fabFinder, findsOneWidget);

      // Tap the icon inside the FAB (a stable hit target).
      final iconFinder = find.descendant(
        of: fabFinder,
        matching: find.byIcon(Icons.arrow_upward_rounded),
      );
      expect(iconFinder, findsOneWidget);
      await tester.tap(iconFinder);
      // Pump enough frames for animateTo(0, 300ms) to finish.
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(sc.pixels, closeTo(0, 1.0));
    });

    testWidgets('FAB does not crash when the preview mounts with a cached scroll offset', (
      tester,
    ) async {
      // Reproduces the real-app cold start: open a note that already has a
      // cached preview offset, enter preview, the FAB must not read
      // scrollController.offset before the ScrollView has attached its
      // ScrollPosition.
      final note = await real(
        () => vaultController.createNote(title: 'FabCold', body: longBody()),
        tester,
      );
      await real(() => editorController.open(note), tester);
      await pumpEditor(tester);

      // Prime the preview cache by switching to preview, scrolling, and
      // switching away — then reopen the note from scratch so the
      // restore path runs on first preview mount.
      editorController.setMode(EditorMode.preview);
      await tester.pumpAndSettle();
      final pos = tester
          .state<ScrollableState>(
            find.descendant(of: find.byType(Scrollbar), matching: find.byType(Scrollable)).first,
          )
          .position;
      pos.jumpTo(200.0);
      await tester.pump();
      editorController.setMode(EditorMode.normal);
      await tester.pumpAndSettle();

      // Reopen the note in preview mode — the restore jump and the FAB
      // constructor both run in the same frame.
      await real(() => editorController.open(note), tester);
      editorController.setMode(EditorMode.preview);
      await tester.pumpAndSettle();

      // If the FAB had asserted on scrollController.offset before attach,
      // this would have thrown. Reaching this line means it built cleanly.
      expect(find.byType(GoToTopFab), findsOneWidget);
    });
  });

  group('Tab indent / Shift+Tab outdent (spec story 46)', () {
    Future<void> openNormal(
      WidgetTester tester, {
      String body = 'hello world',
      EditorMode mode = EditorMode.normal,
    }) async {
      final note = await real(() => vaultController.createNote(title: 'Tab', body: body), tester);
      await real(() => editorController.open(note), tester);
      if (mode != EditorMode.normal) editorController.setMode(mode);
      await pumpEditor(tester);
    }

    void setCaret(WidgetTester tester, int offset) {
      final state = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      state.widget.controller.selection = TextSelection.collapsed(offset: offset);
    }

    void selectRange(WidgetTester tester, int start, int end) {
      final state = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      state.widget.controller.selection = TextSelection(baseOffset: start, extentOffset: end);
    }

    Future<void> pressTab(WidgetTester tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }

    Future<void> pressShiftTab(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
    }

    FocusNode? bodyFocus(WidgetTester tester) {
      final state = tester.state<EditableTextState>(
        find.descendant(
          of: find.byKey(const Key('editor-body')),
          matching: find.byType(EditableText),
        ),
      );
      return state.widget.focusNode;
    }

    testWidgets('Tab indents a single line by four spaces', (tester) async {
      await openNormal(tester, body: 'hello world');
      setCaret(tester, 11);
      await tester.pump();
      final focusedBefore = bodyFocus(tester)?.hasFocus ?? false;
      await pressTab(tester);

      expect(editorController.body, '    hello world');
      expect(
        bodyFocus(tester)?.hasFocus ?? false,
        focusedBefore,
        reason: 'Tab should not steal focus from the body field',
      );
      await real(editorController.flush, tester);
    });

    testWidgets('Shift+Tab outdents a single line by four spaces', (tester) async {
      await openNormal(tester, body: '    hello world');
      setCaret(tester, 0);
      await tester.pump();
      final focusedBefore = bodyFocus(tester)?.hasFocus ?? false;
      await pressShiftTab(tester);

      expect(editorController.body, 'hello world');
      expect(
        bodyFocus(tester)?.hasFocus ?? false,
        focusedBefore,
        reason: 'Shift+Tab should not steal focus from the body field',
      );
      await real(editorController.flush, tester);
    });

    testWidgets('Tab indents every line of a multi-line selection', (tester) async {
      await openNormal(tester, body: 'first\nsecond\nthird');
      selectRange(tester, 0, 18);
      await tester.pump();
      await pressTab(tester);

      expect(editorController.body, '    first\n    second\n    third');
      await real(editorController.flush, tester);
    });

    testWidgets('Shift+Tab outdents every line of a multi-line selection', (tester) async {
      await openNormal(tester, body: '    first\n    second\n    third');
      selectRange(tester, 0, 24);
      await tester.pump();
      await pressShiftTab(tester);

      expect(editorController.body, 'first\nsecond\nthird');
      await real(editorController.flush, tester);
    });

    testWidgets('Shift+Tab on a line with no leading space is a no-op', (tester) async {
      await openNormal(tester, body: 'hello');
      setCaret(tester, 5);
      await tester.pump();
      await pressShiftTab(tester);

      expect(editorController.body, 'hello');
      await real(editorController.flush, tester);
    });

    testWidgets('Tab indents in Markdown mode too', (tester) async {
      await openNormal(tester, body: 'hello', mode: EditorMode.markdown);
      setCaret(tester, 5);
      await tester.pump();
      await pressTab(tester);

      expect(editorController.body, '    hello');
      await real(editorController.flush, tester);
    });
  });
}

/// Collects every TextSpan the body field paints (via its RenderEditable).
List<TextSpan> _bodySpans(WidgetTester tester) {
  final out = <TextSpan>[];
  void walk(InlineSpan span) {
    if (span is TextSpan) {
      out.add(span);
      span.children?.forEach(walk);
    }
  }

  final state = tester.state<EditableTextState>(
    find.descendant(of: find.byKey(const Key('editor-body')), matching: find.byType(EditableText)),
  );
  final root = state.renderEditable.text;
  if (root != null) walk(root);
  return out;
}

/// Current selection of the body field.
TextSelection? _bodySelection(WidgetTester tester) {
  final state = tester.state<EditableTextState>(
    find.descendant(of: find.byKey(const Key('editor-body')), matching: find.byType(EditableText)),
  );
  return state.widget.controller.selection;
}
