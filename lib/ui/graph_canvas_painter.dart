part of 'graph_canvas.dart';

class _CanvasControlButton extends StatelessWidget {
  const _CanvasControlButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space2 + 2),
          child: Icon(
            icon,
            size: AppTokens.iconXs,
            color: AppTokens.inkSecondary,
          ),
        ),
      ),
    );
  }
}

class _ControlDivider extends StatelessWidget {
  const _ControlDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 0.75, height: 22, color: AppTokens.borderSubtle);
  }
}

class _GraphCanvasPainter extends CustomPainter {
  _GraphCanvasPainter({required this.state}) : super(repaint: state);

  final _CanvasRenderState state;

  double _nodeRadius(GraphNode node) {
    return _GraphCanvasState._nodeRadius(node);
  }

  bool get _isCardMode =>
      state.viewMode == GraphViewMode.lens ||
      state.scale >= _GraphCanvasState._cardZoomThreshold;

  /// Computes the point on a card's perimeter (plus 2px gap) along [dir].
  static Offset _boxPerimeterPoint(Offset center, Size size, Offset dir) {
    final hw = size.width / 2;
    final hh = size.height / 2;
    final tx = dir.dx.abs() > 1e-4 ? hw / dir.dx.abs() : double.infinity;
    final ty = dir.dy.abs() > 1e-4 ? hh / dir.dy.abs() : double.infinity;
    final t = math.min(tx, ty);
    return center + dir * (t + 2.0);
  }

  Map<String, Offset> _resolveVisualPositions(Map<String, Offset> base) {
    if (!state.ambientMotionActive || base.isEmpty) return base;
    final t = state.ambientTime;
    final result = <String, Offset>{};
    var idx = 0;
    for (final entry in base.entries) {
      final id = entry.key;
      final isPinned = id == state.draggedNodeId ||
          id == state.hoveredNodeId ||
          id == state.selectedNodeId ||
          state.lockedNodeIds.contains(id);
      if (isPinned) {
        result[id] = entry.value;
      } else {
        final phase = idx * 1.61803398875;
        final dx = math.sin(t * 0.48 + phase) * 2.0 +
            math.cos(t * 0.29 + phase * 1.7) * 0.7;
        final dy = math.cos(t * 0.41 + phase * 1.3) * 2.0 +
            math.sin(t * 0.25 + phase * 0.9) * 0.7;
        result[id] = entry.value.translate(dx, dy);
      }
      idx++;
    }
    return result;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final graph = state.graph;
    final visibleEdges = state.visibleEdges;
    final basePositions = state.positions;
    final scale = state.scale;
    final translation = state.translation;
    final viewMode = state.viewMode;
    final selectedNodeId = state.selectedNodeId;
    final hoveredNodeId = state.hoveredNodeId;
    final linkingSourceId = state.linkingSourceId;
    final linkingCursorWorld = state.linkingCursorWorld;
    final searchMatches = state.searchMatches;
    final contextTaggedIds = state.contextTaggedIds;
    final cardMode = _isCardMode;

    // Pure calm matte canvas background — no noisy grid lines.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppTokens.canvas,
    );

    if (graph == null || basePositions.isEmpty) return;

    final positions = _resolveVisualPositions(basePositions);

    // World-space visible bounds with generous margin for cards & labels.
    final margin = 220.0 / math.max(0.22, scale);
    final visibleWorld = Rect.fromLTRB(
      (-translation.dx) / scale - margin,
      (-translation.dy) / scale - margin,
      (size.width - translation.dx) / scale + margin,
      (size.height - translation.dy) / scale + margin,
    );

    canvas.save();
    canvas.transform(state.camera.storage);

    // Focus mode semantic zone guides.
    if (viewMode == GraphViewMode.lens && selectedNodeId != null) {
      _paintLensGuides(canvas);
    }

    final activeFocusId = hoveredNodeId ?? selectedNodeId;
    final focusNeighbors = activeFocusId == null
        ? const <String>{}
        : graph.neighborsOf(activeFocusId);

