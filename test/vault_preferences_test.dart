import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  group('VaultPreferences', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('graphink_prefs_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('returns null when preferences file does not exist', () async {
      final prefsFile = File(p.join(tempDir.path, 'nested', 'prefs.json'));
      final prefs = VaultPreferences(fileOverride: prefsFile);

      expect(await prefs.loadLastVaultPath(), isNull);
    });

    test('saves, loads, and clears last vault path', () async {
      final prefsFile = File(p.join(tempDir.path, 'config', 'prefs.json'));
      final prefs = VaultPreferences(fileOverride: prefsFile);

      await prefs.saveLastVaultPath('/tmp/my-vault');
      expect(await prefsFile.exists(), isTrue);
      expect(await prefs.loadLastVaultPath(), '/tmp/my-vault');

      // Overwrite with a new path.
      await prefs.saveLastVaultPath('/tmp/second-vault');
      expect(await prefs.loadLastVaultPath(), '/tmp/second-vault');

      // Clear with null.
      await prefs.saveLastVaultPath(null);
      expect(await prefs.loadLastVaultPath(), isNull);

      // Clear with whitespace-only string.
      await prefs.saveLastVaultPath('/tmp/third-vault');
      await prefs.saveLastVaultPath('   ');
      expect(await prefs.loadLastVaultPath(), isNull);
    });

    test('recovers gracefully from corrupt or invalid JSON', () async {
      final prefsFile = File(p.join(tempDir.path, 'prefs.json'));
      await prefsFile.writeAsString('{not valid json!!!');

      final prefs = VaultPreferences(fileOverride: prefsFile);
      expect(await prefs.loadLastVaultPath(), isNull);

      // Saving over a corrupt file should recover cleanly.
      await prefs.saveLastVaultPath('/tmp/recovered-vault');
      expect(await prefs.loadLastVaultPath(), '/tmp/recovered-vault');

      // Non-object JSON should also be handled gracefully.
      await prefsFile.writeAsString('["unexpected", "array"]');
      expect(await prefs.loadLastVaultPath(), isNull);
    });

    test('catches I/O errors gracefully without throwing', () async {
      // Passing an existing directory path as a File triggers a FileSystemException
      // on read/write, which must be caught silently.
      final impossibleFile = File(tempDir.path);
      final prefs = VaultPreferences(fileOverride: impossibleFile);

      expect(await prefs.loadLastVaultPath(), isNull);
      await expectLater(prefs.saveLastVaultPath('/tmp/vault'), completes);
    });

    test('resolves platform-specific config paths cleanly', () {
      const prefs = VaultPreferences();

      final linuxXdg = prefs.resolveFile(
        operatingSystem: 'linux',
        environment: const <String, String>{
          'XDG_CONFIG_HOME': '/home/alice/.xdg',
          'HOME': '/home/alice',
        },
      );
      expect(
        linuxXdg?.path,
        p.join('/home/alice/.xdg', 'graphink', 'prefs.json'),
      );

      final linuxHome = prefs.resolveFile(
        operatingSystem: 'linux',
        environment: const <String, String>{'HOME': '/home/alice'},
      );
      expect(
        linuxHome?.path,
        p.join('/home/alice', '.config', 'graphink', 'prefs.json'),
      );

      final macos = prefs.resolveFile(
        operatingSystem: 'macos',
        environment: const <String, String>{'HOME': '/Users/alice'},
      );
      expect(
        macos?.path,
        p.join(
          '/Users/alice',
          'Library',
          'Application Support',
          'graphink',
          'prefs.json',
        ),
      );

      final windows = prefs.resolveFile(
        operatingSystem: 'windows',
        environment: const <String, String>{
          'APPDATA': r'C:\Users\alice\AppData\Roaming',
        },
      );
      expect(
        windows?.path,
        p.join(r'C:\Users\alice\AppData\Roaming', 'graphink', 'prefs.json'),
      );
    });
  });
}
