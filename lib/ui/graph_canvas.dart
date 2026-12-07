import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../graph/force_layout.dart';
import '../graph/graph_models.dart';
import '../graph/lens_layout.dart';
import '../l10n/app_localizations.dart';
import '../l10n/relation_labels.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Mutable render state shared between [_GraphCanvasState] and
/// [_GraphCanvasPainter] so physics ticks, drags, hovers, and smooth camera
/// glides repaint at 60/120fps without rebuilding the widget tree.
class _CanvasRenderState extends ChangeNotifier {
  GraphIndex? graph;
  AppLocalizations? l10n;
  List<GraphEdge> visibleEdges = const <GraphEdge>[];
  Map<String, Offset> positions = const <String, Offset>{};
  Set<String> lockedNodeIds = const <String>{};
  Matrix4 camera = Matrix4.identity();
  Offset translation = Offset.zero;
  double scale = 1.0;
  GraphViewMode viewMode = GraphViewMode.network;
  String? selectedNodeId;
  String? hoveredNodeId;
  String? hoveredHandleNodeId;
  String? draggedNodeId;
  String? linkingSourceId;
  Offset? linkingCursorWorld;
  Set<String> searchMatches = const <String>{};
  Set<String> contextTaggedIds = const <String>{};
  bool Function(String nodeId) isNodeLabelHidden = _neverHidden;
  bool Function(String edgeId) isEdgeLabelHidden = _neverHidden;
  double ambientTime = 0.0;
  bool ambientMotionActive = false;

  static bool _neverHidden(String _) => false;

  void notifyPaint() => notifyListeners();
}

/// Custom Matrix4 + CustomPainter spatial concept graph canvas.
///
/// Supports:
/// - Smooth damped cursor-centered wheel zoom and simultaneous pinch-zoom + pan
/// - Persistent spatial pinning (`.graphink/layout.json`) + one-shot auto-arrange
/// - Semantic Zoom: dot overview when zoomed out, Monochrome + REC concept cards
///   with core summary when zoomed in (`>= 82%`) or in Focus mode
/// - Canvas-first creation: double-click empty space to drop a card, or drag
///   from a card's right-edge link handle to connect or spawn a linked card
class GraphCanvas extends StatefulWidget {
  const GraphCanvas({
    required this.controller,
    this.bottomControlInset = AppTokens.space4,
    this.enableAmbientMotion = true,
    super.key,
  });

  final WorkspaceController controller;

  /// Extra bottom offset for the floating camera controls.
  final double bottomControlInset;

  /// Enables gentle Obsidian-style ambient sway on unlocked overview dots.
  final bool enableAmbientMotion;

  @override
  State<GraphCanvas> createState() => _GraphCanvasState();
}

