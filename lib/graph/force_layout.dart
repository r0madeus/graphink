import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'graph_models.dart';

/// Pure Dart force-directed layout engine backed by [Float64List] buffers.
///
/// Automatically cools down and marks itself [isSettled] when kinetic energy
/// drops below the threshold so idle graphs consume zero CPU.
class ForceLayoutEngine {
  ForceLayoutEngine();

  final List<String> _nodeIds = <String>[];
  final Map<String, int> _indexById = <String, int>{};

  Float64List _x = Float64List(0);
  Float64List _y = Float64List(0);
  Float64List _vx = Float64List(0);
  Float64List _vy = Float64List(0);

  List<(int, int)> _edgePairs = const <(int, int)>[];

  int? _pinnedIndex;
  double _alpha = 1.0;
  bool _isSettled = true;

  bool get isSettled => _isSettled;
  int get nodeCount => _nodeIds.length;

  /// Re-initializes layout state for [graph], preserving existing coordinates
  /// for nodes that remained across reloads.
  void syncGraph(GraphIndex graph) {
    final previousPositions = <String, Offset>{};
    for (var i = 0; i < _nodeIds.length; i++) {
      previousPositions[_nodeIds[i]] = Offset(_x[i], _y[i]);
    }

    _nodeIds
      ..clear()
      ..addAll(graph.nodes.keys);
    _indexById.clear();

    final n = _nodeIds.length;
    _x = Float64List(n);
    _y = Float64List(n);
    _vx = Float64List(n);
    _vy = Float64List(n);

    final goldenAngle = math.pi * (3 - math.sqrt(5));
    for (var i = 0; i < n; i++) {
      final id = _nodeIds[i];
      _indexById[id] = i;
      final prev = previousPositions[id];
      if (prev != null) {
        _x[i] = prev.dx;
        _y[i] = prev.dy;
      } else {
        // Deterministic Vogel spiral avoids random jumpiness across runs.
        final radius = 48.0 * math.sqrt(i + 1);
        final angle = i * goldenAngle;
        _x[i] = radius * math.cos(angle);
        _y[i] = radius * math.sin(angle);
      }
    }

    final pairs = <(int, int)>[];
    for (final edge in graph.edges) {
      final s = _indexById[edge.sourceId];
      final t = _indexById[edge.targetId];
      if (s != null && t != null && s != t) {
        pairs.add((s, t));
      }
    }
    _edgePairs = pairs;
    _pinnedIndex = null;
    _alpha = n > 1 ? 1.0 : 0.0;
    _isSettled = n <= 1;
  }

  /// Returns current world coordinates for [nodeId].
  Offset? positionOf(String nodeId) {
    final i = _indexById[nodeId];
    if (i == null) return null;
    return Offset(_x[i], _y[i]);
  }

  /// Snapshot of all current node coordinates keyed by node ID.
  Map<String, Offset> snapshotPositions() {
    final map = <String, Offset>{};
    for (var i = 0; i < _nodeIds.length; i++) {
      map[_nodeIds[i]] = Offset(_x[i], _y[i]);
    }
    return map;
  }

  /// Pins a node while the user drags it and gently re-heats neighbors.
  void pinNode(String nodeId, Offset position) {
    final i = _indexById[nodeId];
    if (i == null) return;
    _pinnedIndex = i;
    _x[i] = position.dx;
    _y[i] = position.dy;
    _vx[i] = 0;
    _vy[i] = 0;
    reheat(0.35);
  }

  /// Releases the currently pinned node.
  void unpinNode() {
    _pinnedIndex = null;
  }

  /// Re-heats the simulation so nodes smoothly settle after interaction.
  void reheat([double alpha = 0.5]) {
    if (_nodeIds.length <= 1) return;
    if (alpha > _alpha) _alpha = alpha;
    _isSettled = false;
  }

