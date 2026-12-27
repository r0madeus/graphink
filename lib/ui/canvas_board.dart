import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/canvas_model.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Infinite Obsidian-compatible `.canvas` whiteboard view.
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
  static const double _stageW = 3600;
  static const double _stageH = 2400;
  static const double _originX = 1200;
  static const double _originY = 800;

  late CanvasDocument _doc;
  final TransformationController _transform = TransformationController();
  bool _connectMode = false;
  String? _connectFromId;
  String? _selectedNodeId;
  int _idSeq = 0;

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
    _transform.value = Matrix4.translationValues(-_originX + 80, -_originY + 80, 0);
  }

  @override
  void dispose() {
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

  void _save() {
    final file = _canvasFile;
    if (file != null) {
      _doc.saveToFile(file);
    }
  }

  String _nextId(String prefix) {
    _idSeq += 1;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idSeq';
  }

  void _addTextCard() {
    setState(() {
      final offset = (_doc.nodes.length % 6) * 32.0;
      final node = CanvasNode(
        id: _nextId('card'),
        type: 'text',
        x: 120 + offset,
        y: 120 + offset,
        text: 'New card',
      );
      _doc.nodes.add(node);
      _selectedNodeId = node.id;
    });
    _save();
  }

  Future<void> _addNoteCard() async {
    final notes = widget.controller.snapshot.notes;
    if (notes.isEmpty) return;
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: const Text('Add note to canvas'),
        content: SizedBox(
          width: 340,
          height: 300,
          child: ListView.builder(
            itemCount: notes.length,
            itemBuilder: (context, i) {
              final n = notes[i];
              return ListTile(
                dense: true,
                title: Text(n.title, style: AppTheme.ui(size: AppTokens.textMeta)),
                subtitle: Text(
                  n.relativePath,
                  style: AppTheme.mono(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
                onTap: () => Navigator.of(context).pop(n.relativePath),
              );
            },
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final offset = (_doc.nodes.length % 6) * 36.0;
      final node = CanvasNode(
        id: _nextId('file'),
        type: 'file',
        x: 180 + offset,
        y: 160 + offset,
        width: 240,
        height: 110,
        file: picked,
      );
      _doc.nodes.add(node);
      _selectedNodeId = node.id;
    });
    _save();
  }

  Future<void> _editTextCard(CanvasNode node) async {
    final ctrl = TextEditingController(text: node.text ?? '');
    final updated = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: const Text('Edit card'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 6,
          decoration: const InputDecoration(hintText: 'Markdown text...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(ctrl.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), ctrl.dispose);
    if (updated == null || !mounted) return;
    setState(() => node.text = updated);
    _save();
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
        _save();
      }
      return;
    }
    setState(() => _selectedNodeId = node.id);
  }

  void _deleteSelected() {
    if (_selectedNodeId == null) return;
    setState(() {
      _doc.nodes.removeWhere((n) => n.id == _selectedNodeId);
      _doc.edges.removeWhere(
        (e) => e.fromNode == _selectedNodeId || e.toNode == _selectedNodeId,
      );
      _selectedNodeId = null;
    });
    _save();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
          decoration: BoxDecoration(
            color: AppTokens.surface,
            border: Border(bottom: BorderSide(color: AppTokens.border)),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.layoutDashboard, size: 14, color: AppTokens.inkMuted),
              const SizedBox(width: 6),
              Text(
                p.basenameWithoutExtension(widget.canvasRelativePath),
                style: AppTheme.ui(size: AppTokens.textMeta, weight: FontWeight.w600),
              ),
              const SizedBox(width: AppTokens.space3),
              _CanvasToolbarButton(
                icon: LucideIcons.stickyNote,
                label: '+ Card',
                onTap: _addTextCard,
              ),
              _CanvasToolbarButton(
                icon: LucideIcons.fileText,
                label: '+ Note',
                onTap: _addNoteCard,
              ),
              _CanvasToolbarButton(
                icon: LucideIcons.arrowUpRight,
                label: _connectMode
                    ? (_connectFromId == null ? 'Pick source…' : 'Pick target…')
                    : 'Connect',
                active: _connectMode,
                onTap: () => setState(() {
                  _connectMode = !_connectMode;
                  _connectFromId = null;
                }),
              ),
              if (_selectedNodeId != null)
                _CanvasToolbarButton(
                  icon: LucideIcons.trash2,
                  label: 'Delete',
                  onTap: _deleteSelected,
                ),
              const Spacer(),
              Text(
                '${_doc.nodes.length} cards · ${_doc.edges.length} links',
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: InteractiveViewer(
            transformationController: _transform,
            constrained: false,
            minScale: 0.35,
            maxScale: 2.2,
            boundaryMargin: const EdgeInsets.all(600),
            child: SizedBox(
              width: _stageW,
              height: _stageH,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _CanvasGridAndEdgesPainter(
                        nodes: _doc.nodes,
                        edges: _doc.edges,
                        originX: _originX,
                        originY: _originY,
                        gridColor: AppTokens.border.withValues(alpha: 0.5),
                        edgeColor: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                  for (final node in _doc.nodes)
                    Positioned(
                      left: _originX + node.x,
                      top: _originY + node.y,
                      width: node.width,
                      height: node.height,
                      child: GestureDetector(
                        onTap: () => _handleNodeTap(node),
                        onDoubleTap: () {
                          if (node.type == 'file' && node.file != null) {
                            widget.controller.openNoteByPath(
                              node.file!,
                              openDrawer: true,
                            );
                          } else {
                            _editTextCard(node);
                          }
                        },
                        onPanUpdate: (details) {
                          final scale = _transform.value.getMaxScaleOnAxis();
                          setState(() {
                            node.x += details.delta.dx / scale;
                            node.y += details.delta.dy / scale;
                          });
                        },
                        onPanEnd: (_) => _save(),
                        child: Container(
                          padding: const EdgeInsets.all(AppTokens.space3),
                          decoration: BoxDecoration(
                            color: AppTokens.surface,
                            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                            border: Border.all(
                              color: (_selectedNodeId == node.id ||
                                      _connectFromId == node.id)
                                  ? AppTokens.accentPrimary
                                  : AppTokens.borderStrong,
                              width: (_selectedNodeId == node.id ||
                                      _connectFromId == node.id)
                                  ? 1.5
                                  : 1,
                            ),
                          ),
                          child: node.type == 'file'
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          LucideIcons.fileText,
                                          size: 13,
                                          color: AppTokens.inkMuted,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            p.basenameWithoutExtension(
                                              node.file ?? '',
                                            ),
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
                                    const SizedBox(height: 6),
                                    Text(
                                      node.file ?? '',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.mono(
                                        size: AppTokens.textKicker,
                                        color: AppTokens.inkMuted,
                                      ),
                                    ),
                                  ],
                                )
                              : SingleChildScrollView(
                                  child: Text(
                                    node.text ?? '',
                                    style: AppTheme.ui(
                                      size: AppTokens.textMeta,
                                      height: 1.45,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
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
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: active ? AppTokens.elevated : Colors.transparent,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            border: Border.all(
              color: active ? AppTokens.borderStrong : AppTokens.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: AppTokens.inkSecondary),
              const SizedBox(width: 5),
              Text(label, style: AppTheme.ui(size: AppTokens.textKicker)),
            ],
          ),
        ),
      ),
    );
  }
}

class _CanvasGridAndEdgesPainter extends CustomPainter {
  const _CanvasGridAndEdgesPainter({
    required this.nodes,
    required this.edges,
    required this.originX,
    required this.originY,
    required this.gridColor,
    required this.edgeColor,
  });

  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;
  final double originX;
  final double originY;
  final Color gridColor;
  final Color edgeColor;

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle dot grid.
    final dotPaint = Paint()..color = gridColor;
    const step = 32.0;
    for (double x = 0; x < size.width; x += step) {
      for (double y = 0; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }

    final byId = <String, CanvasNode>{for (final n in nodes) n.id: n};
    final linePaint = Paint()
      ..color = edgeColor
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final arrowPaint = Paint()
      ..color = edgeColor
      ..style = PaintingStyle.fill;

    for (final edge in edges) {
      final a = byId[edge.fromNode];
      final b = byId[edge.toNode];
      if (a == null || b == null) continue;
      final p1 = Offset(originX + a.x + a.width / 2, originY + a.y + a.height / 2);
      final p2 = Offset(originX + b.x + b.width / 2, originY + b.y + b.height / 2);
      canvas.drawLine(p1, p2, linePaint);

      final angle = math.atan2(p2.dy - p1.dy, p2.dx - p1.dx);
      final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
      final path = Path()
        ..moveTo(mid.dx + 6 * math.cos(angle), mid.dy + 6 * math.sin(angle))
        ..lineTo(
          mid.dx + 6 * math.cos(angle + 2.5),
          mid.dy + 6 * math.sin(angle + 2.5),
        )
        ..lineTo(
          mid.dx + 6 * math.cos(angle - 2.5),
          mid.dy + 6 * math.sin(angle - 2.5),
        )
        ..close();
      canvas.drawPath(path, arrowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasGridAndEdgesPainter oldDelegate) => true;
}
