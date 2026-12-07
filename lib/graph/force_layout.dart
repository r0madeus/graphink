import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'graph_models.dart';

/// Pure Dart elastic force-directed layout engine backed by [Float64List] buffers.
///
/// Tuned for an Obsidian-like fluid feel:
/// - Soft-core repulsion prevents jitter when nodes pass near each other
/// - Full-strength interactive springs pull neighbors smoothly during node drag
/// - Uses an O(N log N) Barnes-Hut quadtree for graphs larger than 64 nodes
/// - Automatically cools and sleeps (`isSettled == true`) when idle
class ForceLayoutEngine {
  ForceLayoutEngine();

  static const int _barnesHutThreshold = 64;
  static const double _barnesHutTheta = 0.75;
  static const int _maxQuadDepth = 16;

  final List<String> _nodeIds = <String>[];
  final Map<String, int> _indexById = <String, int>{};

  Float64List _x = Float64List(0);
  Float64List _y = Float64List(0);
  Float64List _vx = Float64List(0);
  Float64List _vy = Float64List(0);

  List<(int, int)> _edgePairs = const <(int, int)>[];

  int? _pinnedIndex;
  final Set<int> _lockedIndices = <int>{};
  double _alpha = 1.0;
  bool _isSettled = true;

  bool get isSettled => _isSettled;
  int get nodeCount => _nodeIds.length;
  bool get hasLockedNodes => _lockedIndices.isNotEmpty;

  bool isLocked(String nodeId) {
    final i = _indexById[nodeId];
    return i != null && _lockedIndices.contains(i);
  }

