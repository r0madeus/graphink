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

  static const double _rowOffsetY = 205.0;
  static const double _columnOffsetX = 310.0;
  static const double _horizontalSpacing = 215.0;
  static const double _verticalSpacing = 115.0;
  static const double _secondHopBaseRadius = 510.0;
  static const double _secondHopMinArcSpacing = 128.0;

  /// Computes world coordinates for the focused [centerId] and its 1-hop (or
  /// 2-hop when [depth] >= 2) neighbors. Nodes outside the requested depth are
  /// omitted from the map.
  Map<String, Offset> compute({
    required GraphIndex graph,
    required String centerId,
    int depth = 1,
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

    void assignToBucket(
      String neighborId,
      RelationCategory category,
      bool isOutgoing,
    ) {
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

    if (depth >= 2) {
      _layoutSecondHop(
        graph: graph,
        oneHopIds: <String>[
          ...topBucket,
          ...bottomBucket,
          ...leftBucket,
          ...rightBucket,
          ...outerBucket,
        ],
        assigned: assigned,
        positions: positions,
      );
    }

    return positions;
  }

  void _layoutSecondHop({
    required GraphIndex graph,
    required List<String> oneHopIds,
    required Set<String> assigned,
    required Map<String, Offset> positions,
  }) {
    final childrenByParent = <String, List<String>>{};
    var totalSecondHop = 0;

    for (final parentId in oneHopIds) {
      final children = <String>[];
      for (final edge in graph.outgoing[parentId] ?? const <GraphEdge>[]) {
        if (assigned.add(edge.targetId)) {
          children.add(edge.targetId);
        }
      }
      for (final edge in graph.incoming[parentId] ?? const <GraphEdge>[]) {
        if (assigned.add(edge.sourceId)) {
          children.add(edge.sourceId);
        }
      }
      if (children.isNotEmpty) {
        childrenByParent[parentId] = children;
        totalSecondHop += children.length;
      }
    }

    if (totalSecondHop == 0) return;

    const twoPi = 2 * math.pi;
    final radius = math.max(
      _secondHopBaseRadius,
      (totalSecondHop * _secondHopMinArcSpacing) / twoPi,
    );
    final minAngleGap = math.min(
      _secondHopMinArcSpacing / radius,
      (twoPi / totalSecondHop) * 0.999,
    );

    final entries = <({String id, double desiredAngle})>[];
    for (final entry in childrenByParent.entries) {
      final parentPos = positions[entry.key] ?? Offset.zero;
      final parentAngle = math.atan2(parentPos.dy, parentPos.dx);
      final children = entry.value;
      for (var i = 0; i < children.length; i++) {
        final fanOffset = (i - (children.length - 1) / 2.0) * minAngleGap;
        entries.add((
          id: children[i],
          desiredAngle: _normalizeAngle(parentAngle + fanOffset),
        ));
      }
    }

    entries.sort((a, b) {
      final cmp = a.desiredAngle.compareTo(b.desiredAngle);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });

    final angles = <double>[for (final e in entries) e.desiredAngle];
    final count = angles.length;

    if (count > 1) {
      // Symmetrically relax crowded angular pairs on the circle while keeping
      // nodes close to their 1-hop parent's radial direction.
      for (var pass = 0; pass < 12; pass++) {
        var moved = false;
        for (var i = 0; i < count; i++) {
          final next = (i + 1) % count;
          final gap = next == 0
              ? (angles[0] + twoPi - angles[i])
              : (angles[next] - angles[i]);
          if (gap < minAngleGap) {
            final push = (minAngleGap - gap) * 0.5;
            angles[i] -= push;
            if (next == 0) {
              angles[0] += push;
            } else {
              angles[next] += push;
            }
            moved = true;
          }
        }
        if (!moved) break;
      }

      // Guarantee strict non-overlapping separation in case of tight clusters.
      for (var i = 1; i < count; i++) {
        if (angles[i] - angles[i - 1] < minAngleGap) {
          angles[i] = angles[i - 1] + minAngleGap;
        }
      }
      final wrapGap = angles[0] + twoPi - angles[count - 1];
      if (wrapGap < minAngleGap) {
        final start = angles[0];
        final step = twoPi / count;
        for (var i = 0; i < count; i++) {
          angles[i] = start + i * step;
        }
      }
    }

    for (var i = 0; i < count; i++) {
      final angle = angles[i];
      positions[entries[i].id] = Offset(
        radius * math.cos(angle),
        radius * math.sin(angle),
      );
    }
  }

  static double _normalizeAngle(double radians) {
    const twoPi = 2 * math.pi;
    var normalized = radians % twoPi;
    if (normalized < 0) normalized += twoPi;
    return normalized;
  }
}
