import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../graph/graph_models.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Compact 1- or 2-hop neighbourhood graph shown inside the note view with
/// outward radial labels, inter-neighbor edges, hover highlight, `+N` overflow
/// badge, and accidental-drag-safe `onTapUp` navigation.
class LocalMiniGraph extends StatefulWidget {
  const LocalMiniGraph({
    required this.controller,
    required this.focusNodeId,
    this.height = 176,
    super.key,
  });

  final WorkspaceController controller;
  final String focusNodeId;
  final double height;

  @override
  State<LocalMiniGraph> createState() => _LocalMiniGraphState();
}

class _LocalMiniGraphState extends State<LocalMiniGraph> {
  int _depth = 1;
  String? _hoveredId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final graph = widget.controller.graph;
    final center = graph.nodes[widget.focusNodeId];
    if (center == null) return const SizedBox.shrink();

    final hop1Ids = graph.neighborsOf(widget.focusNodeId).toSet();
    final allNeighborIds = <String>{...hop1Ids};
    if (_depth >= 2) {
      for (final id in hop1Ids) {
        allNeighborIds.addAll(graph.neighborsOf(id));
      }
      allNeighborIds.remove(widget.focusNodeId);
    }

    final sortedIds = allNeighborIds.toList()
      ..sort((a, b) {
        final aHop1 = hop1Ids.contains(a) ? 0 : 1;
        final bHop1 = hop1Ids.contains(b) ? 0 : 1;
        if (aHop1 != bHop1) return aHop1.compareTo(bHop1);
        final da = graph.nodes[a]?.degree ?? 0;
        final db = graph.nodes[b]?.degree ?? 0;
        return db.compareTo(da);
      });

    const maxShown = 10;
    final overflowCount = math.max(0, sortedIds.length - maxShown);
    final neighbors = sortedIds
        .map((id) => graph.nodes[id])
        .whereType<GraphNode>()
        .take(maxShown)
        .toList(growable: false);
    if (neighbors.isEmpty) return const SizedBox.shrink();

    final visibleIds = <String>{
      widget.focusNodeId,
      for (final n in neighbors) n.id,
    };
    final edges = <GraphEdge>[
      for (final id in visibleIds) ...?graph.outgoing[id],
    ].where((e) => visibleIds.contains(e.sourceId) && visibleIds.contains(e.targetId)).toList(growable: false);

