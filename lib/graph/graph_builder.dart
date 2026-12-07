import 'package:path/path.dart' as p;

import '../vault/markdown_parser.dart';
import '../vault/models.dart';
import 'graph_models.dart';

/// Builds a resolved [GraphIndex] from a [VaultSnapshot].
class GraphBuilder {
  const GraphBuilder();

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
    // Resolution tables ordered by specificity: path > stem > title > alias.
    final byPath = <String, NoteDocument>{};
    final byStem = <String, NoteDocument>{};
    final byTitle = <String, NoteDocument>{};
    final byAlias = <String, NoteDocument>{};

    for (final note in snapshot.notes) {
      byPath[note.id] = note;
      final stem = MarkdownNoteParser.normalizeKey(
        p.basenameWithoutExtension(note.relativePath),
      );
      byStem.putIfAbsent(stem, () => note);
      byTitle.putIfAbsent(MarkdownNoteParser.normalizeKey(note.title), () => note);
      for (final alias in note.aliases) {
        final normAlias = MarkdownNoteParser.normalizeKey(alias);
        if (normAlias.isNotEmpty) {
          byAlias.putIfAbsent(normAlias, () => note);
        }
      }
    }

    String resolveTargetId(String rawTarget) {
      final norm = MarkdownNoteParser.normalizeKey(rawTarget);
      final matched =
          byPath[norm] ?? byStem[norm] ?? byTitle[norm] ?? byAlias[norm];
      if (matched != null) return matched.id;
      return 'ghost:$norm';
    }

    final ghostLabels = <String, String>{};
    final edgesByKey = <String, GraphEdge>{};
    final relationTypes = <String>{};
    final allTags = <String>{};
    final inDegrees = <String, int>{};
    final outDegrees = <String, int>{};

    for (final note in snapshot.notes) {
      for (final tag in note.tags) {
        allTags.add(tag);
        var slash = tag.indexOf('/');
        while (slash != -1) {
          final prefix = tag.substring(0, slash);
          if (prefix.isNotEmpty) {
            allTags.add(prefix);
          }
          slash = tag.indexOf('/', slash + 1);
        }
      }
      for (final rel in note.relations) {
        final targetId = resolveTargetId(rel.target);
        if (targetId == note.id) continue; // Ignore self-loops.

        if (targetId.startsWith('ghost:')) {
          ghostLabels.putIfAbsent(targetId, () => rel.target.trim());
        }

        final normalizedType = rel.type?.trim();
        final edgeKey = '${note.id}->$targetId:${normalizedType ?? ''}';
        final existing = edgesByKey[edgeKey];
        if (existing != null) {
          // If the duplicate carries a qualification note and the existing edge
          // did not (e.g. frontmatter + qualified inline), upgrade it in place.
          if ((existing.note == null || existing.note!.isEmpty) &&
              rel.note != null &&
              rel.note!.isNotEmpty) {
            edgesByKey[edgeKey] = GraphEdge(
              id: existing.id,
              sourceId: existing.sourceId,
              targetId: existing.targetId,
              category: existing.category,
              rawType: existing.rawType,
              note: rel.note,
            );
          }
          continue;
        }

        final category = classifyRelation(normalizedType);
        final edge = GraphEdge(
          id: edgeKey,
          sourceId: note.id,
          targetId: targetId,
          category: category,
          rawType: normalizedType,
          note: rel.note,
        );
        edgesByKey[edgeKey] = edge;
        if (normalizedType != null && normalizedType.isNotEmpty) {
          relationTypes.add(normalizedType);
        }

        outDegrees[note.id] = (outDegrees[note.id] ?? 0) + 1;
        inDegrees[targetId] = (inDegrees[targetId] ?? 0) + 1;
      }
    }

    final edges = edgesByKey.values.toList(growable: false);

    final nodes = <String, GraphNode>{};
    for (final note in snapshot.notes) {
      nodes[note.id] = GraphNode(
        id: note.id,
        label: note.title,
        isGhost: false,
        inDegree: inDegrees[note.id] ?? 0,
        outDegree: outDegrees[note.id] ?? 0,
        note: note,
        tags: note.tags,
      );
    }

    for (final entry in ghostLabels.entries) {
      nodes[entry.key] = GraphNode(
        id: entry.key,
        label: entry.value,
        isGhost: true,
        inDegree: inDegrees[entry.key] ?? 0,
        outDegree: outDegrees[entry.key] ?? 0,
      );
    }

    final outgoing = <String, List<GraphEdge>>{};
    final incoming = <String, List<GraphEdge>>{};
    for (final edge in edges) {
      outgoing.putIfAbsent(edge.sourceId, () => <GraphEdge>[]).add(edge);
      incoming.putIfAbsent(edge.targetId, () => <GraphEdge>[]).add(edge);
    }

    final sortedTypes = relationTypes.toList(growable: false)..sort();
    final sortedTags = allTags.toList(growable: false)..sort();

    return GraphIndex(
      nodes: nodes,
      edges: edges,
      outgoing: outgoing,
      incoming: incoming,
      relationTypes: sortedTypes,
      tags: sortedTags,
    );
  }
}
