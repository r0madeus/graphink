import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/canvas_layout.dart';
import '../core/canvas_model.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Infinite Obsidian-compatible `.canvas` whiteboard view with viewport-culled
/// dot grid, direct resize handles, Bezier arrows, group nodes, Markdown cards,
/// keyboard shortcuts, and tab-switch safety.
class CanvasBoardView extends StatefulWidget {
  const CanvasBoardView({
    required this.controller,
    this.canvasRelativePath = 'Board.canvas',
    super.key,
  });

  final WorkspaceController controller;
  final String canvasRelativePath;

  @override
  State<CanvasBoardView> createState() => _CanvasBoardViewState();
}

class _CanvasBoardViewState extends State<CanvasBoardView> {
  static const double _stageW = 4800;
  static const double _stageH = 3600;
  static const double _originX = 1800;
  static const double _originY = 1200;

  late CanvasDocument _doc;
  final TransformationController _transform = TransformationController();
  bool _connectMode = false;
  String? _connectFromId;
  String? _selectedNodeId;
  String? _selectedEdgeId;
  int _idSeq = 0;
  Size _viewportSize = const Size(800, 600);
  Timer? _saveDebounce;

  File? get _canvasFile {
    if (widget.controller.snapshot.isSample ||
        widget.controller.snapshot.rootPath.isEmpty) {
      return null;
    }
    return File(
      p.join(widget.controller.snapshot.rootPath, widget.canvasRelativePath),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
    _transform.value = Matrix4.translationValues(
      -_originX + 80,
      -_originY + 80,
      0,
    );
  }

  @override
  void didUpdateWidget(covariant CanvasBoardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.canvasRelativePath != widget.canvasRelativePath ||
        oldWidget.controller != widget.controller) {
      _saveDebounce?.cancel();
      _selectedNodeId = null;
      _selectedEdgeId = null;
      _connectMode = false;
      _connectFromId = null;
      _load();
    }
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _transform.dispose();
    super.dispose();
  }

  void _load() {
    final file = _canvasFile;
    if (file != null && file.existsSync()) {
      _doc = CanvasDocument.loadFromFile(file);
    } else {
      _doc = CanvasDocument(
        nodes: [
          CanvasNode(
            id: _nextId('card'),
            type: 'text',
            x: 80,
            y: 80,
            width: 260,
            height: 120,
            text: '# Canvas\n\nDrag cards freely, add notes, or connect ideas.',
          ),
        ],
      );
    }
  }

  void _scheduleSave() {
    _saveDebounce?.cancel();
    final file = _canvasFile;
    if (file == null) return;
    _saveDebounce = Timer(const Duration(milliseconds: 220), () {
      unawaited(_doc.saveToFileAsync(file));
    });
  }

  String _nextId(String prefix) {
    _idSeq += 1;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idSeq';
  }

  Offset _viewportCenterWorld() {
    final m = _transform.value;
    final scale = m.getMaxScaleOnAxis().clamp(0.2, 4.0);
    final tx = m.storage[12];
    final ty = m.storage[13];
    final stageCx = (_viewportSize.width / 2 - tx) / scale;
    final stageCy = (_viewportSize.height / 2 - ty) / scale;
    return Offset(stageCx - _originX, stageCy - _originY);
  }

  void _fitToView() {
    if (_doc.nodes.isEmpty) {
      _transform.value = Matrix4.translationValues(
        -_originX + 80,
        -_originY + 80,
        0,
      );
      return;
    }
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    for (final n in _doc.nodes) {
      minX = math.min(minX, _originX + n.x);
      minY = math.min(minY, _originY + n.y);
      maxX = math.max(maxX, _originX + n.x + n.width);
      maxY = math.max(maxY, _originY + n.y + n.height);
    }
    final contentW = math.max(200.0, maxX - minX + 120);
    final contentH = math.max(160.0, maxY - minY + 120);
    final scale = math
        .min(_viewportSize.width / contentW, _viewportSize.height / contentH)
        .clamp(0.35, 1.4);
    final cx = (minX + maxX) / 2;
    final cy = (minY + maxY) / 2;
    final tx = _viewportSize.width / 2 - cx * scale;
    final ty = _viewportSize.height / 2 - cy * scale;
    setState(() {
      _transform.value = Matrix4.identity()
        ..setEntry(0, 0, scale)
        ..setEntry(1, 1, scale)
        ..setEntry(0, 3, tx)
        ..setEntry(1, 3, ty);
    });
  }

