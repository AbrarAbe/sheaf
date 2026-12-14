import 'package:flutter_test/flutter_test.dart';
import 'package:sheaf/logic/find_controller.dart';

void main() {
  group('matchOffsets', () {
    test('finds case-insensitive matches', () {
      expect(matchOffsets('Ab ab aB', 'ab'), [0, 3, 6]);
    });

    test('returns empty for blank queries', () {
      expect(matchOffsets('anything', ''), isEmpty);
      expect(matchOffsets('anything', '   '), isEmpty);
    });

    test('returns empty when nothing matches', () {
      expect(matchOffsets('hello world', 'nope'), isEmpty);
    });

    test('matches are non-overlapping and advance by query length', () {
      expect(matchOffsets('aaaa', 'aa'), [0, 2]);
    });
  });

  group('initialMatchIndex', () {
    test('returns -1 when there are no matches', () {
      expect(initialMatchIndex(const [], 5), -1);
    });

    test('chooses the match at the preferred selection offset when present', () {
      // The second "one" starts at offset 8; the selected occurrence must win.
      expect(initialMatchIndex(const [0, 8], 8), 1);
    });

    test('chooses the first match when the selection offset is not a match', () {
      expect(initialMatchIndex(const [0, 8], 3), 0);
    });

    test('falls back to the first match for a selection at offset 0', () {
      expect(initialMatchIndex(const [0, 8], 0), 0);
    });
  });
}
