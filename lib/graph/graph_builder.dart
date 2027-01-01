import '../core/bridge/generated/api/graph_api.dart' as rust_graph;
import '../vault/markdown_parser.dart';
import '../vault/models.dart';
import 'graph_models.dart';

/// Converts a Dart note to the Rust graph input DTO.
rust_graph.GraphNoteInput graphNoteInputFor(NoteDocument note) {
  return rust_graph.GraphNoteInput(
    id: note.id,
    path: note.relativePath,
    title: note.title,
    aliases: note.aliases,
    tags: note.tags,
    relations: <rust_graph.GraphRelationInput>[
      for (final relation in note.relations)
        rust_graph.GraphRelationInput(
          target: relation.target,
          relationType: relation.type,
          note: relation.note,
        ),
    ],
  );
}

RelationCategory _relationCategoryFromName(String name) {
  return switch (name) {
    'parent' => RelationCategory.parent,
    'child' => RelationCategory.child,
    'basis' => RelationCategory.basis,
    'cause' => RelationCategory.cause,
    'exception' => RelationCategory.exception,
    'contrast' => RelationCategory.contrast,
    'custom' => RelationCategory.custom,
    _ => RelationCategory.untyped,
  };
}

GraphIndex _graphIndexFromBuild(
  rust_graph.GraphBuildResult result,
  Iterable<NoteDocument> notes,
) {
  final noteById = <String, NoteDocument>{
    for (final note in notes) note.id: note,
  };
  final nodes = <String, GraphNode>{};
  for (final data in result.nodes) {
    nodes[data.id] = GraphNode(
      id: data.id,
      label: data.label,
      isGhost: data.isGhost,
      inDegree: data.inDegree,
      outDegree: data.outDegree,
      note: data.isGhost ? null : noteById[data.id],
      tags: List<String>.unmodifiable(data.tags),
    );
  }
  final edges = <GraphEdge>[];
  final outgoing = <String, List<GraphEdge>>{};
  final incoming = <String, List<GraphEdge>>{};
  for (final data in result.edges) {
    final edge = GraphEdge(
      id: data.id,
      sourceId: data.sourceId,
      targetId: data.targetId,
      category: _relationCategoryFromName(data.category),
      rawType: data.rawType,
      note: data.note,
    );
    edges.add(edge);
    outgoing.putIfAbsent(edge.sourceId, () => <GraphEdge>[]).add(edge);
    incoming.putIfAbsent(edge.targetId, () => <GraphEdge>[]).add(edge);
  }
  return GraphIndex(
    nodes: nodes,
    edges: edges,
    outgoing: outgoing,
    incoming: incoming,
    relationTypes: List<String>.of(result.relationTypes),
    tags: List<String>.of(result.tags),
  );
}

/// Builds a resolved [GraphIndex] from a [VaultSnapshot] using the Rust core.
class GraphBuilder {
  const GraphBuilder();

  /// Exposed for controller full-session builds and tests.
  static GraphIndex fromRustBuild(
    rust_graph.GraphBuildResult result,
    Iterable<NoteDocument> notes,
  ) => _graphIndexFromBuild(result, notes);

  /// Maps a Rust edge category string to the Dart enum.
  static RelationCategory categoryFromName(String name) =>
      _relationCategoryFromName(name);

  static const Set<String> _parentKeys = <String>{
    'parent',
    'broader',
    'super',
    'ust',
    'ust_kavram',
    'üst',
    'üst_kavram',
    'is_a',
  };

  static const Set<String> _childKeys = <String>{
    'child',
    'narrower',
    'sub',
    'alt',
    'alt_kavram',
    'contains',
  };

  static const Set<String> _basisKeys = <String>{
    'basis',
    'foundation',
    'ground',
    'source',
    'dayanak',
    'temel',
    'kaynak',
  };

  static const Set<String> _causeKeys = <String>{
    'cause',
    'effect',
    'leads_to',
    'neden',
    'neden_sonuc',
    'sonuc',
    'sonuç',
  };

  static const Set<String> _exceptionKeys = <String>{
    'exception',
    'override',
    'limit',
    'istisna',
    'sinir',
    'sınır',
  };

  static const Set<String> _contrastKeys = <String>{
    'contrast',
    'opposite',
    'versus',
    'conflict',
    'karsit',
    'karşıt',
    'zit',
    'zıt',
  };

  /// Classifies a user-defined relation label into a [RelationCategory].
  static RelationCategory classifyRelation(String? rawType) {
    if (rawType == null || rawType.trim().isEmpty) {
      return RelationCategory.untyped;
    }
    final key = MarkdownNoteParser.normalizeKey(rawType)
        .replaceAll('-', '_')
        .replaceAll(' ', '_');
    if (_parentKeys.contains(key)) return RelationCategory.parent;
    if (_childKeys.contains(key)) return RelationCategory.child;
    if (_basisKeys.contains(key)) return RelationCategory.basis;
    if (_causeKeys.contains(key)) return RelationCategory.cause;
    if (_exceptionKeys.contains(key)) return RelationCategory.exception;
    if (_contrastKeys.contains(key)) return RelationCategory.contrast;
    return RelationCategory.custom;
  }

  GraphIndex build(VaultSnapshot snapshot) {
    final result = rust_graph.graphBuild(
      notes: <rust_graph.GraphNoteInput>[
        for (final note in snapshot.notes) graphNoteInputFor(note),
      ],
    );
    return _graphIndexFromBuild(result, snapshot.notes);
  }
}
