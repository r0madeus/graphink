import 'dart:io';
import 'dart:math' as math;

import 'canvas_model.dart';

/// Pure layout helpers for `.canvas` boards: automatic tidy-up grid, section
/// auto-grow and PDF-highlight card insertion.
class CanvasLayout {
  CanvasLayout._();

  static const double defaultGap = 48;
  static const int defaultColumns = 3;

  /// Rearranges all non-group nodes into a readable grid starting from the
  /// previous top-left corner, then grows any group nodes that contain cards.
  static void tidy(
    CanvasDocument doc, {
    double gap = defaultGap,
    int columns = defaultColumns,
  }) {
    final items = doc.nodes
        .where((n) => n.type != 'group')
        .toList(growable: false);
    if (items.isEmpty) return;
    items.sort((a, b) {
      final byY = a.y.compareTo(b.y);
      if (byY != 0) return byY;
      return a.x.compareTo(b.x);
    });
    final startX = items.map((n) => n.x).reduce(math.min);
    final startY = items.map((n) => n.y).reduce(math.min);
    final cols = columns.clamp(1, items.length);
    final colWidths = List<double>.filled(cols, 0);
    final rowHeights = <double>[];
    final rowCount = (items.length / cols).ceil();
    for (var i = 0; i < rowCount; i++) {
      rowHeights.add(0);
    }
    for (var i = 0; i < items.length; i++) {
      final col = i % cols;
      final row = i ~/ cols;
      colWidths[col] = math.max(colWidths[col], items[i].width);
      rowHeights[row] = math.max(rowHeights[row], items[i].height);
    }
    for (var i = 0; i < items.length; i++) {
      final col = i % cols;
      final row = i ~/ cols;
      var x = startX;
      for (var c = 0; c < col; c++) {
        x += colWidths[c] + gap;
      }
      var y = startY;
      for (var r = 0; r < row; r++) {
        y += rowHeights[r] + gap;
      }
      items[i].x = x;
      items[i].y = y;
    }
    expandGroups(doc);
  }

  /// Grows group nodes so any non-group node whose center sits inside (or
  /// overlaps heavily with) the group stays fully enclosed with padding.
  static void expandGroups(CanvasDocument doc) {
    final groups = doc.nodes.where((n) => n.type == 'group').toList();
    if (groups.isEmpty) return;
    final cards = doc.nodes.where((n) => n.type != 'group').toList();
    for (final group in groups) {
      var minX = group.x;
      var minY = group.y;
      var maxX = group.x + group.width;
      var maxY = group.y + group.height;
      var touched = false;
      for (final card in cards) {
        final cx = card.x + card.width / 2;
        final cy = card.y + card.height / 2;
        final inside =
            cx >= group.x &&
            cx <= group.x + group.width &&
            cy >= group.y &&
            cy <= group.y + group.height;
        if (!inside) continue;
        touched = true;
        minX = math.min(minX, card.x - 24);
        minY = math.min(minY, card.y - 24);
        maxX = math.max(maxX, card.x + card.width + 24);
        maxY = math.max(maxY, card.y + card.height + 24);
      }
      if (!touched) continue;
      group.x = minX;
      group.y = minY;
      group.width = maxX - minX;
      group.height = maxY - minY;
    }
  }

  /// Adds a Markdown/text card near the right edge of the current layout.
  static CanvasNode addTextCard(
    CanvasDocument doc, {
    required String text,
    required String id,
    String? color,
    double width = 320,
    double height = 190,
  }) {
    final cards = doc.nodes.where((n) => n.type != 'group').toList();
    double x;
    double y;
    if (cards.isEmpty) {
      x = 80;
      y = 80;
    } else {
      final maxX = cards.map((n) => n.x + n.width).reduce(math.max);
      final minY = cards.map((n) => n.y).reduce(math.min);
      x = maxX + defaultGap;
      y = minY;
    }
    final node = CanvasNode(
      id: id,
      type: 'text',
      x: x,
      y: y,
      width: width,
      height: height,
      text: text,
      color: color,
    );
    doc.nodes.add(node);
    return node;
  }

  static int countNodes(doc) => doc is CanvasDocument ? doc.nodes.length : 0;

  /// Default board path used by the Canvas tab and PDF highlight bridge.
  static File boardFile(String vaultRoot, {String? relativePath}) {
    return File(
      '$vaultRoot${Platform.pathSeparator}${relativePath ?? 'Board.canvas'}',
    );
  }
}
