import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/sketch_model.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Pure-Flutter "Eskiz / Çizim Tahtası" board with Excalidraw-compatible
/// `.excalidraw` persistence and SVG export (no WebView).
class SketchView extends StatefulWidget {
  const SketchView({
    required this.controller,
    this.relativePath = 'Sketch.excalidraw',
    super.key,
  });

  final WorkspaceController controller;
  final String relativePath;

  @override
  State<SketchView> createState() => _SketchViewState();
}

class _SketchViewState extends State<SketchView> {
  static const double _stageW = 3200;
  static const double _stageH = 2400;
  static const double _originX = 800;
  static const double _originY = 500;

  late SketchScene _scene;
  final TransformationController _transform = TransformationController();
  String? _selectedId;
  String? _connectFromId;
  bool _connectMode = false;
  Timer? _saveDebounce;

  String get _abs {
    if (p.isAbsolute(widget.relativePath)) return widget.relativePath;
    final root = widget.controller.snapshot.rootPath;
    if (root.trim().isEmpty) return widget.relativePath;
    return p.join(root, widget.relativePath);
  }

  File? get _file {
    if (widget.controller.snapshot.isSample ||
        widget.controller.snapshot.rootPath.trim().isEmpty) {
      return null;
    }
    return File(_abs);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SketchView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.relativePath != widget.relativePath) {
      _saveDebounce?.cancel();
      _selectedId = null;
      _connectFromId = null;
      _connectMode = false;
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
    final file = _file;
    if (file != null && file.existsSync()) {
      _scene = SketchScene.loadFile(file);
    } else {
      _scene = SketchScene();
      final a = _scene.addNode('rectangle', x: 80, y: 80)..text = 'Dava';
      _scene.addNode('ellipse', x: 360, y: 80)..text = 'İtiraz';
      final b = _scene.elements.last;
      _scene.connect(a, b);
    }
    _scene.syncArrows();
  }

  void _scheduleSave() {
    _saveDebounce?.cancel();
    final file = _file;
    if (file == null) return;
    _saveDebounce = Timer(const Duration(milliseconds: 220), () {
      unawaited(_scene.saveFile(file));
    });
  }

  Offset _centerWorld() {
    final size = MediaQuery.sizeOf(context);
    final m = _transform.value;
    final scale = m.getMaxScaleOnAxis().clamp(0.3, 3.0);
    final tx = m.storage[12];
    final ty = m.storage[13];
    return Offset(
      ((size.width / 2) - tx) / scale - _originX,
      ((size.height / 2) - ty) / scale - _originY,
    );
  }

  void _addElement(String type) {
    final center = _centerWorld();
    setState(() {
      final el = _scene.addNode(type, x: center.dx - 90, y: center.dy - 45);
      _selectedId = el.id;
    });
    _scheduleSave();
  }

  void _deleteSelected() {
    if (_selectedId == null) return;
    final id = _selectedId!;
    setState(() {
      _scene.elements.removeWhere((e) => e.id == id);
      _scene.elements.removeWhere(
        (e) => e.type == 'arrow' && (e.startId == id || e.endId == id),
      );
      _selectedId = null;
      _connectFromId = null;
    });
    _scheduleSave();
  }

