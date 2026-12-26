import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/graph/force_layout.dart';
import 'package:graphink/graph/graph_builder.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/vault/layout_store.dart';
import 'package:graphink/vault/markdown_parser.dart';
import 'package:graphink/vault/models.dart';
import 'package:graphink/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  const parser = MarkdownNoteParser();
  final now = DateTime.utc(2026, 12, 7);

  group('Summary extraction for Semantic Zoom cards', () {
    test('prefers YAML summary/ozet over body text', () {
      const raw = '''---
title: Anayasa
ozet: Devletin temel yapısını ve hakları belirleyen en üst norm.
---
# Anayasa

Body paragraph that should not override YAML ozet.
''';
      final note = parser.parse(
        rawContent: raw,
        relativePath: 'Anayasa.md',
        absolutePath: '/vault/Anayasa.md',
        modifiedAt: now,
      );
      expect(
        note.summary,
        'Devletin temel yapısını ve hakları belirleyen en üst norm.',
      );
    });

    test('extracts first clean prose paragraph skipping headings and Dataview lines',
        () {
      const raw = '''---
title: Kanun
---
# Kanun

basis:: [[Anayasa]]

**Yasama** organı tarafından [[Anayasa|anayasal]] usule uygun çıkarılan genel kurallardır.

Second paragraph ignored.
''';
      final note = parser.parse(
        rawContent: raw,
        relativePath: 'Kanun.md',
        absolutePath: '/vault/Kanun.md',
        modifiedAt: now,
      );
      expect(
        note.summary,
        'Yasama organı tarafından anayasal usule uygun çıkarılan genel kurallardır.',
      );
    });
  });

  group('VaultLayoutStore & ForceLayoutEngine spatial locking', () {
    test('persists and reloads pinned positions in .graphink/layout.json',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('graphink_layout_');
      addTearDown(() => tempDir.delete(recursive: true));

      const store = VaultLayoutStore();
      await store.savePinnedPositions(tempDir.path, const <String, Offset>{
        'hukuk/anayasa': Offset(120.5, -80.2),
        'hukuk/kanun': Offset(-45.0, 210.0),
      });

      final loaded = await store.loadPinnedPositions(tempDir.path);
      expect(loaded['hukuk/anayasa'], const Offset(120.5, -80.2));
      expect(loaded['hukuk/kanun'], const Offset(-45.0, 210.0));

      // Clearing removes the sidecar file cleanly.
      await store.savePinnedPositions(tempDir.path, const <String, Offset>{});
      expect(await VaultLayoutStore.layoutFileFor(tempDir.path).exists(), isFalse);
    });

    test('ForceLayoutEngine keeps locked nodes stationary during simulation steps',
        () {
      final snapshot = VaultSnapshot(
        rootPath: '/vault',
        name: 'vault',
        scannedAt: now,
        notes: [
          parser.parse(
            rawContent: '# A\n[[B]]\n',
            relativePath: 'A.md',
            absolutePath: '/vault/A.md',
            modifiedAt: now,
          ),
          parser.parse(
            rawContent: '# B\n',
            relativePath: 'B.md',
            absolutePath: '/vault/B.md',
            modifiedAt: now,
          ),
        ],
      );
      final graph = const GraphBuilder().build(snapshot);
      final engine = ForceLayoutEngine();
      engine.syncGraph(
        graph,
        lockedPositions: const <String, Offset>{'a': Offset(300, -150)},
      );

      for (var i = 0; i < 40; i++) {
        engine.step();
      }
      expect(engine.positionOf('a'), const Offset(300, -150));
      expect(engine.isLocked('a'), isTrue);
      expect(engine.isLocked('b'), isFalse);

      engine.clearAllLocks();
      expect(engine.hasLockedNodes, isFalse);
    });

    test('WorkspaceController pins quick-created card at drop coordinates and restores on reopen',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('graphink_board_');
      addTearDown(() => tempDir.delete(recursive: true));

      final prefsFile = File(p.join(tempDir.path, 'prefs.json'));
      final controller = WorkspaceController(
        preferences: VaultPreferences(fileOverride: prefsFile),
      );
      addTearDown(controller.dispose);

      await controller.openVaultDirectory(tempDir.path);
      final createdId = await controller.createNote(
        title: 'Kuvvetler Ayrılığı',
        summary: 'Yasama, yürütme ve yargının farklı organlara dağıtılması.',
        initialPosition: const Offset(240, 110),
        openDrawer: false,
      );

      expect(createdId, isNotNull);
      expect(controller.pinnedPositions[createdId], const Offset(240, 110));
      expect(
        controller.graph.nodes[createdId]?.summary,
        'Yasama, yürütme ve yargının farklı organlara dağıtılması.',
      );

      // Reopen in a fresh controller: spatial position is restored from `.graphink/layout.json`.
      final controller2 = WorkspaceController(
        preferences: VaultPreferences(fileOverride: prefsFile),
      );
      addTearDown(controller2.dispose);
      await controller2.openVaultDirectory(tempDir.path);
      expect(controller2.pinnedPositions[createdId], const Offset(240, 110));

      // Auto-arrange clears pinned positions and removes sidecar file.
      await controller2.requestAutoArrange();
      expect(controller2.pinnedPositions, isEmpty);
    });
  });
}
