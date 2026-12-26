import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/core/vault_state_store.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  test(
    'corrupt sidecar state falls back to defaults without losing notes',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('graphink_m6_');
      addTearDown(() => tempDir.delete(recursive: true));
      await File(p.join(tempDir.path, 'Not.md'))
          .writeAsString('# Not\n\nİçerik\n');
      final graphink = Directory(p.join(tempDir.path, '.graphink'))
        ..createSync(recursive: true);
      await File(p.join(graphink.path, 'settings.json'))
          .writeAsString('{bozuk');
      await File(p.join(graphink.path, 'workspace.json'))
          .writeAsString('delete_all');
      await File(p.join(graphink.path, 'bookmarks.json')).writeAsString('[1,2');
      await File(p.join(graphink.path, 'search.json')).writeAsString('nope');

      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(tempDir.path, 'prefs.json')),
        ),
      );
      addTearDown(controller.dispose);
      await controller.openVaultDirectory(tempDir.path);
      expect(controller.snapshot.notes.length, 1);
      expect(controller.fontScale, 1.0);
      expect(controller.reducedMotion, isFalse);
      expect(controller.bookmarks, isEmpty);
      expect(controller.searchHistory, isEmpty);
      expect(controller.workspaceLayout.leaves.length, 1);
      expect(controller.workspaceLayout.firstLeaf.tabs, isEmpty);

      const store = VaultStateStore();
      expect(await store.loadMap(tempDir.path, 'settings.json'), isEmpty);
      expect(await store.loadString(tempDir.path, 'workspace.json'), isNotNull);
    },
  );

  test(
    'Turkish uppercase/diacritic search and Turkish file names work',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('graphink_m6_tr_');
      addTearDown(() => tempDir.delete(recursive: true));
      await Directory(p.join(tempDir.path, 'Hukuk')).create();
      await File(p.join(tempDir.path, 'Hukuk', 'İstisna Notu.md'))
          .writeAsString('''---
title: İstisna Notu
tags: [hukuk/istisna]
---
# İstisna Notu

İSTİSNA hâli ve Çağrı Şükrü Işık.
''');
      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(tempDir.path, 'prefs.json')),
        ),
      );
      addTearDown(controller.dispose);
      await controller.openVaultDirectory(tempDir.path);
      expect(controller.snapshot.notes.single.title, 'İstisna Notu');

      for (final query in <String>[
        'İSTİSNA',
        'istisna',
        'ISTISNA',
        'Istisna',
      ]) {
        final result = await controller.searchNotes(query);
        expect(result.total, greaterThanOrEqualTo(1), reason: 'query: $query');
        expect(result.hits.first.path, 'Hukuk/İstisna Notu.md');
      }
      final folded = await controller.searchNotes('cagri sukru isik');
      expect(folded.total, 1);

      controller.selectNode('hukuk/i̇stisna notu');
      // Select through graph lookup to avoid key normalisation assumptions.
      final nodeId = controller.graph.findNodeByQuery('İstisna Notu');
      expect(nodeId, isNotNull);
      controller.selectNode(nodeId!);
      await controller.setSelectedNoteProperty('özel_not', 'değer ıİşŞ');
      expect(
        controller.selectedNode!.note!.rawContent,
        contains('özel_not: "değer ıİşŞ"'),
      );
      final reloaded = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(tempDir.path, 'prefs.json')),
        ),
      );
      addTearDown(reloaded.dispose);
      await reloaded.openVaultDirectory(tempDir.path);
      expect(
        reloaded.snapshot.notes.single.frontmatter['özel_not'],
        'değer ıİşŞ',
      );
    },
  );

  test('workspace layout and sidecar writes are atomic and readable', () async {
    final tempDir = await Directory.systemTemp.createTemp('graphink_m6_state_');
    addTearDown(() => tempDir.delete(recursive: true));
    const store = VaultStateStore();
    await store.saveMap(tempDir.path, 'settings.json', <String, dynamic>{
      'fontScale': 1.15,
      'reducedMotion': true,
    });
    final settings = await store.loadMap(tempDir.path, 'settings.json');
    expect(settings['fontScale'], 1.15);
    expect(settings['reducedMotion'], isTrue);
    final leftovers = Directory(p.join(tempDir.path, '.graphink'))
        .listSync()
        .where((e) => e.path.contains('.tmp-'))
        .toList();
    expect(leftovers, isEmpty);
    // JSON round-trip sanity for unicode data.
    await store.saveMap(tempDir.path, 'unicode.json', <String, dynamic>{
      'özet': 'İstisna hâli',
      'list': <String>['Çağrı', 'Şükrü'],
    });
    final unicode = await store.loadMap(tempDir.path, 'unicode.json');
    expect(jsonEncode(unicode['özet']), jsonEncode('İstisna hâli'));
  });
}