class _GraphCanvasState extends State<GraphCanvas>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final ForceLayoutEngine _forceLayout = ForceLayoutEngine();
  final ContextLensLayout _lensLayout = const ContextLensLayout();
  final _CanvasRenderState _renderState = _CanvasRenderState();
  final ValueNotifier<double> _zoomPercentNotifier = ValueNotifier<double>(1.0);
  final ValueNotifier<MouseCursor> _cursorNotifier =
      ValueNotifier<MouseCursor>(SystemMouseCursors.grab);

  late final Ticker _ticker;

  /// Current and target camera state for smooth damped interpolation.
  double _scale = 1.0;
  Offset _translation = Offset.zero;
  double _targetScale = 1.0;
  Offset _targetTranslation = Offset.zero;
  bool _hasInitializedCamera = false;
  bool _reduceMotion = false;
  double _ambientTime = 0.0;
  Duration _lastTickElapsed = Duration.zero;

  Size _viewportSize = Size.zero;
  GraphIndex? _lastGraph;
  String _lastVaultPath = '';
  GraphViewMode? _lastViewMode;
  String? _lastLensCenterId;
  int _lastLensDepth = 1;
  int _lastFitRequestCount = 0;
  int _lastAutoArrangeCount = 0;

  String? _hoveredNodeId;
  String? _hoveredHandleNodeId;
  String? _draggedNodeId;
  String? _linkingSourceId;
  String? _linkingTargetId;
  Offset? _linkingCursorWorld;
  Offset? _lastFocalPoint;
  double _scaleStartZoom = 1.0;

  Map<String, Offset> _activePositions = const <String, Offset>{};

  static const double _minScale = 0.22;
  static const double _maxScale = 3.5;
  static const double _cameraLerp = 0.24;
  static const double _cardZoomThreshold = 0.82;
  static const double _cardWidth = 176.0;
  static const double _cardHeightFull = 74.0;
  static const double _cardHeightCompact = 46.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick);
    _lastFitRequestCount = widget.controller.fitRequestCount;
    _lastAutoArrangeCount = widget.controller.autoArrangeRequestCount;
    widget.controller.addListener(_onControllerChanged);
    _syncFromController(warmUp: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextReduce = MediaQuery.disableAnimationsOf(context);
    if (nextReduce != _reduceMotion) {
      _reduceMotion = nextReduce;
      if (_needsTick) {
        _startTicker();
      } else {
        _stopTicker();
      }
      _pushRenderState();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.inactive) {
      _stopTicker();
    } else if (state == AppLifecycleState.resumed) {
      if (_needsTick) {
        _startTicker();
      }
    }
  }

  @override
  void didUpdateWidget(covariant GraphCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _lastFitRequestCount = widget.controller.fitRequestCount;
      _lastAutoArrangeCount = widget.controller.autoArrangeRequestCount;
      _syncFromController(warmUp: true);
    } else if (oldWidget.enableAmbientMotion != widget.enableAmbientMotion) {
      if (_needsTick) {
        _startTicker();
      } else {
        _stopTicker();
      }
      _pushRenderState();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onControllerChanged);
    _ticker.dispose();
    _renderState.dispose();
    _zoomPercentNotifier.dispose();
    _cursorNotifier.dispose();
    super.dispose();
  }

  bool get _isCardMode =>
      widget.controller.viewMode == GraphViewMode.lens ||
      _scale >= _cardZoomThreshold;

  static Size _cardSizeFor(GraphNode node) {
    return Size(
      _cardWidth,
      node.summary.isNotEmpty ? _cardHeightFull : _cardHeightCompact,
    );
  }

  static Offset _linkHandleWorldPos(
    GraphNode node,
    Offset center,
    bool isCardMode,
  ) {
    if (isCardMode) {
      return Offset(center.dx + _cardWidth / 2 + 8.0, center.dy);
    }
    return Offset(center.dx + _nodeRadius(node) + 11.0, center.dy);
  }

  bool get _isAmbientSwayActive =>
      widget.enableAmbientMotion &&
      !_reduceMotion &&
      widget.controller.viewMode == GraphViewMode.network &&
      !_isCardMode &&
      !_forceLayout.hasLockedNodes &&
      _activePositions.length > 1;

  bool get _isCameraAnimating =>
      (_targetScale - _scale).abs() > 0.0008 ||
      (_targetTranslation - _translation).distance > 0.35;

  bool get _needsTick =>
      _isCameraAnimating ||
      _isAmbientSwayActive ||
      (widget.controller.viewMode == GraphViewMode.network &&
          !_forceLayout.isSettled);

  void _onControllerChanged() {
    if (_lastFitRequestCount != widget.controller.fitRequestCount) {
      _lastFitRequestCount = widget.controller.fitRequestCount;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitToView(animate: true);
      });
    }
    if (_lastAutoArrangeCount != widget.controller.autoArrangeRequestCount) {
      _lastAutoArrangeCount = widget.controller.autoArrangeRequestCount;
      _forceLayout.clearAllLocks();
      if (widget.controller.graph.nodeCount <= 120) {
        _forceLayout.settle(maxTicks: 40);
        _forceLayout.reheat(0.5);
      }
      _activePositions = _forceLayout.snapshotPositions();
      _startTicker();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitToView(animate: true);
      });
    }
    _syncFromController(warmUp: false);
    _pushRenderState();
  }

  void _syncFromController({required bool warmUp}) {
    final controller = widget.controller;
    final graphChanged = !identical(_lastGraph, controller.graph);
    final vaultChanged = _lastVaultPath != controller.snapshot.rootPath;
    final modeChanged = _lastViewMode != controller.viewMode;
    final lensCenterChanged = controller.viewMode == GraphViewMode.lens &&
        _lastLensCenterId != controller.selectedNodeId;
    final lensDepthChanged = controller.viewMode == GraphViewMode.lens &&
        _lastLensDepth != controller.lensDepth;

    if (graphChanged) {
      _lastGraph = controller.graph;
      _lastVaultPath = controller.snapshot.rootPath;
      final pinned = controller.pinnedPositions;
      _forceLayout.syncGraph(controller.graph, lockedPositions: pinned);
      if (!_forceLayout.isSettled) {
        if (widget.enableAmbientMotion &&
            controller.graph.nodeCount <= 120 &&
            pinned.isEmpty) {
          _forceLayout.settle(maxTicks: 28);
          _forceLayout.reheat(0.55);
        } else if (warmUp || controller.graph.nodeCount <= 120) {
          _forceLayout.settle(maxTicks: 120);
        }
      }
      if (vaultChanged || !_hasInitializedCamera) {
        _hasInitializedCamera = false;
      }
    }

    _lastViewMode = controller.viewMode;

    if (controller.viewMode == GraphViewMode.lens) {
      final centerId = controller.selectedNodeId;
      _lastLensCenterId = centerId;
      _lastLensDepth = controller.lensDepth;
      _activePositions = centerId == null
          ? const <String, Offset>{}
          : _lensLayout.compute(
              graph: controller.graph,
              centerId: centerId,
              depth: controller.lensDepth,
            );
      if (modeChanged || lensCenterChanged || lensDepthChanged || graphChanged) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _fitToView(animate: _hasInitializedCamera);
        });
      }
      if (!_needsTick) {
        _stopTicker();
      }
    } else {
      _lastLensCenterId = null;
      _activePositions = _forceLayout.snapshotPositions();
      if (_needsTick) {
        _startTicker();
      } else {
        _stopTicker();
      }
      if (modeChanged || vaultChanged || !_hasInitializedCamera) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _fitToView(animate: _hasInitializedCamera);
        });
      }
    }
    _pushRenderState();
  }

  void _pushRenderState() {
    final controller = widget.controller;
    _renderState
      ..graph = controller.graph
      ..visibleEdges = controller.visibleEdges
      ..positions = _activePositions
      ..lockedNodeIds = controller.pinnedPositions.keys.toSet()
      ..camera = _buildCameraMatrix(_scale, _translation)
      ..translation = _translation
      ..scale = _scale
      ..viewMode = controller.viewMode
      ..selectedNodeId = controller.selectedNodeId
      ..hoveredNodeId = _linkingTargetId ?? _hoveredNodeId
      ..hoveredHandleNodeId = _hoveredHandleNodeId
      ..draggedNodeId = _draggedNodeId
      ..linkingSourceId = _linkingSourceId
      ..linkingCursorWorld = _linkingCursorWorld
      ..searchMatches = controller.searchMatchedNodeIds
      ..contextTaggedIds = controller.contextTaggedNodeIds
      ..isNodeLabelHidden = controller.isNodeLabelHidden
      ..isEdgeLabelHidden = controller.isEdgeLabelHidden
      ..ambientTime = _ambientTime
      ..ambientMotionActive = _isAmbientSwayActive;
    _renderState.notifyPaint();
    if ((_zoomPercentNotifier.value - _scale).abs() > 0.005) {
      _zoomPercentNotifier.value = _scale;
    }
  }

  Matrix4 _buildCameraMatrix(double scale, Offset translation) {
    return Matrix4.identity()
      ..translateByDouble(translation.dx, translation.dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  void _updateCursor() {
    final next = _linkingSourceId != null || _hoveredHandleNodeId != null
        ? SystemMouseCursors.precise
        : (_draggedNodeId != null
            ? SystemMouseCursors.grabbing
            : (_hoveredNodeId != null
                ? SystemMouseCursors.click
                : SystemMouseCursors.grab));
    if (_cursorNotifier.value != next) {
      _cursorNotifier.value = next;
    }
  }

  void _startTicker() {
    if (!_ticker.isActive) {
      _lastTickElapsed = Duration.zero;
      _ticker.start();
    }
  }

  void _stopTicker() {
    if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    var didChange = false;
    final dtSec = _lastTickElapsed == Duration.zero
        ? 0.016
        : ((elapsed - _lastTickElapsed).inMicroseconds / 1e6)
            .clamp(0.0, 0.05);
    _lastTickElapsed = elapsed;

    if (widget.controller.viewMode == GraphViewMode.network &&
        !_forceLayout.isSettled) {
      _forceLayout.step();
      _activePositions = _forceLayout.snapshotPositions();
      didChange = true;
    }

    if (_isAmbientSwayActive) {
      _ambientTime += dtSec;
      didChange = true;
    }

    if (_isCameraAnimating) {
      final ds = _targetScale - _scale;
      final dt = _targetTranslation - _translation;
      if (ds.abs() <= 0.0008 && dt.distance <= 0.35) {
        _scale = _targetScale;
        _translation = _targetTranslation;
      } else {
        _scale += ds * _cameraLerp;
        _translation += dt * _cameraLerp;
      }
      didChange = true;
    }

    if (didChange) {
      _pushRenderState();
    }

    if (!_needsTick) {
      _stopTicker();
    }
  }

  Offset _screenToWorld(Offset screenPoint) {
    return Offset(
      (screenPoint.dx - _translation.dx) / _scale,
      (screenPoint.dy - _translation.dy) / _scale,
    );
  }

  void _fitToView({bool animate = true}) {
    if (_viewportSize.isEmpty || _activePositions.isEmpty) return;

    var minX = double.infinity;
    var maxX = double.negativeInfinity;
    var minY = double.infinity;
    var maxY = double.negativeInfinity;

    for (final pos in _activePositions.values) {
      if (pos.dx < minX) minX = pos.dx;
      if (pos.dx > maxX) maxX = pos.dx;
      if (pos.dy < minY) minY = pos.dy;
      if (pos.dy > maxY) maxY = pos.dy;
    }

    final pad = widget.controller.viewMode == GraphViewMode.lens ? 148.0 : 124.0;
    final worldWidth = math.max(220.0, (maxX - minX) + pad * 2);
    final worldHeight = math.max(160.0, (maxY - minY) + pad * 2);

    final nextScale = math
        .min(_viewportSize.width / worldWidth, _viewportSize.height / worldHeight)
        .clamp(_minScale, 1.35);

    final worldCenter = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    final viewportCenter = Offset(
      _viewportSize.width / 2,
      _viewportSize.height / 2,
    );
    final nextTranslation = viewportCenter - worldCenter * nextScale;

    _targetScale = nextScale;
    _targetTranslation = nextTranslation;
    _hasInitializedCamera = true;

    if (!animate) {
      _scale = nextScale;
      _translation = nextTranslation;
      _pushRenderState();
    } else {
      _startTicker();
    }
  }

  void _zoomAt(Offset focalScreenPoint, double factor, {bool animate = true}) {
    final nextScale = (_targetScale * factor).clamp(_minScale, _maxScale);
    if ((nextScale - _targetScale).abs() < 0.0001) return;

    final worldAtTarget = Offset(
      (focalScreenPoint.dx - _targetTranslation.dx) / _targetScale,
      (focalScreenPoint.dy - _targetTranslation.dy) / _targetScale,
    );
    _targetScale = nextScale;
    _targetTranslation = focalScreenPoint - worldAtTarget * nextScale;

    if (!animate) {
      _scale = _targetScale;
      _translation = _targetTranslation;
      _pushRenderState();
    } else {
      _startTicker();
    }
  }

  static double _nodeRadius(GraphNode node) {
    return (5.5 + math.sqrt(node.degree) * 2.1).clamp(5.5, 13.0);
  }

  bool get _isCompactViewport =>
      _viewportSize.width > 0 && _viewportSize.width < 600;

  String? _hitTestLinkHandle(Offset screenPoint) {
    final candidates = <String>{
      if (_hoveredNodeId != null) _hoveredNodeId!,
      if (widget.controller.selectedNodeId != null)
        widget.controller.selectedNodeId!,
    };
    if (candidates.isEmpty) return null;

    final worldPoint = _screenToWorld(screenPoint);
    final graph = widget.controller.graph;
    final cardMode = _isCardMode;
    final hitRadius = (_isCompactViewport ? 18.0 : 11.0) / _scale;

    for (final id in candidates) {
      final node = graph.nodes[id];
      final center = _activePositions[id];
      if (node == null || center == null || node.isGhost) continue;
      final handlePos = _linkHandleWorldPos(node, center, cardMode);
      if ((worldPoint - handlePos).distance <= hitRadius) {
        return id;
      }
    }
    return null;
  }

  String? _hitTestNode(Offset screenPoint) {
    final worldPoint = _screenToWorld(screenPoint);
    final graph = widget.controller.graph;
    final touchPadding = _isCompactViewport ? 18.0 : 9.0;
    final cardMode = _isCardMode;

    // Check in reverse paint order so topmost nodes win hits.
    for (final entry in _activePositions.entries.toList().reversed) {
      final node = graph.nodes[entry.key];
      if (node == null) continue;
      if (cardMode) {
        final sz = _cardSizeFor(node);
        final extra = _isCompactViewport ? (10.0 / _scale) : 3.0;
        final rect = Rect.fromCenter(
          center: entry.value,
          width: sz.width + extra * 2,
          height: sz.height + extra * 2,
        );
        if (rect.contains(worldPoint)) {
          return entry.key;
        }
      } else {
        final hitRadius =
            math.max(_nodeRadius(node), 10.5) + (touchPadding / _scale);
        if ((worldPoint - entry.value).distance <= hitRadius) {
          return entry.key;
        }
      }
    }
    return null;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final zoomFactor =
          math.pow(1.0018, -event.scrollDelta.dy).toDouble().clamp(0.75, 1.35);
      _zoomAt(event.localPosition, zoomFactor, animate: true);
    }
  }

  bool get _shouldLinkOnDrag =>
      widget.controller.isLinkMode || HardwareKeyboard.instance.isShiftPressed;

  void _handleScaleStart(ScaleStartDetails details) {
    // Snap any ongoing camera glide so direct gestures feel 1:1 immediate.
    _targetScale = _scale;
    _targetTranslation = _translation;
    _lastFocalPoint = details.localFocalPoint;
    _scaleStartZoom = _scale;

    if (details.pointerCount == 1) {
      // 1. Direct link handle drag (no mode toggle or Shift key required).
      final handleId = _hitTestLinkHandle(details.localFocalPoint);
      if (handleId != null) {
        _linkingSourceId = handleId;
        _linkingTargetId = null;
        _linkingCursorWorld = _screenToWorld(details.localFocalPoint);
        _updateCursor();
        _pushRenderState();
        return;
      }

      final hitId = _hitTestNode(details.localFocalPoint);
      if (hitId != null && _shouldLinkOnDrag) {
        final node = widget.controller.graph.nodes[hitId];
        if (node != null && !node.isGhost) {
          _linkingSourceId = hitId;
          _linkingTargetId = null;
          _linkingCursorWorld = _screenToWorld(details.localFocalPoint);
          _updateCursor();
          _pushRenderState();
          return;
        }
      }
      if (hitId != null && widget.controller.viewMode == GraphViewMode.network) {
        _draggedNodeId = hitId;
        _forceLayout.pinNode(hitId, _screenToWorld(details.localFocalPoint));
        _updateCursor();
        if (_needsTick) {
          _startTicker();
        }
      }
    }
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    if (_linkingSourceId != null && details.pointerCount == 1) {
      final worldPos = _screenToWorld(details.localFocalPoint);
      final hitTarget = _hitTestNode(details.localFocalPoint);
      _linkingCursorWorld = worldPos;
      _linkingTargetId =
          (hitTarget != null && hitTarget != _linkingSourceId) ? hitTarget : null;
      _pushRenderState();
      return;
    }

    if (_draggedNodeId != null && details.pointerCount == 1) {
      final worldPos = _screenToWorld(details.localFocalPoint);
      _forceLayout.pinNode(_draggedNodeId!, worldPos);
      _activePositions = _forceLayout.snapshotPositions();
      _pushRenderState();
      return;
    }

    // Release node drag if user adds a second finger for pinch-zoom.
    if (_draggedNodeId != null && details.pointerCount > 1) {
      _forceLayout.unpinNode();
      _draggedNodeId = null;
      _updateCursor();
    }

    final previousFocal = _lastFocalPoint ?? details.localFocalPoint;
    final panDelta = details.localFocalPoint - previousFocal;

    if (details.scale != 1.0) {
      final nextScale =
          (_scaleStartZoom * details.scale).clamp(_minScale, _maxScale);
      final worldBefore = _screenToWorld(previousFocal);
      _scale = nextScale;
      _translation = details.localFocalPoint - worldBefore * _scale;
      _targetScale = _scale;
      _targetTranslation = _translation;
      _pushRenderState();
      _lastFocalPoint = details.localFocalPoint;
      return;
    }

    if (panDelta != Offset.zero) {
      _translation += panDelta;
      _targetTranslation = _translation;
      _pushRenderState();
    }
    _lastFocalPoint = details.localFocalPoint;
  }

  void _handleScaleEnd(ScaleEndDetails details) {
    if (_linkingSourceId != null) {
      final sourceId = _linkingSourceId!;
      final targetId = _linkingTargetId;
      final dropWorld = _linkingCursorWorld;
      final sourcePos = _activePositions[sourceId];
      _linkingSourceId = null;
      _linkingTargetId = null;
      _linkingCursorWorld = null;
      _updateCursor();
      _pushRenderState();
      if (targetId != null && targetId != sourceId) {
        _promptLinkRelationType(sourceId, targetId);
      } else if (dropWorld != null &&
          sourcePos != null &&
          (dropWorld - sourcePos).distance > 42.0 &&
          widget.controller.viewMode == GraphViewMode.network) {
        _promptCreateLinkedCard(sourceId, dropWorld);
      }
      _lastFocalPoint = null;
      return;
    }

    if (_draggedNodeId != null) {
      final draggedId = _draggedNodeId!;
      final finalPos = _forceLayout.positionOf(draggedId);
      if (finalPos != null) {
        _forceLayout.lockNode(draggedId, finalPos);
        widget.controller.pinNodePosition(draggedId, finalPos);
      } else {
        _forceLayout.unpinNode();
      }
      _draggedNodeId = null;
      _activePositions = _forceLayout.snapshotPositions();
      _updateCursor();
      _pushRenderState();
    }
    _lastFocalPoint = null;
  }

  Future<void> _promptLinkRelationType(String sourceId, String targetId) async {
    final source = widget.controller.graph.nodes[sourceId];
    final target = widget.controller.graph.nodes[targetId];
    if (source == null || target == null) return;

    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _ConnectRelationDialog(
        sourceLabel: source.label,
        targetLabel: target.label,
      ),
    );

    if (result != null && result.$1.isNotEmpty) {
      await widget.controller.addTypedRelation(
        sourceId: sourceId,
        relationType: result.$1,
        targetTitle: target.label,
        note: result.$2.trim().isEmpty ? null : result.$2.trim(),
      );
    }
  }

  Future<void> _promptQuickCardAt(Offset worldPos) async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _QuickCardDialog(),
    );
    if (result == null || result.$1.trim().isEmpty) return;

    await widget.controller.createNote(
      title: result.$1,
      summary: result.$2,
      initialPosition: worldPos,
      openDrawer: false,
    );
  }

  Future<void> _promptCreateLinkedCard(
    String sourceId,
    Offset dropWorldPos,
  ) async {
    final source = widget.controller.graph.nodes[sourceId];
    if (source == null) return;

    final result = await showDialog<(String, String, String, String)>(
      context: context,
      builder: (_) => _QuickLinkedCardDialog(sourceLabel: source.label),
    );
    if (result == null || result.$1.trim().isEmpty) return;

    final (title, summary, relationType, conditionNote) = result;
    final createdId = await widget.controller.createNote(
      title: title,
      summary: summary,
      initialPosition: dropWorldPos,
      openDrawer: false,
    );
    if (createdId != null && relationType.isNotEmpty) {
      final createdNode = widget.controller.graph.nodes[createdId];
      await widget.controller.addTypedRelation(
        sourceId: sourceId,
        relationType: relationType,
        targetTitle: createdNode?.label ?? title,
        note: conditionNote.trim().isEmpty ? null : conditionNote.trim(),
      );
      widget.controller.selectNode(createdId, openDrawer: false);
    }
  }

  void _handleTapUp(TapUpDetails details) {
    final hitId = _hitTestNode(details.localPosition);
    if (hitId != null) {
      widget.controller.selectNode(hitId);
    } else {
      widget.controller.selectNode(null, openDrawer: false);
    }
  }

  void _handleDoubleTapDown(TapDownDetails details) {
    final hitId = _hitTestNode(details.localPosition);
    if (hitId != null) {
      widget.controller.focusNodeInLens(hitId);
    } else if (widget.controller.viewMode == GraphViewMode.network) {
      _promptQuickCardAt(_screenToWorld(details.localPosition));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_renderState.l10n != l10n) {
      _renderState.l10n = l10n;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final nextSize = constraints.biggest;
        if (nextSize != _viewportSize) {
          _viewportSize = nextSize;
          if (!_hasInitializedCamera && _activePositions.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _fitToView(animate: false);
            });
          }
        }

        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                onPointerSignal: _handlePointerSignal,
                child: ValueListenableBuilder<MouseCursor>(
                  valueListenable: _cursorNotifier,
                  builder: (context, cursor, child) {
                    return MouseRegion(
                      cursor: cursor,
                      onHover: (event) {
                        final handleHit =
                            _hitTestLinkHandle(event.localPosition);
                        final nodeHit = handleHit ??
                            _hitTestNode(event.localPosition);
                        if (nodeHit != _hoveredNodeId ||
                            handleHit != _hoveredHandleNodeId) {
                          _hoveredNodeId = nodeHit;
                          _hoveredHandleNodeId = handleHit;
                          _updateCursor();
                          _pushRenderState();
                        }
                      },
                      onExit: (_) {
                        if (_hoveredNodeId != null ||
                            _hoveredHandleNodeId != null) {
                          _hoveredNodeId = null;
                          _hoveredHandleNodeId = null;
                          _updateCursor();
                          _pushRenderState();
                        }
                      },
                      child: child,
                    );
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: _handleScaleStart,
                    onScaleUpdate: _handleScaleUpdate,
                    onScaleEnd: _handleScaleEnd,
                    onTapUp: _handleTapUp,
                    onDoubleTapDown: _handleDoubleTapDown,
                    onDoubleTap: () {},
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _GraphCanvasPainter(state: _renderState),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Bottom-left minimal camera controls
            Positioned(
              left: AppTokens.space4,
              bottom: widget.bottomControlInset,
              child: Container(
                decoration: BoxDecoration(
                  color: AppTokens.surface.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  border: Border.all(color: AppTokens.border, width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _CanvasControlButton(
                      icon: LucideIcons.plus,
                      tooltip: l10n.zoomInTooltip,
                      onPressed: () => _zoomAt(
                        Offset(
                          _viewportSize.width / 2,
                          _viewportSize.height / 2,
                        ),
                        1.25,
                      ),
                    ),
                    const _ControlDivider(),
                    _CanvasControlButton(
                      icon: LucideIcons.minus,
                      tooltip: l10n.zoomOutTooltip,
                      onPressed: () => _zoomAt(
                        Offset(
                          _viewportSize.width / 2,
                          _viewportSize.height / 2,
                        ),
                        0.8,
                      ),
                    ),
                    const _ControlDivider(),
                    _CanvasControlButton(
                      icon: LucideIcons.maximize2,
                      tooltip: l10n.fitViewTooltip,
                      onPressed: () => _fitToView(animate: true),
                    ),
                    if (widget.controller.viewMode == GraphViewMode.network) ...[
                      const _ControlDivider(),
                      _CanvasControlButton(
                        icon: LucideIcons.layoutGrid,
                        tooltip: l10n.autoArrangeTooltip,
                        onPressed: widget.controller.requestAutoArrange,
                      ),
                    ],
                    const _ControlDivider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space2,
                      ),
                      child: ValueListenableBuilder<double>(
                        valueListenable: _zoomPercentNotifier,
                        builder: (context, scale, _) {
                          return Text(
                            '${(scale * 100).round()}%',
                            style: AppTheme.mono(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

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
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space2),
          child: Icon(icon, size: 13, color: AppTokens.inkSecondary),
        ),
      ),
    );
  }
}

class _ControlDivider extends StatelessWidget {
  const _ControlDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 24, color: AppTokens.border);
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
    Color color = AppTokens.inkMuted,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: AppTheme.ui(
          size: AppTokens.textKicker,
          weight: FontWeight.w500,
          color: color,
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
      const Radius.circular(AppTokens.radiusXs),
    );
    final opacity = isDimmed ? 0.22 : 1.0;

    final fillColor = node.isGhost
        ? AppTokens.canvas
        : (isSelected || isHovered ? AppTokens.elevated : AppTokens.surface);
    final borderColor = isSearchMatch
        ? AppTokens.signalRec
        : (isSelected || isHovered
            ? AppTokens.inkPrimary
            : (node.isGhost ? AppTokens.border : AppTokens.borderStrong));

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
            ? AppTheme.mono(
                size: 11,
                color: titleColor.withValues(alpha: opacity),
              )
            : AppTheme.ui(
                size: 11.5,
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
            ? AppTheme.mono(
                size: 10.5,
                color: baseLabelColor.withValues(alpha: finalLabelAlpha),
              )
            : AppTheme.ui(
                size: 11.5,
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
      oldDelegate.state != state;
}

const List<String> _canvasRelationPresets = <String>[
  'parent',
  'child',
  'basis',
  'cause',
  'exception',
  'contrast',
];

class _ConnectRelationDialog extends StatefulWidget {
  const _ConnectRelationDialog({
    required this.sourceLabel,
    required this.targetLabel,
  });

  final String sourceLabel;
  final String targetLabel;

  @override
  State<_ConnectRelationDialog> createState() => _ConnectRelationDialogState();
}

class _ConnectRelationDialogState extends State<_ConnectRelationDialog> {
  final TextEditingController _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Dialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        side: const BorderSide(color: AppTokens.borderStrong, width: 1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.connectDialogTitle,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w500,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              Text(
                '${widget.sourceLabel} → ${widget.targetLabel}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textBody,
                  weight: FontWeight.w600,
                  color: AppTokens.inkPrimary,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              TextField(
                controller: _noteController,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  hintText: l10n.optionalConditionHint,
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                children: _canvasRelationPresets.map((type) {
                  final isSignal = type == 'exception' || type == 'contrast';
                  return OutlinedButton(
                    onPressed: () => Navigator.of(context)
                        .pop((type, _noteController.text)),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: isSignal
                            ? AppTokens.signalRec
                            : AppTokens.borderStrong,
                        width: 1,
                      ),
                      foregroundColor: isSignal
                          ? AppTokens.signalRec
                          : AppTokens.inkPrimary,
                    ),
                    child: Text(localizedRelationLabel(l10n, type)),
                  );
                }).toList(growable: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickCardDialog extends StatefulWidget {
  const _QuickCardDialog();

  @override
  State<_QuickCardDialog> createState() => _QuickCardDialogState();
}

class _QuickCardDialogState extends State<_QuickCardDialog> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _summaryController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    _summaryController.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop((_titleController.text, _summaryController.text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Dialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        side: const BorderSide(color: AppTokens.borderStrong, width: 1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.quickCardTitle,
                style: AppTheme.ui(
                  size: AppTokens.textBody,
                  weight: FontWeight.w600,
                  color: AppTokens.inkPrimary,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              TextField(
                controller: _titleController,
                autofocus: true,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: InputDecoration(hintText: l10n.newNoteHint),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppTokens.space2),
              TextField(
                controller: _summaryController,
                maxLines: 2,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  hintText: l10n.quickCardSummaryHint,
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppTokens.space4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  FilledButton(
                    onPressed: _submit,
                    child: Text(l10n.create),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickLinkedCardDialog extends StatefulWidget {
  const _QuickLinkedCardDialog({required this.sourceLabel});

  final String sourceLabel;

  @override
  State<_QuickLinkedCardDialog> createState() => _QuickLinkedCardDialogState();
}

class _QuickLinkedCardDialogState extends State<_QuickLinkedCardDialog> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _summaryController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  String _selectedType = 'basis';

  @override
  void dispose() {
    _titleController.dispose();
    _summaryController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop((
      _titleController.text,
      _summaryController.text,
      _selectedType,
      _noteController.text,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Dialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        side: const BorderSide(color: AppTokens.borderStrong, width: 1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.quickLinkedCardTitle,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w500,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.sourceLabel} → …',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textBody,
                  weight: FontWeight.w600,
                  color: AppTokens.inkPrimary,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              TextField(
                controller: _titleController,
                autofocus: true,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: InputDecoration(hintText: l10n.newNoteHint),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppTokens.space2),
              TextField(
                controller: _summaryController,
                maxLines: 2,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  hintText: l10n.quickCardSummaryHint,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              Text(
                l10n.relationTypeLabel,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _canvasRelationPresets.map((type) {
                  final isSelected = _selectedType == type;
                  final isSignal = type == 'exception' || type == 'contrast';
                  return InkWell(
                    onTap: () => setState(() => _selectedType = type),
                    borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (isSignal
                                ? AppTokens.signalRec
                                : AppTokens.accentPrimary)
                            : AppTokens.surface,
                        borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                        border: Border.all(
                          color: isSelected
                              ? (isSignal
                                  ? AppTokens.signalRec
                                  : AppTokens.accentPrimary)
                              : AppTokens.border,
                        ),
                      ),
                      child: Text(
                        localizedRelationLabel(l10n, type),
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight:
                              isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: isSelected
                              ? (isSignal
                                  ? AppTokens.inkPrimary
                                  : AppTokens.accentOnPrimary)
                              : AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  );
                }).toList(growable: false),
              ),
              const SizedBox(height: AppTokens.space2),
              TextField(
                controller: _noteController,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  hintText: l10n.optionalConditionHint,
                  isDense: true,
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppTokens.space4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  FilledButton(
                    onPressed: _submit,
                    child: Text(l10n.create),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
