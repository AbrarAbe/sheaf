/// Prepares Markdown source for rendering without mutating the note buffer.
///
/// `markdown` 7.3.1 drops the text of a parent list item when the next
/// indented child is an empty list marker (for example, `- Parent` followed
/// by `  - `). Adding an invisible zero-width space to the empty marker keeps
/// the parser's list structure while preserving the parent's visible text.
library;

/// The zero-width space used to make an empty list marker non-empty.
const String emptyListMarkerPlaceholder = '\u200B';

final RegExp _emptyUnorderedMarker = RegExp(r'^(\s*[-*+])(\s*)$');
final RegExp _fence = RegExp(r'^\s{0,3}(`{3,}|~{3,})');
final RegExp _inlineTag = RegExp(r'#([A-Za-z_][A-Za-z0-9_/-]*)');

/// Returns [source] prepared for the Preview renderer.
///
/// Empty unordered list markers receive [emptyListMarkerPlaceholder]. Ordered
/// markers, task-list markers, fenced code blocks, and inline code spans are
/// left untouched. When [showTags] is false (v0.3.9 task 5), inline `#tags`
/// in prose are removed from the rendered text; tags inside inline code spans
/// and fenced code blocks stay literal. The input string itself is immutable
/// and therefore never changed.
String prepareMarkdownForPreview(String source, {bool showTags = true}) {
  final lines = source.split('\n');
  final fencedLines = _fencedCodeLines(lines);
  final codeSpanLines = _inlineCodeSpanLines(lines, fencedLines);
  final codeRanges = _inlineCodeSpanRanges(lines, fencedLines);
  final result = <String>[];

  String? fenceMarker;

  for (var index = 0; index < lines.length; index++) {
    var line = lines[index];
    final carriageReturn = line.endsWith('\r');
    if (carriageReturn) line = line.substring(0, line.length - 1);

    final fence = _fence.firstMatch(line);
    if (fenceMarker != null) {
      result.add(carriageReturn ? '$line\r' : line);
      final marker = fence?.group(1);
      if (marker != null &&
          marker.startsWith(fenceMarker[0]) &&
          marker.length >= fenceMarker.length) {
        fenceMarker = null;
      }
      continue;
    }

    if (fence != null) {
      fenceMarker = fence.group(1);
      result.add(carriageReturn ? '$line\r' : line);
      continue;
    }

    if (!showTags) {
      line = _hideInlineTagsInProse(line, codeRanges[index] ?? const []);
    }

    final unordered = _emptyUnorderedMarker.firstMatch(line);
    if (unordered != null && !codeSpanLines.contains(index)) {
      final prepared = '${unordered.group(1)}${unordered.group(2)}$emptyListMarkerPlaceholder';
      result.add(carriageReturn ? '$prepared\r' : prepared);
    } else {
      result.add(carriageReturn ? '$line\r' : line);
    }
  }

  return result.join('\n');
}

/// Removes inline `#tags` from a single line of prose.
///
/// Follows the same grammar as `extractTags`: a tag must start with a letter or
/// underscore, the preceding character may not be a word character, another
/// hash, or a slash (so `page#anchor`, `C#`, and `###Heading` stay put), and
/// trailing `-`/`/` are trimmed before the tag is accepted. When the trimmed
/// tag is empty (e.g. `#`), the text is left untouched.
String _hideInlineTags(String line) {
  return line.replaceAllMapped(_inlineTag, (m) {
    final preceding = m.start == 0 ? ' ' : line[m.start - 1];
    if (RegExp(r'[A-Za-z0-9_/#]').hasMatch(preceding)) {
      return m.group(0)!;
    }
    var tag = m.group(1)!;
    while (tag.endsWith('-') || tag.endsWith('/')) {
      tag = tag.substring(0, tag.length - 1);
    }
    if (tag.isEmpty) return m.group(0)!;
    return '';
  });
}

/// Hides inline `#tags` in [line] only within its prose regions, leaving any
/// inline-code span (as described by [codeRanges]) literal.
///
/// [codeRanges] are character ranges (start inclusive, end exclusive) of
/// inline-code spans already matched on the `\r`-stripped line. Ranges may
/// overlap (e.g. nested spans of different backtick-run lengths), so they are
/// unioned into a per-character code mask before scanning into alternating
/// code/prose segments. Each prose segment is passed to [_hideInlineTags]; a
/// prose segment preceded by code has a backtick immediately before it, and a
/// backtick is not a word character, hash, or slash, so treating the segment
/// start as a word boundary matches whole-line tag-hiding behavior.
String _hideInlineTagsInProse(String line, List<({int start, int end})> codeRanges) {
  if (codeRanges.isEmpty) {
    return _hideInlineTags(line);
  }
  final isCode = List<bool>.filled(line.length, false);
  for (final range in codeRanges) {
    for (var i = range.start; i < range.end && i < line.length; i++) {
      isCode[i] = true;
    }
  }
  final buffer = StringBuffer();
  var i = 0;
  while (i < line.length) {
    if (isCode[i]) {
      buffer.write(line[i]);
      i++;
    } else {
      final start = i;
      while (i < line.length && !isCode[i]) {
        i++;
      }
      buffer.write(_hideInlineTags(line.substring(start, i)));
    }
  }
  return buffer.toString();
}

