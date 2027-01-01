import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/graph/graph_models.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  test('controller applies incremental Rust graph deltas on save and add', () async {
    final dir = await Directory.systemTemp.createTemp('locus_rust_graph_');
    addTearDown(() => dir.delete(recursive: true));
    await File(p.join(dir.path, 'A.md')).writeAsString('# A\n');
    await File(p.join(dir.path, 'B.md')).writeAsString('# B\n');

    final controller = WorkspaceController(
      preferences: VaultPreferences(
        fileOverride: File(p.join(dir.path, 'prefs.json')),
      ),
    );
    addTearDown(controller.dispose);
    await controller.openVaultDirectory(dir.path);

    expect(controller.graph.nodes.containsKey('a'), isTrue);
    expect(controller.graph.edges, isEmpty);

    // Saving a link adds an edge and a ghost node through the incremental path.
    await controller.saveNoteById('a', '# A\n\nbasis:: [[Missing Target]]\n');
    expect(controller.graph.edges.length, 1);
    expect(controller.graph.edges.single.targetId, 'ghost:missing target');
    expect(controller.graph.edges.single.category, RelationCategory.basis);
    expect(controller.graph.nodes['a']!.outDegree, 1);
    expect(controller.graph.nodes['ghost:missing target']!.inDegree, 1);

    // A body-only edit updates the GraphNode note reference even though the
    // graph topology is unchanged.
    await controller.saveNoteById('b', '# B\n\nGenişletilmiş gövde.\n');
    expect(
      controller.graph.nodes['b']!.note!.rawContent,
      contains('Genişletilmiş'),
    );

    // Adding the missing note resolves the ghost edge to the real node.
    await File(p.join(dir.path, 'Hedef.md'))
        .writeAsString('---\naliases:\n  - Missing Target\n---\n# Hedef\n');
    await controller.applyIncrementalFileChanges(<String>{
      p.join(dir.path, 'Hedef.md'),
    });
    expect(controller.graph.nodes.containsKey('ghost:missing target'), isFalse);
    expect(controller.graph.nodes.containsKey('hedef'), isTrue);
    final edge = controller.graph.edges.single;
    expect(edge.targetId, 'hedef');
    expect(controller.graph.nodes['a']!.outDegree, 1);
    expect(controller.graph.nodes['hedef']!.inDegree, 1);

    // Removing the link removes the edge and updates degrees incrementally.
    await controller.saveNoteById('a', '# A\n');
    expect(controller.graph.edges, isEmpty);
    expect(controller.graph.nodes['a']!.outDegree, 0);
    expect(controller.graph.nodes['hedef']!.inDegree, 0);
  });

  test('incremental removal drops deleted notes and their edges', () async {
    final dir = await Directory.systemTemp.createTemp('locus_rust_graph_del_');
    addTearDown(() => dir.delete(recursive: true));
    await File(p.join(dir.path, 'Kaynak.md'))
        .writeAsString('basis:: [[Hedef]]\n');
    await File(p.join(dir.path, 'Hedef.md')).writeAsString('# Hedef\n');

    final controller = WorkspaceController(
      preferences: VaultPreferences(
        fileOverride: File(p.join(dir.path, 'prefs.json')),
      ),
    );
    addTearDown(controller.dispose);
    await controller.openVaultDirectory(dir.path);
    expect(controller.graph.edgeCount, 1);

    final hedefPath = p.join(dir.path, 'Hedef.md');
    await File(hedefPath).delete();
    await controller.applyIncrementalFileChanges(<String>{hedefPath});
    expect(controller.graph.nodes.containsKey('hedef'), isFalse);
    // Unresolved link becomes a ghost again.
    expect(controller.graph.edges.length, 1);
    expect(controller.graph.edges.single.targetId, 'ghost:hedef');
    expect(controller.graph.nodes.containsKey('ghost:hedef'), isTrue);
    expect(controller.graph.nodes['kaynak']!.outDegree, 1);
    expect(controller.graph.nodes['ghost:hedef']!.inDegree, 1);
  });
}
