import 'dart:math' as math;
import 'dart:ui';

import 'graph_models.dart';

/// Deterministic layered layout for the Context Lens (Focus Mode).
///
/// Places the focused concept at `(0, 0)` and arranges its 1-hop neighborhood
/// by semantic role so relationships read cleanly without hairball overlap:
/// - Upper concepts (`parent`) -> top row (`y < 0`)
/// - Sub-concepts (`child`) -> bottom row (`y > 0`)
/// - Foundations / causes (`basis`, `cause`) -> left column (`x < 0`)
/// - Exceptions / contrasts (`exception`, `contrast`) -> right column (`x > 0`)
/// - Untyped / custom links -> neat outer arc
class ContextLensLayout {
  const ContextLensLayout();

  static const double _rowOffsetY = 190.0;
  static const double _columnOffsetX = 270.0;
  static const double _horizontalSpacing = 175.0;
  static const double _verticalSpacing = 105.0;

  /// Computes world coordinates for the focused [centerId] and its 1-hop
  /// neighbors. Nodes outside the 1-hop neighborhood are omitted from the map.
  Map<String, Offset> compute({
    required GraphIndex graph,
    required String centerId,
  }) {
    if (!graph.nodes.containsKey(centerId)) {
      return const <String, Offset>{};
    }

    final positions = <String, Offset>{centerId: Offset.zero};

    final topBucket = <String>[];
    final bottomBucket = <String>[];
    final leftBucket = <String>[];
    final rightBucket = <String>[];
    final outerBucket = <String>[];
    final assigned = <String>{centerId};

    void assignToBucket(String neighborId, RelationCategory category, bool isOutgoing) {
      if (!assigned.add(neighborId)) return;

      switch (category) {
        case RelationCategory.parent:
          if (isOutgoing) {
            topBucket.add(neighborId);
          } else {
            bottomBucket.add(neighborId);
          }
        case RelationCategory.child:
          if (isOutgoing) {
            bottomBucket.add(neighborId);
          } else {
            topBucket.add(neighborId);
          }
        case RelationCategory.basis:
        case RelationCategory.cause:
          leftBucket.add(neighborId);
        case RelationCategory.exception:
        case RelationCategory.contrast:
          rightBucket.add(neighborId);
        case RelationCategory.custom:
        case RelationCategory.untyped:
          outerBucket.add(neighborId);
      }
    }

    for (final edge in graph.outgoing[centerId] ?? const <GraphEdge>[]) {
      assignToBucket(edge.targetId, edge.category, true);
    }
    for (final edge in graph.incoming[centerId] ?? const <GraphEdge>[]) {
      assignToBucket(edge.sourceId, edge.category, false);
    }

    void layoutHorizontalRow(List<String> ids, double y) {
      if (ids.isEmpty) return;
      final totalWidth = (ids.length - 1) * _horizontalSpacing;
      final startX = -totalWidth / 2;
      for (var i = 0; i < ids.length; i++) {
        positions[ids[i]] = Offset(startX + i * _horizontalSpacing, y);
      }
    }

    void layoutVerticalColumn(List<String> ids, double x) {
      if (ids.isEmpty) return;
      final totalHeight = (ids.length - 1) * _verticalSpacing;
      final startY = -totalHeight / 2;
      for (var i = 0; i < ids.length; i++) {
        positions[ids[i]] = Offset(x, startY + i * _verticalSpacing);
      }
    }

    layoutHorizontalRow(topBucket, -_rowOffsetY);
    layoutHorizontalRow(bottomBucket, _rowOffsetY);
    layoutVerticalColumn(leftBucket, -_columnOffsetX);
    layoutVerticalColumn(rightBucket, _columnOffsetX);

    if (outerBucket.isNotEmpty) {
      final radius = 330.0;
      for (var i = 0; i < outerBucket.length; i++) {
        // Place outer untyped neighbors along a clean lower-diagonal arc.
        final angle = (math.pi / 4) +
            (i / math.max(1, outerBucket.length)) * (2 * math.pi);
        positions[outerBucket[i]] = Offset(
          radius * math.cos(angle),
          radius * math.sin(angle),
        );
      }
    }

    return positions;
  }
}
