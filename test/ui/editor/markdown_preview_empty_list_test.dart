import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sheaf/ui/editor/markdown_preview.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sheaf_preview_empty_list_test');
  });

  tearDown(() async => tempDir.delete(recursive: true));

  testWidgets('parent text remains visible beside an empty nested list item', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    const source = '- Parent text\n  - ';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MarkdownPreview(
            body: source,
            vaultRoot: tempDir,
            scrollController: scrollController,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(_visibleText(tester), contains('Parent text'));
    // The source string remains unchanged; only the preview render input gets
    // the invisible compatibility placeholder.
    expect(source, '- Parent text\n  - ');
  });
}

String _visibleText(WidgetTester tester) {
  final buffer = StringBuffer();
  void walk(InlineSpan span) {
    if (span is TextSpan) {
      if (span.text != null) buffer.write(span.text);
      span.children?.forEach(walk);
    }
  }

  for (final richText in tester.widgetList<RichText>(find.byType(RichText))) {
    walk(richText.text);
  }
  return buffer.toString();
}