    // Group edges by unordered node pair so multiple connections between the
    // same two notes fan out gently without overlapping.
    final edgeGroups = <String, List<GraphEdge>>{};
    for (final edge in visibleEdges) {
      final a = edge.sourceId;
      final b = edge.targetId;
      final key = a.compareTo(b) <= 0 ? '$a|$b' : '$b|$a';
      edgeGroups.putIfAbsent(key, () => <GraphEdge>[]).add(edge);
    }

    final curveOffsets = <String, double>{};
    for (final group in edgeGroups.values) {
      if (group.length == 1) {
        curveOffsets[group.first.id] = 0.0;
        continue;
      }
      final count = group.length;
      for (var i = 0; i < count; i++) {
        final centered = i - (count - 1) / 2.0;
        final edge = group[i];
        final sign = edge.sourceId.compareTo(edge.targetId) <= 0 ? 1.0 : -1.0;
        curveOffsets[edge.id] = centered * 24.0 * sign;
      }
    }

    // Paint clean unified solid edges (no arrowheads).
    for (final edge in visibleEdges) {
      final start = positions[edge.sourceId];
      final end = positions[edge.targetId];
      if (start == null || end == null) continue;

      final edgeBounds = Rect.fromPoints(start, end);
      if (!visibleWorld.overlaps(edgeBounds)) continue;

      final sourceNode = graph.nodes[edge.sourceId];
      final targetNode = graph.nodes[edge.targetId];
      if (sourceNode == null || targetNode == null) continue;

      final isConnectedToFocus = activeFocusId != null &&
          (edge.sourceId == activeFocusId || edge.targetId == activeFocusId);
      final isDimmed = activeFocusId != null && !isConnectedToFocus;

      _paintEdge(
        canvas: canvas,
        edge: edge,
        sourceNode: sourceNode,
        targetNode: targetNode,
        start: start,
        end: end,
        isHighlighted: isConnectedToFocus,
        isDimmed: isDimmed,
        curveOffset: curveOffsets[edge.id] ?? 0.0,
        scale: scale,
        viewMode: viewMode,
        cardMode: cardMode,
      );
    }

    // Direct canvas link drag preview line (REC dashed signal while dragging).
    if (linkingSourceId != null && linkingCursorWorld != null) {
      final sourcePos = positions[linkingSourceId];
      final sourceNode = graph.nodes[linkingSourceId];
      if (sourcePos != null && sourceNode != null) {
        final targetSnap =
            hoveredNodeId != null && hoveredNodeId != linkingSourceId
                ? positions[hoveredNodeId]
                : null;
        final endPos = targetSnap ?? linkingCursorWorld;
        final delta = endPos - sourcePos;
        if (delta.distance > 12) {
          final dir = delta / delta.distance;
          final p0 = cardMode
              ? _boxPerimeterPoint(
                  sourcePos,
                  _GraphCanvasState._cardSizeFor(sourceNode),
                  dir,
                )
              : sourcePos + dir * (_nodeRadius(sourceNode) + 3);
          final previewPaint = Paint()
            ..color = AppTokens.signalRec
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5;
          _drawStyledSegment(
            canvas,
            p0,
            endPos,
            EdgeStrokeStyle.dashed,
            previewPaint,
          );
          // Drop target indicator when dragging to empty canvas to spawn a card.
          if (targetSnap == null && delta.distance > 42.0) {
            canvas.drawCircle(
              endPos,
              4.0,
              Paint()..color = AppTokens.signalRec,
            );
          }
        }
      }
    }

