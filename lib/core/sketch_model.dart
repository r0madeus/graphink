import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

/// Lightweight Excalidraw-compatible scene element used by the pure-Flutter
/// Eskiz module and `.excalidraw` viewer.
class SketchElement {
  SketchElement({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.text = '',
    this.points = const <List<double>>[],
    this.startId,
    this.endId,
    this.strokeColor = '#18181B',
    this.backgroundColor = 'transparent',
  });

  final String id;
  String type; // rectangle | ellipse | diamond | text | arrow
  double x;
  double y;
  double width;
  double height;
  String text;
  List<List<double>> points;
  String? startId;
  String? endId;
  String strokeColor;
  String backgroundColor;

  bool get isNode =>
      type == 'rectangle' || type == 'ellipse' || type == 'diamond';

  Map<String, dynamic> toExcalidraw() {
    final base = <String, dynamic>{
      'id': id,
      'type': type,
      'x': x,
      'y': y,
      'width': width,
      'height': height,
      'angle': 0,
      'strokeColor': strokeColor,
      'backgroundColor': backgroundColor,
      'fillStyle': 'solid',
      'strokeWidth': 2,
      'strokeStyle': 'solid',
      'roughness': 0,
      'opacity': 100,
      'groupIds': <String>[],
      'frameId': null,
      'roundness': type == 'rectangle' ? <String, dynamic>{'type': 3} : null,
      'seed': id.hashCode & 0x7fffffff,
      'version': 1,
      'versionNonce': id.hashCode & 0x7fffffff,
      'isDeleted': false,
      'boundElements': null,
      'updated': DateTime.now().millisecondsSinceEpoch,
      'link': null,
      'locked': false,
    };
    if (type == 'text') {
      base.addAll(<String, dynamic>{
        'text': text,
        'fontSize': 18,
        'fontFamily': 1,
        'textAlign': 'left',
        'verticalAlign': 'top',
        'containerId': null,
        'originalText': text,
        'lineHeight': 1.25,
        'autoResize': true,
      });
    } else if (type == 'arrow') {
      final pts = points.isEmpty
          ? <List<double>>[
              <double>[0, 0],
              <double>[width, height],
            ]
          : points;
      base.addAll(<String, dynamic>{
        'points': pts,
        'lastCommittedPoint': null,
        'startBinding': null,
        'endBinding': null,
        'startArrowhead': null,
        'endArrowhead': 'arrow',
        'elbowed': false,
      });
    }
    return base;
  }

  static SketchElement? fromExcalidraw(
    Map<String, dynamic> raw, {
    Map<String, String> containerText = const <String, String>{},
  }) {
    if (raw['isDeleted'] == true) return null;
    final type = raw['type']?.toString() ?? '';
    if (!const <String>{
      'rectangle',
      'ellipse',
      'diamond',
      'text',
      'arrow',
    }.contains(type)) {
      return null;
    }
    final id = raw['id']?.toString() ?? 'el_${raw.hashCode}';
    final x = (raw['x'] as num?)?.toDouble() ?? 0;
    final y = (raw['y'] as num?)?.toDouble() ?? 0;
    final width = (raw['width'] as num?)?.toDouble() ?? 120;
    final height = (raw['height'] as num?)?.toDouble() ?? 60;
    var text = raw['text']?.toString() ?? '';
    if (type == 'text' && raw['containerId'] != null) {
      // Bound labels are attached to their container during import.
      final container = raw['containerId'].toString();
      if (containerText.containsKey(container)) return null;
    }
    if (containerText.containsKey(id)) {
      text = containerText[id]!;
    }
    var points = <List<double>>[];
    if (type == 'arrow' && raw['points'] is List) {
      points = (raw['points'] as List)
          .whereType<List>()
          .map(
            (p) => p.length >= 2
                ? <double>[(p[0] as num).toDouble(), (p[1] as num).toDouble()]
                : <double>[0, 0],
          )
          .toList();
    }
    return SketchElement(
      id: id,
      type: type,
      x: x,
      y: y,
      width: width.abs() == 0 ? 120 : width,
      height: height.abs() == 0 ? 60 : height,
      text: text,
      points: points,
      strokeColor: raw['strokeColor']?.toString() ?? '#18181B',
      backgroundColor: raw['backgroundColor']?.toString() ?? 'transparent',
    );
  }
}

