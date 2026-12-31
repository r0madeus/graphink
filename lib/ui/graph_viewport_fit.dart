import 'dart:math' as math;
import 'dart:ui';

/// Pure geometry for fitting a graph overview into the canvas viewport.
///
/// Kept separate from [GraphCanvas] so the mobile fit behavior can be unit
/// tested without pumping the full workspace shell.
class GraphViewportFit {
  const GraphViewportFit({required this.scale, required this.translation});

  final double scale;
  final Offset translation;

  /// Fits [positions] into [viewport].
  ///
  /// [worldPadding] is in graph-world units (kept for the desktop canvas);
  /// [screenPadding] is a fixed inset in logical pixels, which gives compact
  /// mobile screens a predictable margin regardless of graph scale.
  static GraphViewportFit compute({
    required Iterable<Offset> positions,
    required Size viewport,
    required double minScale,
    double maxScale = 1.35,
    double worldPadding = 0,
    double screenPadding = 0,
    double minWorldWidth = 1,
    double minWorldHeight = 1,
  }) {
    if (viewport.isEmpty) {
      return const GraphViewportFit(scale: 1, translation: Offset.zero);
    }
    var minX = double.infinity;
    var maxX = double.negativeInfinity;
    var minY = double.infinity;
    var maxY = double.negativeInfinity;
    for (final pos in positions) {
      if (pos.dx < minX) minX = pos.dx;
      if (pos.dx > maxX) maxX = pos.dx;
      if (pos.dy < minY) minY = pos.dy;
      if (pos.dy > maxY) maxY = pos.dy;
    }
    if (!minX.isFinite || !maxX.isFinite || !minY.isFinite || !maxY.isFinite) {
      return const GraphViewportFit(scale: 1, translation: Offset.zero);
    }

    final worldWidth = math.max(
      minWorldWidth,
      (maxX - minX) + worldPadding * 2,
    );
    final worldHeight = math.max(
      minWorldHeight,
      (maxY - minY) + worldPadding * 2,
    );
    final availableWidth = math.max(1.0, viewport.width - screenPadding * 2);
    final availableHeight = math.max(1.0, viewport.height - screenPadding * 2);
    final scale = math
        .min(availableWidth / worldWidth, availableHeight / worldHeight)
        .clamp(minScale, maxScale);
    final worldCenter = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    final viewportCenter = Offset(viewport.width / 2, viewport.height / 2);
    return GraphViewportFit(
      scale: scale,
      translation: viewportCenter - worldCenter * scale,
    );
  }
}