    // Paint concept nodes or Semantic Zoom cards (viewport culled).
    for (final entry in positions.entries) {
      if (!visibleWorld.contains(entry.value)) continue;
      final node = graph.nodes[entry.key];
      if (node == null) continue;

      final isSelected = entry.key == selectedNodeId;
      final isHovered = entry.key == hoveredNodeId;
      final isSearchMatch = searchMatches.contains(entry.key);
      final isNeighbor = focusNeighbors.contains(entry.key);
      final isLocked = state.lockedNodeIds.contains(entry.key);
      final isOutsideContextSlice = contextTaggedIds.isNotEmpty &&
          !contextTaggedIds.contains(entry.key);
      final isDimmed = isOutsideContextSlice ||
          (activeFocusId != null &&
              !isSelected &&
              !isHovered &&
              !isNeighbor &&
              !isSearchMatch);

      if (cardMode) {
        _paintCardNode(
          canvas: canvas,
          node: node,
          center: entry.value,
          isSelected: isSelected,
          isHovered: isHovered,
          isSearchMatch: isSearchMatch,
          isLocked: isLocked,
          isDimmed: isDimmed,
        );
      } else {
        _paintDotNode(
          canvas: canvas,
          node: node,
          center: entry.value,
          isSelected: isSelected,
          isHovered: isHovered,
          isNeighbor: isNeighbor,
          isSearchMatch: isSearchMatch,
          isDimmed: isDimmed,
          scale: scale,
        );
      }

      // Draw right-edge link handle on focused/hovered non-ghost node.
      if (!node.isGhost &&
          !isDimmed &&
          (isSelected || isHovered) &&
          linkingSourceId == null) {
        _paintLinkHandle(
          canvas: canvas,
          node: node,
          center: entry.value,
          cardMode: cardMode,
          isHandleHovered: state.hoveredHandleNodeId == node.id,
        );
      }
    }