/// Excalidraw-compatible JSON document backed by [SketchElement]s.
class SketchScene {
  SketchScene({List<SketchElement>? elements})
    : elements = elements ?? <SketchElement>[];

  final List<SketchElement> elements;

  static SketchScene fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return SketchScene();
      final rawElements = (decoded['elements'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();
      final labels = <String, String>{};
      for (final rawEl in rawElements) {
        if (rawEl['type'] == 'text' &&
            rawEl['containerId'] != null &&
            rawEl['isDeleted'] != true) {
          labels[rawEl['containerId'].toString()] =
              rawEl['text']?.toString() ?? '';
        }
      }
      final elements = <SketchElement>[];
      for (final rawEl in rawElements) {
        final element = SketchElement.fromExcalidraw(
          rawEl,
          containerText: labels,
        );
        if (element != null) elements.add(element);
      }
      return SketchScene(elements: elements);
    } catch (_) {
      return SketchScene();
    }
  }

  String toJsonString() {
    final out = <Map<String, dynamic>>[];
    for (final el in elements) {
      out.add(el.toExcalidraw());
      if (el.isNode && el.text.trim().isNotEmpty) {
        final bound = SketchElement(
          id: '${el.id}_label',
          type: 'text',
          x: el.x + 12,
          y: el.y + el.height / 2 - 11,
          width: math.max(24, el.width - 24),
          height: 22,
          text: el.text,
        ).toExcalidraw();
        bound['containerId'] = el.id;
        out.add(bound);
      }
    }
    return const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
      'type': 'excalidraw',
      'version': 2,
      'source': 'locus-sketch',
      'elements': out,
      'appState': <String, dynamic>{
        'gridSize': null,
        'viewBackgroundColor': '#F7F6F2',
      },
      'files': <String, dynamic>{},
    });
  }

  static SketchScene loadFile(File file) {
    if (!file.existsSync()) return SketchScene();
    return SketchScene.fromJsonString(file.readAsStringSync());
  }

  Future<void> saveFile(File file) async {
    await file.parent.create(recursive: true);
    await file.writeAsString('${toJsonString()}\n', flush: true);
  }

  String idFor(String prefix) {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    var id = '${prefix}_$stamp';
    var n = 1;
    while (elements.any((e) => e.id == id)) {
      id = '${prefix}_${stamp}_$n';
      n++;
    }
    return id;
  }

  SketchElement addNode(String type, {double x = 80, double y = 80}) {
    final element = SketchElement(
      id: idFor(type),
      type: type,
      x: x,
      y: y,
      width: 180,
      height: 90,
      text: type == 'ellipse' ? 'Kavram' : 'Metin',
    );
    elements.add(element);
    return element;
  }

  SketchElement? connect(SketchElement from, SketchElement to) {
    if (from.id == to.id) return null;
    final arrow = SketchElement(
      id: idFor('arrow'),
      type: 'arrow',
      x: from.x + from.width / 2,
      y: from.y + from.height / 2,
      width: 0,
      height: 0,
      startId: from.id,
      endId: to.id,
    );
    elements.add(arrow);
    syncArrows();
    return arrow;
  }

  /// Recomputes free arrow geometry for arrows bound to two nodes.
  void syncArrows() {
    final byId = <String, SketchElement>{for (final e in elements) e.id: e};
    for (final el in elements) {
      if (el.type == 'arrow' && el.startId != null && el.endId != null) {
        final from = byId[el.startId];
        final to = byId[el.endId];
        if (from == null || to == null) continue;
        final start = _anchor(from, to);
        final end = _anchor(to, from);
        el.x = start.dx;
        el.y = start.dy;
        el.width = end.dx - start.dx;
        el.height = end.dy - start.dy;
      }
    }
  }

  static ({double dx, double dy}) _anchor(
    SketchElement from,
    SketchElement to,
  ) {
    final fc = (x: from.x + from.width / 2, y: from.y + from.height / 2);
    final tc = (x: to.x + to.width / 2, y: to.y + to.height / 2);
    final dx = tc.x - fc.x;
    final dy = tc.y - fc.y;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len == 0) return (dx: fc.x, dy: fc.y);
    // Intersect the ray with the source rectangle edge.
    final tx = dx.abs() < 1e-6 ? double.infinity : (from.width / 2) / dx.abs();
    final ty = dy.abs() < 1e-6 ? double.infinity : (from.height / 2) / dy.abs();
    final t = math.min(tx, ty);
    return (dx: fc.x + dx * t, dy: fc.y + dy * t);
  }

  String toSvg() {
    final buffer = StringBuffer();
    var maxX = 800.0;
    var maxY = 600.0;
    for (final el in elements) {
      maxX = math.max(maxX, el.x + el.width + 40);
      maxY = math.max(maxY, el.y + el.height + 40);
    }
    buffer.write(
      '<svg xmlns="http://www.w3.org/2000/svg" width="${maxX.ceil()}" '
      'height="${maxY.ceil()}" viewBox="0 0 ${maxX.ceil()} ${maxY.ceil()}">',
    );
    buffer.write(
      '<defs><marker id="arrow" markerWidth="10" markerHeight="10" refX="8" '
      'refY="3" orient="auto"><path d="M0,0 L0,6 L9,3 z" fill="#18181B"/>'
      '</marker></defs>',
    );
    buffer.write('<rect width="100%" height="100%" fill="#F7F6F2"/>');
    for (final el in elements) {
      final stroke = el.strokeColor;
      final fill = el.backgroundColor == 'transparent'
          ? 'none'
          : el.backgroundColor;
      if (el.type == 'rectangle' || el.type == 'diamond') {
        if (el.type == 'rectangle') {
          buffer.write(
            '<rect x="${el.x}" y="${el.y}" width="${el.width}" '
            'height="${el.height}" rx="10" fill="$fill" stroke="$stroke" '
            'stroke-width="2"/>',
          );
        } else {
          final cx = el.x + el.width / 2;
          final cy = el.y + el.height / 2;
          buffer.write(
            '<polygon points="$cx,${el.y} ${el.x + el.width},$cy $cx,${el.y + el.height} ${el.x},$cy" '
            'fill="$fill" stroke="$stroke" stroke-width="2"/>',
          );
        }
        if (el.text.trim().isNotEmpty) {
          buffer.write(
            '<text x="${el.x + el.width / 2}" y="${el.y + el.height / 2}" '
            'font-family="sans-serif" font-size="16" fill="#18181B" '
            'text-anchor="middle" dominant-baseline="middle">'
            '${_escapeXml(el.text)}</text>',
          );
        }
      } else if (el.type == 'ellipse') {
        final cx = el.x + el.width / 2;
        final cy = el.y + el.height / 2;
        buffer.write(
          '<ellipse cx="$cx" cy="$cy" rx="${el.width / 2}" '
          'ry="${el.height / 2}" fill="$fill" stroke="$stroke" '
          'stroke-width="2"/>',
        );
        if (el.text.trim().isNotEmpty) {
          buffer.write(
            '<text x="$cx" y="$cy" font-family="sans-serif" font-size="16" '
            'fill="#18181B" text-anchor="middle" dominant-baseline="middle">'
            '${_escapeXml(el.text)}</text>',
          );
        }
      } else if (el.type == 'text') {
        buffer.write(
          '<text x="${el.x}" y="${el.y + 18}" font-family="sans-serif" '
          'font-size="18" fill="#18181B">${_escapeXml(el.text)}</text>',
        );
      } else if (el.type == 'arrow') {
        final pts = el.points.isEmpty
            ? <List<double>>[
                <double>[0, 0],
                <double>[el.width, el.height],
              ]
            : el.points;
        final start = pts.first;
        final end = pts.last;
        final x1 = el.x + start[0];
        final y1 = el.y + start[1];
        final x2 = el.x + end[0];
        final y2 = el.y + end[1];
        buffer.write(
          '<line x1="$x1" y1="$y1" x2="$x2" y2="$y2" stroke="$stroke" '
          'stroke-width="2" marker-end="url(#arrow)"/>',
        );
      }
    }
    buffer.write('</svg>');
    return buffer.toString();
  }

  static String _escapeXml(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}
