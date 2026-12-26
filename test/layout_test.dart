import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/graph/force_layout.dart';
import 'package:graphink/graph/graph_builder.dart';
import 'package:graphink/graph/graph_models.dart';
import 'package:graphink/graph/lens_layout.dart';
import 'package:graphink/vault/markdown_parser.dart';
import 'package:graphink/vault/models.dart';
import 'package:graphink/vault/sample_vault.dart';

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  group('ForceLayoutEngine', () {
    test('initializes node positions deterministically for the same graph', () {
      const builder = GraphBuilder();
      final graph = builder.build(SampleVault.build());

      final engineA = ForceLayoutEngine()..syncGraph(graph);
      final engineB = ForceLayoutEngine()..syncGraph(graph);

      expect(engineA.nodeCount, graph.nodeCount);
      expect(engineA.isSettled, isFalse);
      expect(engineA.snapshotPositions(), engineB.snapshotPositions());
    });

    test('cools down and settles to isSettled == true', () {
      const builder = GraphBuilder();
      final graph = builder.build(SampleVault.build());

      final engine = ForceLayoutEngine()..syncGraph(graph);
      expect(engine.isSettled, isFalse);

      engine.settle(maxTicks: 400);

      expect(engine.isSettled, isTrue);
      for (final pos in engine.snapshotPositions().values) {
        expect(pos.dx.isFinite, isTrue);
        expect(pos.dy.isFinite, isTrue);
      }
    });

    test('preserves pinned node coordinates across simulation steps', () {
      const builder = GraphBuilder();
      final graph = builder.build(SampleVault.build());

      final engine = ForceLayoutEngine()..syncGraph(graph);
      final pinnedId = graph.nodes.keys.first;
      const pinnedOffset = Offset(320.0, -145.0);

      engine.pinNode(pinnedId, pinnedOffset);
      for (var i = 0; i < 30; i++) {
        engine.step();
      }

      expect(engine.positionOf(pinnedId), pinnedOffset);

      engine.unpinNode();
      engine.reheat(0.8);
      for (var i = 0; i < 10; i++) {
        engine.step();
      }
      expect(engine.positionOf(pinnedId), isNot(pinnedOffset));
    });

    test('handles 500-node Barnes-Hut layout deterministically and settles', () {
      GraphIndex buildSyntheticGraph(int count) {
        final nodes = <String, GraphNode>{};
        final edges = <GraphEdge>[];
        final outgoing = <String, List<GraphEdge>>{};
        final incoming = <String, List<GraphEdge>>{};

        for (var i = 0; i < count; i++) {
          final id = 'node_$i';
          nodes[id] = GraphNode(
            id: id,
            label: 'Node $i',
            isGhost: false,
            inDegree: 0,
            outDegree: 0,
          );
        }

        void addEdge(int s, int t) {
          final sourceId = 'node_$s';
          final targetId = 'node_$t';
          final edge = GraphEdge(
            id: 'e_${edges.length}',
            sourceId: sourceId,
            targetId: targetId,
            category: RelationCategory.untyped,
          );
          edges.add(edge);
          outgoing.putIfAbsent(sourceId, () => <GraphEdge>[]).add(edge);
          incoming.putIfAbsent(targetId, () => <GraphEdge>[]).add(edge);
        }

        // Ring + deterministic cross-cluster hub links.
        for (var i = 0; i < count; i++) {
          addEdge(i, (i + 1) % count);
          if (i % 10 == 0) {
            addEdge(i, (i + 37) % count);
          }
        }

        return GraphIndex(
          nodes: nodes,
          edges: edges,
          outgoing: outgoing,
          incoming: incoming,
          relationTypes: const <String>[],
        );
      }

      final graph = buildSyntheticGraph(500);
      final engineA = ForceLayoutEngine()..syncGraph(graph);
      final engineB = ForceLayoutEngine()..syncGraph(graph);

      expect(engineA.nodeCount, 500);
      expect(engineA.isSettled, isFalse);

      final stopwatch = Stopwatch()..start();
      for (var i = 0; i < 30; i++) {
        engineA.step();
      }
      stopwatch.stop();

      // O(N log N) Barnes-Hut should compute 30 ticks on 500 nodes quickly.
      expect(stopwatch.elapsedMilliseconds, lessThan(2000));

      for (var i = 0; i < 30; i++) {
        engineB.step();
      }
      expect(engineA.snapshotPositions(), engineB.snapshotPositions());

      engineA.settle(maxTicks: 400);
      expect(engineA.isSettled, isTrue);

      final positions = engineA.snapshotPositions();
      expect(positions.length, 500);
      for (final pos in positions.values) {
        expect(pos.dx.isFinite, isTrue);
        expect(pos.dy.isFinite, isTrue);
      }
    });

    test('handles degenerate coincident coordinates in Barnes-Hut without crashing', () {
      const count = 80;
      final nodes = <String, GraphNode>{
        for (var i = 0; i < count; i++)
          'n_$i': GraphNode(
            id: 'n_$i',
            label: 'N $i',
            isGhost: false,
            inDegree: 0,
            outDegree: 0,
          ),
      };
      final graph = GraphIndex(
        nodes: nodes,
        edges: const <GraphEdge>[],
        outgoing: const <String, List<GraphEdge>>{},
        incoming: const <String, List<GraphEdge>>{},
        relationTypes: const <String>[],
      );

      final engine = ForceLayoutEngine()..syncGraph(graph);
      // Force all 80 nodes onto the exact same coordinate to exercise depth cap.
      for (var i = 0; i < count; i++) {
        engine.pinNode('n_$i', Offset.zero);
      }
      engine.unpinNode();
      engine.reheat(1.0);

      for (var i = 0; i < 20; i++) {
        engine.step();
      }

      final positions = engine.snapshotPositions();
      for (final pos in positions.values) {
        expect(pos.dx.isFinite, isTrue);
        expect(pos.dy.isFinite, isTrue);
      }
      // Coincident nodes should separate rather than staying stuck at origin.
      expect(positions.values.toSet().length, greaterThan(1));
    });
  });

  group('ContextLensLayout', () {
    test('places center at Offset.zero and neighbors in semantic quadrants', () {
      const parser = MarkdownNoteParser();
      const builder = GraphBuilder();
      const lens = ContextLensLayout();
      final now = DateTime.utc(2026, 12, 6);

      NoteDocument makeNote(String name, String content) {
        return parser.parse(
          rawContent: content,
          relativePath: '$name.md',
          absolutePath: '',
          modifiedAt: now,
        );
      }

      final notes = <NoteDocument>[
        makeNote(
          'Center',
          '''
parent:: [[Upper Concept]]
child:: [[Sub Concept]]
basis:: [[Foundation]]
cause:: [[Trigger]]
exception:: [[Special Exception]]
contrast:: [[Opposite Concept]]
''',
        ),
        makeNote('Upper Concept', '# Upper Concept'),
        makeNote('Sub Concept', '# Sub Concept'),
        makeNote('Foundation', '# Foundation'),
        makeNote('Trigger', '# Trigger'),
        makeNote('Special Exception', '# Special Exception'),
        makeNote('Opposite Concept', '# Opposite Concept'),
        makeNote('Distant Node', 'parent:: [[Upper Concept]]'),
      ];

      final graph = builder.build(
        VaultSnapshot(
          rootPath: '',
          name: 'Lens Test Vault',
          notes: notes,
          scannedAt: now,
        ),
      );

      final positions = lens.compute(graph: graph, centerId: 'center');

      expect(positions['center'], Offset.zero);
      expect(positions['upper concept']!.dy, lessThan(0));
      expect(positions['sub concept']!.dy, greaterThan(0));
      expect(positions['foundation']!.dx, lessThan(0));
      expect(positions['trigger']!.dx, lessThan(0));
      expect(positions['special exception']!.dx, greaterThan(0));
      expect(positions['opposite concept']!.dx, greaterThan(0));

      // Nodes outside the 1-hop neighborhood are omitted.
      expect(positions.containsKey('distant node'), isFalse);

      // Unknown center returns an empty map.
      expect(lens.compute(graph: graph, centerId: 'nonexistent'), isEmpty);
    });

    test('places 2-hop neighbors on non-overlapping outer ring near 1-hop parents', () {
      const parser = MarkdownNoteParser();
      const builder = GraphBuilder();
      const lens = ContextLensLayout();
      final now = DateTime.utc(2026, 12, 6);

      NoteDocument makeNote(String name, String content) {
        return parser.parse(
          rawContent: content,
          relativePath: '$name.md',
          absolutePath: '',
          modifiedAt: now,
        );
      }

      final notes = <NoteDocument>[
        makeNote(
          'Center',
          '''
parent:: [[Upper Concept]]
basis:: [[Foundation]]
exception:: [[Special Exception]]
''',
        ),
        makeNote(
          'Upper Concept',
          '''
parent:: [[Grandparent A]]
parent:: [[Grandparent B]]
parent:: [[Grandparent C]]
''',
        ),
        makeNote('Foundation', 'basis:: [[Deep Basis]]'),
        makeNote('Special Exception', 'contrast:: [[Far Contrast]]'),
        makeNote('Grandparent A', 'parent:: [[Third Hop Node]]'),
        makeNote('Grandparent B', '# Grandparent B'),
        makeNote('Grandparent C', '# Grandparent C'),
        makeNote('Deep Basis', '# Deep Basis'),
        makeNote('Far Contrast', '# Far Contrast'),
        makeNote('Third Hop Node', '# Third Hop Node'),
      ];

      final graph = builder.build(
        VaultSnapshot(
          rootPath: '',
          name: '2-Hop Lens Vault',
          notes: notes,
          scannedAt: now,
        ),
      );

      final depth1 = lens.compute(graph: graph, centerId: 'center', depth: 1);
      final depth2 = lens.compute(graph: graph, centerId: 'center', depth: 2);

      // Depth 1 preserves all 1-hop positions and omits 2-hop nodes.
      expect(depth1.containsKey('grandparent a'), isFalse);
      for (final entry in depth1.entries) {
        expect(depth2[entry.key], entry.value);
      }

      // Depth 2 includes 2-hop nodes and omits 3-hop nodes.
      const secondHopIds = <String>[
        'grandparent a',
        'grandparent b',
        'grandparent c',
        'deep basis',
        'far contrast',
      ];
      for (final id in secondHopIds) {
        expect(depth2.containsKey(id), isTrue, reason: 'Missing 2-hop node $id');
        final pos = depth2[id]!;
        expect(pos.distance, closeTo(510.0, 1.0));
      }
      expect(depth2.containsKey('third hop node'), isFalse);

      // 2-hop nodes stay radially aligned with their 1-hop parent's quadrant.
      expect(depth2['grandparent a']!.dy, lessThan(0));
      expect(depth2['grandparent b']!.dy, lessThan(0));
      expect(depth2['grandparent c']!.dy, lessThan(0));
      expect(depth2['deep basis']!.dx, lessThan(0));
      expect(depth2['far contrast']!.dx, greaterThan(0));

      // No two 2-hop nodes overlap.
      for (var i = 0; i < secondHopIds.length; i++) {
        for (var j = i + 1; j < secondHopIds.length; j++) {
          final dist =
              (depth2[secondHopIds[i]]! - depth2[secondHopIds[j]]!).distance;
          expect(
            dist,
            greaterThan(80.0),
            reason:
                '${secondHopIds[i]} and ${secondHopIds[j]} are too close ($dist)',
          );
        }
      }
    });
  });
}
