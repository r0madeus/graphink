import '../vault/models.dart';

/// Semantic category used for deterministic Context Lens placement and
/// Monochrome + REC stroke encoding.
enum RelationCategory {
  parent,
  child,
  basis,
  cause,
  exception,
  contrast,
  custom,
  untyped,
}

/// Visual stroke style for an edge in the Monochrome + REC design language.
enum EdgeStrokeStyle {
  solid,
  dashed,
  dotted,
}

extension RelationCategoryMeta on RelationCategory {
  /// Whether this relation carries the REC signal accent (`#E5484D`).
  bool get isSignal =>
      this == RelationCategory.exception || this == RelationCategory.contrast;

  EdgeStrokeStyle get strokeStyle => switch (this) {
        RelationCategory.parent ||
        RelationCategory.child ||
        RelationCategory.basis =>
          EdgeStrokeStyle.solid,
        RelationCategory.exception ||
        RelationCategory.contrast ||
        RelationCategory.cause =>
          EdgeStrokeStyle.dashed,
        RelationCategory.custom || RelationCategory.untyped =>
          EdgeStrokeStyle.dotted,
      };
}

/// A node in the concept graph (either backed by a local `.md` note or a ghost
/// placeholder for an unresolved wikilink).
class GraphNode {
  const GraphNode({
    required this.id,
    required this.label,
    required this.isGhost,
    required this.inDegree,
    required this.outDegree,
    this.note,
    this.tags = const <String>[],
  });

  final String id;
  final String label;
  final bool isGhost;
  final int inDegree;
  final int outDegree;
  final NoteDocument? note;
  final List<String> tags;

  int get degree => inDegree + outDegree;
}

/// A directed edge between two concept nodes.
class GraphEdge {
  const GraphEdge({
    required this.id,
    required this.sourceId,
    required this.targetId,
    required this.category,
    this.rawType,
    this.note,
  });

  final String id;
  final String sourceId;
  final String targetId;
  final RelationCategory category;

  /// Original relation label declared by the user (null for untyped wikilinks).
  final String? rawType;

  /// Optional short qualification/condition explaining why the relation holds.
  final String? note;

  String get displayLabel => rawType ?? 'link';

  /// Human-readable label when viewing this edge from its target node's
  /// perspective (incoming direction) so readers do not have to invert arrows
  /// mentally.
  String get inverseDisplayLabel {
    if (rawType == null || rawType!.isEmpty) return 'linked from';
    return switch (category) {
      RelationCategory.parent => 'sub-concept',
      RelationCategory.child => 'parent of',
      RelationCategory.basis => 'supports',
      RelationCategory.cause => 'effect of',
      RelationCategory.exception => 'limits',
      RelationCategory.contrast => 'contrasts with',
      RelationCategory.custom => '← $rawType',
      RelationCategory.untyped => 'linked from',
    };
  }
}

/// Immutable indexed graph built from a [VaultSnapshot].
class GraphIndex {
  const GraphIndex({
    required this.nodes,
    required this.edges,
    required this.outgoing,
    required this.incoming,
    required this.relationTypes,
    this.tags = const <String>[],
  });

  static const GraphIndex empty = GraphIndex(
    nodes: <String, GraphNode>{},
    edges: <GraphEdge>[],
    outgoing: <String, List<GraphEdge>>{},
    incoming: <String, List<GraphEdge>>{},
    relationTypes: <String>[],
    tags: <String>[],
  );

  final Map<String, GraphNode> nodes;
  final List<GraphEdge> edges;
  final Map<String, List<GraphEdge>> outgoing;
  final Map<String, List<GraphEdge>> incoming;

  /// Distinct normalized relation type labels present in this vault.
  final List<String> relationTypes;

  /// Distinct normalized tags across all notes for context slicing.
  final List<String> tags;

  int get nodeCount => nodes.length;
  int get edgeCount => edges.length;

  /// Returns all 1-hop neighbor node IDs connected to [nodeId].
  Set<String> neighborsOf(String nodeId) {
    final result = <String>{};
    for (final edge in outgoing[nodeId] ?? const <GraphEdge>[]) {
      result.add(edge.targetId);
    }
    for (final edge in incoming[nodeId] ?? const <GraphEdge>[]) {
      result.add(edge.sourceId);
    }
    return result;
  }

  /// Resolves a wikilink target string to a node ID if present.
  String? findNodeByQuery(String rawTarget) {
    final normalized = rawTarget.trim().toLowerCase();
    if (nodes.containsKey(normalized)) return normalized;
    for (final node in nodes.values) {
      if (node.label.toLowerCase() == normalized) return node.id;
      final note = node.note;
      if (note != null) {
        for (final alias in note.aliases) {
          if (alias.toLowerCase() == normalized) return node.id;
        }
      }
    }
    return null;
  }
}
