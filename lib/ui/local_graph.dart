import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../graph/graph_models.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Compact one-hop neighbourhood graph shown inside the note view.
class LocalMiniGraph extends StatelessWidget {
  const LocalMiniGraph({
    required this.controller,
    required this.focusNodeId,
    this.height = 168,
    super.key,
  });

  final WorkspaceController controller;
  final String focusNodeId;
  final double height;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final graph = controller.graph;
    final center = graph.nodes[focusNodeId];
    if (center == null) return const SizedBox.shrink();
    final neighborIds = graph.neighborsOf(focusNodeId).toList()
      ..sort((a, b) {
        final da = graph.nodes[a]?.degree ?? 0;
        final db = graph.nodes[b]?.degree ?? 0;
        return db.compareTo(da);
      });
    final neighbors = neighborIds
        .map((id) => graph.nodes[id])
        .whereType<GraphNode>()
        .take(10)
        .toList(growable: false);
    if (neighbors.isEmpty) return const SizedBox.shrink();
    final edges = <GraphEdge>[
      ...?graph.outgoing[focusNodeId],
      ...?graph.incoming[focusNodeId],
    ];
    return Container(
      decoration: BoxDecoration(
        color: AppTokens.canvas,
        border: Border.all(color: AppTokens.border),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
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
              const SizedBox(width: AppTokens.space2),
              Flexible(
                flex: 2,
                child: Text(
                  l10n.localGraphHint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(
            height: height - 32,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, constraints.maxHeight);
                final centerPoint = Offset(size.width / 2, size.height / 2);
                final radius = math.min(size.width, size.height) * 0.36;
                final points = <String, Offset>{focusNodeId: centerPoint};
                for (var i = 0; i < neighbors.length; i++) {
                  final angle =
                      -math.pi / 2 + (2 * math.pi * i) / neighbors.length;
                  points[neighbors[i].id] = Offset(
                    centerPoint.dx + radius * math.cos(angle),
                    centerPoint.dy + radius * math.sin(angle),
                  );
                }
                return Semantics(
                  label: l10n.panelLocalGraph,
                  value: l10n.localGraphHint,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) {
                      String? hit;
                      var bestDistance = double.infinity;
                      for (final neighbor in neighbors) {
                        final point = points[neighbor.id]!;
                        final distance =
                            (point - details.localPosition).distance;
                        if (distance < 22 && distance < bestDistance) {
                          bestDistance = distance;
                          hit = neighbor.id;
                        }
                      }
                      if (hit != null) {
                        controller.selectNode(hit);
                      }
                    },
                    child: CustomPaint(
                      size: size,
                      painter: _MiniGraphPainter(
                        centerId: focusNodeId,
                        neighbors: neighbors,
                        edges: edges,
                        points: points,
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
    required this.centerId,
    required this.neighbors,
    required this.edges,
    required this.points,
  });

  final String centerId;
  final List<GraphNode> neighbors;
  final List<GraphEdge> edges;
  final Map<String, Offset> points;

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = AppTokens.borderStrong
      ..strokeWidth = 1.2;
    final signalPaint = Paint()
      ..color = AppTokens.signalRec.withValues(alpha: 0.85)
      ..strokeWidth = 1.4;
    final seen = <String>{};
    for (final edge in edges) {
      final fromId = edge.sourceId == centerId ? centerId : edge.targetId;
      final toId = edge.sourceId == centerId ? edge.targetId : edge.sourceId;
      final from = points[fromId];
      final to = points[toId];
      if (from == null || to == null) continue;
      final key = '${edge.sourceId}->${edge.targetId}';
      if (!seen.add(key)) continue;
      canvas.drawLine(
        from,
        to,
        edge.category.isSignal ? signalPaint : linePaint,
      );
    }
    final centerPaint = Paint()..color = AppTokens.inkPrimary;
    canvas.drawCircle(points[centerId]!, 6, centerPaint);
    final neighborPaint = Paint()..color = AppTokens.surface;
    final borderPaint = Paint()
      ..color = AppTokens.inkSecondary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    for (final neighbor in neighbors) {
      final point = points[neighbor.id]!;
      canvas.drawCircle(point, 5, neighborPaint);
      canvas.drawCircle(point, 5, borderPaint);
      final painter = TextPainter(
        text: TextSpan(
          text: neighbor.label,
          style: AppTheme.ui(size: 9.5, color: AppTokens.inkSecondary),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 92);
      final dx = (point.dx - painter.width / 2)
          .clamp(0.0, math.max(0.0, size.width - painter.width))
          .toDouble();
      final dy =
          (point.dy > size.height / 2
                  ? point.dy - painter.height - 9
                  : point.dy + 8)
              .clamp(0.0, math.max(0.0, size.height - painter.height))
              .toDouble();
      painter.paint(canvas, Offset(dx, dy));
    }
  }

  @override
  bool shouldRepaint(covariant _MiniGraphPainter oldDelegate) {
    return oldDelegate.centerId != centerId ||
        oldDelegate.edges != edges ||
        oldDelegate.neighbors != neighbors ||
        oldDelegate.points != points;
  }
}