  /// Advances the force simulation by one tick. Returns `true` if still moving.
  bool step() {
    final n = _nodeIds.length;
    if (n <= 1 || _isSettled) {
      _isSettled = true;
      return false;
    }

    const repulsionStrength = 26000.0;
    const springRestLength = 150.0;
    const springStiffness = 0.045;
    const centerGravity = 0.014;
    const damping = 0.82;
    const maxSpeed = 28.0;

    // 1. Coulomb repulsion: exact pairwise for small graphs, O(N log N)
    // Barnes-Hut quadtree approximation for larger graphs.
    if (n <= _barnesHutThreshold) {
      _applyPairwiseRepulsion(n, repulsionStrength);
    } else {
      _applyBarnesHutRepulsion(n, repulsionStrength);
    }

    // 2. Hooke spring attraction along edges.
    for (final (s, t) in _edgePairs) {
      final dx = _x[t] - _x[s];
      final dy = _y[t] - _y[s];
      final dist = math.sqrt(dx * dx + dy * dy).clamp(1.0, double.infinity);
      final displacement = dist - springRestLength;
      final force = displacement * springStiffness * _alpha;
      final fx = (dx / dist) * force;
      final fy = (dy / dist) * force;

      _vx[s] += fx;
      _vy[s] += fy;
      _vx[t] -= fx;
      _vy[t] -= fy;
    }

    // 3. Center gravity + integration + velocity clamping.
    var totalEnergy = 0.0;
    for (var i = 0; i < n; i++) {
      if (i == _pinnedIndex) {
        _vx[i] = 0;
        _vy[i] = 0;
        continue;
      }

      _vx[i] = (_vx[i] - _x[i] * centerGravity * _alpha) * damping;
      _vy[i] = (_vy[i] - _y[i] * centerGravity * _alpha) * damping;

      final speed = math.sqrt(_vx[i] * _vx[i] + _vy[i] * _vy[i]);
      if (speed > maxSpeed) {
        final scale = maxSpeed / speed;
        _vx[i] *= scale;
        _vy[i] *= scale;
      }

      _x[i] += _vx[i];
      _y[i] += _vy[i];
      totalEnergy += _vx[i] * _vx[i] + _vy[i] * _vy[i];
    }

    _alpha *= 0.985;
    if (_alpha < 0.012 || (totalEnergy / n) < 0.015) {
      _isSettled = true;
      return false;
    }
    return true;
  }

  static const int _barnesHutThreshold = 64;
  static const double _barnesHutTheta = 0.75;
  static const double _barnesHutThetaSq = _barnesHutTheta * _barnesHutTheta;

  void _applyPairwiseRepulsion(int n, double repulsionStrength) {
    for (var i = 0; i < n; i++) {
      final xi = _x[i];
      final yi = _y[i];
      for (var j = i + 1; j < n; j++) {
        var dx = xi - _x[j];
        var dy = yi - _y[j];
        var distSq = dx * dx + dy * dy;
        if (distSq < 1.0) {
          dx = 0.5;
          dy = -0.5;
          distSq = 1.0;
        }
        final dist = math.sqrt(distSq);
        final force = (repulsionStrength / distSq) * _alpha;
        final fx = (dx / dist) * force;
        final fy = (dy / dist) * force;

        _vx[i] += fx;
        _vy[i] += fy;
        _vx[j] -= fx;
        _vy[j] -= fy;
      }
    }
  }

  void _applyBarnesHutRepulsion(int n, double repulsionStrength) {
    var minX = _x[0];
    var maxX = _x[0];
    var minY = _y[0];
    var maxY = _y[0];
    for (var i = 1; i < n; i++) {
      final xi = _x[i];
      final yi = _y[i];
      if (xi < minX) minX = xi;
      if (xi > maxX) maxX = xi;
      if (yi < minY) minY = yi;
      if (yi > maxY) maxY = yi;
    }

    final cx = (minX + maxX) * 0.5;
    final cy = (minY + maxY) * 0.5;
    final span = math.max(maxX - minX, maxY - minY);
    final halfSize = math.max(span * 0.5, 0.5) + 1.0;

    final root = _QuadNode(cx, cy, halfSize, 0);
    for (var i = 0; i < n; i++) {
      root.insert(i, _x[i], _y[i], _x, _y);
    }

    final alphaStrength = repulsionStrength * _alpha;
    for (var i = 0; i < n; i++) {
      _accumulateQuadRepulsion(root, i, _x[i], _y[i], alphaStrength);
    }
  }

