import 'package:flutter/rendering.dart';

/// Paints a Find match range beneath editable text without relying on the
/// editor's focus state.
///
/// Material's [TextField] removes its native selection paint when the editor
/// loses focus. Find intentionally focuses its query field, so the current
/// match needs an explicit, focus-independent painter in that state.
class FindMatchHighlightPainter extends RenderEditablePainter {
  FindMatchHighlightPainter({this._range, required this.color});

  final Color color;
  TextRange? _range;

  TextRange? get range => _range;

  set range(TextRange? value) {
    if (_range == value) return;
    _range = value;
    notifyListeners();
  }

  @override
  void paint(Canvas canvas, Size size, RenderEditable renderEditable) {
    final range = _range;
    if (range == null || range.isCollapsed) return;

    final boxes = renderEditable.getBoxesForSelection(
      TextSelection(baseOffset: range.start, extentOffset: range.end),
    );
    final paint = Paint()..color = color;
    for (final box in boxes) {
      canvas.drawRect(box.toRect(), paint);
    }
  }

  @override
  bool shouldRepaint(RenderEditablePainter? oldDelegate) {
    return oldDelegate is! FindMatchHighlightPainter ||
        oldDelegate.range != range ||
        oldDelegate.color != color;
  }
}