  /// Re-initializes layout state for [graph], preserving existing coordinates
  /// and permanently honoring any user-arranged [lockedPositions].
  void syncGraph(
    GraphIndex graph, {
    Map<String, Offset> lockedPositions = const <String, Offset>{},
  }) {
    final previousPositions = <String, Offset>{};
    for (var i = 0; i < _nodeIds.length; i++) {
      previousPositions[_nodeIds[i]] = Offset(_x[i], _y[i]);
    }

    _nodeIds
      ..clear()
      ..addAll(graph.nodes.keys);
    _indexById.clear();
    _lockedIndices.clear();

    final n = _nodeIds.length;
    _x = Float64List(n);
    _y = Float64List(n);
    _vx = Float64List(n);
    _vy = Float64List(n);

    final goldenAngle = math.pi * (3 - math.sqrt(5));
    for (var i = 0; i < n; i++) {
      final id = _nodeIds[i];
      _indexById[id] = i;
      final locked = lockedPositions[id];
      if (locked != null) {
        _x[i] = locked.dx;
        _y[i] = locked.dy;
        _lockedIndices.add(i);
        continue;
      }
      final prev = previousPositions[id];
      if (prev != null) {
        _x[i] = prev.dx;
        _y[i] = prev.dy;
        continue;
      }

      // Spawn newly discovered nodes near an already-placed neighbor when possible.
      Offset? anchor;
      for (final neighborId in graph.neighborsOf(id)) {
        final neighborPos =
            lockedPositions[neighborId] ?? previousPositions[neighborId];
        if (neighborPos != null) {
          anchor = neighborPos;
          break;
        }
      }
      if (anchor != null) {
        final angle = i * goldenAngle;
        _x[i] = anchor.dx + 140.0 * math.cos(angle);
        _y[i] = anchor.dy + 140.0 * math.sin(angle);
      } else {
        final radius = 56.0 * math.sqrt(i + 1);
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

    final hasUnlocked = _lockedIndices.length < n;
    _alpha = (n > 1 && hasUnlocked) ? 1.0 : 0.0;
    _isSettled = n <= 1 || !hasUnlocked;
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

  /// Pins a node while the user drags it and keeps unlocked neighbors responsive.
  void pinNode(String nodeId, Offset position) {
    final i = _indexById[nodeId];
    if (i == null) return;
    _pinnedIndex = i;
    _x[i] = position.dx;
    _y[i] = position.dy;
    _vx[i] = 0;
    _vy[i] = 0;
    if (_lockedIndices.length < _nodeIds.length - 1) {
      reheat(0.65);
    }
  }

  /// Permanently locks [nodeId] at [position] so force physics never moves it.
  void lockNode(String nodeId, Offset position) {
    final i = _indexById[nodeId];
    if (i == null) return;
    _lockedIndices.add(i);
    _x[i] = position.dx;
    _y[i] = position.dy;
    _vx[i] = 0;
    _vy[i] = 0;
    if (_pinnedIndex == i) {
      _pinnedIndex = null;
    }
  }

  /// Unlocks a previously pinned node so force layout can reposition it.
  void unlockNode(String nodeId) {
    final i = _indexById[nodeId];
    if (i == null) return;
    _lockedIndices.remove(i);
    reheat(0.5);
  }

  /// Clears all user spatial locks and reheats for a fresh auto-arrange pass.
  void clearAllLocks() {
    _lockedIndices.clear();
    _pinnedIndex = null;
    reheat(1.0);
  }

  /// Releases the currently dragged node and lets unlocked nodes glide to rest.
  void unpinNode() {
    _pinnedIndex = null;
    if (_lockedIndices.length < _nodeIds.length) {
      reheat(0.35);
    }
  }

  /// Re-heats the simulation so unlocked nodes smoothly settle.
  void reheat([double alpha = 0.65]) {
    if (_nodeIds.length <= 1 || _lockedIndices.length >= _nodeIds.length) {
      _isSettled = true;
      return;
    }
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

    // Keep forces lively during interactive node dragging (Obsidian-like web).
    final isDragging = _pinnedIndex != null;
    final effectiveAlpha = isDragging ? math.max(_alpha, 0.72) : _alpha;

    const repulsionStrength = 26000.0;
    const softCoreSq = 560.0;
    const springRestLength = 165.0;
    const springStiffness = 0.052;
    const centerGravity = 0.010;
    const damping = 0.85;
    const maxSpeed = 24.0;

    // 1. Repulsion: exact pairwise for small graphs, Barnes-Hut for N > 64.
    if (n <= _barnesHutThreshold) {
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
          final force =
              (repulsionStrength / (distSq + softCoreSq)) * effectiveAlpha;
          final fx = (dx / dist) * force;
          final fy = (dy / dist) * force;

          _vx[i] += fx;
          _vy[i] += fy;
          _vx[j] -= fx;
          _vy[j] -= fy;
        }
      }
    } else {
      final root = _buildQuadtree(n);
      final repulsionScale = repulsionStrength * effectiveAlpha;
      for (var i = 0; i < n; i++) {
        _applyBarnesHutForce(root, i, repulsionScale, softCoreSq);
      }
    }

    // 2. Elastic Hooke spring attraction along edges.
    for (final (s, t) in _edgePairs) {
      final dx = _x[t] - _x[s];
      final dy = _y[t] - _y[s];
      final dist = math.sqrt(dx * dx + dy * dy).clamp(1.0, double.infinity);
      final displacement = dist - springRestLength;
      final force = displacement * springStiffness * effectiveAlpha;
      final fx = (dx / dist) * force;
      final fy = (dy / dist) * force;

      _vx[s] += fx;
      _vy[s] += fy;
      _vx[t] -= fx;
      _vy[t] -= fy;
    }

    // 3. Center gravity + integration + velocity clamping.
    var totalEnergy = 0.0;
    var activeUnlocked = 0;
    for (var i = 0; i < n; i++) {
      if (i == _pinnedIndex || _lockedIndices.contains(i)) {
        _vx[i] = 0;
        _vy[i] = 0;
        continue;
      }
      activeUnlocked++;

      _vx[i] = (_vx[i] - _x[i] * centerGravity * effectiveAlpha) * damping;
      _vy[i] = (_vy[i] - _y[i] * centerGravity * effectiveAlpha) * damping;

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

    if (isDragging) {
      return true;
    }

    if (activeUnlocked == 0) {
      _isSettled = true;
      return false;
    }

    _alpha *= 0.988;
    if (_alpha < 0.008 || (totalEnergy / activeUnlocked) < 0.008) {
      _isSettled = true;
      return false;
    }
    return true;
  }

  _QuadNode _buildQuadtree(int n) {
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

    final span = math.max(maxX - minX, maxY - minY);
    final halfSize = math.max(span * 0.5 + 1.0, 1.0);
    final root = _QuadNode(
      cx: (minX + maxX) * 0.5,
      cy: (minY + maxY) * 0.5,
      halfSize: halfSize,
    );

    for (var i = 0; i < n; i++) {
      _insertIntoQuad(root, i, _x[i], _y[i], 0);
    }
    return root;
  }

  void _insertIntoQuad(
    _QuadNode node,
    int bodyIndex,
    double bx,
    double by,
    int depth,
  ) {
    if (node.mass == 0) {
      node.mass = 1;
      node.comX = bx;
      node.comY = by;
      node.bodyIndex = bodyIndex;
      return;
    }

    final newMass = node.mass + 1;
    node.comX = (node.comX * node.mass + bx) / newMass;
    node.comY = (node.comY * node.mass + by) / newMass;
    node.mass = newMass;

    if (depth >= _maxQuadDepth) {
      node.bodyIndex = -1;
      return;
    }

    if (node.isLeaf) {
      final existingIdx = node.bodyIndex;
      if (existingIdx >= 0) {
        final ex = _x[existingIdx];
        final ey = _y[existingIdx];
        if ((ex - bx).abs() < 1e-6 && (ey - by).abs() < 1e-6) {
          node.bodyIndex = -1;
          return;
        }
        node.bodyIndex = -1;
        node.subdivide();
        _insertIntoChild(node, existingIdx, ex, ey, depth + 1);
      } else {
        return;
      }
    }

    _insertIntoChild(node, bodyIndex, bx, by, depth + 1);
  }

  void _insertIntoChild(
    _QuadNode parent,
    int bodyIndex,
    double bx,
    double by,
    int nextDepth,
  ) {
    final east = bx >= parent.cx ? 1 : 0;
    final south = by >= parent.cy ? 2 : 0;
    final quadrant = east | south;
    final child = parent.children![quadrant]!;
    _insertIntoQuad(child, bodyIndex, bx, by, nextDepth);
  }

  void _applyBarnesHutForce(
    _QuadNode node,
    int bodyIndex,
    double repulsionScale,
    double softCoreSq,
  ) {
    if (node.mass == 0) return;

    if (node.isLeaf && node.bodyIndex == bodyIndex) {
      return;
    }

    var dx = _x[bodyIndex] - node.comX;
    var dy = _y[bodyIndex] - node.comY;
    var distSq = dx * dx + dy * dy;

    if (node.isLeaf) {
      final effectiveMass =
          node.bodyIndex == -1 ? (node.mass - 1).toDouble() : node.mass.toDouble();
      if (effectiveMass <= 0) return;

      if (distSq < 1.0) {
        final angle = (bodyIndex % 8) * (math.pi / 4.0) + 0.35;
        dx = math.cos(angle);
        dy = math.sin(angle);
        distSq = 1.0;
      }
      final dist = math.sqrt(distSq);
      final force = (repulsionScale * effectiveMass) / (distSq + softCoreSq);
      _vx[bodyIndex] += (dx / dist) * force;
      _vy[bodyIndex] += (dy / dist) * force;
      return;
    }

    final width = node.halfSize * 2.0;
    if ((width * width) < (_barnesHutTheta * _barnesHutTheta * distSq) &&
        distSq >= 1.0) {
      final dist = math.sqrt(distSq);
      final force = (repulsionScale * node.mass) / (distSq + softCoreSq);
      _vx[bodyIndex] += (dx / dist) * force;
      _vy[bodyIndex] += (dy / dist) * force;
      return;
    }

    final children = node.children!;
    for (var q = 0; q < 4; q++) {
      final child = children[q];
      if (child != null && child.mass > 0) {
        _applyBarnesHutForce(child, bodyIndex, repulsionScale, softCoreSq);
      }
    }
  }

  /// Runs up to [maxTicks] synchronously (useful for initial warm-up & tests).
  void settle({int maxTicks = 180}) {
    for (var i = 0; i < maxTicks; i++) {
      if (!step()) break;
    }
  }
}

class _QuadNode {
  _QuadNode({
    required this.cx,
    required this.cy,
    required this.halfSize,
  });

  final double cx;
  final double cy;
  final double halfSize;

  int mass = 0;
  double comX = 0.0;
  double comY = 0.0;
  int bodyIndex = -1;
  List<_QuadNode?>? children;

  bool get isLeaf => children == null;

  void subdivide() {
    final quarter = halfSize * 0.5;
    children = <_QuadNode?>[
      _QuadNode(cx: cx - quarter, cy: cy - quarter, halfSize: quarter),
      _QuadNode(cx: cx + quarter, cy: cy - quarter, halfSize: quarter),
      _QuadNode(cx: cx - quarter, cy: cy + quarter, halfSize: quarter),
      _QuadNode(cx: cx + quarter, cy: cy + quarter, halfSize: quarter),
    ];
  }
}
