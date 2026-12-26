import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/vault/vault_scanner.dart';
import 'package:path/path.dart' as p;

void main() {
  group('Rust vault core via GraphinkCore', () {
    test(
      'scans, saves atomically and creates notes through the native core',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('graphink_rust_');
        addTearDown(() => tempDir.delete(recursive: true));

        final noteFile = File(p.join(tempDir.path, 'Not.md'));
        await noteFile.writeAsString('# Not\n\n[[Diğer]]\n');

        const scanner = VaultScanner();
        final snapshot = await scanner.scan(tempDir.path);
        expect(snapshot.notes.map((n) => n.relativePath), ['Not.md']);
        expect(snapshot.notes.single.title, 'Not');

        final saved = await scanner.saveNote(
          note: snapshot.notes.single,
          content: '# Not\n\nGüncellendi.\n',
        );
        expect(saved.body, contains('Güncellendi.'));
        expect(await noteFile.readAsString(), '# Not\n\nGüncellendi.\n');

        final created = await scanner.createNoteFile(
          rootPath: tempDir.path,
          relativePath: 'Hukuk/Kanun.md',
          content: '---\ntitle: Kanun\n---\n# Kanun\n',
        );
        expect(created, isTrue);
        expect(
          await File(p.join(tempDir.path, 'Hukuk', 'Kanun.md')).exists(),
          isTrue,
        );

        final duplicate = await scanner.createNoteFile(
          rootPath: tempDir.path,
          relativePath: 'Hukuk/Kanun.md',
          content: 'SHOULD NOT OVERWRITE',
        );
        expect(duplicate, isFalse);
        expect(
          await File(p.join(tempDir.path, 'Hukuk', 'Kanun.md')).readAsString(),
          contains('title: Kanun'),
        );

        final rescanned = await scanner.scan(tempDir.path);
        expect(rescanned.notes.map((n) => n.relativePath), [
          'Hukuk/Kanun.md',
          'Not.md',
        ]);
      },
    );

    test('watcher emits debounced batches for external file changes', () async {
      final tempDir = await Directory.systemTemp.createTemp('graphink_watch_');
      addTearDown(() => tempDir.delete(recursive: true));
      await File(p.join(tempDir.path, 'Var.md')).writeAsString('# Var\n');

      const scanner = VaultScanner();
      await scanner.scan(tempDir.path);

      final completer = Completer<Set<String>>();
      final subscription = scanner
          .watchVaultPaths(
            tempDir.path,
            debounce: const Duration(milliseconds: 100),
          )
          .listen((batch) {
            if (!completer.isCompleted) {
              completer.complete(batch);
            }
          });
      addTearDown(subscription.cancel);
      await Future<void>.delayed(const Duration(milliseconds: 300));

      final newFile = File(p.join(tempDir.path, 'Yeni.md'));
      await newFile.writeAsString('# Yeni\n');

      final batch = await completer.future.timeout(const Duration(seconds: 5));
      expect(batch, contains(p.normalize(newFile.path)));
    });

    test('native rename operation rewrites links and moves to trash', () async {
      final tempDir = await Directory.systemTemp.createTemp('graphink_ops_');
      addTearDown(() => tempDir.delete(recursive: true));
      await File(p.join(tempDir.path, 'Kaynak.md'))
          .writeAsString('Bak: [[Hedef|Hedef Notu]]\n');
      await File(p.join(tempDir.path, 'Hedef.md')).writeAsString('# Hedef\n');

      const scanner = VaultScanner();
      await scanner.scan(tempDir.path);
      final core = await GraphinkCore.ensureInitialized();
      final vaultId = await core.ensureVaultId(tempDir.path);

      final renamed = await core.renameEntry(
        vaultId,
        oldPath: 'Hedef.md',
        newPath: 'Yeni Hedef.md',
      );
      expect(renamed.updatedLinks, 1);
      expect(
        await File(p.join(tempDir.path, 'Kaynak.md')).readAsString(),
        'Bak: [[Yeni Hedef|Hedef Notu]]\n',
      );

      final trashed = await core.moveToTrash(vaultId, 'Yeni Hedef.md');
      expect(trashed.trashPath, '.trash/Yeni Hedef.md');
      final restored = await core.restoreFromTrash(vaultId, trashed.trashPath);
      expect(restored.path, 'Yeni Hedef.md');
      expect(
        await File(p.join(tempDir.path, 'Yeni Hedef.md')).exists(),
        isTrue,
      );
    });
  });
}