  Future<void> _editText(SketchElement element) async {
    final l10n = AppLocalizations.of(context)!;
    final ctrl = TextEditingController(text: element.text);
    final updated = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.sketchEditLabel),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 2,
          style: AppTheme.ui(size: AppTokens.textMeta),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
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
    setState(() => element.text = updated);
    _scheduleSave();
  }

  void _handleTap(SketchElement element) {
    if (_connectMode) {
      if (_connectFromId == null) {
        setState(() => _connectFromId = element.id);
      } else if (_connectFromId != element.id) {
        final from = _scene.elements
            .where((e) => e.id == _connectFromId)
            .firstOrNull;
        if (from != null) {
          setState(() {
            _scene.connect(from, element);
          });
          _scheduleSave();
        }
        setState(() {
          _connectFromId = null;
          _connectMode = false;
        });
      }
      return;
    }
    setState(() {
      _selectedId = element.id;
    });
  }

  Future<void> _exportSvg() async {
    final l10n = AppLocalizations.of(context)!;
    final dirPath = p.dirname(_abs);
    final stem = p.basenameWithoutExtension(_abs);
    final svgFile = File(p.join(dirPath, '$stem.svg'));
    try {
      await svgFile.parent.create(recursive: true);
      await svgFile.writeAsString(_scene.toSvg(), flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            l10n.sketchExported(p.basename(svgFile.path)),
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text('$err', style: AppTheme.ui(size: AppTokens.textMeta)),
        ),
      );
    }
  }

  void _fitToView() {
    final nodes = _scene.elements
        .where((e) => e.isNode || e.type == 'text')
        .toList();
    if (nodes.isEmpty) return;
    var minX = nodes.map((e) => e.x).reduce((a, b) => a < b ? a : b);
    var minY = nodes.map((e) => e.y).reduce((a, b) => a < b ? a : b);
    var maxX = nodes.map((e) => e.x + e.width).reduce((a, b) => a > b ? a : b);
    var maxY = nodes.map((e) => e.y + e.height).reduce((a, b) => a > b ? a : b);
    final size = MediaQuery.sizeOf(context);
    final scale = (size.width / ((maxX - minX) + 160)).clamp(0.4, 1.25);
    final cx = _originX + (minX + maxX) / 2;
    final cy = _originY + (minY + maxY) / 2;
    setState(() {
      _transform.value = Matrix4.identity()
        ..setEntry(0, 0, scale)
        ..setEntry(1, 1, scale)
        ..setEntry(0, 3, size.width / 2 - cx * scale)
        ..setEntry(1, 3, size.height / 2 - cy * scale);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final nodes = _scene.elements
        .where((e) => e.isNode || e.type == 'text')
        .toList();
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.delete): _deleteSelected,
        const SingleActivator(LogicalKeyboardKey.backspace): _deleteSelected,
        const SingleActivator(LogicalKeyboardKey.escape): () {
          setState(() {
            _selectedId = null;
            _connectFromId = null;
            _connectMode = false;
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
                            LucideIcons.pencilRuler,
                            size: AppTokens.iconSm,
                            color: AppTokens.inkMuted,
                          ),
                          const SizedBox(width: AppTokens.space2),
                          Text(
                            p.basename(widget.relativePath),
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: AppTokens.space3),
                          _SketchTool(
                            icon: LucideIcons.square,
                            label: l10n.sketchAddBox,
                            onTap: () => _addElement('rectangle'),
                          ),
                          _SketchTool(
                            icon: LucideIcons.circle,
                            label: l10n.sketchAddEllipse,
                            onTap: () => _addElement('ellipse'),
                          ),
                          _SketchTool(
                            icon: LucideIcons.type,
                            label: l10n.sketchAddText,
                            onTap: () => _addElement('text'),
                          ),
                          _SketchTool(
                            icon: LucideIcons.arrowUpRight,
                            label: l10n.sketchConnect,
                            active: _connectMode,
                            onTap: () => setState(() {
                              _connectMode = !_connectMode;
                              _connectFromId = null;
                            }),
                          ),
                          _SketchTool(
                            icon: LucideIcons.maximize2,
                            label: l10n.canvasFitView,
                            onTap: _fitToView,
                          ),
                          _SketchTool(
                            icon: LucideIcons.fileDown,
                            label: l10n.sketchExportSvg,
                            onTap: () => unawaited(_exportSvg()),
                          ),
                          if (_selectedId != null)
                            _SketchTool(
                              icon: LucideIcons.trash2,
                              label: l10n.canvasDeleteSelected,
                              onTap: _deleteSelected,
                            ),
                        ],
                      ),
                    ),
                  ),
                  Text(
                    '${_scene.elements.length} · ${l10n.sketchTitle}',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                      tabular: true,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                transformationController: _transform,
                constrained: false,
                minScale: 0.3,
                maxScale: 2.5,
                boundaryMargin: const EdgeInsets.all(600),
                child: SizedBox(
                  width: _stageW,
                  height: _stageH,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: () => setState(() {
                            _selectedId = null;
                            _connectMode = false;
                            _connectFromId = null;
                          }),
                          child: CustomPaint(
                            painter: _SketchGridPainter(
                              gridColor: AppTokens.border.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _SketchArrowPainter(
                            elements: _scene.elements,
                            originX: _originX,
                            originY: _originY,
                            color: AppTokens.inkSecondary,
                            selectedColor: AppTokens.accentPrimary,
                            selectedId: _selectedId,
                          ),
                        ),
                      ),
                      for (final element in nodes) _buildElement(element),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildElement(SketchElement element) {
    final selected = _selectedId == element.id || _connectFromId == element.id;
    final isText = element.type == 'text';
    final shape = isText
        ? Container(
            padding: const EdgeInsets.all(AppTokens.space2),
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(
                color: selected ? AppTokens.accentPrimary : Colors.transparent,
              ),
            ),
            child: Text(
              element.text.isEmpty ? 'Metin' : element.text,
              style: AppTheme.ui(
                size: AppTokens.textBody,
                weight: FontWeight.w500,
                color: AppTokens.inkPrimary,
              ),
            ),
          )
        : Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.all(AppTokens.space2),
            decoration: BoxDecoration(
              color: AppTokens.surface,
              borderRadius: BorderRadius.circular(
                element.type == 'ellipse'
                    ? AppTokens.radiusFull
                    : AppTokens.radiusMd,
              ),
              border: Border.all(
                color: selected
                    ? AppTokens.accentPrimary
                    : AppTokens.borderStrong,
                width: selected ? 2 : 1.5,
              ),
              boxShadow: AppTheme.floatingShadow(),
            ),
            child: Text(
              element.text.isEmpty ? '…' : element.text,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                weight: FontWeight.w600,
              ),
            ),
          );
    return Positioned(
      left: _originX + element.x,
      top: _originY + element.y,
      width: element.width,
      height: isText ? 40 : element.height,
      child: GestureDetector(
        onTap: () => _handleTap(element),
        onDoubleTap: () => unawaited(_editText(element)),
        onPanUpdate: (details) {
          setState(() {
            element.x += details.delta.dx;
            element.y += details.delta.dy;
            if (element.type != 'arrow') _scene.syncArrows();
          });
        },
        onPanEnd: (_) => _scheduleSave(),
        child: MouseRegion(cursor: SystemMouseCursors.move, child: shape),
      ),
    );
  }
}

