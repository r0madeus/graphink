import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../graph/force_layout.dart';
import '../graph/graph_models.dart';
import '../graph/lens_layout.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Custom Matrix4 + CustomPainter concept graph canvas.
///
/// Supports:
/// - Cursor-centered mouse wheel zoom and simultaneous pinch-zoom + pan
/// - Canvas panning, node dragging, and direct node-to-node linking
/// - Network (force-directed) and Context Lens (1-hop / 2-hop layered) modes
/// - Multi-edge curve separation, Monochrome + REC strokes, and recall masking
class GraphCanvas extends StatefulWidget {
  const GraphCanvas({
    required this.controller,
    super.key,
  });

  final WorkspaceController controller;

  @override
  State<GraphCanvas> createState() => _GraphCanvasState();
}

class _GraphCanvasState extends State<GraphCanvas>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final ForceLayoutEngine _forceLayout = ForceLayoutEngine();
  final ContextLensLayout _lensLayout = const ContextLensLayout();

  late final Ticker _ticker;

  /// Camera transform mapping world coordinates -> viewport coordinates.
  Matrix4 _camera = Matrix4.identity();
  double _scale = 1.0;
  Offset _translation = Offset.zero;
  bool _hasInitializedCamera = false;

  Size _viewportSize = Size.zero;
  GraphIndex? _lastGraph;
  GraphViewMode? _lastViewMode;
  String? _lastLensCenterId;
  int _lastLensDepth = 1;
  int _lastFitRequestCount = 0;

  String? _hoveredNodeId;
  String? _draggedNodeId;
  String? _linkingSourceId;
  String? _linkingTargetId;
  Offset? _linkingCursorWorld;
  Offset? _lastFocalPoint;
  double _scaleStartZoom = 1.0;

  Map<String, Offset> _activePositions = const <String, Offset>{};

  static const double _minScale = 0.25;
  static const double _maxScale = 3.2;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick);
    _lastFitRequestCount = widget.controller.fitRequestCount;
    widget.controller.addListener(_onControllerChanged);
    _syncFromController(warmUp: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.inactive) {
      _stopTicker();
    } else if (state == AppLifecycleState.resumed) {
      if (widget.controller.viewMode == GraphViewMode.network &&
          !_forceLayout.isSettled) {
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
      _syncFromController(warmUp: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onControllerChanged);
    _ticker.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (_lastFitRequestCount != widget.controller.fitRequestCount) {
      _lastFitRequestCount = widget.controller.fitRequestCount;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitToView();
      });
    }
    _syncFromController(warmUp: false);
    if (mounted) setState(() {});
  }

  void _syncFromController({required bool warmUp}) {
    final controller = widget.controller;
    final graphChanged = !identical(_lastGraph, controller.graph);
    final modeChanged = _lastViewMode != controller.viewMode;
    final lensCenterChanged = controller.viewMode == GraphViewMode.lens &&
        _lastLensCenterId != controller.selectedNodeId;
    final lensDepthChanged = controller.viewMode == GraphViewMode.lens &&
        _lastLensDepth != controller.lensDepth;

    if (graphChanged) {
      _lastGraph = controller.graph;
      _forceLayout.syncGraph(controller.graph);
      if (warmUp || controller.graph.nodeCount <= 120) {
        _forceLayout.settle(maxTicks: 110);
      }
      _hasInitializedCamera = false;
    }

    _lastViewMode = controller.viewMode;

    if (controller.viewMode == GraphViewMode.lens) {
      _stopTicker();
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
          if (mounted) _fitToView();
        });
      }
    } else {
      _lastLensCenterId = null;
      _activePositions = _forceLayout.snapshotPositions();
      if (!_forceLayout.isSettled) {
        _startTicker();
      }
      if (modeChanged || graphChanged) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _fitToView();
        });
      }
    }
  }

  void _startTicker() {
    if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  void _stopTicker() {
    if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration _) {
    if (widget.controller.viewMode != GraphViewMode.network) {
      _stopTicker();
      return;
    }
    final stillMoving = _forceLayout.step();
    _activePositions = _forceLayout.snapshotPositions();
    if (!stillMoving) {
      _stopTicker();
    }
    if (mounted) setState(() {});
  }

  void _rebuildCamera() {
    _camera = Matrix4.identity()
      ..translateByDouble(_translation.dx, _translation.dy, 0, 1)
      ..scaleByDouble(_scale, _scale, 1, 1);
  }

  Offset _screenToWorld(Offset screenPoint) {
    return Offset(
      (screenPoint.dx - _translation.dx) / _scale,
      (screenPoint.dy - _translation.dy) / _scale,
    );
  }

  void _fitToView() {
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

    const padding = 96.0;
    final worldWidth = math.max(180.0, (maxX - minX) + padding * 2);
    final worldHeight = math.max(140.0, (maxY - minY) + padding * 2);

    final nextScale = math
        .min(_viewportSize.width / worldWidth, _viewportSize.height / worldHeight)
        .clamp(_minScale, 1.35);

    final worldCenter = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    final viewportCenter = Offset(
      _viewportSize.width / 2,
      _viewportSize.height / 2,
    );

    setState(() {
      _scale = nextScale;
      _translation = viewportCenter - worldCenter * _scale;
      _rebuildCamera();
      _hasInitializedCamera = true;
    });
  }

  void _zoomAt(Offset focalScreenPoint, double factor) {
    final nextScale = (_scale * factor).clamp(_minScale, _maxScale);
    if ((nextScale - _scale).abs() < 0.0001) return;

    final worldBefore = _screenToWorld(focalScreenPoint);
    setState(() {
      _scale = nextScale;
      _translation = focalScreenPoint - worldBefore * _scale;
      _rebuildCamera();
    });
  }

  double _nodeRadius(GraphNode node) {
    return (10.0 + math.min(node.degree, 12) * 1.1).clamp(10.0, 22.0);
  }

  bool get _isCompactViewport => _viewportSize.width > 0 && _viewportSize.width < 600;

  String? _hitTestNode(Offset screenPoint) {
    final worldPoint = _screenToWorld(screenPoint);
    final graph = widget.controller.graph;
    final touchPadding = _isCompactViewport ? 18.0 : 9.0;
    // Check in reverse paint order so topmost nodes win hits.
    for (final entry in _activePositions.entries.toList().reversed) {
      final node = graph.nodes[entry.key];
      if (node == null) continue;
      final hitRadius = _nodeRadius(node) + (touchPadding / _scale);
      if ((worldPoint - entry.value).distance <= hitRadius) {
        return entry.key;
      }
    }
    return null;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final zoomFactor = event.scrollDelta.dy > 0 ? 0.9 : 1.11;
      _zoomAt(event.localPosition, zoomFactor);
    }
  }

  bool get _shouldLinkOnDrag =>
      widget.controller.isLinkMode || HardwareKeyboard.instance.isShiftPressed;

  void _handleScaleStart(ScaleStartDetails details) {
    _lastFocalPoint = details.localFocalPoint;
    _scaleStartZoom = _scale;
    if (details.pointerCount == 1) {
      final hitId = _hitTestNode(details.localFocalPoint);
      if (hitId != null && _shouldLinkOnDrag) {
        final node = widget.controller.graph.nodes[hitId];
        if (node != null && !node.isGhost) {
          setState(() {
            _linkingSourceId = hitId;
            _linkingTargetId = null;
            _linkingCursorWorld = _screenToWorld(details.localFocalPoint);
          });
          return;
        }
      }
      if (hitId != null && widget.controller.viewMode == GraphViewMode.network) {
        _draggedNodeId = hitId;
        _forceLayout.pinNode(hitId, _screenToWorld(details.localFocalPoint));
        _startTicker();
      }
    }
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    if (_linkingSourceId != null && details.pointerCount == 1) {
      final worldPos = _screenToWorld(details.localFocalPoint);
      final hitTarget = _hitTestNode(details.localFocalPoint);
      setState(() {
        _linkingCursorWorld = worldPos;
        _linkingTargetId =
            (hitTarget != null && hitTarget != _linkingSourceId)
                ? hitTarget
                : null;
      });
      return;
    }

    if (_draggedNodeId != null && details.pointerCount == 1) {
      final worldPos = _screenToWorld(details.localFocalPoint);
      _forceLayout.pinNode(_draggedNodeId!, worldPos);
      _activePositions = _forceLayout.snapshotPositions();
      setState(() {});
      return;
    }

    // Release node drag if user adds a second finger for pinch-zoom.
    if (_draggedNodeId != null && details.pointerCount > 1) {
      _forceLayout.unpinNode();
      _draggedNodeId = null;
    }

    final previousFocal = _lastFocalPoint ?? details.localFocalPoint;
    final panDelta = details.localFocalPoint - previousFocal;

    if (details.scale != 1.0) {
      final targetScale =
          (_scaleStartZoom * details.scale).clamp(_minScale, _maxScale);
      final worldBefore = _screenToWorld(previousFocal);
      setState(() {
        _scale = targetScale;
        _translation = details.localFocalPoint - worldBefore * _scale;
        _rebuildCamera();
      });
      _lastFocalPoint = details.localFocalPoint;
      return;
    }

    if (panDelta != Offset.zero) {
      setState(() {
        _translation += panDelta;
        _rebuildCamera();
      });
    }
    _lastFocalPoint = details.localFocalPoint;
  }

  void _handleScaleEnd(ScaleEndDetails details) {
    if (_linkingSourceId != null) {
      final sourceId = _linkingSourceId!;
      final targetId = _linkingTargetId;
      setState(() {
        _linkingSourceId = null;
        _linkingTargetId = null;
        _linkingCursorWorld = null;
      });
      if (targetId != null && targetId != sourceId) {
        _promptLinkRelationType(sourceId, targetId);
      }
      _lastFocalPoint = null;
      return;
    }

    if (_draggedNodeId != null) {
      _forceLayout.unpinNode();
      _draggedNodeId = null;
    }
    _lastFocalPoint = null;
  }

  Future<void> _promptLinkRelationType(String sourceId, String targetId) async {
    final source = widget.controller.graph.nodes[sourceId];
    final target = widget.controller.graph.nodes[targetId];
    if (source == null || target == null) return;

    const presets = <String>[
      'parent',
      'child',
      'basis',
      'cause',
      'exception',
      'contrast',
    ];

    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: AppTokens.overlay,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            side: const BorderSide(color: AppTokens.borderStrong, width: 1),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Padding(
              padding: const EdgeInsets.all(AppTokens.space4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'CONNECT CONCEPTS',
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space2),
                  Text(
                    '${source.label} → ${target.label}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textBody,
                      weight: FontWeight.w600,
                      color: AppTokens.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space3),
                  Wrap(
                    spacing: AppTokens.space2,
                    runSpacing: AppTokens.space2,
                    children: presets.map((type) {
                      final isSignal =
                          type == 'exception' || type == 'contrast';
                      return OutlinedButton(
                        onPressed: () => Navigator.of(dialogContext).pop(type),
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
                        child: Text(type),
                      );
                    }).toList(growable: false),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (chosen != null && chosen.isNotEmpty) {
      await widget.controller.addTypedRelation(
        sourceId: sourceId,
        relationType: chosen,
        targetTitle: target.label,
      );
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
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final nextSize = constraints.biggest;
        if (nextSize != _viewportSize) {
          _viewportSize = nextSize;
          if (!_hasInitializedCamera && _activePositions.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _fitToView();
            });
          }
        }

        final controller = widget.controller;
        final visibleEdges = controller.visibleEdges;
        final searchMatches = controller.searchMatchedNodeIds;

        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                onPointerSignal: _handlePointerSignal,
                child: MouseRegion(
                  cursor: _draggedNodeId != null
                      ? SystemMouseCursors.grabbing
                      : (_hoveredNodeId != null
                          ? SystemMouseCursors.click
                          : SystemMouseCursors.grab),
                  onHover: (event) {
                    final hit = _hitTestNode(event.localPosition);
                    if (hit != _hoveredNodeId) {
                      setState(() => _hoveredNodeId = hit);
                    }
                  },
                  onExit: (_) {
                    if (_hoveredNodeId != null) {
                      setState(() => _hoveredNodeId = null);
                    }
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
                        painter: _GraphCanvasPainter(
                          graph: controller.graph,
                          visibleEdges: visibleEdges,
                          positions: _activePositions,
                          camera: _camera,
                          translation: _translation,
                          scale: _scale,
                          viewMode: controller.viewMode,
                          selectedNodeId: controller.selectedNodeId,
                          hoveredNodeId: _linkingTargetId ?? _hoveredNodeId,
                          linkingSourceId: _linkingSourceId,
                          linkingCursorWorld: _linkingCursorWorld,
                          searchMatches: searchMatches,
                          contextTaggedIds: controller.contextTaggedNodeIds,
                          isNodeLabelHidden: controller.isNodeLabelHidden,
                          isEdgeLabelHidden: controller.isEdgeLabelHidden,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Bottom-left camera instrument controls
            Positioned(
              left: AppTokens.space4,
              bottom: AppTokens.space4,
              child: Container(
                decoration: BoxDecoration(
                  color: AppTokens.surface,
                  borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                  border: Border.all(color: AppTokens.border, width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _CanvasControlButton(
                      icon: LucideIcons.plus,
                      tooltip: 'Zoom in',
                      onPressed: () => _zoomAt(
                        Offset(_viewportSize.width / 2, _viewportSize.height / 2),
                        1.2,
                      ),
                    ),
                    const _ControlDivider(),
                    _CanvasControlButton(
                      icon: LucideIcons.minus,
                      tooltip: 'Zoom out',
                      onPressed: () => _zoomAt(
                        Offset(_viewportSize.width / 2, _viewportSize.height / 2),
                        0.82,
                      ),
                    ),
                    const _ControlDivider(),
                    _CanvasControlButton(
                      icon: LucideIcons.maximize2,
                      tooltip: 'Fit to view',
                      onPressed: _fitToView,
                    ),
                    const _ControlDivider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space2,
                      ),
                      child: Text(
                        '${(_scale * 100).round()}%',
                        style: AppTheme.mono(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Top-left Context Lens (with 1-HOP / 2-HOP toggle) or Link Mode indicator
            if ((controller.viewMode == GraphViewMode.lens &&
                    controller.selectedNode != null) ||
                controller.isLinkMode)
              Positioned(
                left: AppTokens.space4,
                right: AppTokens.space4,
                top: AppTokens.space4,
                child: Wrap(
                  spacing: AppTokens.space2,
                  runSpacing: AppTokens.space2,
                  children: [
                    if (controller.viewMode == GraphViewMode.lens &&
                        controller.selectedNode != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space3,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppTokens.surface,
                          borderRadius:
                              BorderRadius.circular(AppTokens.radiusXs),
                          border: Border.all(
                            color: AppTokens.borderStrong,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: AppTokens.signalRec,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: AppTokens.space2),
                            Flexible(
                              child: Text(
                                'CONTEXT LENS · ${controller.selectedNode!.label.toUpperCase()}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.mono(
                                  size: AppTokens.textKicker,
                                  color: AppTokens.inkPrimary,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppTokens.space2),
                            InkWell(
                              onTap: controller.toggleLensDepth,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: controller.lensDepth == 2
                                      ? AppTokens.accentPrimary
                                      : AppTokens.canvas,
                                  borderRadius:
                                      BorderRadius.circular(AppTokens.radiusXs),
                                  border: Border.all(
                                    color: controller.lensDepth == 2
                                        ? AppTokens.accentPrimary
                                        : AppTokens.borderStrong,
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  '${controller.lensDepth}-HOP',
                                  style: AppTheme.mono(
                                    size: 10,
                                    color: controller.lensDepth == 2
                                        ? AppTokens.accentOnPrimary
                                        : AppTokens.inkSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (controller.isLinkMode)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space3,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppTokens.surface,
                          borderRadius:
                              BorderRadius.circular(AppTokens.radiusXs),
                          border: Border.all(
                            color: AppTokens.signalRec,
                            width: 1,
                          ),
                        ),
                        child: Text(
                          'LINK MODE · DRAG NODE → NODE',
                          style: AppTheme.mono(
                            size: AppTokens.textKicker,
                            color: AppTokens.signalRec,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                  ],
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
          child: Icon(icon, size: 14, color: AppTokens.inkPrimary),
        ),
      ),
    );
  }
}

class _ControlDivider extends StatelessWidget {
  const _ControlDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 28, color: AppTokens.border);
  }
}

class _GraphCanvasPainter extends CustomPainter {
  _GraphCanvasPainter({
    required this.graph,
    required this.visibleEdges,
    required this.positions,
    required this.camera,
    required this.translation,
    required this.scale,
    required this.viewMode,
    required this.selectedNodeId,
    required this.hoveredNodeId,
    required this.linkingSourceId,
    required this.linkingCursorWorld,
    required this.searchMatches,
    required this.contextTaggedIds,
    required this.isNodeLabelHidden,
    required this.isEdgeLabelHidden,
  });

  final GraphIndex graph;
  final List<GraphEdge> visibleEdges;
  final Map<String, Offset> positions;
  final Matrix4 camera;
  final Offset translation;
  final double scale;
  final GraphViewMode viewMode;
  final String? selectedNodeId;
  final String? hoveredNodeId;
  final String? linkingSourceId;
  final Offset? linkingCursorWorld;
  final Set<String> searchMatches;
  final Set<String> contextTaggedIds;
  final bool Function(String nodeId) isNodeLabelHidden;
  final bool Function(String edgeId) isEdgeLabelHidden;

  double _nodeRadius(GraphNode node) {
    return (10.0 + math.min(node.degree, 12) * 1.1).clamp(10.0, 22.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle 40px instrument grid on canvas background.
    _paintBackgroundGrid(canvas, size);

    // Compute world-space visible bounds with generous margin for labels/arrows.
    final margin = 180.0 / math.max(0.25, scale);
    final visibleWorld = Rect.fromLTRB(
      (-translation.dx) / scale - margin,
      (-translation.dy) / scale - margin,
      (size.width - translation.dx) / scale + margin,
      (size.height - translation.dy) / scale + margin,
    );

    canvas.save();
    canvas.transform(camera.storage);

    // 2. Context Lens semantic zone guides.
    if (viewMode == GraphViewMode.lens && selectedNodeId != null) {
      _paintLensGuides(canvas);
    }

    final activeFocusId = hoveredNodeId ?? selectedNodeId;
    final focusNeighbors = activeFocusId == null
        ? const <String>{}
        : graph.neighborsOf(activeFocusId);

    // Group edges by unordered node pair so parallel same-direction AND
    // bidirectional edges fan out cleanly without overlapping arrows or labels.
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
        // Flip sign when edge runs reverse to canonical pair order so opposing
        // arrows curve outward cleanly on opposite sides.
        final sign = edge.sourceId.compareTo(edge.targetId) <= 0 ? 1.0 : -1.0;
        curveOffsets[edge.id] = centered * 32.0 * sign;
      }
    }

    // 3. Paint directed edges with stroke style, arrowheads, and labels.
    for (final edge in visibleEdges) {
      final start = positions[edge.sourceId];
      final end = positions[edge.targetId];
      if (start == null || end == null) continue;

      // Viewport cull edges whose bounding box cannot intersect the viewport.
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
        start: start,
        end: end,
        sourceRadius: _nodeRadius(sourceNode),
        targetRadius: _nodeRadius(targetNode),
        isHighlighted: isConnectedToFocus,
        isDimmed: isDimmed,
        curveOffset: curveOffsets[edge.id] ?? 0.0,
      );
    }

    // 3b. Direct canvas link drag preview arrow (REC dashed signal).
    if (linkingSourceId != null && linkingCursorWorld != null) {
      final sourcePos = positions[linkingSourceId!];
      final sourceNode = graph.nodes[linkingSourceId!];
      if (sourcePos != null && sourceNode != null) {
        final targetSnap =
            hoveredNodeId != null && hoveredNodeId != linkingSourceId
                ? positions[hoveredNodeId!]
                : null;
        final endPos = targetSnap ?? linkingCursorWorld!;
        final delta = endPos - sourcePos;
        if (delta.distance > _nodeRadius(sourceNode) + 8) {
          final dir = delta / delta.distance;
          final p0 = sourcePos + dir * (_nodeRadius(sourceNode) + 3);
          final previewPaint = Paint()
            ..color = AppTokens.signalRec
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8;
          _drawStyledSegment(
            canvas,
            p0,
            endPos,
            EdgeStrokeStyle.dashed,
            previewPaint,
          );
          _drawArrowhead(canvas, endPos, dir, AppTokens.signalRec, 8.5);
        }
      }
    }

    // 4. Paint concept nodes and labels (viewport culled).
    for (final entry in positions.entries) {
      if (!visibleWorld.contains(entry.value)) continue;
      final node = graph.nodes[entry.key];
      if (node == null) continue;

      final isSelected = entry.key == selectedNodeId;
      final isHovered = entry.key == hoveredNodeId;
      final isSearchMatch = searchMatches.contains(entry.key);
      final isNeighbor = focusNeighbors.contains(entry.key);
      final isOutsideContextSlice = contextTaggedIds.isNotEmpty &&
          !contextTaggedIds.contains(entry.key);
      final isDimmed = isOutsideContextSlice ||
          (activeFocusId != null &&
              !isSelected &&
              !isHovered &&
              !isNeighbor &&
              !isSearchMatch);

      _paintNode(
        canvas: canvas,
        node: node,
        center: entry.value,
        isSelected: isSelected,
        isHovered: isHovered,
        isSearchMatch: isSearchMatch,
        isDimmed: isDimmed,
      );
    }

    canvas.restore();
  }

  void _paintBackgroundGrid(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = AppTokens.border.withValues(alpha: 0.22)
      ..strokeWidth = 1;

    const step = 40.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  void _paintLensGuides(Canvas canvas) {
    final guidePaint = Paint()
      ..color = AppTokens.border.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    canvas.drawLine(const Offset(-380, 0), const Offset(380, 0), guidePaint);
    canvas.drawLine(const Offset(0, -250), const Offset(0, 250), guidePaint);

    _drawWorldLabel(canvas, 'UPPER CONCEPTS', const Offset(0, -252));
    _drawWorldLabel(canvas, 'SUB-CONCEPTS', const Offset(0, 248));
    _drawWorldLabel(canvas, 'BASIS / CAUSE', const Offset(-290, -145));
    _drawWorldLabel(
      canvas,
      'EXCEPTION / CONTRAST',
      const Offset(290, -145),
      color: AppTokens.signalRec.withValues(alpha: 0.85),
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
        style: AppTheme.mono(
          size: AppTokens.textKicker,
          color: color,
          letterSpacing: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  void _paintEdge({
    required Canvas canvas,
    required GraphEdge edge,
    required Offset start,
    required Offset end,
    required double sourceRadius,
    required double targetRadius,
    required bool isHighlighted,
    required bool isDimmed,
    required double curveOffset,
  }) {
    final delta = end - start;
    final dist = delta.distance;
    if (dist < sourceRadius + targetRadius + 8) return;

    final dir = delta / dist;
    final perp = Offset(-dir.dy, dir.dx);
    final p0 = start + dir * (sourceRadius + 3);
    final p2 = end - dir * (targetRadius + 6);
    final mid = Offset((p0.dx + p2.dx) / 2, (p0.dy + p2.dy) / 2) +
        perp * curveOffset;

    final Color baseColor;
    if (edge.category.isSignal) {
      baseColor = isDimmed
          ? AppTokens.signalRec.withValues(alpha: 0.25)
          : AppTokens.signalRec;
    } else if (isHighlighted) {
      baseColor = AppTokens.inkPrimary;
    } else if (isDimmed) {
      baseColor = AppTokens.border.withValues(alpha: 0.35);
    } else {
      baseColor = AppTokens.borderStrong;
    }

    final strokePaint = Paint()
      ..color = baseColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = isHighlighted ? 1.6 : 1.1;

    if (curveOffset == 0) {
      _drawStyledSegment(canvas, p0, p2, edge.category.strokeStyle, strokePaint);
    } else {
      final path = Path()
        ..moveTo(p0.dx, p0.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, p2.dx, p2.dy);
      _drawStyledPath(canvas, path, edge.category.strokeStyle, strokePaint);
    }

    // Directed arrowhead aligned with arrival tangent.
    final tangent = (p2 - mid);
    final tangentDir =
        tangent.distance > 0.001 ? tangent / tangent.distance : dir;
    _drawArrowhead(canvas, p2, tangentDir, baseColor, isHighlighted ? 8.0 : 6.5);

    // Draw relation label when zoomed enough or highlighted.
    if (edge.rawType != null && (scale >= 0.65 || isHighlighted) && !isDimmed) {
      final hidden = isEdgeLabelHidden(edge.id);
      final labelText = hidden ? '[ ??? ]' : edge.displayLabel;
      final labelPoint = curveOffset == 0
          ? Offset((p0.dx + p2.dx) / 2, (p0.dy + p2.dy) / 2)
          : Offset(
              0.25 * p0.dx + 0.5 * mid.dx + 0.25 * p2.dx,
              0.25 * p0.dy + 0.5 * mid.dy + 0.25 * p2.dy,
            );

      final tp = TextPainter(
        text: TextSpan(
          text: labelText,
          style: AppTheme.mono(
            size: 10,
            color: hidden
                ? AppTokens.signalRec
                : (edge.category.isSignal
                    ? AppTokens.signalRec
                    : (isHighlighted
                        ? AppTokens.inkPrimary
                        : AppTokens.inkSecondary)),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final bgRect = Rect.fromCenter(
        center: labelPoint,
        width: tp.width + 8,
        height: tp.height + 4,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bgRect, const Radius.circular(AppTokens.radiusXs)),
        Paint()..color = AppTokens.canvas.withValues(alpha: 0.92),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bgRect, const Radius.circular(AppTokens.radiusXs)),
        Paint()
          ..color = edge.category.isSignal
              ? AppTokens.signalRec.withValues(alpha: 0.5)
              : AppTokens.border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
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
    final dashLength = style == EdgeStrokeStyle.dashed ? 7.0 : 2.2;
    final gapLength = style == EdgeStrokeStyle.dashed ? 4.5 : 4.0;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gapLength;
      }
    }
  }

  void _drawArrowhead(
    Canvas canvas,
    Offset tip,
    Offset direction,
    Color color,
    double size,
  ) {
    final perp = Offset(-direction.dy, direction.dx);
    final base = tip - direction * size;
    final left = base + perp * (size * 0.48);
    final right = base - perp * (size * 0.48);

    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(left.dx, left.dy)
      ..lineTo(right.dx, right.dy)
      ..close();

    canvas.drawPath(path, Paint()..color = color);
  }

  void _paintNode({
    required Canvas canvas,
    required GraphNode node,
    required Offset center,
    required bool isSelected,
    required bool isHovered,
    required bool isSearchMatch,
    required bool isDimmed,
  }) {
    final radius = _nodeRadius(node);

    final fillColor = isSelected
        ? AppTokens.accentPrimary
        : (isHovered ? AppTokens.elevated : AppTokens.surface);

    final borderColor = isSearchMatch
        ? AppTokens.signalRec
        : (isSelected
            ? AppTokens.accentPrimary
            : (isHovered
                ? AppTokens.inkPrimary
                : (node.isGhost
                    ? AppTokens.inkMuted
                    : AppTokens.borderStrong)));

    final opacity = isDimmed ? 0.25 : 1.0;

    // Outer focus ring for selected or search-matched nodes.
    if (isSelected || isSearchMatch) {
      canvas.drawCircle(
        center,
        radius + 4,
        Paint()
          ..color = (isSearchMatch ? AppTokens.signalRec : AppTokens.inkPrimary)
              .withValues(alpha: opacity * 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }

    canvas.drawCircle(
      center,
      radius,
      Paint()..color = fillColor.withValues(alpha: opacity),
    );

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = borderColor.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected || isHovered ? 1.8 : 1.2,
    );

    // Small REC indicator dot inside selected node.
    if (isSelected) {
      canvas.drawCircle(
        center,
        3.0,
        Paint()..color = AppTokens.signalRec,
      );
    }

    // Node label below circle.
    final hidden = isNodeLabelHidden(node.id);
    final labelText = hidden ? '••••••' : node.label;
    final labelColor = hidden
        ? AppTokens.signalRec.withValues(alpha: opacity)
        : (isSelected || isHovered
            ? AppTokens.inkPrimary
            : (node.isGhost ? AppTokens.inkMuted : AppTokens.inkSecondary))
            .withValues(alpha: opacity);

    final tp = TextPainter(
      text: TextSpan(
        text: labelText,
        style: hidden
            ? AppTheme.mono(size: 11, color: labelColor)
            : AppTheme.ui(
                size: 12,
                weight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: labelColor,
              ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 165);

    tp.paint(
      canvas,
      Offset(center.dx - tp.width / 2, center.dy + radius + 6),
    );
  }

  @override
  bool shouldRepaint(covariant _GraphCanvasPainter oldDelegate) => true;
}
