import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/graph/graph_builder.dart';
import 'package:graphink/graph/graph_models.dart';
import 'package:graphink/vault/markdown_parser.dart';
import 'package:graphink/vault/models.dart';
import 'package:graphink/vault/vault_scanner.dart';
import 'package:path/path.dart' as p;

void main() {
  const parser = MarkdownNoteParser();
  const builder = GraphBuilder();
  final now = DateTime.utc(2026, 12, 6);

  NoteDocument makeNote(String relativePath, String rawContent) {
    return parser.parse(
      rawContent: rawContent,
      relativePath: relativePath,
      absolutePath: '/vault/$relativePath',
      modifiedAt: now,
    );
  }

  VaultSnapshot makeSnapshot(List<NoteDocument> notes) {
    return VaultSnapshot(
      rootPath: '/vault',
      name: 'Test Vault',
      notes: notes,
      scannedAt: now,
    );
  }

  group('GraphBuilder.classifyRelation', () {
    test('classifies Turkish and English semantic relation categories', () {
      expect(
        GraphBuilder.classifyRelation('exception'),
        RelationCategory.exception,
      );
      expect(
        GraphBuilder.classifyRelation('istisna'),
        RelationCategory.exception,
      );
      expect(
        GraphBuilder.classifyRelation('basis'),
        RelationCategory.basis,
      );
      expect(
        GraphBuilder.classifyRelation('dayanak'),
        RelationCategory.basis,
      );
      expect(
        GraphBuilder.classifyRelation('parent'),
        RelationCategory.parent,
      );
      expect(
        GraphBuilder.classifyRelation('ust_kavram'),
        RelationCategory.parent,
      );
      expect(
        GraphBuilder.classifyRelation('üst_kavram'),
        RelationCategory.parent,
      );
      expect(
        GraphBuilder.classifyRelation('child'),
        RelationCategory.child,
      );
      expect(
        GraphBuilder.classifyRelation('alt_kavram'),
        RelationCategory.child,
      );
      expect(
        GraphBuilder.classifyRelation('contrast'),
        RelationCategory.contrast,
      );
      expect(
        GraphBuilder.classifyRelation('karsit'),
        RelationCategory.contrast,
      );
      expect(
        GraphBuilder.classifyRelation('karşıt'),
        RelationCategory.contrast,
      );
      expect(
        GraphBuilder.classifyRelation('cause'),
        RelationCategory.cause,
      );
      expect(
        GraphBuilder.classifyRelation('neden'),
        RelationCategory.cause,
      );
      expect(
        GraphBuilder.classifyRelation('related_to'),
        RelationCategory.custom,
      );
      expect(
        GraphBuilder.classifyRelation(null),
        RelationCategory.untyped,
      );
      expect(
        GraphBuilder.classifyRelation('   '),
        RelationCategory.untyped,
      );
    });
  });

  group('GraphBuilder.build', () {
    test('resolves targets by priority: path > stem > title > alias', () {
      final pathTarget = makeNote(
        'alpha/Target.md',
        '''---
title: Path Node Title
---
''',
      );
      final stemTarget = makeNote(
        'beta/StemName.md',
        '''---
title: Different Stem Title
---
''',
      );
      final titleTarget = makeNote(
        'gamma/FileOne.md',
        '''---
title: StemName
aliases:
  - SharedName
---
''',
      );
      final aliasOnlyTarget = makeNote(
        'delta/FileTwo.md',
        '''---
title: Distinct Title
aliases:
  - Unique Alias
---
''',
      );
      final source = makeNote(
        'Source.md',
        '''
- by_path:: [[alpha/Target]]
- by_stem:: [[StemName]]
- by_title:: [[Different Stem Title]]
- by_alias:: [[Unique Alias]]
''',
      );

      final graph = builder.build(
        makeSnapshot([
          pathTarget,
          stemTarget,
          titleTarget,
          aliasOnlyTarget,
          source,
        ]),
      );

      final outgoing = graph.outgoing['source'] ?? const <GraphEdge>[];
      final byType = {for (final e in outgoing) e.rawType: e.targetId};

      expect(byType['by_path'], 'alpha/target');
      // `StemName` matches both `beta/StemName.md` (stem) and `gamma/FileOne.md` (title);
      // stem priority must win over title.
      expect(byType['by_stem'], 'beta/stemname');
      expect(byType['by_title'], 'beta/stemname');
      expect(byType['by_alias'], 'delta/filetwo');
    });

    test('deduplicates identical relations declared in both frontmatter and body',
        () {
      final a = makeNote(
        'A.md',
        '''---
relations:
  basis:
    - "[[B]]"
---
basis:: [[B]]
''',
      );
      final b = makeNote('B.md', '# B');

      final graph = builder.build(makeSnapshot([a, b]));

      expect(graph.edgeCount, 1);
      expect(graph.edges.single.sourceId, 'a');
      expect(graph.edges.single.targetId, 'b');
      expect(graph.edges.single.category, RelationCategory.basis);
      expect(graph.nodes['a']!.outDegree, 1);
      expect(graph.nodes['b']!.inDegree, 1);
    });

    test('filters out self-loops by path, title, or alias', () {
      final selfNote = makeNote(
        'Concept.md',
        '''---
title: Main Concept
aliases:
  - Self Alias
relations:
  parent:
    - "[[Concept]]"
---
See [[Main Concept]] and contrast:: [[Self Alias]].
''',
      );

      final graph = builder.build(makeSnapshot([selfNote]));

      expect(graph.nodeCount, 1);
      expect(graph.edgeCount, 0);
      expect(graph.nodes['concept']!.degree, 0);
    });

    test('creates ghost nodes for unresolved links', () {
      final note = makeNote(
        'Constitution.md',
        '''
exception:: [[Missing Emergency Law]]
Also mentions [[Missing Emergency Law]].
''',
      );

      final graph = builder.build(makeSnapshot([note]));

      const ghostId = 'ghost:missing emergency law';
      expect(graph.nodes.containsKey(ghostId), isTrue);

      final ghost = graph.nodes[ghostId]!;
      expect(ghost.isGhost, isTrue);
      expect(ghost.label, 'Missing Emergency Law');
      expect(ghost.note, isNull);
      expect(ghost.inDegree, 2);
      expect(ghost.outDegree, 0);
    });
  });

  group('VaultScanner.scanSync', () {
    test('scans nested markdown files and skips .obsidian directory', () {
      final tempDir = Directory.systemTemp.createTempSync('graphink_vault_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      // Hidden Obsidian config directory that must be ignored.
      final obsidianDir = Directory(p.join(tempDir.path, '.obsidian'))
        ..createSync(recursive: true);
      File(p.join(obsidianDir.path, 'workspace.md'))
          .writeAsStringSync('# Should be skipped');

      // Nested real notes.
      final nestedDir = Directory(p.join(tempDir.path, 'constitutional'))
        ..createSync(recursive: true);
      File(p.join(tempDir.path, 'Root.md'))
          .writeAsStringSync('basis:: [[Sub Note]]');
      File(p.join(nestedDir.path, 'Sub Note.md'))
          .writeAsStringSync('# Sub Note');
      File(p.join(nestedDir.path, 'diagram.png'))
          .writeAsBytesSync(<int>[0, 1, 2, 3]);

      final snapshot = VaultScanner.scanSync(tempDir.path);

      expect(snapshot.rootPath, tempDir.path);
      expect(snapshot.isSample, isFalse);
      expect(
        snapshot.notes.map((n) => n.relativePath).toList(),
        <String>['Root.md', 'constitutional/Sub Note.md'],
      );
    });
  });
}