/// Character ranges of genuine inline code spans, keyed by line index.
///
/// Uses the same backtick-run matching semantics as [_inlineCodeSpanLines]: a
/// run is an opener only when a later run of the same length closes it, and
/// backticks inside fenced code do not participate. Only closed spans produce
/// ranges, so an unmatched opener contributes nothing (matching the existing
/// line-granular behavior). Each range is `start` inclusive, `end` exclusive on
/// the `\r`-stripped line; ranges may overlap and are not merged here.
Map<int, List<({int start, int end})>> _inlineCodeSpanRanges(
  List<String> lines,
  Set<int> fencedLines,
) {
  final openRuns = <int, ({int line, int start, int end})>{};
  final ranges = <int, List<({int start, int end})>>{};

  void addRange(int lineIndex, int start, int end) {
    (ranges[lineIndex] ??= <({int start, int end})>[]).add((start: start, end: end));
  }

  for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
    if (fencedLines.contains(lineIndex)) continue;
    final rawLine = lines[lineIndex];
    final line = rawLine.endsWith('\r') ? rawLine.substring(0, rawLine.length - 1) : rawLine;
    final runs = _tickRunsWithPositions(line);
    for (final run in runs) {
      final length = run.end - run.start;
      final opener = openRuns.remove(length);
      if (opener == null) {
        openRuns[length] = (line: lineIndex, start: run.start, end: run.end);
      } else if (opener.line == lineIndex) {
        addRange(lineIndex, opener.start, run.end);
      } else {
        addRange(opener.line, opener.start, line.length);
        for (var mid = opener.line + 1; mid < lineIndex; mid++) {
          addRange(mid, 0, lines[mid].length);
        }
        addRange(lineIndex, 0, run.end);
      }
    }
  }

  return ranges;
}

/// Backtick runs in [line] with their start (inclusive) and end (exclusive)
/// positions, ignoring escaped backticks. Mirrors [_tickRuns] run semantics.
List<({int start, int end})> _tickRunsWithPositions(String line) {
  final runs = <({int start, int end})>[];
  var index = 0;
  while (index < line.length) {
    if (line[index] != '`') {
      index++;
      continue;
    }
    var backslashes = 0;
    for (var i = index - 1; i >= 0 && line[i] == r'\'; i--) {
      backslashes++;
    }
    if (backslashes.isOdd) {
      index++;
      continue;
    }
    var end = index;
    while (end < line.length && line[end] == '`') {
      end++;
    }
    runs.add((start: index, end: end));
    index = end;
  }
  return runs;
}

/// Finds lines covered by fenced code blocks.
Set<int> _fencedCodeLines(List<String> lines) {
  final fenced = <int>{};
  String? fenceMarker;

  for (var index = 0; index < lines.length; index++) {
    final line = lines[index].endsWith('\r')
        ? lines[index].substring(0, lines[index].length - 1)
        : lines[index];
    final fence = _fence.firstMatch(line);
    if (fenceMarker != null) {
      fenced.add(index);
      final marker = fence?.group(1);
      if (marker != null &&
          marker.startsWith(fenceMarker[0]) &&
          marker.length >= fenceMarker.length) {
        fenceMarker = null;
      }
    } else if (fence != null) {
      fenceMarker = fence.group(1);
      fenced.add(index);
    }
  }

  return fenced;
}

/// Finds lines covered by genuine inline code spans.
///
/// A backtick run is an opener only when a later run of the same length closes
/// it. This avoids treating an unmatched backtick as the start of code that
/// would incorrectly cover every following line. Backticks inside fenced code
/// do not participate in inline span matching.
Set<int> _inlineCodeSpanLines(List<String> lines, Set<int> fencedLines) {
  final openRuns = <int, int>{};
  final covered = <int>{};

  for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
    if (fencedLines.contains(lineIndex)) continue;
    final runs = _tickRuns(lines[lineIndex]);
    for (final count in runs) {
      final opener = openRuns.remove(count);
      if (opener == null) {
        openRuns[count] = lineIndex;
      } else {
        for (var coveredLine = opener; coveredLine <= lineIndex; coveredLine++) {
          covered.add(coveredLine);
        }
      }
    }
  }

  return covered;
}

/// Backtick run lengths in [line], ignoring escaped backticks.
List<int> _tickRuns(String line) {
  final runs = <int>[];
  var index = 0;
  while (index < line.length) {
    if (line[index] != '`') {
      index++;
      continue;
    }
    var backslashes = 0;
    for (var i = index - 1; i >= 0 && line[i] == r'\'; i--) {
      backslashes++;
    }
    if (backslashes.isOdd) {
      index++;
      continue;
    }
    var end = index;
    while (end < line.length && line[end] == '`') {
      end++;
    }
    runs.add(end - index);
    index = end;
  }
  return runs;
}
