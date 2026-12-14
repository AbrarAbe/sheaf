/// Match scanning for the find-in-note bar (spec story 14).
///
/// Pure functions — no Flutter imports. Traversal state (current match,
/// wrapping) lives with the widget; this module only locates matches.
library;

/// Returns non-overlapping start offsets of [query] in [text].
/// Blank queries yield no matches. Case-insensitive by default.
List<int> matchOffsets(String text, String query, {bool caseSensitive = false}) {
  final needle = query.trim();
  if (needle.isEmpty) return const [];

  final haystack = caseSensitive ? text : text.toLowerCase();
  final target = caseSensitive ? needle : needle.toLowerCase();
  if (target.isEmpty || target.length > haystack.length) return const [];

  final offsets = <int>[];
  var from = 0;
  while (from <= haystack.length - target.length) {
    final hit = haystack.indexOf(target, from);
    if (hit == -1) break;
    offsets.add(hit);
    from = hit + target.length;
  }
  return offsets;
}

/// Returns the index of the match that begins exactly at [selectionStart],
/// or 0 (the first match) when no match starts there. Returns -1 when
/// [offsets] is empty.
///
/// Used when opening find with a selected word: the query equals the selected
/// text, so the occurrence at [selectionStart] is the one the user selected.
/// A later occurrence (not offset 0) must become the current match — otherwise
/// [_runFind] would always highlight the first match instead.
int initialMatchIndex(List<int> offsets, int selectionStart) {
  if (offsets.isEmpty) return -1;
  final idx = offsets.indexOf(selectionStart);
  return idx >= 0 ? idx : 0;
}
