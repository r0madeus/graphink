import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  test('backup, restore and health check work through the Rust bridge', () async {
    final temp = await Directory.systemTemp.createTemp('locus_backup_test_');
    addTearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });
    final vault = Directory(p.join(temp.path, 'vault'));
    await Directory(p.join(vault.path, 'Hukuk')).create(recursive: true);
    await File(p.join(vault.path, 'Hukuk', 'Not.md')).writeAsString(
      '# Not\n\n[[Eksik]]\n',
    );
    await File(p.join(vault.path, 'Ek.txt')).writeAsString('attachment');
    await Directory(p.join(vault.path, '.locus')).create();
    await File(p.join(vault.path, '.locus', 'settings.json')).writeAsString(
      '{"fontScale":1.0}',
    );

    final core = await LocusCore.ensureInitialized();
    final info = await core.openVault(vault.path);
    final report = await core.checkVaultHealth(info.vaultId);
    expect(report.noteCount, 1);
    expect(report.fileCount, 2); // hidden sidecar is excluded from visible file count
    expect(report.brokenLinkCount, 1);
    expect(report.issues.any((issue) => issue.kind == 'broken_link'), isTrue);

    final zipPath = p.join(temp.path, 'vault-backup.zip');
    final backup = await core.backupVault(info.vaultId, zipPath);
    expect(backup.fileCount, 3);
    expect(File(zipPath).existsSync(), isTrue);

    final restoredDir = p.join(temp.path, 'restored-vault');
    final restored = await core.restoreBackupZip(zipPath, restoredDir);
    expect(restored.fileCount, 3);
    expect(File(p.join(restoredDir, 'Hukuk', 'Not.md')).existsSync(), isTrue);
    expect(File(p.join(restoredDir, 'Ek.txt')).existsSync(), isTrue);
    expect(
      File(p.join(restoredDir, '.locus', 'settings.json')).existsSync(),
      isTrue,
    );
  });
}
