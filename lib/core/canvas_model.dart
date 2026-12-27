import 'dart:convert';
import 'dart:io';

/// Node inside an Obsidian-compatible JSON Canvas 1.0 (`.canvas`) document.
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
  });

  final String id;
  final String type; // 'text' | 'file' | 'group'
  double x;
  double y;
  double width;
  double height;
  String? text;
  String? file;
  String? label;
  String? color;

  Map<String, dynamic> toJson() => <String, dynamic>{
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

  factory CanvasNode.fromJson(Map<String, dynamic> json) => CanvasNode(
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
      );
}

/// Directed edge connecting two [CanvasNode]s in a `.canvas` document.
class CanvasEdge {
  CanvasEdge({
    required this.id,
    required this.fromNode,
    required this.toNode,
    this.label,
    this.color,
  });

  final String id;
  final String fromNode;
  final String toNode;
  String? label;
  String? color;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'fromNode': fromNode,
        'toNode': toNode,
        if (label != null && label!.isNotEmpty) 'label': label,
        if (color != null) 'color': color,
      };

  factory CanvasEdge.fromJson(Map<String, dynamic> json) => CanvasEdge(
        id: json['id']?.toString() ?? 'edge',
        fromNode: json['fromNode']?.toString() ?? '',
        toNode: json['toNode']?.toString() ?? '',
        label: json['label']?.toString(),
        color: json['color']?.toString(),
      );
}

/// Obsidian JSON Canvas 1.0 document (`.canvas` file).
class CanvasDocument {
  CanvasDocument({
    List<CanvasNode>? nodes,
    List<CanvasEdge>? edges,
  })  : nodes = nodes ?? <CanvasNode>[],
        edges = edges ?? <CanvasEdge>[];

  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;

  String toJsonString() => const JsonEncoder.withIndent('  ').convert({
        'nodes': nodes.map((n) => n.toJson()).toList(growable: false),
        'edges': edges.map((e) => e.toJson()).toList(growable: false),
      });

  factory CanvasDocument.fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return CanvasDocument();
      final nodes = (decoded['nodes'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CanvasNode.fromJson)
          .toList();
      final edges = (decoded['edges'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CanvasEdge.fromJson)
          .toList();
      return CanvasDocument(nodes: nodes, edges: edges);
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
}
