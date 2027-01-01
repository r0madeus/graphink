import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mermaid_core/mermaid_core.dart' as core;
import 'package:mermaid_flutter/mermaid_flutter.dart';

import '../theme/app_theme.dart';
import '../theme/locus_palette.dart';
import 'sketch_model.dart';

/// Builds a Mermaid theme that follows the active Locus palette (Calm Paper
/// light/dark or custom JSON themes) instead of Material's default blues.
core.MermaidTheme mermaidThemeForPalette(LocusPalette palette) {
  final base = palette.brightness == Brightness.dark
      ? const ColorScheme.dark()
      : const ColorScheme.light();
  final scheme = base.copyWith(
    primary: palette.accentPrimary,
    onPrimary: palette.accentOnPrimary,
    primaryContainer: palette.elevated,
    onPrimaryContainer: palette.inkPrimary,
    secondary: palette.elevated,
    onSecondary: palette.inkPrimary,
    secondaryContainer: palette.surface,
    onSecondaryContainer: palette.inkPrimary,
    tertiary: palette.border,
    onTertiary: palette.inkPrimary,
    tertiaryContainer: palette.elevated,
    onTertiaryContainer: palette.inkPrimary,
    error: palette.signalRec,
    onError: Colors.white,
    surface: palette.canvas,
    onSurface: palette.inkPrimary,
    onSurfaceVariant: palette.inkSecondary,
    outline: palette.border,
    outlineVariant: palette.borderSubtle,
    surfaceContainerHighest: palette.elevated,
    surfaceContainerHigh: palette.elevated,
    surfaceContainer: palette.surface,
    surfaceContainerLow: palette.surface,
    surfaceContainerLowest: palette.canvas,
  );
  return MaterialMermaidTheme.fromColorScheme(
    scheme,
    textTheme: TextTheme(
      bodyMedium: TextStyle(
        fontFamily: AppTheme.uiFontFamily,
        fontFamilyFallback: AppTheme.uiFontFallback,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

/// Fixed light Calm Paper theme used for HTML/PDF/print exports.
core.MermaidTheme get exportMermaidTheme =>
    mermaidThemeForPalette(LocusPalette.paperLight);

/// Parses and lays out [source] with the Flutter text measurer.
core.RenderScene renderMermaidScene(
  String source, {
  core.MermaidTheme? theme,
}) {
  return core.Mermaid(
    measurer: const FlutterTextMeasurer(),
    theme: theme ?? exportMermaidTheme,
  ).render(source);
}

/// Renders [source] as a standalone SVG document string.
String renderMermaidSvg(String source, {core.MermaidTheme? theme}) {
  final scene = renderMermaidScene(source, theme: theme);
  return core.renderSceneToSvg(scene);
}

/// Renders [source] to PNG bytes without mounting a widget.
Future<Uint8List> renderMermaidPng(
  String source, {
  core.MermaidTheme? theme,
  double pixelRatio = 2,
}) {
  return renderToPng(
    source,
    pixelRatio: pixelRatio,
    theme: theme ?? exportMermaidTheme,
  );
}

/// Converts the rendered scene nodes and edges into an editable `.excalidraw`
/// scene with rectangles and arrows. This is intentionally approximate:
/// styling, clusters and non-graph diagram types keep their positions but use
/// simple sketch primitives.
SketchScene? mermaidToSketchScene(
  String source, {
  core.MermaidTheme? theme,
}) {
  final scene = renderMermaidScene(source, theme: theme);
  final labels = <String, String>{};
  final edges = <({String from, String to})>[];
  void walk(core.SceneNode node) {
    if (node is! core.SceneGroup) return;
    if (node.role == core.SceneGroupRole.node && node.id != null) {
      labels[node.id!] = (node.semanticLabel ?? node.id!).replaceAll('\n', ' ');
    }
    final edge = node.edge;
    if (edge != null) {
      edges.add((from: edge.fromId, to: edge.toId));
    }
    for (final child in node.children) {
      walk(child);
    }
  }

  for (final node in scene.nodes) {
    walk(node);
  }
  final bounds = scene.nodeBounds;
  if (bounds.isEmpty) return null;
  final sketch = SketchScene();
  final byId = <String, SketchElement>{};
  const margin = 24.0;
  for (final entry in bounds.entries) {
    final rect = entry.value;
    final element = SketchElement(
      id: 'mermaid_${entry.key}',
      type: 'rectangle',
      x: rect.left + margin,
      y: rect.top + margin,
      width: rect.width.clamp(60.0, 360.0),
      height: rect.height.clamp(40.0, 200.0),
      text: labels[entry.key] ?? entry.key,
    );
    sketch.elements.add(element);
    byId[entry.key] = element;
  }
  final seen = <String>{};
  for (final edge in edges) {
    final from = byId[edge.from];
    final to = byId[edge.to];
    if (from == null || to == null || from.id == to.id) continue;
    final key = '${from.id}->${to.id}';
    if (!seen.add(key)) continue;
    sketch.connect(from, to);
  }
  sketch.syncArrows();
  return sketch;
}
