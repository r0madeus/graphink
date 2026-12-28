import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/deep_link_service.dart';
import 'package:locus/core/vault_state_store.dart';
import 'package:locus/update/app_updater.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  test('parses locus:// and legacy graphink:// deep links', () {
    final current = DeepLinkService.parse('locus://open?file=A.md');
    expect(current, isNotNull);
    expect(current!.scheme, 'locus');
    expect(current.host, 'open');
    final legacy = DeepLinkService.parse('graphink://capture?text=hello');
    expect(legacy, isNotNull);
    expect(legacy!.scheme, 'graphink');
    expect(legacy.host, 'capture');
    expect(DeepLinkService.parse('https://example.com'), isNull);
    expect(DeepLinkService.parse('locus:open'), isNull);
  });

  test('migrates .graphink sidecar directory to .locus once', () async {
    final vault = await Directory.systemTemp.createTemp('locus_migrate_test_');
    addTearDown(() async {
      if (await vault.exists()) await vault.delete(recursive: true);
    });
    final legacyDir = Directory(p.join(vault.path, '.graphink', 'themes'));
    await legacyDir.create(recursive: true);
    await File(
      p.join(vault.path, '.graphink', 'workspace-v2.json'),
    ).writeAsString('{"tabs":[]}');
    await File(p.join(legacyDir.path, 'custom.json')).writeAsString('{}');

    await VaultStateStore.migrateLegacyDir(vault.path);
    expect(Directory(p.join(vault.path, '.graphink')).existsSync(), isFalse);
    expect(
      File(p.join(vault.path, '.locus', 'workspace-v2.json')).existsSync(),
      isTrue,
    );
    expect(
      File(p.join(vault.path, '.locus', 'themes', 'custom.json')).existsSync(),
      isTrue,
    );

    // Existing .locus is never overwritten by a later legacy directory.
    await Directory(p.join(vault.path, '.graphink')).create();
    await File(
      p.join(vault.path, '.graphink', 'workspace-v2.json'),
    ).writeAsString('{"old":true}');
    await VaultStateStore.migrateLegacyDir(vault.path);
    expect(
      File(
        p.join(vault.path, '.locus', 'workspace-v2.json'),
      ).readAsStringSync(),
      '{"tabs":[]}',
    );
    expect(Directory(p.join(vault.path, '.graphink')).existsSync(), isTrue);
  });

  test('migrates legacy desktop app data and preferences directories', () async {
    final tmp = await Directory.systemTemp.createTemp('locus_desktop_migrate_');
    addTearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });
    final dataHome = p.join(tmp.path, 'data');
    final cacheHome = p.join(tmp.path, 'cache');
    final configHome = p.join(tmp.path, 'config');

    final oldData = Directory(
      p.join(dataHome, 'com.r0madeus.graphink', 'graphink'),
    );
    await oldData.create(recursive: true);
    await File(p.join(oldData.path, 'vaults.json')).writeAsString('[]');
    final oldCache = Directory(
      p.join(cacheHome, 'com.r0madeus.graphink', 'graphink'),
    );
    await oldCache.create(recursive: true);
    await File(p.join(oldCache.path, 'cache.db')).writeAsString('x');
    final oldConfig = Directory(p.join(configHome, 'graphink'));
    await oldConfig.create(recursive: true);
    await File(
      p.join(oldConfig.path, 'prefs.json'),
    ).writeAsString('{"lastVaultPath":"/v"}');

    final env = <String, String>{
      'XDG_DATA_HOME': dataHome,
      'XDG_CACHE_HOME': cacheHome,
      'XDG_CONFIG_HOME': configHome,
      'HOME': tmp.path,
    };
    final prefs = VaultPreferences().resolveFile(
      environment: env,
      operatingSystem: 'linux',
    );
    expect(prefs?.path, p.join(configHome, 'locus', 'prefs.json'));
    expect(prefs!.readAsStringSync(), '{"lastVaultPath":"/v"}');
    expect(
      File(
        p.join(dataHome, 'com.r0madeus.locus', 'locus', 'vaults.json'),
      ).existsSync(),
      isTrue,
    );
    expect(
      File(
        p.join(cacheHome, 'com.r0madeus.locus', 'locus', 'cache.db'),
      ).existsSync(),
      isTrue,
    );
    expect(Directory(p.join(dataHome, 'com.r0madeus.graphink')).existsSync(), isFalse);
    expect(Directory(p.join(configHome, 'graphink')).existsSync(), isFalse);
  });

  test('updater defaults to the Locus repository', () {
    expect(AppUpdater().repository, 'r0madeus/locus');
  });
}