    canvas.restore();
  }

  void _paintLinkHandle({
    required Canvas canvas,
    required GraphNode node,
    required Offset center,
    required bool cardMode,
    required bool isHandleHovered,
  }) {
    final pos = _GraphCanvasState._linkHandleWorldPos(node, center, cardMode);
    final r = isHandleHovered ? 5.5 : 4.2;
    canvas.drawCircle(
      pos,
      r,
      Paint()
        ..color = isHandleHovered ? AppTokens.signalRec : AppTokens.surface,
    );
    canvas.drawCircle(
      pos,
      r,
      Paint()
        ..color = isHandleHovered
            ? AppTokens.signalRec
            : AppTokens.inkSecondary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    // Tiny `+` cross inside the link handle.
    final crossPaint = Paint()
      ..color = isHandleHovered ? AppTokens.inkPrimary : AppTokens.inkSecondary
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(pos.dx - 2.0, pos.dy),
      Offset(pos.dx + 2.0, pos.dy),
      crossPaint,
    );
    canvas.drawLine(
      Offset(pos.dx, pos.dy - 2.0),
      Offset(pos.dx, pos.dy + 2.0),
      crossPaint,
    );
  }

  void _paintLensGuides(Canvas canvas) {
    final l10n = state.l10n;
    final guidePaint = Paint()
      ..color = AppTokens.border.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    canvas.drawLine(const Offset(-430, 0), const Offset(430, 0), guidePaint);
    canvas.drawLine(const Offset(0, -270), const Offset(0, 270), guidePaint);

    _drawWorldLabel(
      canvas,
      l10n?.guideBroader ?? 'Broader',
      const Offset(0, -276),
    );
    _drawWorldLabel(
      canvas,
      l10n?.guideNarrower ?? 'Narrower',
      const Offset(0, 274),
    );
    _drawWorldLabel(
      canvas,
      l10n?.guideBasisCause ?? 'Basis & cause',
      const Offset(-330, -160),
    );
    _drawWorldLabel(
      canvas,
      l10n?.guideExceptionContrast ?? 'Exception & contrast',
      const Offset(330, -160),
      color: AppTokens.signalRec.withValues(alpha: 0.8),
    );
  }

  void _drawWorldLabel(
    Canvas canvas,
    String text,
    Offset center, {
    Color? color,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: AppTheme.ui(
          size: AppTokens.textKicker,
          weight: FontWeight.w500,
          color: color ?? AppTokens.inkMuted,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  void _paintEdge({
    required Canvas canvas,
    required GraphEdge edge,
    required GraphNode sourceNode,
    required GraphNode targetNode,
    required Offset start,
    required Offset end,
    required bool isHighlighted,
    required bool isDimmed,
    required double curveOffset,
    required double scale,
    required GraphViewMode viewMode,
    required bool cardMode,
  }) {
    final delta = end - start;
    final dist = delta.distance;
    if (dist < 8) return;

    final dir = delta / dist;
    final perp = Offset(-dir.dy, dir.dx);

    final Offset p0;
    final Offset p2;
    if (cardMode) {
      p0 = _boxPerimeterPoint(
        start,
        _GraphCanvasState._cardSizeFor(sourceNode),
        dir,
      );
      p2 = _boxPerimeterPoint(
        end,
        _GraphCanvasState._cardSizeFor(targetNode),
        -dir,
      );
      // Skip drawing if the two cards overlap completely.
      if ((p2 - p0).dx * dir.dx + (p2 - p0).dy * dir.dy <= 4) return;
    } else {
      final sourceRadius = _nodeRadius(sourceNode);
      final targetRadius = _nodeRadius(targetNode);
      if (dist < sourceRadius + targetRadius + 4) return;
      p0 = start + dir * (sourceRadius + 2.0);
      p2 = end - dir * (targetRadius + 2.0);
    }

    final mid = Offset((p0.dx + p2.dx) / 2, (p0.dy + p2.dy) / 2) +
        perp * curveOffset;

    final Color baseColor;
    if (edge.category.isSignal) {
      baseColor = isDimmed
          ? AppTokens.signalRec.withValues(alpha: 0.16)
          : (isHighlighted
              ? AppTokens.signalRec
              : AppTokens.signalRec.withValues(alpha: 0.65));
    } else if (isHighlighted) {
      baseColor = AppTokens.inkPrimary.withValues(alpha: 0.85);
    } else if (isDimmed) {
      baseColor = AppTokens.border.withValues(alpha: 0.22);
    } else {
      baseColor = AppTokens.borderStrong.withValues(alpha: 0.58);
    }

    final strokePaint = Paint()
      ..color = baseColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = isHighlighted ? 1.4 : 0.95
      ..strokeCap = StrokeCap.round;

    // Single unified solid line — no dashes, no dots, no arrowheads.
    if (curveOffset == 0) {
      canvas.drawLine(p0, p2, strokePaint);
    } else {
      final path = Path()
        ..moveTo(p0.dx, p0.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, p2.dx, p2.dy);
      canvas.drawPath(path, strokePaint);
    }

    // Show relation labels in Card Mode (for readable Novak propositions),
    // on focused edges, in Focus mode, or during Study mode.
    final hidden = state.isEdgeLabelHidden(edge.id);
    final showLabel = edge.rawType != null &&
        !isDimmed &&
        (cardMode ||
            isHighlighted ||
            viewMode == GraphViewMode.lens ||
            scale >= 1.45 ||
            hidden);

    if (showLabel) {
      final l10n = state.l10n;
      final baseLabel = hidden
          ? '[ ??? ]'
          : (l10n != null && edge.rawType != null
              ? localizedRelationLabel(l10n, edge.rawType!)
              : edge.displayLabel);
      final cond = (!hidden && edge.note != null && edge.note!.trim().isNotEmpty)
          ? edge.note!.trim()
          : '';
      final shortCond =
          cond.length > 26 ? '${cond.substring(0, 24).trimRight()}…' : cond;
      final labelText =
          (cardMode && shortCond.isNotEmpty) ? '$baseLabel · $shortCond' : baseLabel;

      final labelPoint = curveOffset == 0
          ? Offset((p0.dx + p2.dx) / 2, (p0.dy + p2.dy) / 2)
          : Offset(
              0.25 * p0.dx + 0.5 * mid.dx + 0.25 * p2.dx,
              0.25 * p0.dy + 0.5 * mid.dy + 0.25 * p2.dy,
            );

      final tp = TextPainter(
        text: TextSpan(
          text: labelText,
          style: AppTheme.ui(
            size: 10,
            weight: FontWeight.w500,
            color: hidden || edge.category.isSignal
                ? AppTokens.signalRec
                : (isHighlighted
                    ? AppTokens.inkPrimary
                    : AppTokens.inkSecondary),
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 160);

      final bgRect = Rect.fromCenter(
        center: labelPoint,
        width: tp.width + 8,
        height: tp.height + 3,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          bgRect,
          const Radius.circular(AppTokens.radiusXs),
        ),
        Paint()..color = AppTokens.canvas.withValues(alpha: 0.92),
      );
      if (edge.category.isSignal || hidden) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            bgRect,
            const Radius.circular(AppTokens.radiusXs),
          ),
          Paint()
            ..color = AppTokens.signalRec.withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.7,
        );
      }
      tp.paint(
        canvas,
        Offset(labelPoint.dx - tp.width / 2, labelPoint.dy - tp.height / 2),
      );
    }
  }

  void _drawStyledSegment(
    Canvas canvas,
    Offset start,
    Offset end,
    EdgeStrokeStyle style,
    Paint paint,
  ) {
    if (style == EdgeStrokeStyle.solid) {
      canvas.drawLine(start, end, paint);
      return;
    }
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..lineTo(end.dx, end.dy);
    _drawStyledPath(canvas, path, style, paint);
  }

  void _drawStyledPath(
    Canvas canvas,
    Path path,
    EdgeStrokeStyle style,
    Paint paint,
  ) {
    if (style == EdgeStrokeStyle.solid) {
      canvas.drawPath(path, paint);
      return;
    }
    final dashLength = style == EdgeStrokeStyle.dashed ? 6.5 : 2.0;
    final gapLength = style == EdgeStrokeStyle.dashed ? 4.0 : 3.8;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gapLength;
      }
    }
  }

  /// Renders a sharp Monochrome + REC concept card when zoomed in or in Focus
  /// mode, surfacing the note's title and 1–2 line core summary right on the
  /// canvas for side-by-side comparison.
  void _paintCardNode({
    required Canvas canvas,
    required GraphNode node,
    required Offset center,
    required bool isSelected,
    required bool isHovered,
    required bool isSearchMatch,
    required bool isLocked,
    required bool isDimmed,
  }) {
    final sz = _GraphCanvasState._cardSizeFor(node);
    final rect = Rect.fromCenter(
      center: center,
      width: sz.width,
      height: sz.height,
    );
    final rrect = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(AppTokens.radiusSm),
    );
    final opacity = isDimmed ? 0.22 : 1.0;

    final fillColor = node.isGhost
        ? AppTokens.canvas
        : (isSelected || isHovered ? AppTokens.elevated : AppTokens.surface);
    final borderColor = isSearchMatch
        ? AppTokens.signalRec
        : (isSelected || isHovered
            ? AppTokens.inkPrimary
            : AppTokens.borderSubtle);

    canvas.drawRRect(
      rrect,
      Paint()..color = fillColor.withValues(alpha: opacity),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = borderColor.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (isSelected || isSearchMatch) ? 1.4 : 1.0,
    );

    // Top-right status dot: REC red for selected, subtle muted dot if pinned.
    if (isSelected) {
      canvas.drawCircle(
        Offset(rect.right - 8, rect.top + 8),
        2.6,
        Paint()..color = AppTokens.signalRec.withValues(alpha: opacity),
      );
    } else if (isLocked && !node.isGhost) {
      canvas.drawCircle(
        Offset(rect.right - 8, rect.top + 8),
        2.0,
        Paint()..color = AppTokens.inkMuted.withValues(alpha: opacity * 0.7),
      );
    }

    final hidden = state.isNodeLabelHidden(node.id);
    final titleText = hidden ? '••••••' : node.label;
    final titleColor = hidden
        ? AppTokens.signalRec
        : (node.isGhost ? AppTokens.inkMuted : AppTokens.inkPrimary);

    final titlePainter = TextPainter(
      text: TextSpan(
        text: titleText,
        style: hidden
            ? AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: titleColor.withValues(alpha: opacity),
                tabular: true,
              )
            : AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: titleColor.withValues(alpha: opacity),
              ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: sz.width - 26);

    const padX = 10.0;
    const padY = 8.0;
    titlePainter.paint(canvas, Offset(rect.left + padX, rect.top + padY));

    if (node.summary.isNotEmpty) {
      final summaryText = hidden ? '••••••••••••' : node.summary;
      final summaryPainter = TextPainter(
        text: TextSpan(
          text: summaryText,
          style: AppTheme.ui(
            size: 10.0,
            height: 1.32,
            color: (hidden ? AppTokens.inkMuted : AppTokens.inkSecondary)
                .withValues(alpha: opacity),
          ),
        ),
        maxLines: 2,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: sz.width - padX * 2);

      summaryPainter.paint(
        canvas,
        Offset(rect.left + padX, rect.top + padY + titlePainter.height + 4),
      );
    }
  }

  void _paintDotNode({
    required Canvas canvas,
    required GraphNode node,
    required Offset center,
    required bool isSelected,
    required bool isHovered,
    required bool isNeighbor,
    required bool isSearchMatch,
    required bool isDimmed,
    required double scale,
  }) {
    final radius = _nodeRadius(node);
    final opacity = isDimmed ? 0.16 : 1.0;

    // Subtle outer halo ring for selected, hovered, or search-matched nodes.
    if (isSelected || isSearchMatch || isHovered) {
      final haloColor = isSearchMatch
          ? AppTokens.signalRec
          : AppTokens.inkPrimary;
      canvas.drawCircle(
        center,
        radius + (isSelected || isSearchMatch ? 4.0 : 3.0),
        Paint()
          ..color = haloColor.withValues(
            alpha: opacity * (isSelected || isSearchMatch ? 0.65 : 0.35),
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }

    if (node.isGhost) {
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = AppTokens.canvas,
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = (isSelected || isHovered
                  ? AppTokens.inkPrimary
                  : AppTokens.inkMuted)
              .withValues(alpha: opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );
    } else {
      final fillColor = isSelected || isHovered
          ? AppTokens.accentPrimary
          : (isNeighbor
              ? AppTokens.inkPrimary.withValues(alpha: 0.85)
              : AppTokens.inkSecondary.withValues(alpha: 0.85));

      canvas.drawCircle(
        center,
        radius,
        Paint()..color = fillColor.withValues(alpha: opacity),
      );
    }

    if (isSelected) {
      canvas.drawCircle(
        center,
        2.5,
        Paint()..color = AppTokens.signalRec,
      );
    }

    final alwaysShowLabel =
        isSelected || isHovered || isSearchMatch || isNeighbor;
    final zoomLabelAlpha = alwaysShowLabel
        ? 1.0
        : ((scale - 0.36) / 0.24).clamp(0.0, 1.0);
    final finalLabelAlpha = opacity * zoomLabelAlpha;
    if (finalLabelAlpha <= 0.04) return;

    final hidden = state.isNodeLabelHidden(node.id);
    final labelText = hidden ? '••••••' : node.label;
    final baseLabelColor = hidden
        ? AppTokens.signalRec
        : (isSelected || isHovered
            ? AppTokens.inkPrimary
            : (node.isGhost ? AppTokens.inkMuted : AppTokens.inkSecondary));

    final tp = TextPainter(
      text: TextSpan(
        text: labelText,
        style: hidden
            ? AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: baseLabelColor.withValues(alpha: finalLabelAlpha),
                tabular: true,
              )
            : AppTheme.ui(
                size: AppTokens.textKicker,
                weight: isSelected || isHovered
                    ? FontWeight.w600
                    : FontWeight.w400,
                color: baseLabelColor.withValues(alpha: finalLabelAlpha),
              ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 160);

    tp.paint(
      canvas,
      Offset(center.dx - tp.width / 2, center.dy + radius + 5),
    );
  }

  @override
  bool shouldRepaint(covariant _GraphCanvasPainter oldDelegate) =>
      oldDelegate.state != state ||
      oldDelegate.state.paletteId != AppTokens.palette.id;
}

const List<String> _canvasRelationPresets = <String>[
  'parent',
  'child',
  'basis',
  'cause',
  'exception',
  'contrast',
];

