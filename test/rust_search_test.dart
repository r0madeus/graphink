import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/vault/vault_scanner.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  test(
    'Rust index powers search, quick switch, backlinks and metadata queries',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('graphink_search_');
      addTearDown(() => tempDir.delete(recursive: true));
      await Directory(p.join(tempDir.path, 'Hukuk')).create();
      await Directory(p.join(tempDir.path, 'Notlar')).create();

      final anayasaPath = p.join(tempDir.path, 'Hukuk', 'Anayasa.md');
      await File(anayasaPath).writeAsString('''---
title: Anayasa Hukuku
aliases:
  - Anayasa
  - Temel Kanun
tags:
  - hukuk/anayasa
summary: Anayasa özeti
---
# Anayasa

İstisna hâli ve kuvvetler ayrılığı ilkesi.

Dayanak: [[Kanun]].
''');
      await File(p.join(tempDir.path, 'Hukuk', 'Kanun.md')).writeAsString('''---
title: Kanun
tags: [hukuk]
---
# Kanun

[[Anayasa Hukuku]] ve yargı düzeni.
''');
      await File(p.join(tempDir.path, 'Notlar', 'Diğer.md'))
          .writeAsString('''# Diğer

Burada Anayasa hukuku anılıyor ama bağlantı yok.
''');

      const scanner = VaultScanner();
      await scanner.scan(tempDir.path);
      final core = await GraphinkCore.ensureInitialized();
      final vaultId = await core.ensureVaultId(tempDir.path);

      // Turkish case/diacritic folded full-text search with UTF-16 hit spans.
      final search = await core.searchNotes(vaultId, 'ISTISNA');
      expect(search.total, 1);
      final hit = search.hits.single;
      expect(hit.path, 'Hukuk/Anayasa.md');
      expect(hit.lineText, contains('İstisna'));
      final raw = await File(anayasaPath).readAsString();
      final span = hit.spans.first;
      final highlighted = raw.substring(span.startU16, span.endU16);
      expect(highlighted, 'İstisna');

      // Filters and boolean operators through the bridge.
      final filtered = await core.searchNotes(vaultId, 'tag:hukuk istisna');
      expect(filtered.total, 1);
      final negative = await core.searchNotes(vaultId, 'tag:hukuk -kuvvetler');
      expect(negative.hits.any((h) => h.path == 'Hukuk/Anayasa.md'), isFalse);

      // Quick switch matches aliases and recent paths.
      final quick = await core.quickSwitch(
        vaultId,
        'temel',
        recentPaths: ['Hukuk/Kanun.md'],
      );
      expect(quick.first.path, 'Hukuk/Anayasa.md');

      // Backlinks, outgoing links, unlinked mentions.
      final back = await core.backlinks(vaultId, 'Hukuk/Anayasa.md');
      expect(back.map((b) => b.sourcePath), contains('Hukuk/Kanun.md'));
      expect(back.first.context, isNotEmpty);
      final outgoing = await core.outgoingLinks(vaultId, 'Hukuk/Anayasa.md');
      expect(outgoing.single.target, 'Kanun');
      expect(outgoing.single.resolvedPath, 'Hukuk/Kanun.md');
      final mentions = await core.unlinkedMentions(vaultId, 'Hukuk/Anayasa.md');
      expect(mentions.map((m) => m.path), contains('Notlar/Diğer.md'));
      expect(mentions.map((m) => m.path), isNot(contains('Hukuk/Kanun.md')));

      // Tags, outline and properties.
      final tags = await core.tagsWithCounts(vaultId);
      expect(tags.any((t) => t.tag == 'hukuk/anayasa' && t.count == 1), isTrue);
      final outline = await core.noteOutline(vaultId, 'Hukuk/Anayasa.md');
      expect(outline.single.text, 'Anayasa');
      expect(outline.single.level, 1);
      final props = await core.allProperties(vaultId);
      expect(props.any((p) => p.key == 'title' && p.count == 2), isTrue);

      // Saving through scanner refreshes the persistent index immediately.
      final snapshot = await scanner.scan(tempDir.path);
      final note = snapshot.notes.firstWhere(
        (n) => n.relativePath == 'Hukuk/Anayasa.md',
      );
      await scanner.saveNote(
        note: note,
        content: '# Anayasa\n\nYeni anahtar kelime: meşruiyet.\n',
      );
      final oldTerm = await core.searchNotes(vaultId, 'kuvvetler');
      expect(oldTerm.total, 0);
      final newTerm = await core.searchNotes(vaultId, 'mesruiyet');
      expect(newTerm.total, 1);
    },
  );
}