  void _addTextCard() {
    final center = _viewportCenterWorld();
    setState(() {
      final jitter = (_doc.nodes.length % 5) * 18.0;
      final node = CanvasNode(
        id: _nextId('card'),
        type: 'text',
        x: center.dx - 120 + jitter,
        y: center.dy - 65 + jitter,
        text: 'New card',
      );
      _doc.nodes.add(node);
      _selectedNodeId = node.id;
      _selectedEdgeId = null;
    });
    _scheduleSave();
  }

  void _addGroupNode() {
    final center = _viewportCenterWorld();
    setState(() {
      final node = CanvasNode(
        id: _nextId('group'),
        type: 'group',
        x: center.dx - 180,
        y: center.dy - 120,
        width: 360,
        height: 240,
        label: 'Group',
      );
      _doc.nodes.insert(0, node);
      _selectedNodeId = node.id;
      _selectedEdgeId = null;
    });
    _scheduleSave();
  }

  Future<void> _addNoteCard() async {
    final l10n = AppLocalizations.of(context)!;
    final notes = widget.controller.snapshot.notes;
    if (notes.isEmpty) return;
    final queryCtrl = TextEditingController();
    final picked = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final q = queryCtrl.text.trim().toLowerCase();
          final filtered = q.isEmpty
              ? notes
              : notes
                    .where(
                      (n) =>
                          n.title.toLowerCase().contains(q) ||
                          n.relativePath.toLowerCase().contains(q),
                    )
                    .toList(growable: false);
          return AlertDialog(
            backgroundColor: AppTokens.overlay,
            title: Text(l10n.canvasAddNote),
            content: SizedBox(
              width: 360,
              height: 340,
              child: Column(
                children: [
                  TextField(
                    controller: queryCtrl,
                    autofocus: true,
                    onChanged: (_) => setDialogState(() {}),
                    style: AppTheme.ui(size: AppTokens.textMeta),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(LucideIcons.search, size: 14),
                      hintText: l10n.canvasSearchNotesHint,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space2),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, i) {
                        final n = filtered[i];
                        return ListTile(
                          dense: true,
                          title: Text(
                            n.title,
                            style: AppTheme.ui(size: AppTokens.textMeta),
                          ),
                          subtitle: Text(
                            n.relativePath,
                            style: AppTheme.mono(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                          onTap: () =>
                              Navigator.of(dialogContext).pop(n.relativePath),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.cancel),
              ),
            ],
          );
        },
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), queryCtrl.dispose);
    if (picked == null || !mounted) return;
    final center = _viewportCenterWorld();
    setState(() {
      final node = CanvasNode(
        id: _nextId('file'),
        type: 'file',
        x: center.dx - 120,
        y: center.dy - 55,
        width: 240,
        height: 110,
        file: picked,
      );
      _doc.nodes.add(node);
      _selectedNodeId = node.id;
      _selectedEdgeId = null;
    });
    _scheduleSave();
  }

