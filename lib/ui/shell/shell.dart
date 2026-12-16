import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart';

import '../../logic/editor_controller.dart';
import '../../logic/matugen_theme_service.dart';
import '../../logic/vault_controller.dart';
import '../../logic/zoom.dart';
import '../../models/note.dart';
import '../../models/settings.dart';
import '../common/corner_toast.dart';
import '../common/widgets/loading_overlay.dart';
import '../dialogs/confirm_delete.dart';
import '../dialogs/new_note_dialog.dart' as new_note_dialog;
import '../dialogs/settings_dialog.dart';
import '../dialogs/welcome_screen.dart';
import '../editor/editor_pane.dart';
import '../note_list/list_pane.dart';
import '../sidebar/sidebar.dart';
import '../sidebar/trash_view.dart';
import 'command_palette.dart';
import 'drag_divider.dart';
import 'pane_widths.dart';
import 'shortcuts.dart';
import 'widgets/header_bar.dart';
import 'widgets/stack_shell.dart';
import 'window_controls.dart';

/// The desktop shell: sidebar | note list | editor, folding through the three
/// window tiers of layout-and-space.md. Owns the editor controller and keeps
/// it in sync with the selected note.
class Shell extends StatefulWidget {
  Shell({
    super.key,
    required this.controller,
    PaneWidths? paneWidths,
    this.onCreateNote,
    Future<new_note_dialog.NewNoteRequest?> Function(BuildContext, VaultController)?
    showNewNoteDialog,
    Future<String?> Function({String? initialDirectory, String? dialogTitle, String? fileName})?
    pickNotePath,
    Future<bool> Function()? isOsFullscreen,
    Future<void> Function(bool full)? setOsFullscreen,
    this._windowControls,
    this.matugenTheme,
  }) : paneWidths = paneWidths ?? _default,
       showNewNoteDialog = showNewNoteDialog ?? new_note_dialog.showNewNoteDialog,
       pickNotePath = pickNotePath ?? WelcomeScreen.defaultPickNotePath,
       isOsFullscreen = isOsFullscreen ?? windowManager.isFullScreen,
       setOsFullscreen = setOsFullscreen ?? windowManager.setFullScreen;

  final VaultController controller;
  final PaneWidths paneWidths;

  /// Injectable note factory for tests; defaults to creating 'Untitled'
  /// in the selected folder.
  final Future<Note?> Function()? onCreateNote;

  /// Path → modal seam (Task C). Defaults to the real dialog.
  final Future<new_note_dialog.NewNoteRequest?> Function(BuildContext, VaultController)
  showNewNoteDialog;

  /// OS "save" seam for the new-note system picker (Task C). Defaults to the
  /// real Save dialog, which returns the chosen absolute path (already without
  /// the portal's empty stub file) or null on cancel. Pass an [initialDirectory]
  /// to open the dialog there, a [dialogTitle] for its heading, and a
  /// [fileName] for the default name field value.
  final Future<String?> Function({String? initialDirectory, String? dialogTitle, String? fileName})
  pickNotePath;

  /// OS-fullscreen seam (task 12). Defaults drive the real window via
  /// window_manager; tests inject fakes to stay off the platform channel.
  final Future<bool> Function() isOsFullscreen;
  final Future<void> Function(bool full) setOsFullscreen;

  /// Native-chrome seam for the traffic-light dots (feedback F15).
  /// Defaults to the real window manager; tests inject a recorder.
  final WindowControls? _windowControls;

  /// Optional live Matugen palette source used by the Appearance settings.
  final MatugenThemeService? matugenTheme;

  static final PaneWidths _default = PaneWidths();

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  EditorController? _editor;
  String? _syncedPath;
  bool _focusMode = false;
  late final FocusNode _shellFocus;

  void _toggleFocusMode() => setState(() => _focusMode = !_focusMode);

  Future<void> _toggleOsFullscreen() async {
    final current = await widget.isOsFullscreen();
    await widget.setOsFullscreen(!current);
  }

  @override
  void initState() {
    super.initState();
    _shellFocus = FocusNode(debugLabel: 'shell');
    widget.controller.addListener(_syncSelection);
    _bindWidths(widget.paneWidths);
    _ensureEditor();
    widget.controller.addListener(_syncEditorModes);
    _syncEditorModes();
  }

