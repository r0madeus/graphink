import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'document_markdown_editing_controller.dart';

/// Paint outside the editable so numbers never enter the source or selection.
class LineNumberPainter extends CustomPainter {
  LineNumberPainter({
    required this.controller,
    required this.focus,
    required ScrollController scroll,
    required this.editable,
    required this.stackKey,
    required this.style,
    required this.activeColor,
    required this.scaler,
  }) : super(repaint: Listenable.merge([controller, focus, scroll]));

  final DocumentMarkdownEditingController controller;
  final FocusNode focus;
  final RenderEditable? Function() editable;
  final GlobalKey stackKey;
  final TextStyle style;
  final Color activeColor;
  final TextScaler scaler;
  static const _gap = 10.0;

  double measureWidth(int digits) {
    final painter = TextPainter(
      text: TextSpan(text: '0' * digits, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final width = painter.width.ceilToDouble() + _gap;
    painter.dispose();
    return width;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final field = editable();
    final stack = stackKey.currentContext?.findRenderObject();
    if (field == null || stack == null || !field.hasSize) return;
    final lines = controller.syntaxTree.lines;
    final origin = field.localToGlobal(Offset.zero, ancestor: stack);
    final top = field.getPositionForPoint(field.localToGlobal(Offset.zero));
    // Find the source line at the viewport edge, including wrapped lines.
    var first = 0;
    var end = lines.length;
    while (first + 1 < end) {
      final mid = (first + end) ~/ 2;
      if (lines[mid].fullRange.start <= top.offset) {
        first = mid;
      } else {
        end = mid;
      }
    }
    final caret = controller.selection.extentOffset;
    final right = size.width - stack.paintBounds.width - _gap;
    final label = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    );
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var i = first; i < lines.length; i++) {
      final line = lines[i];
      final start = line.fullRange.start;
      // A preview table or callout replaces its internal newlines with spans.
      if (start > 0 && field.plainText.codeUnitAt(start - 1) != 10) continue;
      final box = field
          .getBoxesForSelection(
            TextSelection(
              baseOffset: start,
              extentOffset: start < controller.text.length ? start + 1 : start,
            ),
          )
          .firstOrNull;
      // Empty documents, trailing newlines and partial grapheme clusters can
      // lack a selection box. The native caret still has a position there.
      final center =
          origin.dy +
          (box == null
              ? field
                    .getLocalRectForCaret(TextPosition(offset: start))
                    .center
                    .dy
              : (box.top + box.bottom) / 2);
      if (center - field.preferredLineHeight > size.height) break;
      if (center + field.preferredLineHeight < 0) continue;
      final active =
          focus.hasFocus &&
          caret >= start &&
          caret <= line.lineEndingRange.start;
      label.text = TextSpan(
        text: '${i + 1}',
        style: active ? style.copyWith(color: activeColor) : style,
      );
      label.layout();
      label.paint(
        canvas,
        Offset(right - label.width, center - label.height / 2),
      );
    }
    canvas.restore();
    label.dispose();
  }

  @override
  bool shouldRepaint(LineNumberPainter oldDelegate) => true;

  @override
  bool? hitTest(Offset position) => false;
}