  Future<void> _editCard(CanvasNode node) async {
    final l10n = AppLocalizations.of(context)!;
    final isGroup = node.type == 'group';
    final ctrl = TextEditingController(
      text: isGroup ? (node.label ?? '') : (node.text ?? ''),
    );
    final updated = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(isGroup ? l10n.canvasAddGroup : l10n.canvasAddText),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: isGroup ? 1 : 6,
          decoration: const InputDecoration(hintText: 'Markdown…'),
          onSubmitted: isGroup
              ? (v) => Navigator.of(dialogContext).pop(v)
              : null,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(ctrl.text),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), ctrl.dispose);
    if (updated == null || !mounted) return;
    setState(() {
      if (isGroup) {
        node.label = updated;
      } else {
        node.text = updated;
      }
    });
    _scheduleSave();
  }

  void _tidyUp() {
    setState(() {
      CanvasLayout.tidy(_doc);
    });
    _scheduleSave();
  }

  void _handleNodeTap(CanvasNode node) {
    if (_connectMode) {
      if (_connectFromId == null) {
        setState(() => _connectFromId = node.id);
      } else if (_connectFromId != node.id) {
        setState(() {
          _doc.edges.add(
            CanvasEdge(
              id: _nextId('edge'),
              fromNode: _connectFromId!,
              toNode: node.id,
            ),
          );
          _connectFromId = null;
          _connectMode = false;
        });
        _scheduleSave();
      }
      return;
    }
    setState(() {
      _selectedNodeId = node.id;
      _selectedEdgeId = null;
    });
  }

  void _handleBackgroundTap(TapUpDetails details) {
    final tap = details.localPosition;
    // Check if user tapped near an edge midpoint to select it.
    final byId = <String, CanvasNode>{for (final n in _doc.nodes) n.id: n};
    String? hitEdge;
    for (final edge in _doc.edges) {
      final a = byId[edge.fromNode];
      final b = byId[edge.toNode];
      if (a == null || b == null) continue;
      final p1 = Offset(
        _originX + a.x + a.width / 2,
        _originY + a.y + a.height / 2,
      );
      final p2 = Offset(
        _originX + b.x + b.width / 2,
        _originY + b.y + b.height / 2,
      );
      final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
      if ((tap - mid).distance <= 22) {
        hitEdge = edge.id;
        break;
      }
    }
    setState(() {
      _selectedNodeId = null;
      _selectedEdgeId = hitEdge;
      if (_connectMode) {
        _connectMode = false;
        _connectFromId = null;
      }
    });
  }

  void _deleteSelected() {
    if (_selectedNodeId != null) {
      setState(() {
        _doc.nodes.removeWhere((n) => n.id == _selectedNodeId);
        _doc.edges.removeWhere(
          (e) => e.fromNode == _selectedNodeId || e.toNode == _selectedNodeId,
        );
        _selectedNodeId = null;
      });
      _scheduleSave();
    } else if (_selectedEdgeId != null) {
      setState(() {
        _doc.edges.removeWhere((e) => e.id == _selectedEdgeId);
        _selectedEdgeId = null;
      });
      _scheduleSave();
    }
  }

  Color? _parseCanvasColor(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (const <String>{'1', '2', '3', '4', '5', '6'}.contains(raw)) {
      return AppTokens.canvasSwatch(raw);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasSelection = _selectedNodeId != null || _selectedEdgeId != null;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.delete): _deleteSelected,
        const SingleActivator(LogicalKeyboardKey.backspace): _deleteSelected,
        const SingleActivator(LogicalKeyboardKey.escape): () {
          setState(() {
            _selectedNodeId = null;
            _selectedEdgeId = null;
            _connectMode = false;
            _connectFromId = null;
          });
        },
      },
      child: Focus(
        child: Column(
          children: [
            Container(
              height: AppTokens.topBarHeight,
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
              decoration: BoxDecoration(
                color: AppTokens.surface,
                border: Border(
                  bottom: BorderSide(
                    color: AppTokens.borderSubtle,
                    width: 0.75,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.layoutDashboard,
                            size: AppTokens.iconSm,
                            color: AppTokens.inkMuted,
                          ),
                          const SizedBox(width: AppTokens.space2),
                          Text(
                            p.basenameWithoutExtension(
                              widget.canvasRelativePath,
                            ),
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: AppTokens.space3),
                          _CanvasToolbarButton(
                            icon: LucideIcons.stickyNote,
                            label: l10n.canvasAddText,
                            onTap: _addTextCard,
                          ),
                          _CanvasToolbarButton(
                            icon: LucideIcons.fileText,
                            label: l10n.canvasAddNote,
                            onTap: _addNoteCard,
                          ),
                          _CanvasToolbarButton(
                            icon: LucideIcons.boxSelect,
                            label: l10n.canvasAddGroup,
                            onTap: _addGroupNode,
                          ),
                          _CanvasToolbarButton(
                            icon: LucideIcons.arrowUpRight,
                            label: _connectMode
                                ? (_connectFromId == null ? '1→' : '→2')
                                : l10n.connectDialogTitle,
                            active: _connectMode,
                            onTap: () => setState(() {
                              _connectMode = !_connectMode;
                              _connectFromId = null;
                            }),
                          ),
                          _CanvasToolbarButton(
                            icon: LucideIcons.layoutGrid,
                            label: l10n.canvasTidyUp,
                            onTap: _tidyUp,
                          ),
                          _CanvasToolbarButton(
                            icon: LucideIcons.maximize2,
                            label: l10n.canvasFitView,
                            onTap: _fitToView,
                          ),
                          if (hasSelection)
                            _CanvasToolbarButton(
                              icon: LucideIcons.trash2,
                              label: l10n.canvasDeleteSelected,
                              onTap: _deleteSelected,
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Text(
                    '${_doc.nodes.length} · ${_doc.edges.length}',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: AppTokens.inkMuted,
                      tabular: true,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _viewportSize = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  return InteractiveViewer(
                    transformationController: _transform,
                    constrained: false,
                    minScale: 0.3,
                    maxScale: 2.5,
                    boundaryMargin: const EdgeInsets.all(800),
                    child: SizedBox(
                      width: _stageW,
                      height: _stageH,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.translucent,
                              onTapUp: _handleBackgroundTap,
                              child: AnimatedBuilder(
                                animation: _transform,
                                builder: (context, _) => CustomPaint(
                                  painter: _CanvasGridAndEdgesPainter(
                                    nodes: _doc.nodes,
                                    edges: _doc.edges,
                                    selectedEdgeId: _selectedEdgeId,
                                    originX: _originX,
                                    originY: _originY,
                                    transform: _transform.value,
                                    viewportSize: _viewportSize,
                                    gridColor: AppTokens.border.withValues(
                                      alpha: 0.55,
                                    ),
                                    edgeColor: AppTokens.inkMuted,
                                    selectedEdgeColor: AppTokens.accentPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          for (final node in _doc.nodes) _buildCanvasNode(node),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCanvasNode(CanvasNode node) {
    final isSelected = _selectedNodeId == node.id || _connectFromId == node.id;
    final isGroup = node.type == 'group';
    final tint = _parseCanvasColor(node.color);
    final borderColor = isSelected
        ? AppTokens.accentPrimary
        : (tint ?? AppTokens.borderSubtle);

    return Positioned(
      left: _originX + node.x,
      top: _originY + node.y,
      width: node.width,
      height: node.height,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => _handleNodeTap(node),
              onDoubleTap: () {
                if (node.type == 'file' && node.file != null) {
                  widget.controller.openNoteByPath(
                    node.file!,
                    openDrawer: true,
                  );
                } else {
                  _editCard(node);
                }
              },
              // Inside InteractiveViewer, details.delta is already in child
              // coordinates — no extra division by scale!
              onPanUpdate: (details) {
                setState(() {
                  node.x += details.delta.dx;
                  node.y += details.delta.dy;
                });
              },
              onPanEnd: (_) => _scheduleSave(),
              child: Container(
                padding: const EdgeInsets.all(AppTokens.space3),
                decoration: BoxDecoration(
                  color: isGroup
                      ? (tint ?? AppTokens.surface).withValues(alpha: 0.14)
                      : (tint != null
                            ? Color.alphaBlend(
                                tint.withValues(alpha: 0.08),
                                AppTokens.surface,
                              )
                            : AppTokens.surface),
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  border: Border.all(
                    color: borderColor,
                    width: isSelected ? 1.6 : 1,
                  ),
                  boxShadow: isGroup ? null : AppTheme.floatingShadow(),
                ),
                child: isGroup
                    ? Align(
                        alignment: Alignment.topLeft,
                        child: Text(
                          node.label ?? 'Group',
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            weight: FontWeight.w700,
                            color: AppTokens.inkSecondary,
                          ),
                        ),
                      )
                    : node.type == 'file'
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                LucideIcons.fileText,
                                size: AppTokens.iconXs,
                                color: AppTokens.inkMuted,
                              ),
                              const SizedBox(width: AppTokens.space1 + 2),
                              Expanded(
                                child: Text(
                                  p.basenameWithoutExtension(node.file ?? ''),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.ui(
                                    size: AppTokens.textMeta,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppTokens.space1 + 2),
                          Text(
                            node.file ?? '',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                        ],
                      )
                    : SingleChildScrollView(
                        child: MarkdownBody(
                          data: node.text ?? '',
                          styleSheet: MarkdownStyleSheet(
                            p: AppTheme.ui(
                              size: AppTokens.textMeta,
                              height: 1.45,
                            ),
                            h1: AppTheme.heading(size: AppTokens.textBody),
                            h2: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: FontWeight.w700,
                            ),
                            code: AppTheme.mono(size: AppTokens.textKicker),
                          ),
                        ),
                      ),
              ),
            ),
          ),
          // Bottom-right resize handle.
          if (isSelected)
            Positioned(
              right: 2,
              bottom: 2,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (details) {
                  setState(() {
                    node.width = math.max(140.0, node.width + details.delta.dx);
                    node.height = math.max(
                      80.0,
                      node.height + details.delta.dy,
                    );
                  });
                },
                onPanEnd: (_) => _scheduleSave(),
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeUpLeftDownRight,
                  child: Container(
                    width: 18,
                    height: 18,
                    alignment: Alignment.bottomRight,
                    padding: const EdgeInsets.all(3),
                    child: Icon(
                      LucideIcons.moveDiagonal2,
                      size: AppTokens.iconXs,
                      color: AppTokens.accentPrimary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CanvasToolbarButton extends StatelessWidget {
  const _CanvasToolbarButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppTokens.accentPrimary : AppTokens.inkSecondary;
    return Padding(
      padding: const EdgeInsets.only(right: AppTokens.space1),
      child: Material(
        color: active ? AppTokens.activeBg : Colors.transparent,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space2,
              vertical: AppTokens.space1 + 1,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: AppTokens.iconSm, color: fg),
                const SizedBox(width: AppTokens.space1 + 2),
                Text(
                  label,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    weight: active ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CanvasGridAndEdgesPainter extends CustomPainter {
  _CanvasGridAndEdgesPainter({
    required this.nodes,
    required this.edges,
    required this.selectedEdgeId,
    required this.originX,
    required this.originY,
    required this.transform,
    required this.viewportSize,
    required this.gridColor,
    required this.edgeColor,
    required this.selectedEdgeColor,
  });

  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;
  final String? selectedEdgeId;
  final double originX;
  final double originY;
  final Matrix4 transform;
  final Size viewportSize;
  final Color gridColor;
  final Color edgeColor;
  final Color selectedEdgeColor;

  @override
  void paint(Canvas canvas, Size size) {
    // Viewport-culled dot grid (only draws dots currently inside the viewport).
    const step = 32.0;
    final scale = transform.getMaxScaleOnAxis().clamp(0.2, 4.0);
    final tx = transform.storage[12];
    final ty = transform.storage[13];
    final visibleLeft = ((-tx) / scale).clamp(0.0, size.width);
    final visibleTop = ((-ty) / scale).clamp(0.0, size.height);
    final visibleRight = ((viewportSize.width - tx) / scale).clamp(
      0.0,
      size.width,
    );
    final visibleBottom = ((viewportSize.height - ty) / scale).clamp(
      0.0,
      size.height,
    );

    final startX = (visibleLeft / step).floor() * step;
    final startY = (visibleTop / step).floor() * step;
    final dotPaint = Paint()..color = gridColor;
    final dotRadius = (1.15 / scale).clamp(0.7, 2.2);
    for (var x = startX; x <= visibleRight + step; x += step) {
      for (var y = startY; y <= visibleBottom + step; y += step) {
        canvas.drawCircle(Offset(x, y), dotRadius, dotPaint);
      }
    }

    final byId = <String, CanvasNode>{for (final n in nodes) n.id: n};
    for (final edge in edges) {
      final a = byId[edge.fromNode];
      final b = byId[edge.toNode];
      if (a == null || b == null) continue;
      final isSelected = edge.id == selectedEdgeId;
      final strokeColor = isSelected ? selectedEdgeColor : edgeColor;
      final linePaint = Paint()
        ..color = strokeColor
        ..strokeWidth = isSelected ? 2.2 : 1.5
        ..style = PaintingStyle.stroke;

      final p1 = Offset(
        originX + a.x + a.width / 2,
        originY + a.y + a.height / 2,
      );
      final p2 = Offset(
        originX + b.x + b.width / 2,
        originY + b.y + b.height / 2,
      );
      final dx = (p2.dx - p1.dx).abs() * 0.35;
      final c1 = Offset(p1.dx + (p2.dx >= p1.dx ? dx : -dx), p1.dy);
      final c2 = Offset(p2.dx - (p2.dx >= p1.dx ? dx : -dx), p2.dy);
      final path = Path()
        ..moveTo(p1.dx, p1.dy)
        ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
      canvas.drawPath(path, linePaint);

      // Directional arrowhead at midpoint so it is never hidden under cards.
      final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
      final angle = math.atan2(p2.dy - p1.dy, p2.dx - p1.dx);
      const arrowLen = 8.0;
      const arrowSpread = 0.45;
      final arrowPath = Path()
        ..moveTo(mid.dx, mid.dy)
        ..lineTo(
          mid.dx - arrowLen * math.cos(angle - arrowSpread),
          mid.dy - arrowLen * math.sin(angle - arrowSpread),
        )
        ..lineTo(
          mid.dx - arrowLen * math.cos(angle + arrowSpread),
          mid.dy - arrowLen * math.sin(angle + arrowSpread),
        )
        ..close();
      canvas.drawPath(arrowPath, Paint()..color = strokeColor);
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasGridAndEdgesPainter oldDelegate) => true;
}
