import 'dart:convert';
import 'dart:io';

/// Node inside an Obsidian-compatible JSON Canvas 1.0 (`.canvas`) document.
/// Preserves unknown JSON fields in [extra] so round-tripping never strips
/// Obsidian-specific attributes (e.g. `url`, `subpath`, `background`).
class CanvasNode {
  CanvasNode({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    this.width = 240,
    this.height = 130,
    this.text,
    this.file,
    this.label,
    this.color,
    Map<String, dynamic>? extra,
  }) : extra = extra ?? <String, dynamic>{};

  final String id;
  final String type; // 'text' | 'file' | 'group' | 'link'
  double x;
  double y;
  double width;
  double height;
  String? text;
  String? file;
  String? label;
  String? color;
  final Map<String, dynamic> extra;

  static const Set<String> _knownKeys = <String>{
    'id',
    'type',
    'x',
    'y',
    'width',
    'height',
    'text',
    'file',
    'label',
    'color',
  };

  Map<String, dynamic> toJson() => <String, dynamic>{
        ...extra,
        'id': id,
        'type': type,
        'x': x.round(),
        'y': y.round(),
        'width': width.round(),
        'height': height.round(),
        if (text != null) 'text': text,
        if (file != null) 'file': file,
        if (label != null) 'label': label,
        if (color != null) 'color': color,
      };

  factory CanvasNode.fromJson(Map<String, dynamic> json) {
    final extra = <String, dynamic>{
      for (final entry in json.entries)
        if (!_knownKeys.contains(entry.key)) entry.key: entry.value,
    };
    return CanvasNode(
      id: json['id']?.toString() ?? 'node',
      type: json['type']?.toString() ?? 'text',
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
      width: (json['width'] as num?)?.toDouble() ?? 240,
      height: (json['height'] as num?)?.toDouble() ?? 130,
      text: json['text']?.toString(),
      file: json['file']?.toString(),
      label: json['label']?.toString(),
      color: json['color']?.toString(),
      extra: extra,
    );
  }
}

/// Directed edge connecting two [CanvasNode]s in a `.canvas` document.
/// Preserves unknown JSON fields in [extra] (e.g. `fromSide`, `toSide`,
/// `fromEnd`, `toEnd`).
class CanvasEdge {
  CanvasEdge({
    required this.id,
    required this.fromNode,
    required this.toNode,
    this.label,
    this.color,
    Map<String, dynamic>? extra,
  }) : extra = extra ?? <String, dynamic>{};

  final String id;
  final String fromNode;
  final String toNode;
  String? label;
  String? color;
  final Map<String, dynamic> extra;

  static const Set<String> _knownKeys = <String>{
    'id',
    'fromNode',
    'toNode',
    'label',
    'color',
  };

  Map<String, dynamic> toJson() => <String, dynamic>{
        ...extra,
        'id': id,
        'fromNode': fromNode,
        'toNode': toNode,
        if (label != null && label!.isNotEmpty) 'label': label,
        if (color != null) 'color': color,
      };

  factory CanvasEdge.fromJson(Map<String, dynamic> json) {
    final extra = <String, dynamic>{
      for (final entry in json.entries)
        if (!_knownKeys.contains(entry.key)) entry.key: entry.value,
    };
    return CanvasEdge(
      id: json['id']?.toString() ?? 'edge',
      fromNode: json['fromNode']?.toString() ?? '',
      toNode: json['toNode']?.toString() ?? '',
      label: json['label']?.toString(),
      color: json['color']?.toString(),
      extra: extra,
    );
  }
}

/// Obsidian JSON Canvas 1.0 document (`.canvas` file).
class CanvasDocument {
  CanvasDocument({
    List<CanvasNode>? nodes,
    List<CanvasEdge>? edges,
    Map<String, dynamic>? extra,
  })  : nodes = nodes ?? <CanvasNode>[],
        edges = edges ?? <CanvasEdge>[],
        extra = extra ?? <String, dynamic>{};

  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;
  final Map<String, dynamic> extra;

  String toJsonString() => const JsonEncoder.withIndent('  ').convert({
        ...extra,
        'nodes': nodes.map((n) => n.toJson()).toList(growable: false),
        'edges': edges.map((e) => e.toJson()).toList(growable: false),
      });

  factory CanvasDocument.fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return CanvasDocument();
      final extra = <String, dynamic>{
        for (final entry in decoded.entries)
          if (entry.key != 'nodes' && entry.key != 'edges')
            entry.key: entry.value,
      };
      final nodes = (decoded['nodes'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CanvasNode.fromJson)
          .toList();
      final edges = (decoded['edges'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CanvasEdge.fromJson)
          .toList();
      return CanvasDocument(nodes: nodes, edges: edges, extra: extra);
    } catch (_) {
      return CanvasDocument();
    }
  }

  static CanvasDocument loadFromFile(File file) {
    if (!file.existsSync()) return CanvasDocument();
    return CanvasDocument.fromJsonString(file.readAsStringSync());
  }

  void saveToFile(File file) {
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('${toJsonString()}\n');
  }

  Future<void> saveToFileAsync(File file) async {
    await file.parent.create(recursive: true);
    await file.writeAsString('${toJsonString()}\n');
  }
}
