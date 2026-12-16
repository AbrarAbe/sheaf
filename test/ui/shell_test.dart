import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sheaf/data/settings_repository.dart';
import 'package:sheaf/data/vault_repository.dart';
import 'package:sheaf/logic/vault_controller.dart';
import 'package:sheaf/models/settings.dart';
import 'package:sheaf/ui/dialogs/new_note_dialog.dart';
import 'package:sheaf/ui/note_list/list_pane.dart';
import 'package:sheaf/ui/shell/drag_divider.dart';
import 'package:sheaf/ui/shell/pane_widths.dart';
import 'package:sheaf/ui/shell/shell.dart';
import 'package:sheaf/ui/shell/window_controls.dart';
import 'package:sheaf/ui/sidebar/sidebar.dart';

import '../helpers/spy_vault_controller.dart';
import '../helpers/test_vault.dart';

void main() {
  group('tierForWidth', () {
    test('matches layout doc breakpoints', () {
      expect(tierForWidth(360), WindowTier.stack);
      expect(tierForWidth(719), WindowTier.stack);
      expect(tierForWidth(720), WindowTier.full);
      expect(tierForWidth(1119), WindowTier.full);
      expect(tierForWidth(1120), WindowTier.expanded);
    });
  });

  group('PaneWidths', () {
    test('defaults match the design spec', () {
      final w = PaneWidths();
      expect(w.sidebar, 240);
      expect(w.list, 340);
      expect(w.isSidebarVisible(WindowTier.expanded), isTrue);
      expect(w.isSidebarVisible(WindowTier.full), isFalse);
      expect(w.isSidebarVisible(WindowTier.stack), isFalse);
    });

    test('per-tier visibility toggles independently and fires callback', () {
      final w = PaneWidths();
      final seen = <(WindowTier, bool)>[];
      w.onVisibilityChanged = (tier, visible) => seen.add((tier, visible));

      w.toggleSidebarFor(WindowTier.full);
      expect(w.isSidebarVisible(WindowTier.full), isTrue);
      expect(seen.single, (WindowTier.full, true));

      w.toggleSidebarFor(WindowTier.expanded); // hide expanded; full untouched
      expect(w.isSidebarVisible(WindowTier.expanded), isFalse);
      expect(w.isSidebarVisible(WindowTier.full), isTrue);
      expect(seen.length, 2);
    });

    test('restoreVisibility seeds without firing callbacks', () {
      final w = PaneWidths();
      var fired = false;
      w.onVisibilityChanged = (_, _) => fired = true;
      w.restoreVisibility(expanded: false, full: true, stack: true);
      expect(fired, isFalse);
      expect(w.isSidebarVisible(WindowTier.expanded), isFalse);
      expect(w.isSidebarVisible(WindowTier.full), isTrue);
    });

    test('clamps drags to documented ranges', () {
      final w = PaneWidths()
        ..sidebar = 100
        ..list = 999;
      expect(w.sidebar, 200); // min 200
      expect(w.list, 420); // max 420
      w.sidebar = 500;
      expect(w.sidebar, 320); // max 320
      w.list = 100;
      expect(w.list, 300); // min 300
    });
  });

  group('shell widget', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('sheaf_shell_test');
    });

    tearDown(() async => tempDir.delete(recursive: true));

    Future<void> pumpShell(
      WidgetTester tester, {
      required double width,
      required double height,
      PaneWidths? paneWidths,
      VaultController? controller,
      bool showWindowControls = true,
      WindowControls? windowControls,
      TextDirection textDirection = TextDirection.ltr,
    }) async {
      if (!showWindowControls) {
        // Real disk IO must leave the FakeAsync zone (test-harness rule).
        await tester.runAsync(
          () =>
              File('${tempDir.path}/settings.json')
                  .writeAsString(jsonEncode({'showWindowControls': false})),
        );
      }
      final ctrl =
          controller ??
          VaultController(
            settings: SettingsRepository(file: File('${tempDir.path}/settings.json')),
            vaultFactory: (path) => VaultRepository(root: Directory(path)),
          );
      await tester.runAsync(ctrl.initialize);
      addTearDown(ctrl.dispose);

      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: Size(width, height)),
            child: Directionality(
              textDirection: textDirection,
              child: Shell(
                controller: ctrl,
                paneWidths: paneWidths ?? PaneWidths(),
                windowControls: windowControls,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('expanded shows sidebar + list + editor', (tester) async {
      await pumpShell(tester, width: 1280, height: 800);

      expect(find.byType(Sidebar), findsOneWidget);
      expect(find.byKey(const Key('pane-list')), findsOneWidget);
      expect(find.byKey(const Key('pane-editor')), findsOneWidget);
    });

    testWidgets('keeps sidebar, list, and editor left-to-right under ambient RTL', (tester) async {
      await pumpShell(tester, width: 1280, height: 800, textDirection: TextDirection.rtl);

      final sidebarLeft = tester.getTopLeft(find.byType(Sidebar)).dx;
      final listLeft = tester.getTopLeft(find.byKey(const Key('pane-list'))).dx;
      final editorLeft = tester.getTopLeft(find.byKey(const Key('pane-editor'))).dx;

      expect(sidebarLeft, lessThan(listLeft));
      expect(listLeft, lessThan(editorLeft));
    });

    testWidgets('keeps narrow-tier panes and drawer inside the app viewport', (tester) async {
      const viewportWidth = 600.0;
      await pumpShell(tester, width: viewportWidth, height: 700);

      final listRect = tester.getRect(find.byKey(const Key('pane-list')));
      expect(listRect.left, greaterThanOrEqualTo(0));
      expect(listRect.right, lessThanOrEqualTo(viewportWidth));

      await tester.tap(find.byKey(const Key('sidebar-toggle')));
      await tester.pump();

      final sidebarRect = tester.getRect(find.byType(Sidebar));
      expect(sidebarRect.left, 0);
      expect(sidebarRect.right, lessThanOrEqualTo(viewportWidth));
    });

    testWidgets('stack drawer is opaque and blocks input to the list underneath', (tester) async {
      await pumpShell(tester, width: 600, height: 700);

      await tester.tap(find.byKey(const Key('sidebar-toggle')));
      await tester.pump();

      final surface = tester.widget<ColoredBox>(find.byKey(const Key('stack-sidebar-surface')));
      final theme = Theme.of(tester.element(find.byKey(const Key('stack-sidebar-surface'))));
      expect(surface.color, theme.colorScheme.surface);
      expect(surface.color.a, 1);

      final listRenderObject = tester.renderObject(find.byType(ListPane));
      final hitTargets = tester
          .hitTestOnBinding(const Offset(310, 200))
          .path
          .map((entry) => entry.target);
      expect(hitTargets, isNot(contains(listRenderObject)));
    });

    testWidgets('full tier hides the sidebar by default; toggle reveals it', (tester) async {
      final controller = VaultController(
        settings: SettingsRepository(file: File('${tempDir.path}/settings.json')),
        vaultFactory: (path) => VaultRepository(root: Directory(path)),
      );
      await tester.runAsync(controller.initialize);
      await pumpShell(tester, width: 900, height: 700, controller: controller);

      expect(find.byType(Sidebar), findsNothing);
      expect(find.byKey(const Key('sidebar-toggle')), findsOneWidget);

      await tester.tap(find.byKey(const Key('sidebar-toggle')));
      await tester.pump();
      expect(find.byType(Sidebar), findsOneWidget);
      expect(controller.settings.sidebarFull, isTrue, reason: 'visibility persists');
    });

    testWidgets('stack tier opens the sidebar as an overlay drawer', (tester) async {
      final controller = VaultController(
        settings: SettingsRepository(file: File('${tempDir.path}/settings.json')),
        vaultFactory: (path) => VaultRepository(root: Directory(path)),
      );
      await tester.runAsync(controller.initialize);
      await pumpShell(tester, width: 600, height: 700, controller: controller);

      expect(find.byType(Sidebar), findsNothing);
      expect(find.byKey(const Key('pane-list')), findsOneWidget);

      await tester.tap(find.byKey(const Key('sidebar-toggle')));
      await tester.pump();
      expect(find.byType(Sidebar), findsOneWidget);
      expect(controller.settings.sidebarStack, isTrue);

      // Tapping the scrim (right of the 320dp drawer) closes it.
      await tester.tapAt(const Offset(500, 350));
      await tester.pump();
      expect(find.byType(Sidebar), findsNothing);
    });

    testWidgets('collapse toggle fully hides and restores the sidebar', (tester) async {
      final widths = PaneWidths();
      await pumpShell(tester, width: 1280, height: 800, paneWidths: widths);

      expect(find.byType(Sidebar), findsOneWidget);

      widths.toggleSidebarFor(WindowTier.expanded);
      await tester.pump();
      expect(find.byType(Sidebar), findsNothing);
      expect(find.byKey(const Key('rail')), findsNothing, reason: 'rail is retired');

      widths.toggleSidebarFor(WindowTier.expanded);
      await tester.pump();
      expect(find.byType(Sidebar), findsOneWidget);
    });

    testWidgets('regular drag divider keeps a 12 dp hit target; end divider is a lighter 6 dp', (
      tester,
    ) async {
      await pumpShell(tester, width: 1280, height: 800);

      final dividers = find.byType(DragDivider);
      expect(dividers, findsNWidgets(2));

      // The regular (left) divider carries the full 12 dp grab strip; the end
      // divider is deliberately narrower (6 dp) as a lighter pane boundary.
      for (final element in dividers.evaluate()) {
        final widget = element.widget as DragDivider;
        final box = element.renderObject! as RenderBox;
        if (widget.isEnd == true) {
          expect(box.size.width, 6, reason: 'end divider should stay the lighter 6 dp target');
        } else {
          expect(box.size.width, greaterThanOrEqualTo(12), reason: 'divider hit target too narrow');
        }
      }
    });

    testWidgets('selecting a note in the list opens it in the editor', (tester) async {
      final controller = (await tester.runAsync(
        () => TestVault.seeded(
          tempDir,
          seed: (vault) async {
            await vault.createNote(title: 'Wire me', body: 'body text');
          },
        ),
      ))!;
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(home: Shell(controller: controller)));
      await tester.pump();

      await tester.tap(find.text('Wire me'));
      await tester.pump();

      expect(find.widgetWithText(TextField, 'Wire me'), findsOneWidget);
    });

    testWidgets('New note button creates and opens a note', (tester) async {
      final controller = (await tester.runAsync(
        () => TestVault.seeded(tempDir, seed: (vault) async {}),
      ))!;
      addTearDown(controller.dispose);

      // Create through real I/O up front; the factory below just hands it
      // back so the widget flow stays zone-safe.
      final created = (await tester.runAsync(() => controller.createNote(title: 'Untitled')))!;
      var calls = 0;

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Shell(
            controller: controller,
            onCreateNote: () async {
              calls++;
              return created;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('New note'));
      await tester.pump();

      expect(calls, 1);
      expect(controller.selectedNotePath, 'Untitled.md');
      expect(find.widgetWithText(TextField, 'Untitled'), findsOneWidget);
    });

    testWidgets('modal path feeds request to createNote', (tester) async {
      final controller = SpyVaultController('${tempDir.path}/settings.json');
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Shell(
            controller: controller,
            showNewNoteDialog: (ctx, c) async =>
                const NewNoteRequest(title: 'Custom', relFolder: 'foo'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('New note'));
      await tester.pump();

      expect(controller.createdNoteCalls.length, 1);
      expect(controller.createdNoteCalls.single.title, 'Custom');
      expect(controller.createdNoteCalls.single.folder, 'foo');
      expect(controller.selectedNotePath, 'foo/Custom.md');
    });

    testWidgets('modal cancel leaves vault untouched', (tester) async {
      final controller = SpyVaultController('${tempDir.path}/settings.json');
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Shell(controller: controller, showNewNoteDialog: (ctx, c) async => null),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('New note'));
      await tester.pump();

      expect(controller.createdNoteCalls, isEmpty);
      expect(controller.selectedNotePath, isNull);
    });

    testWidgets('system picker saves with typed name in scoped folder', (tester) async {
      for (final scenario in [1, 2, 3, 4, 5]) {
        final controller = SpyVaultController('${tempDir.path}/settings.json');
        controller.newNotePicker = NewNotePicker.system;
        controller.vaultPath = scenario == 3 ? '' : '/old/vault';
        addTearDown(controller.dispose);

        String? lastInitialDirectory;
        String? lastDialogTitle;
        String? lastFileName;
        Future<String?> picker({
          String? initialDirectory,
          String? dialogTitle,
          String? fileName,
        }) async {
          lastInitialDirectory = initialDirectory;
          lastDialogTitle = dialogTitle;
          lastFileName = fileName;
          switch (scenario) {
            case 1:
              return '/old/vault/sub/My Note.md';
            case 2:
              return '/elsewhere/outside/note.md';
            case 3:
              return '/anywhere/note.md';
            case 4:
              return '/old/vault/..hidden/Note.md';
            case 5:
              return '/old/vault/a/b/Deep.md';
            default:
              return null;
          }
        }

        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            home: Shell(controller: controller, pickNotePath: picker),
          ),
        );
        await tester.pumpAndSettle();

        // Scenario 5 scopes the sidebar to a nested folder; the Save dialog
        // must open there rather than at the vault root.
        if (scenario == 5) controller.selectedFolder = 'a/b';

        await tester.tap(find.text('New note'));
        await tester.pump();

        // The Save dialog is titled for the action, carries the default note
        // name, and opens in the sidebar-scoped folder — the vault root when
        // unscoped, and no initial directory when no vault is open.
        expect(lastDialogTitle, 'Create new note');
        expect(lastFileName, 'Untitled.md');
        expect(
          lastInitialDirectory,
          scenario == 3
              ? null
              : scenario == 5
              ? '/old/vault/a/b'
              : '/old/vault',
        );

        switch (scenario) {
          case 1:
            expect(controller.createdNoteCalls.length, 1);
            expect(controller.createdNoteCalls.single.title, 'My Note');
            expect(controller.createdNoteCalls.single.folder, 'sub');
          case 4:
            // `..hidden` is a real folder name inside the vault, not a
            // parent-directory escape; it must stay creatable.
            expect(controller.createdNoteCalls.length, 1);
            expect(controller.createdNoteCalls.single.title, 'Note');
            expect(controller.createdNoteCalls.single.folder, '..hidden');
          case 5:
            expect(controller.createdNoteCalls.length, 1);
            expect(controller.createdNoteCalls.single.title, 'Deep');
            expect(controller.createdNoteCalls.single.folder, 'a/b');
          default:
            expect(controller.createdNoteCalls, isEmpty);
        }
      }
    });

    testWidgets('header controls stay vertically centered in the bar', (tester) async {
      await pumpShell(tester, width: 1280, height: 800);

      // Bar is 48 tall; a centered 34px button sits at y≈24. A loose Stack
      // fit used to pin the row to the top (round 6 bug).
      final rect = tester.getRect(find.byKey(const Key('sidebar-toggle')));
      expect((rect.center.dy - 24).abs(), lessThan(1.0));
    });

    testWidgets('hiding dots keeps the search pill anchored', (tester) async {
      final centers = <double>[];

      for (final shown in [true, false]) {
        await pumpShell(tester, width: 1280, height: 800, showWindowControls: shown);
        centers.add(tester.getRect(find.byKey(const Key('palette-pill'))).center.dx);
      }

      // The pill is layer-centered, so toggling the setting cannot move it.
      expect((centers[0] - centers[1]).abs(), lessThan(0.5));
    });

    testWidgets('hiding dots slides the chrome buttons flush right', (tester) async {
      final rights = <double>[];

      for (final shown in [true, false]) {
        await pumpShell(tester, width: 1280, height: 800, showWindowControls: shown);
        rights.add(tester.getRect(find.byKey(const Key('theme-toggle'))).right);
      }

      // With the dots gone, theme/focus slide right toward the edge.
      expect(rights[1], greaterThan(rights[0]));
    });

    testWidgets('traffic-light dots drive the injected window seam (F15)', (tester) async {
      final controls = RecordingControls();
      await pumpShell(tester, width: 1280, height: 800, windowControls: controls);

      await tester.tap(find.byKey(const Key('win-minimize')));
      await tester.tap(find.byKey(const Key('win-maximize')));
      await tester.tap(find.byKey(const Key('win-close')));
      await tester.pump();

      expect(controls.calls, ['minimize', 'maximize', 'close']);
    });

    testWidgets('window dots hide when the setting disables them (F15)', (tester) async {
      await pumpShell(tester, width: 1280, height: 800, showWindowControls: false);

      expect(find.byKey(const Key('win-minimize')), findsNothing);
      expect(find.byKey(const Key('win-maximize')), findsNothing);
      expect(find.byKey(const Key('win-close')), findsNothing);
    });
    testWidgets('externally deleted open note clears the editor without recreating (Task 3)', (
      tester,
    ) async {
      final controller = (await tester.runAsync(
        () => TestVault.seeded(
          tempDir,
          seed: (vault) async {
            await vault.createNote(title: 'Doomed', body: 'original body');
          },
        ),
      ))!;
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(home: Shell(controller: controller)));
      await tester.pump();

      // Open the note so it is selected and shown in the editor.
      await tester.tap(find.text('Doomed'));
      await tester.pump();
      expect(find.widgetWithText(TextField, 'Doomed'), findsOneWidget);

      // Dirty the body so a pending autosave would otherwise recreate the file.
      await tester.enterText(find.byKey(const Key('editor-body')), 'edited body');
      await tester.pump();

      // Delete the file externally, then rescan the vault.
      await tester.runAsync(() async {
        File('${tempDir.path}/vault/Doomed.md').deleteSync();
        await controller.refresh();
      });
      await tester.pump();
      await tester.pump();

      // The stale selection is cleared and the editor is closed.
      expect(controller.selectedNote, isNull);
      expect(find.widgetWithText(TextField, 'Doomed'), findsNothing);
      expect(find.byKey(const Key('editor-body')), findsNothing);

      // The deleted file was NOT recreated by autosave/close.
      expect(File('${tempDir.path}/vault/Doomed.md').existsSync(), isFalse);
    });

    testWidgets('deleting the containing directory clears the editor (Task 3)', (tester) async {
      final controller = (await tester.runAsync(
        () => TestVault.seeded(
          tempDir,
          seed: (vault) async {
            await vault.createFolder('proj');
            await vault.createNote(title: 'Deep', body: 'deep body', folder: 'proj');
          },
        ),
      ))!;
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(home: Shell(controller: controller)));
      await tester.pump();

      // Open the note inside the directory.
      await tester.tap(find.text('Deep'));
      await tester.pump();
      expect(find.widgetWithText(TextField, 'Deep'), findsOneWidget);

      // Dirty the body so a pending autosave would otherwise recreate the file.
      await tester.enterText(find.byKey(const Key('editor-body')), 'edited body');
      await tester.pump();

      // Delete the containing directory recursively, then rescan.
      await tester.runAsync(() async {
        Directory('${tempDir.path}/vault/proj').deleteSync(recursive: true);
        await controller.refresh();
      });
      await tester.pump();
      await tester.pump();

      // The stale selection is cleared and the editor is closed.
      expect(controller.selectedNote, isNull);
      expect(find.widgetWithText(TextField, 'Deep'), findsNothing);
      expect(find.byKey(const Key('editor-body')), findsNothing);

      // The deleted file stays deleted.
      expect(File('${tempDir.path}/vault/proj/Deep.md').existsSync(), isFalse);
    });
  });
}

/// Records chrome calls instead of touching the real window manager.
class RecordingControls implements WindowControls {
  final calls = <String>[];

  @override
  Future<void> minimize() async => calls.add('minimize');

  @override
  Future<void> toggleMaximize() async => calls.add('maximize');

  @override
  Future<void> close() async => calls.add('close');
}