  void _accumulateQuadRepulsion(
    _QuadNode quad,
    int bodyIndex,
    double xi,
    double yi,
    double alphaStrength,
  ) {
    if (quad.mass <= 0.0) return;

    if (!quad.isInternal) {
      if (quad.bodyIndex == bodyIndex) return;

      var effMass = quad.mass;
      if (quad.bodyIndex < 0 && quad.contains(xi, yi)) {
        effMass -= 1.0;
        if (effMass <= 0.0) return;
      }

      var dx = xi - quad.comX;
      var dy = yi - quad.comY;
      var distSq = dx * dx + dy * dy;
      if (distSq < 1.0) {
        dx = (bodyIndex & 1) == 0 ? 0.5 : -0.5;
        dy = (bodyIndex & 2) == 0 ? -0.5 : 0.5;
        distSq = 1.0;
      }
      final dist = math.sqrt(distSq);
      final force = (alphaStrength * effMass) / distSq;
      _vx[bodyIndex] += (dx / dist) * force;
      _vy[bodyIndex] += (dy / dist) * force;
      return;
    }

    final dx = xi - quad.comX;
    final dy = yi - quad.comY;
    final distSq = dx * dx + dy * dy;
    final width = quad.halfSize * 2.0;

    if (distSq > 0.0 && (width * width) < _barnesHutThetaSq * distSq) {
      final effectiveDistSq = distSq < 1.0 ? 1.0 : distSq;
      final dist = math.sqrt(effectiveDistSq);
      final force = (alphaStrength * quad.mass) / effectiveDistSq;
      _vx[bodyIndex] += (dx / dist) * force;
      _vy[bodyIndex] += (dy / dist) * force;
      return;
    }

    final nw = quad.nw;
    if (nw != null) {
      _accumulateQuadRepulsion(nw, bodyIndex, xi, yi, alphaStrength);
    }
    final ne = quad.ne;
    if (ne != null) {
      _accumulateQuadRepulsion(ne, bodyIndex, xi, yi, alphaStrength);
    }
    final sw = quad.sw;
    if (sw != null) {
      _accumulateQuadRepulsion(sw, bodyIndex, xi, yi, alphaStrength);
    }
    final se = quad.se;
    if (se != null) {
      _accumulateQuadRepulsion(se, bodyIndex, xi, yi, alphaStrength);
    }
  }

  /// Runs up to [maxTicks] synchronously (useful for initial warm-up & tests).
  void settle({int maxTicks = 180}) {
    for (var i = 0; i < maxTicks; i++) {
      if (!step()) break;
    }
  }
}

/// Quadtree cell used by the Barnes-Hut repulsion pass.
///
/// Caps subdivision depth at [maxDepth] and merges leaf mass so degenerate
/// coincident coordinates can never trigger infinite recursion.
final class _QuadNode {
  _QuadNode(this.cx, this.cy, this.halfSize, this.depth);

  static const int maxDepth = 16;

  final double cx;
  final double cy;
  final double halfSize;
  final int depth;

  double mass = 0.0;
  double sumX = 0.0;
  double sumY = 0.0;
  double comX = 0.0;
  double comY = 0.0;

  bool isInternal = false;
  int bodyIndex = -1;

  _QuadNode? nw;
  _QuadNode? ne;
  _QuadNode? sw;
  _QuadNode? se;

  bool contains(double x, double y) {
    return x >= cx - halfSize &&
        x <= cx + halfSize &&
        y >= cy - halfSize &&
        y <= cy + halfSize;
  }

  void insert(int index, double x, double y, Float64List xs, Float64List ys) {
    if (mass == 0.0) {
      bodyIndex = index;
      sumX = x;
      sumY = y;
      mass = 1.0;
      comX = x;
      comY = y;
      return;
    }

    if (!isInternal) {
      if (depth >= maxDepth) {
        // Coincident or near-coincident nodes at max depth share merged mass.
        bodyIndex = -1;
        sumX += x;
        sumY += y;
        mass += 1.0;
        comX = sumX / mass;
        comY = sumY / mass;
        return;
      }

      isInternal = true;
      final existingIndex = bodyIndex;
      bodyIndex = -1;
      _insertIntoChild(existingIndex, xs[existingIndex], ys[existingIndex], xs, ys);
      _insertIntoChild(index, x, y, xs, ys);
      sumX += x;
      sumY += y;
      mass += 1.0;
      comX = sumX / mass;
      comY = sumY / mass;
      return;
    }

    _insertIntoChild(index, x, y, xs, ys);
    sumX += x;
    sumY += y;
    mass += 1.0;
    comX = sumX / mass;
    comY = sumY / mass;
  }

  void _insertIntoChild(
    int index,
    double x,
    double y,
    Float64List xs,
    Float64List ys,
  ) {
    final east = x >= cx;
    final south = y >= cy;
    final qHalf = halfSize * 0.5;
    final nextDepth = depth + 1;

    if (!east && !south) {
      (nw ??= _QuadNode(cx - qHalf, cy - qHalf, qHalf, nextDepth)).insert(
        index,
        x,
        y,
        xs,
        ys,
      );
    } else if (east && !south) {
      (ne ??= _QuadNode(cx + qHalf, cy - qHalf, qHalf, nextDepth)).insert(
        index,
        x,
        y,
        xs,
        ys,
      );
    } else if (!east && south) {
      (sw ??= _QuadNode(cx - qHalf, cy + qHalf, qHalf, nextDepth)).insert(
        index,
        x,
        y,
        xs,
        ys,
      );
    } else {
      (se ??= _QuadNode(cx + qHalf, cy + qHalf, qHalf, nextDepth)).insert(
        index,
        x,
        y,
        xs,
        ys,
      );
    }
  }
}