    return Container(
      decoration: BoxDecoration(
        color: AppTokens.canvas,
        border: Border.all(color: AppTokens.borderSubtle),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space3,
        AppTokens.space2,
        AppTokens.space3,
        AppTokens.space1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.panelLocalGraph,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: FontWeight.w600,
                    color: AppTokens.inkSecondary,
                  ),
                ),
              ),
              if (overflowCount > 0) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTokens.elevated.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                  ),
                  child: Text(
                    '+$overflowCount',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: AppTokens.inkMuted,
                      tabular: true,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Material(
                color: AppTokens.elevated,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  hoverColor: AppTokens.hoverBg,
                  onTap: () => setState(() => _depth = _depth == 1 ? 2 : 1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space2,
                      vertical: 3,
                    ),
                    child: Text(
                      l10n.localGraphDepth(_depth),
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        weight: FontWeight.w600,
                        color: AppTokens.accentPrimary,
                        tabular: true,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(
            height: widget.height - 32,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, constraints.maxHeight);
                final centerPoint = Offset(size.width / 2, size.height / 2);
                final radius = math.min(size.width, size.height) * 0.34;
                final points = <String, Offset>{
                  widget.focusNodeId: centerPoint,
                };
                for (var i = 0; i < neighbors.length; i++) {
                  final angle =
                      -math.pi / 2 + (2 * math.pi * i) / neighbors.length;
                  final r = hop1Ids.contains(neighbors[i].id)
                      ? radius
                      : radius * 1.16;
                  points[neighbors[i].id] = Offset(
                    centerPoint.dx + r * math.cos(angle),
                    centerPoint.dy + r * math.sin(angle),
                  );
                }

                String? hitTest(Offset local) {
                  String? hit;
                  var bestDistance = double.infinity;
                  for (final neighbor in neighbors) {
                    final point = points[neighbor.id]!;
                    final distance = (point - local).distance;
                    if (distance < 22 && distance < bestDistance) {
                      bestDistance = distance;
                      hit = neighbor.id;
                    }
                  }
                  return hit;
                }

                return Semantics(
                  label: l10n.panelLocalGraph,
                  value: l10n.localGraphHint,
                  child: MouseRegion(
                    cursor: _hoveredId != null
                        ? SystemMouseCursors.click
                        : SystemMouseCursors.basic,
                    onHover: (event) {
                      final hit = hitTest(event.localPosition);
                      if (hit != _hoveredId) {
                        setState(() => _hoveredId = hit);
                      }
                    },
                    onExit: (_) {
                      if (_hoveredId != null) {
                        setState(() => _hoveredId = null);
                      }
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) {
                        final hit = hitTest(details.localPosition);
                        if (hit != null) {
                          widget.controller.selectNode(hit);
                        }
                      },
                      child: CustomPaint(
                        size: size,
                        painter: _MiniGraphPainter(
                          centerNode: center,
                          neighbors: neighbors,
                          edges: edges,
                          points: points,
                          hoveredId: _hoveredId,
                          paletteId: AppTokens.palette.id,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniGraphPainter extends CustomPainter {
  _MiniGraphPainter({
    required this.centerNode,
    required this.neighbors,
    required this.edges,
    required this.points,
    required this.hoveredId,
    required this.paletteId,
  });

  final GraphNode centerNode;
  final List<GraphNode> neighbors;
  final List<GraphEdge> edges;
  final Map<String, Offset> points;
  final String? hoveredId;
  final String paletteId;

  @override
  void paint(Canvas canvas, Size size) {
    final centerPoint = points[centerNode.id]!;
    final linePaint = Paint()
      ..color = AppTokens.borderStrong
      ..strokeWidth = 1.1;
    final signalPaint = Paint()
      ..color = AppTokens.signalRec.withValues(alpha: 0.85)
      ..strokeWidth = 1.4;
    final seen = <String>{};
    for (final edge in edges) {
      final from = points[edge.sourceId];
      final to = points[edge.targetId];
      if (from == null || to == null) continue;
      final key = '${edge.sourceId}->${edge.targetId}';
      if (!seen.add(key)) continue;
      canvas.drawLine(
        from,
        to,
        edge.category.isSignal ? signalPaint : linePaint,
      );
    }

    // Center node + compact label.
    canvas.drawCircle(centerPoint, 6, Paint()..color = AppTokens.accentPrimary);
    final centerLabel = TextPainter(
      text: TextSpan(
        text: centerNode.label,
        style: AppTheme.ui(
          size: 9.5,
          weight: FontWeight.w600,
          color: AppTokens.inkPrimary,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 96);
    centerLabel.paint(
      canvas,
      Offset(
        (centerPoint.dx - centerLabel.width / 2).clamp(
          0.0,
          math.max(0.0, size.width - centerLabel.width),
        ),
        (centerPoint.dy + 8).clamp(
          0.0,
          math.max(0.0, size.height - centerLabel.height),
        ),
      ),
    );

    final neighborPaint = Paint()..color = AppTokens.surface;
    final borderPaint = Paint()
      ..color = AppTokens.inkSecondary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final hoverBorderPaint = Paint()
      ..color = AppTokens.accentPrimary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    for (final neighbor in neighbors) {
      final point = points[neighbor.id]!;
      final hovered = neighbor.id == hoveredId;
      canvas.drawCircle(point, hovered ? 6 : 5, neighborPaint);
      canvas.drawCircle(
        point,
        hovered ? 6 : 5,
        hovered ? hoverBorderPaint : borderPaint,
      );
      final painter = TextPainter(
        text: TextSpan(
          text: neighbor.label,
          style: AppTheme.ui(
            size: 9.5,
            weight: hovered ? FontWeight.w600 : FontWeight.w400,
            color: hovered ? AppTokens.inkPrimary : AppTokens.inkSecondary,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 88);

      // Place labels radially OUTWARD from center (above top half, below bottom half).
      final dx = (point.dx - painter.width / 2)
          .clamp(0.0, math.max(0.0, size.width - painter.width))
          .toDouble();
      final dy =
          (point.dy < centerPoint.dy
                  ? point.dy - painter.height - 7
                  : point.dy + 7)
              .clamp(0.0, math.max(0.0, size.height - painter.height))
              .toDouble();
      painter.paint(canvas, Offset(dx, dy));
    }
  }

  @override
  bool shouldRepaint(covariant _MiniGraphPainter oldDelegate) {
    return oldDelegate.centerNode.id != centerNode.id ||
        oldDelegate.edges != edges ||
        oldDelegate.neighbors != neighbors ||
        oldDelegate.points != points ||
        oldDelegate.hoveredId != hoveredId ||
        oldDelegate.paletteId != paletteId;
  }
}