  void _bindWidths(PaneWidths widths) {
    widths.onVisibilityChanged = (tier, visible) {
      widget.controller.setSidebarVisibility(tier, visible);
    };
    final settings = widget.controller.settings;
    widths.restoreVisibility(
      expanded: settings.sidebarExpanded,
      full: settings.sidebarFull,
      stack: settings.sidebarStack,
    );
  }

  void _ensureEditor() {
    if (_editor == null && widget.controller.hasVault) {
      final settings = widget.controller.settings;
      _editor = EditorController(
        vault: widget.controller.repository,
        initialMode: settings.editorMode,
        onModeChanged: widget.controller.setEditorMode,
        normalModeEnabled: settings.normalModeEnabled,
        markdownModeEnabled: settings.markdownModeEnabled,
      );
    }
  }

  /// Pushes the persisted mode-enablement toggles into the live editor so a
  /// settings change takes effect without a restart (v0.3.9 task 4).
  void _syncEditorModes() {
    final settings = widget.controller.settings;
    _editor?.setEnabledModes(
      normal: settings.normalModeEnabled,
      markdown: settings.markdownModeEnabled,
    );
  }

  @override
  void didUpdateWidget(Shell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      widget.controller.removeListener(_syncSelection);
      widget.controller.removeListener(_syncEditorModes);
      widget.controller.addListener(_syncSelection);
      widget.controller.addListener(_syncEditorModes);
      _editor?.dispose();
      _editor = null;
      _syncedPath = null;
      _ensureEditor();
      _syncSelection();
      _syncEditorModes();
      _bindWidths(widget.paneWidths);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncSelection);
    widget.controller.removeListener(_syncEditorModes);
    _editor?.dispose();
    _shellFocus.dispose();
    super.dispose();
  }

  void _syncSelection() {
    _ensureEditor();
    final editor = _editor;
    if (editor == null) return;

    final oldPath = _syncedPath;
    final note = widget.controller.selectedNote;
    if (note?.path == oldPath) return;
    _syncedPath = note?.path;

    // The note object is already parsed in memory — no disk round-trip,
    // so opening stays safe in any synchronous context.
    if (note == null) {
      // When the previously open note (or its containing directory) was
      // deleted externally, a normal [close] would autosave the in-memory
      // body and recreate the deleted file. Close without flushing instead
      // so the file stays deleted (Task 3).
      final deleted = oldPath != null && !widget.controller.fileOf(oldPath).existsSync();
      if (deleted) {
        editor.closeWithoutFlush();
      } else {
        editor.close();
      }
    } else {
      editor.open(note);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final widths = widget.paneWidths;

    return Scaffold(
      body: ListenableBuilder(
        listenable: widths,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) {
            final tier = tierForWidth(constraints.maxWidth);
            final sidebarVisible = widths.isSidebarVisible(tier);
            // Built per layout pass so Ctrl+\ toggles the CURRENT tier's
            // visibility without a separate intent parameter.
            final actions = sheafActions(
              onCreateNote: _createNote,
              onToggleSidebar: () => widths.toggleSidebarFor(tier),
              onCycleTheme: () => controller.cycleTheme(),
              onDeleteSelectedNote: () {
                // Del keeps its text-editing meaning while an editor holds
                // focus (feedback F7): re-dispatch the native character-delete
                // so the shell binding doesn't swallow it.
                if (_focusInsideEditable()) {
                  final editCtx = FocusManager.instance.primaryFocus?.context;
                  if (editCtx != null && editCtx.mounted) {
                    Actions.invoke(editCtx, const DeleteCharacterIntent(forward: true));
                  }
                  return;
                }
                _trashNote(context);
              },
              onZoomIn: () =>
                  controller.setZoom(stepZoom(controller.settings.zoomFactor, up: true)),
              onZoomOut: () =>
                  controller.setZoom(stepZoom(controller.settings.zoomFactor, up: false)),
              onZoomReset: () => controller.setZoom(1.0),
              onCycleEditorMode: () => _editor?.cycleMode(),
              onCycleNote: _cycleNote,
              onToggleFocusMode: _toggleFocusMode,
              onToggleFullscreen: () => _toggleOsFullscreen(),
              onOpenPalette: () => showCommandPalette(context, controller),
            );

            Widget paneArea = _focusMode
                ? _editorPane(key: const Key('pane-editor'), focusMode: true)
                : switch (tier) {
                    WindowTier.expanded || WindowTier.full => Row(
                      textDirection: TextDirection.ltr,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (sidebarVisible) ...[
                          Sidebar(
                            controller: controller,
                            width: widths.sidebar,
                            onTrashTapped: () => showTrashDialog(context, controller),
                            onSettingsTapped: () => showSettingsDialog(
                              context,
                              controller,
                              matugenTheme: widget.matugenTheme,
                            ),
                            onCreateNote: _createNote,
                          ),
                          DragDivider(onDrag: (dx) => widths.sidebar += dx),
                        ],
                        Expanded(child: _listAndEditor(controller, widths)),
                      ],
                    ),
                    WindowTier.stack => StackShell(
                      controller: controller,
                      editor: _editor,
                      onCreateNote: _createNote,
                    ),
                  };

            Widget content = Column(
              children: [
                HeaderBar(
                  controller: controller,
                  tier: tier,
                  sidebarVisible: sidebarVisible && !_focusMode,
                  focusMode: _focusMode,
                  onToggleSidebar: () => widths.toggleSidebarFor(tier),
                  onToggleFocusMode: _toggleFocusMode,
                  windowControls: widget._windowControls ?? const WindowManagerControls(),
                  showWindowControls: controller.settings.showWindowControls,
                  onOpenPalette: () => showCommandPalette(context, controller),
                ),
                Expanded(child: paneArea),
              ],
            );

            if (tier == WindowTier.stack && sidebarVisible && !_focusMode) {
              content = Stack(
                children: [
                  content,
                  Positioned.fill(
                    child: Row(
                      textDirection: TextDirection.ltr,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ColoredBox(
                          key: const Key('stack-sidebar-surface'),
                          color: Theme.of(context).colorScheme.surface,
                          child: Sidebar(
                            controller: controller,
                            width: (constraints.maxWidth * 0.82).clamp(
                              PaneWidths.sidebarMin,
                              PaneWidths.sidebarMax,
                            ),
                            onTrashTapped: () => showTrashDialog(context, controller),
                            onSettingsTapped: () => showSettingsDialog(
                              context,
                              controller,
                              matugenTheme: widget.matugenTheme,
                            ),
                            onCreateNote: _createNote,
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => widths.setSidebarVisible(WindowTier.stack, false),
                            child: ColoredBox(color: Colors.black.withValues(alpha: 0.38)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }

            return ListenableBuilder(
              listenable: controller,
              builder: (context, _) => Shortcuts(
                shortcuts: sheafShortcuts(controller.settings),
                child: Actions(
                  actions: actions,
                  child: FocusScope(
                    autofocus: true,
                    child: Focus(focusNode: _shellFocus, autofocus: true, child: content),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Shared by Ctrl+N and the list pane's New-note affordance.
  Future<Note?> _createNote() async {
    final custom = widget.onCreateNote;
    final controller = widget.controller;
    if (custom != null) {
      final note = await custom();
      if (note != null) controller.selectNote(note);
      return note;
    }

    final picker = controller.settings.newNotePicker;
    new_note_dialog.NewNoteRequest? request;
    if (picker == NewNotePicker.system) {
      // Open the OS Save dialog in the sidebar-scoped folder (vault root when
      // the all-notes view is active) so the user types the note title in the
      // dialog's name field, and give it a title that matches the action.
      final vault = controller.vaultPath;
      final scope = controller.selectedFolder;
      final startDir = vault.isEmpty
          ? null
          : (scope == null || scope.isEmpty ? vault : p.join(vault, scope));
      final picked = await widget.pickNotePath(
        initialDirectory: startDir,
        dialogTitle: 'Create new note',
        fileName: 'Untitled.md',
      );
      if (picked == null) return null;
      if (controller.vaultPath.isEmpty) return null;
      final rel = p.relative(picked, from: controller.vaultPath);
      if (p.isAbsolute(rel) || rel == '..' || rel.startsWith('../')) {
        return null;
      }
      final dir = p.dirname(rel);
      final rawTitle = p.basenameWithoutExtension(rel);
      request = new_note_dialog.NewNoteRequest(
        title: rawTitle.isEmpty ? 'Untitled' : rawTitle,
        relFolder: dir == '.' ? '' : dir,
      );
      if (!mounted) return null;
    } else {
      final dlg = await widget.showNewNoteDialog(context, controller);
      if (!mounted) return null;
      request = dlg;
    }

    if (request == null) return null;
    if (!mounted) return null;
    // Wrap only the disk-write so the wait cursor/busy spinner appears during
    // the create itself, not while the (interactive) picker/dialog is up.
    final note = await showLoadingOverlay(
      context,
      controller.createNote(title: request.title, folder: request.relFolder),
    );
    if (!mounted) return null;
    controller.selectNote(note);
    return note;
  }

  /// True when the primary focus sits inside any text field.
  bool _focusInsideEditable() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null || !ctx.mounted) return false;
    var inside = false;
    ctx.visitAncestorElements((element) {
      if (element.widget is EditableText) {
        inside = true;
        return false;
      }
      return true;
    });
    return inside;
  }

  /// Moves the selection through the visible list order, wrapping at the
  /// ends (story 11). With nothing selected, forward picks the first and
  /// backward picks the last note.
  void _cycleNote(bool forward) {
    final controller = widget.controller;
    final visible = controller.visibleNotes.toList(growable: false);
    if (visible.isEmpty) return;

    final current = controller.selectedNote;
    final index = current == null ? -1 : visible.indexWhere((n) => n.path == current.path);
    final step = forward ? 1 : -1;
    // +visible.length keeps negative indexes (nothing selected) in range.
    final next = visible[(index + step + visible.length) % visible.length];
    controller.selectNote(next);
  }

  /// Deletes the selected note after confirming, then offers an undo toast.
  Future<void> _trashNote(BuildContext context) async {
    final controller = widget.controller;
    final note = controller.selectedNote;
    if (note == null) return;

    final confirmed = await showConfirmDeleteDialog(
      context,
      title: 'Move to trash?',
      message: 'Are you sure you want to move "${note.title}" to trash?',
      confirmLabel: 'Move to trash',
    );
    if (!confirmed || !context.mounted) return;

    await showLoadingOverlay(context, controller.trashNote(note.path));
    final entries = await controller.trash();
    if (!context.mounted || entries.isEmpty) return;
    // The entry we just created is the last one in the list.
    final entry = entries.last;
    CornerToast.show(
      context,
      message: 'Trashed "${note.title}"',
      actionLabel: 'Undo',
      icon: Icons.delete_outline_rounded,
      onAction: () => controller.restoreFromTrash(entry.trashedName),
    );
  }

  /// File-manager Move: flushes the editor's current note (if it is the one
  /// being moved) BEFORE the repository move, then moves and re-syncs the
  /// selection to the new path. Flushing first is critical — otherwise a
  /// pending autosave would write to the old path after the move and
  /// recreate the original file.
  Future<void> _moveNote(String relPath, String destFolder) async {
    final editor = _editor;
    final note = widget.controller.selectedNote;
    if (editor != null && note != null && note.path == relPath) {
      await editor.flush();
    }
    await widget.controller.moveNote(relPath, destFolder);
  }

  /// Settings-derived type controls handed down to the editor (story 16).
  Widget _editorPane({Key? key, bool focusMode = false}) {
    final s = widget.controller.settings;
    return EditorPane(
      key: key,
      controller: _editor,
      baseFontSize: s.editorFontSize,
      focusMode: focusMode,
      settings: s,
      vaultController: widget.controller,
    );
  }

  Widget _listAndEditor(VaultController controller, PaneWidths widths) {
    return Row(
      textDirection: TextDirection.ltr,
      children: [
        SizedBox(
          key: const Key('pane-list'),
          width: widths.list,
          child: ListPane(controller: controller, onCreateNote: _createNote, onMoveNote: _moveNote),
        ),
        DragDivider(onDrag: (dx) => widths.list += dx, isEnd: true),
        Expanded(key: const Key('pane-editor'), child: _editorPane()),
      ],
    );
  }
}
