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
import 'graph_viewport_fit.dart';

part 'graph_canvas_painter.dart';
part 'graph_canvas_dialogs.dart';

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
  String paletteId = '';

  static bool _neverHidden(String _) => false;

  void notifyPaint() => notifyListeners();
}

/// Custom Matrix4 + CustomPainter spatial concept graph canvas.
///
/// Supports:
/// - Smooth damped cursor-centered wheel zoom and simultaneous pinch-zoom + pan
/// - Persistent spatial pinning (`.locus/layout.json`) + one-shot auto-arrange
/// - Semantic Zoom: dot overview when zoomed out, Monochrome + REC concept cards
///   with core summary when zoomed in (`>= 82%`) or in Focus mode
/// - Canvas-first creation: double-click empty space to drop a card, or drag
///   from a card's right-edge link handle to connect or spawn a linked card
class GraphCanvas extends StatefulWidget {
  const GraphCanvas({
    required this.controller,
    this.bottomControlInset = AppTokens.space4,
    this.enableAmbientMotion = false,
    super.key,
  });

  final WorkspaceController controller;

  /// Extra bottom offset for the floating camera controls.
  final double bottomControlInset;

  /// Enables gentle Obsidian-style ambient sway on unlocked overview dots.
  /// Off by default: continuous idle rendering costs GPU memory (K34).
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
  bool _appResumed = true;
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
    _appResumed = state == AppLifecycleState.resumed;
    if (!_appResumed) {
      _stopTicker();
    } else if (_needsTick) {
      _startTicker();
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
      ..ambientMotionActive = _isAmbientSwayActive
      ..paletteId = AppTokens.palette.id;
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
    // Never restart an animation/ambient ticker while the window is hidden or
    // unfocused; controller notifications can arrive while inactive.
    if (!_appResumed) return;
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

  Map<String, Offset> _fitPositions() {
    if (!_isCompactViewport || _activePositions.length <= 2) {
      return _activePositions;
    }
    // On phones the force layout scatters isolated notes far from the main
    // cluster. Fitting all of them shrinks the connected graph to ~22% and
    // pushes it off the right edge; fit the connected component instead.
    final graph = widget.controller.graph;
    final selectedId = widget.controller.selectedNodeId;
    final connected = <String, Offset>{};
    for (final entry in _activePositions.entries) {
      final node = graph.nodes[entry.key];
      if ((node?.degree ?? 0) > 0 || entry.key == selectedId) {
        connected[entry.key] = entry.value;
      }
    }
    return connected.length >= 2 ? connected : _activePositions;
  }

  void _fitToView({bool animate = true}) {
    if (_viewportSize.isEmpty || _activePositions.isEmpty) return;

    final compact = _isCompactViewport;
    final lens = widget.controller.viewMode == GraphViewMode.lens;
    final fit = GraphViewportFit.compute(
      positions: _fitPositions().values,
      viewport: _viewportSize,
      minScale: _minScale,
      maxScale: 1.35,
      worldPadding: compact ? 0 : (lens ? 148.0 : 124.0),
      screenPadding: compact ? (lens ? 56 : 28) : 0,
      minWorldWidth: compact ? 1 : 220.0,
      minWorldHeight: compact ? 1 : 160.0,
    );

    _targetScale = fit.scale;
    _targetTranslation = fit.translation;
    _hasInitializedCamera = true;

    if (!animate) {
      _scale = fit.scale;
      _translation = fit.translation;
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
      ?_hoveredNodeId,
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

  Offset _dragGrabDelta = Offset.zero;

  void _handleScaleStart(ScaleStartDetails details) {
    // Snap any ongoing camera glide so direct gestures feel 1:1 immediate.
    _targetScale = _scale;
    _targetTranslation = _translation;
    _lastFocalPoint = details.localFocalPoint;
    _scaleStartZoom = _scale;
    _dragGrabDelta = Offset.zero;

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
        final worldTap = _screenToWorld(details.localFocalPoint);
        final currentPos = _activePositions[hitId] ?? worldTap;
        _dragGrabDelta = currentPos - worldTap;
        _forceLayout.pinNode(hitId, currentPos);
        _updateCursor();
        if (_needsTick) {
          _startTicker();
        }
      }
    }
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    // Cancel active link drag or node drag if user adds a second finger for pinch-zoom.
    if (details.pointerCount > 1) {
      if (_linkingSourceId != null) {
        _linkingSourceId = null;
        _linkingTargetId = null;
        _linkingCursorWorld = null;
        _updateCursor();
        _pushRenderState();
      }
      if (_draggedNodeId != null) {
        _forceLayout.unpinNode();
        _draggedNodeId = null;
        _dragGrabDelta = Offset.zero;
        _updateCursor();
      }
    }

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
      final worldPos = _screenToWorld(details.localFocalPoint) + _dragGrabDelta;
      _forceLayout.pinNode(_draggedNodeId!, worldPos);
      _activePositions = _forceLayout.snapshotPositions();
      _pushRenderState();
      return;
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
          final previous = _viewportSize;
          _viewportSize = nextSize;
          final orientationChanged = !previous.isEmpty &&
              (previous.width > previous.height) !=
                  (nextSize.width > nextSize.height);
          if (_activePositions.isNotEmpty &&
              (!_hasInitializedCamera || orientationChanged)) {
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
                  color: AppTokens.surface.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  border: Border.all(color: AppTokens.borderSubtle, width: 1),
                  boxShadow: AppTheme.floatingShadow(),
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
                        horizontal: AppTokens.space3,
                      ),
                      child: ValueListenableBuilder<double>(
                        valueListenable: _zoomPercentNotifier,
                        builder: (context, scale, _) {
                          return Text(
                            '${(scale * 100).round()}%',
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              weight: FontWeight.w500,
                              color: AppTokens.inkMuted,
                              tabular: true,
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

