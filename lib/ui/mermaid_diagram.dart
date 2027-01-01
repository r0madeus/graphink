import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:mermaid_core/mermaid_core.dart' as core;
import 'package:mermaid_flutter/mermaid_flutter.dart';

import '../core/mermaid_export.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../theme/locus_palette.dart';

typedef MermaidExportCallback =
    Future<void> Function(String extension, String label, List<int> bytes);
typedef MermaidSketchExportCallback = Future<void> Function(String source);

/// Renders a Mermaid fenced block as a native, pan/zoomable diagram card.
///
/// Uses the pure-Dart `mermaid_flutter`/`mermaid_core` engine (no WebView or
/// JavaScript) and supports all diagram types the engine detects (flowcharts,
/// sequence, state, class, ER, Gantt and more). Invalid syntax falls back to
/// an error card that still exposes the source and copy action.
class MermaidDiagramCard extends StatefulWidget {
  const MermaidDiagramCard({
    required this.source,
    required this.l10n,
    this.onExport,
    this.onExportToSketch,
    this.onEditSource,
    super.key,
  });

  final String source;
  final AppLocalizations l10n;
  final MermaidExportCallback? onExport;
  final MermaidSketchExportCallback? onExportToSketch;
  final VoidCallback? onEditSource;

  @override
  State<MermaidDiagramCard> createState() => _MermaidDiagramCardState();
}

class _MermaidDiagramCardState extends State<MermaidDiagramCard> {
  bool _showSource = false;
  LocusPalette? _themePalette;
  String? _sceneSource;
  core.RenderScene? _scene;
  Object? _sceneError;
  core.MermaidTheme? _mermaidTheme;

