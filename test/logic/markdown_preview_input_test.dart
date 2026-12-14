import 'package:flutter_test/flutter_test.dart';
import 'package:sheaf/logic/markdown_preview_input.dart';

void main() {
  group('prepareMarkdownForPreview', () {
    test('adds an invisible placeholder to an empty nested list marker', () {
      const source = '- Parent text\n  - ';

      final prepared = prepareMarkdownForPreview(source);

      expect(prepared, '- Parent text\n  - \u200B');
      expect(source, '- Parent text\n  - ');
    });

    test('leaves non-empty list items unchanged', () {
      const source = '- Parent text\n  - Child text';

      expect(prepareMarkdownForPreview(source), source);
    });

    test('leaves ordered empty markers unchanged', () {
      const source = '- Parent text\n  1. ';

      expect(prepareMarkdownForPreview(source), source);
    });

    test('leaves task markers unchanged', () {
      const source = '- Parent text\n  - [ ] ';

      expect(prepareMarkdownForPreview(source), source);
    });

    test('leaves list markers inside fenced code blocks unchanged', () {
      const source = '```markdown\n- Parent text\n  - \n```';

      expect(prepareMarkdownForPreview(source), source);
    });

    test('a backtick inside a fence does not hide a later list marker', () {
      const source = '```\n`\n```\n- Parent text\n  - ';

      expect(prepareMarkdownForPreview(source), '```\n`\n```\n- Parent text\n  - \u200B');
    });

    test('leaves list markers inside multi-line inline code unchanged', () {
      const source = 'Example:\n`\n- Parent text\n  - \n`';

      expect(prepareMarkdownForPreview(source), source);
    });

    test('an unmatched backtick does not hide a later list marker', () {
      const source = 'Unmatched `\n- Parent text\n  - ';

      expect(prepareMarkdownForPreview(source), 'Unmatched `\n- Parent text\n  - \u200B');
    });

    test('preserves line endings and all other content', () {
      const source = '- Parent\r\n  - \r\n\r\nAfter';

      expect(prepareMarkdownForPreview(source), '- Parent\r\n  - \u200B\r\n\r\nAfter');
    });
  });
}
