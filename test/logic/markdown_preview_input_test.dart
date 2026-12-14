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

  group('prepareMarkdownForPreview showTags (v0.3.9 task 5)', () {
    test('defaults to showing inline tags', () {
      expect(prepareMarkdownForPreview('see #foo now'), 'see #foo now');
    });

    test('showTags true keeps inline tags', () {
      expect(prepareMarkdownForPreview('see #foo now', showTags: true), 'see #foo now');
    });

    test('showTags false hides inline tags', () {
      expect(prepareMarkdownForPreview('see #foo now', showTags: false), 'see  now');
    });

    test('showTags false hides multiple tags on one line', () {
      expect(prepareMarkdownForPreview('#alpha and #beta', showTags: false), ' and ');
    });

    test('showTags false leaves a # Heading alone (not a tag)', () {
      expect(prepareMarkdownForPreview('# Heading', showTags: false), '# Heading');
      expect(prepareMarkdownForPreview('## Sub heading', showTags: false), '## Sub heading');
    });

    test('showTags false leaves tags inside inline code', () {
      expect(prepareMarkdownForPreview('a `#foo` b', showTags: false), 'a `#foo` b');
    });

    test(
      'showTags false hides a prose tag but keeps an inline-code tag on the same line (tag first)',
      () {
        // Story 81: tag hiding is region-aware, not line-granular. A line with
        // both prose and inline code must hide the prose tag and keep the code
        // tag literal, preserving the surrounding prose.
        const source = 'a #foo and `#bar`';
        expect(prepareMarkdownForPreview(source, showTags: false), 'a  and `#bar`');
      },
    );

    test(
      'showTags false hides a prose tag but keeps an inline-code tag on the same line (code first)',
      () {
        const source = '`#foo` and #bar';
        expect(prepareMarkdownForPreview(source, showTags: false), '`#foo` and ');
      },
    );

    test('showTags false keeps tags inside a multi-line inline code span', () {
      const source = '`\n#foo\n`';
      expect(prepareMarkdownForPreview(source, showTags: false), source);
    });

    test('showTags false leaves tags inside fenced code', () {
      const source = '```\n#foo\n```';
      expect(prepareMarkdownForPreview(source, showTags: false), source);
    });

    test('showTags false leaves an empty-list placeholder intact', () {
      const source = '- Parent text\n  - ';
      expect(prepareMarkdownForPreview(source, showTags: false), '- Parent text\n  - \u200B');
    });
  });
}