  void _ensureScene() {
    final palette = AppTokens.palette;
    if (_themePalette == palette && _sceneSource == widget.source) return;
    _themePalette = palette;
    _sceneSource = widget.source;
    _mermaidTheme = mermaidThemeForPalette(palette);
    try {
      _scene = renderMermaidScene(widget.source, theme: _mermaidTheme);
      _sceneError = null;
    } catch (err) {
      _scene = null;
      _sceneError = err;
    }
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(message, style: AppTheme.ui(size: AppTokens.textMeta)),
      ),
    );
  }

  Future<void> _copySvg() async {
    final l10n = widget.l10n;
    try {
      final svg = renderMermaidSvg(widget.source, theme: _mermaidTheme);
      await Clipboard.setData(ClipboardData(text: svg));
      _notice(l10n.mermaidCopySvgDone);
    } catch (_) {
      _notice(l10n.mermaidExportFailed);
    }
  }

  Future<void> _exportSvg() async {
    final callback = widget.onExport;
    if (callback == null) return;
    try {
      final svg = renderMermaidSvg(widget.source, theme: _mermaidTheme);
      await callback('svg', 'SVG', utf8.encode(svg));
    } catch (_) {
      _notice(widget.l10n.mermaidExportFailed);
    }
  }

  Future<void> _exportPng() async {
    final callback = widget.onExport;
    if (callback == null) return;
    try {
      final bytes = await renderMermaidPng(
        widget.source,
        theme: _mermaidTheme,
      );
      await callback('png', 'PNG', bytes);
    } catch (_) {
      _notice(widget.l10n.mermaidExportFailed);
    }
  }

  Future<void> _exportSketch() async {
    final callback = widget.onExportToSketch;
    if (callback == null) return;
    try {
      await callback(widget.source);
    } catch (_) {
      _notice(widget.l10n.mermaidExportFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    _ensureScene();
    final l10n = widget.l10n;
    final valid = _scene != null;
    final unsupported = _sceneError is UnsupportedError;
    final theme = _mermaidTheme!;
    return Container(
      key: const ValueKey<String>('mermaid-card'),
      margin: const EdgeInsets.symmetric(vertical: AppTokens.space3),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space1 + 2,
            ),
            decoration: BoxDecoration(
              color: AppTokens.canvas,
              border: Border(
                bottom: BorderSide(color: AppTokens.borderSubtle, width: 1),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  LucideIcons.waypoints,
                  size: AppTokens.iconXs,
                  color: AppTokens.inkMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l10n.mermaidDiagramTitle,
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
                if (widget.onEditSource != null)
                  _MermaidToolbarButton(
                    key: const ValueKey<String>('mermaid-edit-source'),
                    tooltip: l10n.mermaidEditSource,
                    icon: LucideIcons.pencil,
                    onTap: widget.onEditSource!,
                  ),
                _MermaidToolbarButton(
                  key: const ValueKey<String>('mermaid-toggle-source'),
                  tooltip: _showSource
                      ? l10n.mermaidHideSource
                      : l10n.mermaidShowSource,
                  icon: _showSource ? LucideIcons.eyeOff : LucideIcons.code,
                  onTap: () => setState(() => _showSource = !_showSource),
                ),
                PopupMenuButton<String>(
                  key: const ValueKey<String>('mermaid-export-menu'),
                  tooltip: l10n.exportPdf,
                  color: AppTokens.overlay,
                  padding: EdgeInsets.zero,
                  iconSize: AppTokens.iconXs,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  icon: Icon(
                    LucideIcons.download,
                    color: AppTokens.inkSecondary,
                  ),
                  onSelected: (action) {
                    switch (action) {
                      case 'copySvg':
                        unawaited(_copySvg());
                      case 'exportSvg':
                        unawaited(_exportSvg());
                      case 'exportPng':
                        unawaited(_exportPng());
                      case 'exportSketch':
                        unawaited(_exportSketch());
                    }
                  },
                  itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(
                      value: 'copySvg',
                      child: Text(l10n.mermaidCopySvg),
                    ),
                    if (widget.onExport != null) ...[
                      PopupMenuItem<String>(
                        value: 'exportSvg',
                        child: Text(l10n.mermaidExportSvg),
                      ),
                      PopupMenuItem<String>(
                        value: 'exportPng',
                        child: Text(l10n.mermaidExportPng),
                      ),
                    ],
                    if (widget.onExportToSketch != null)
                      PopupMenuItem<String>(
                        value: 'exportSketch',
                        child: Text(l10n.mermaidExportSketch),
                      ),
                  ],
                ),
                _MermaidToolbarButton(
                  key: const ValueKey<String>('mermaid-fullscreen'),
                  tooltip: l10n.mermaidFullscreen,
                  icon: LucideIcons.maximize2,
                  onTap: () => _openFullscreen(context),
                ),
              ],
            ),
          ),
          if (!valid)
            _MermaidErrorView(
              l10n: l10n,
              unsupported: unsupported,
            )
          else
            _MermaidCanvas(
              source: widget.source,
              l10n: l10n,
              theme: theme,
              height: (MediaQuery.sizeOf(context).height * 0.32).clamp(
                200.0,
                340.0,
              ),
            ),
          if (_showSource || !valid)
            _MermaidSourceView(
              source: widget.source,
              copyLabel: l10n.copyCode,
              showHeader: valid,
            ),
        ],
      ),
    );
  }

  Future<void> _openFullscreen(BuildContext context) async {
    await showDialog<void>(
      context: context,
      barrierColor: AppTokens.scrimColor,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: AppTokens.canvas,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: AppTokens.modalHeaderHeight,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space4,
                ),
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
                    Icon(
                      LucideIcons.waypoints,
                      size: AppTokens.iconSm,
                      color: AppTokens.inkSecondary,
                    ),
                    const SizedBox(width: AppTokens.space2),
                    Expanded(
                      child: Text(
                        widget.l10n.mermaidDiagramTitle,
                        style: AppTheme.ui(
                          size: AppTokens.textSection,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: widget.l10n.mermaidExitFullscreen,
                      iconSize: AppTokens.iconSm,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: Icon(
                        LucideIcons.minimize2,
                        color: AppTokens.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _MermaidCanvas(
                  source: widget.source,
                  l10n: widget.l10n,
                  theme: _mermaidTheme!,
                  height: double.infinity,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MermaidCanvas extends StatefulWidget {
  const _MermaidCanvas({
    required this.source,
    required this.l10n,
    required this.theme,
    required this.height,
  });

  final String source;
  final AppLocalizations l10n;
  final core.MermaidTheme theme;
  final double height;

  @override
  State<_MermaidCanvas> createState() => _MermaidCanvasState();
}

class _MermaidCanvasState extends State<_MermaidCanvas> {
  final TransformationController _transform = TransformationController();
  final GlobalKey _diagramKey = GlobalKey();
  Size _viewport = Size.zero;
  bool _fitPending = true;

  @override
  void didUpdateWidget(covariant _MermaidCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _fitPending = true;
    }
  }

  void _scheduleInitialFit() {
    if (!_fitPending) return;
    _fitPending = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fit();
    });
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _applyScale(double scale) {
    final current = _transform.value.getMaxScaleOnAxis();
    final next = (current * scale).clamp(0.25, 4.0);
    final factor = next / (current == 0 ? 1 : current);
    final matrix = Matrix4.copy(_transform.value)
      ..multiply(Matrix4.diagonal3Values(factor, factor, 1));
    _transform.value = matrix;
  }

  void _reset() {
    _transform.value = Matrix4.identity();
  }

  void _fit() {
    final box = _diagramKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || _viewport.isEmpty) {
      _reset();
      return;
    }
    final child = box.size;
    if (child.width <= 0 || child.height <= 0) {
      _reset();
      return;
    }
    final availableWidth = math.max(80.0, _viewport.width - 40);
    final scale = math
        .min(
          availableWidth / (child.width + 2 * AppTokens.space3),
          _viewport.height / (child.height + 2 * AppTokens.space3),
        )
        .clamp(0.25, 4.0);
    final dx = 8 + (availableWidth - child.width * scale) / 2;
    final dy = (_viewport.height - child.height * scale) / 2;
    _transform.value = Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final body = LayoutBuilder(
      builder: (context, constraints) {
        _viewport = Size(constraints.maxWidth, constraints.maxHeight);
        _scheduleInitialFit();
        return Stack(
          children: [
            Positioned.fill(
              child: ClipRect(
                child: InteractiveViewer(
                  transformationController: _transform,
                  minScale: 0.25,
                  maxScale: 4,
                  constrained: false,
                  boundaryMargin: const EdgeInsets.all(160),
                  child: RepaintBoundary(
                    key: _diagramKey,
                    child: Padding(
                      padding: const EdgeInsets.all(AppTokens.space3),
                      child: MermaidDiagram(
                        source: widget.source,
                        theme: widget.theme,
                        keepLastGoodSceneOnError: false,
                        errorBuilder: (context, error) =>
                            const SizedBox(width: 120, height: 60),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: AppTokens.space2,
              top: AppTokens.space2,
              child: _MermaidZoomControls(
                l10n: widget.l10n,
                onZoomIn: () => _applyScale(1.25),
                onZoomOut: () => _applyScale(0.8),
                onReset: _reset,
                onFit: _fit,
              ),
            ),
          ],
        );
      },
    );
    if (widget.height.isInfinite) return body;
    return SizedBox(height: widget.height, child: body);
  }
}

class _MermaidZoomControls extends StatelessWidget {
  const _MermaidZoomControls({
    required this.l10n,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onReset,
    required this.onFit,
  });

  final AppLocalizations l10n;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onReset;
  final VoidCallback onFit;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTokens.overlay.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.borderSubtle, width: 0.75),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MermaidToolbarButton(
            key: const ValueKey<String>('mermaid-zoom-in'),
            tooltip: l10n.zoomInTooltip,
            icon: LucideIcons.zoomIn,
            onTap: onZoomIn,
          ),
          _MermaidToolbarButton(
            key: const ValueKey<String>('mermaid-zoom-out'),
            tooltip: l10n.zoomOutTooltip,
            icon: LucideIcons.zoomOut,
            onTap: onZoomOut,
          ),
          _MermaidToolbarButton(
            key: const ValueKey<String>('mermaid-reset'),
            tooltip: l10n.mermaidResetZoom,
            icon: LucideIcons.refreshCw,
            onTap: onReset,
          ),
          _MermaidToolbarButton(
            key: const ValueKey<String>('mermaid-fit'),
            tooltip: l10n.fitViewTooltip,
            icon: LucideIcons.scan,
            onTap: onFit,
          ),
        ],
      ),
    );
  }
}

class _MermaidToolbarButton extends StatelessWidget {
  const _MermaidToolbarButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space1 + 2),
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

class _MermaidErrorView extends StatelessWidget {
  const _MermaidErrorView({
    required this.l10n,
    required this.unsupported,
  });

  final AppLocalizations l10n;
  final bool unsupported;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey<String>('mermaid-error'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppTokens.space4),
      color: AppTokens.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.triangleAlert,
                size: AppTokens.iconSm,
                color: AppTokens.signalRec,
              ),
              const SizedBox(width: AppTokens.space2),
              Expanded(
                child: Text(
                  l10n.mermaidRenderError,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    weight: FontWeight.w600,
                    color: AppTokens.signalRec,
                  ),
                ),
              ),
            ],
          ),
          if (unsupported) ...[
            const SizedBox(height: AppTokens.space1),
            Text(
              l10n.mermaidUnsupported,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MermaidSourceView extends StatelessWidget {
  const _MermaidSourceView({
    required this.source,
    required this.copyLabel,
    required this.showHeader,
  });

  final String source;
  final String copyLabel;
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey<String>('mermaid-source'),
      decoration: BoxDecoration(
        color: AppTokens.codeBg,
        border: Border(
          top: BorderSide(color: AppTokens.borderSubtle, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showHeader)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space3,
                AppTokens.space1,
                4,
                AppTokens.space1,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'mermaid',
                      style: AppTheme.mono(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                  _MermaidCopyButton(code: source, copyLabel: copyLabel),
                ],
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(
              AppTokens.space3,
              showHeader ? 0 : AppTokens.space3,
              AppTokens.space3,
              AppTokens.space3,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  source,
                  style: AppTheme.mono(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkPrimary,
                  ).copyWith(height: 1.5),
                ),
                if (!showHeader) ...[
                  const SizedBox(width: AppTokens.space2),
                  _MermaidCopyButton(code: source, copyLabel: copyLabel),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MermaidCopyButton extends StatefulWidget {
  const _MermaidCopyButton({required this.code, required this.copyLabel});

  final String code;
  final String copyLabel;

  @override
  State<_MermaidCopyButton> createState() => _MermaidCopyButtonState();
}

class _MermaidCopyButtonState extends State<_MermaidCopyButton> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.code));
    _timer?.cancel();
    setState(() => _copied = true);
    _timer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.copyLabel,
      child: InkWell(
        onTap: _copy,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space1),
          child: Icon(
            _copied ? LucideIcons.check : LucideIcons.copy,
            size: AppTokens.iconXs,
            color: _copied ? AppTokens.statusOk : AppTokens.inkMuted,
          ),
        ),
      ),
    );
  }
}
