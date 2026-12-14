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

/// Returns [source] prepared for the Preview renderer.
///
/// Empty unordered list markers receive [emptyListMarkerPlaceholder]. Ordered
/// markers, task-list markers, fenced code blocks, and inline code spans are
/// left untouched. The input string itself is immutable and therefore never
/// changed.
String prepareMarkdownForPreview(String source) {
  final lines = source.split('\n');
  final fencedLines = _fencedCodeLines(lines);
  final codeSpanLines = _inlineCodeSpanLines(lines, fencedLines);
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
