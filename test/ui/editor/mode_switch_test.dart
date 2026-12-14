import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sheaf/models/settings.dart';
import 'package:sheaf/ui/editor/widgets/mode_switch.dart';

void main() {
  Future<void> pumpSwitch(
    WidgetTester tester, {
    required EditorMode mode,
    bool normalEnabled = true,
    bool markdownEnabled = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ModeSwitch(
            mode: mode,
            normalEnabled: normalEnabled,
            markdownEnabled: markdownEnabled,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('defaults render all three segments', (tester) async {
    await pumpSwitch(tester, mode: EditorMode.normal);
    expect(find.byKey(const Key('mode-normal')), findsOneWidget);
    expect(find.byKey(const Key('mode-markdown')), findsOneWidget);
    expect(find.byKey(const Key('mode-preview')), findsOneWidget);
  });

  testWidgets('disabled normal hides the Normal segment', (tester) async {
    await pumpSwitch(tester, mode: EditorMode.markdown, normalEnabled: false);
    expect(find.byKey(const Key('mode-normal')), findsNothing);
    expect(find.byKey(const Key('mode-markdown')), findsOneWidget);
    expect(find.byKey(const Key('mode-preview')), findsOneWidget);
  });

  testWidgets('disabled markdown hides the Markdown segment', (tester) async {
    await pumpSwitch(tester, mode: EditorMode.normal, markdownEnabled: false);
    expect(find.byKey(const Key('mode-normal')), findsOneWidget);
    expect(find.byKey(const Key('mode-markdown')), findsNothing);
    expect(find.byKey(const Key('mode-preview')), findsOneWidget);
  });

  testWidgets('both editable disabled leaves only Preview', (tester) async {
    await pumpSwitch(
      tester,
      mode: EditorMode.preview,
      normalEnabled: false,
      markdownEnabled: false,
    );
    expect(find.byKey(const Key('mode-normal')), findsNothing);
    expect(find.byKey(const Key('mode-markdown')), findsNothing);
    expect(find.byKey(const Key('mode-preview')), findsOneWidget);
  });
}