class _SketchTool extends StatelessWidget {
  const _SketchTool({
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

class _SketchGridPainter extends CustomPainter {
  _SketchGridPainter({required this.gridColor});

  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    const step = 32.0;
    for (var x = 0.0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SketchGridPainter oldDelegate) =>
      oldDelegate.gridColor != gridColor;
}

class _SketchArrowPainter extends CustomPainter {
  _SketchArrowPainter({
    required this.elements,
    required this.originX,
    required this.originY,
    required this.color,
    required this.selectedColor,
    required this.selectedId,
  });

  final List<SketchElement> elements;
  final double originX;
  final double originY;
  final Color color;
  final Color selectedColor;
  final String? selectedId;

  @override
  void paint(Canvas canvas, Size size) {
    for (final el in elements) {
      if (el.type != 'arrow') continue;
      final paint = Paint()
        ..color = selectedId == el.id ? selectedColor : color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      final pts = el.points.isEmpty
          ? <List<double>>[
              <double>[0, 0],
              <double>[el.width, el.height],
            ]
          : el.points;
      final path = Path();
      for (var i = 0; i < pts.length; i++) {
        final x = originX + el.x + pts[i][0];
        final y = originY + el.y + pts[i][1];
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, paint);
      final last = pts.last;
      final prev = pts.length > 1 ? pts[pts.length - 2] : <double>[0, 0];
      final dx = last[0] - prev[0];
      final dy = last[1] - prev[1];
      final len = (dx * dx + dy * dy) > 0 ? math.sqrt(dx * dx + dy * dy) : 1.0;
      final ux = dx / len;
      final uy = dy / len;
      final ex = originX + el.x + last[0];
      final ey = originY + el.y + last[1];
      const head = 10.0;
      final left = Offset(
        ex - ux * head - uy * head * 0.5,
        ey - uy * head + ux * head * 0.5,
      );
      final right = Offset(
        ex - ux * head + uy * head * 0.5,
        ey - uy * head - ux * head * 0.5,
      );
      final headPath = Path()
        ..moveTo(ex, ey)
        ..lineTo(left.dx, left.dy)
        ..lineTo(right.dx, right.dy)
        ..close();
      canvas.drawPath(
        headPath,
        Paint()..color = selectedId == el.id ? selectedColor : color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SketchArrowPainter oldDelegate) => true;
}
