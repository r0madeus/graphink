import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/update/app_updater.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('AppUpdater version and checksum helpers', () {
    test('isNewerVersion compares semantic versions accurately', () {
      expect(AppUpdater.isNewerVersion('v0.2.0', '0.1.0'), isTrue);
      expect(AppUpdater.isNewerVersion('1.0.1', '1.0.0+1'), isTrue);
      expect(AppUpdater.isNewerVersion('2.0.0', '1.9.9'), isTrue);
      expect(AppUpdater.isNewerVersion('1.0.0', '1.0.0-beta.1'), isTrue);

      expect(AppUpdater.isNewerVersion('0.1.0', '0.1.0'), isFalse);
      expect(AppUpdater.isNewerVersion('0.1.0', '0.2.0'), isFalse);
      expect(AppUpdater.isNewerVersion('1.0.0-rc.1', '1.0.0'), isFalse);
    });

    test('parseSha256Sums parses GNU checksum lines cleanly', () {
      final hashA = 'a' * 64;
      final hashB = 'B' * 64;
      final content = '''
# Graphink release checksums
$hashA  Graphink-0.2.0-windows-x64.zip
$hashB *Graphink-0.2.0-android-arm64.apk
''';
      final parsed = AppUpdater.parseSha256Sums(content);
      expect(parsed['Graphink-0.2.0-windows-x64.zip'], hashA);
      expect(parsed['Graphink-0.2.0-android-arm64.apk'], 'b' * 64);
    });

    test('selectPlatformAsset picks the right asset per platform', () {
      const assets = <Object?>[
        {'name': 'Graphink-0.2.0-windows-x64.zip'},
        {'name': 'Graphink-0.2.0-linux-x64.tar.gz'},
        {'name': 'Graphink-0.2.0-android-arm64.apk'},
        {'name': 'SHA256SUMS.txt'},
      ];

      expect(
        AppUpdater.selectPlatformAsset(assets, 'android')?['name'],
        'Graphink-0.2.0-android-arm64.apk',
      );
      expect(
        AppUpdater.selectPlatformAsset(assets, 'windows')?['name'],
        'Graphink-0.2.0-windows-x64.zip',
      );
      expect(
        AppUpdater.selectPlatformAsset(
          const <Object?>[
            {'name': 'Graphink-0.2.1-windows-x64.zip'},
            {'name': 'Graphink-0.2.1-windows-x64-setup.exe'},
          ],
          'windows',
        )?['name'],
        'Graphink-0.2.1-windows-x64-setup.exe',
      );
      expect(
        AppUpdater.selectPlatformAsset(assets, 'linux')?['name'],
        'Graphink-0.2.0-linux-x64.tar.gz',
      );
    });
  });

  group('AppUpdater network check and SHA-256 verification', () {
    test('checkForUpdates detects newer release and resolves SHA256SUMS.txt', () async {
      final mockClient = MockClient((request) async {
        expect(
          request.url.toString(),
          'https://api.github.com/repos/r0madeus/graphink/releases/latest',
        );
        return http.Response(
          jsonEncode({
            'tag_name': 'v0.2.0',
            'body': 'Added 2-hop Context Lens.',
            'html_url': 'https://github.com/r0madeus/graphink/releases/tag/v0.2.0',
            'assets': [
              {
                'name': 'Graphink-0.2.0-android-arm64.apk',
                'browser_download_url':
                    'https://example.com/Graphink-0.2.0-android-arm64.apk',
              },
              {
                'name': 'SHA256SUMS.txt',
                'browser_download_url': 'https://example.com/SHA256SUMS.txt',
              },
            ],
          }),
          200,
        );
      });

      final updater = AppUpdater(
        httpClient: mockClient,
        versionProvider: () async => '0.1.0',
        platformOverride: 'android',
      );

      final result = await updater.checkForUpdates();
      expect(result.hasUpdate, isTrue);
      expect(result.release?.tagName, 'v0.2.0');
      expect(result.release?.assetName, 'Graphink-0.2.0-android-arm64.apk');
      expect(result.release?.checksumsUrl, 'https://example.com/SHA256SUMS.txt');
    });

    test('downloadAndVerify verifies matching SHA-256 and rejects mismatch', () async {
      final tempDir = await Directory.systemTemp.createTemp('graphink_upd_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final payload = utf8.encode('graphink-binary-payload-v0.2.0');
      final goodHash = sha256.convert(payload).toString();
      final badHash = '0' * 64;

      var serveBadChecksum = false;
      final mockClient = MockClient.streaming((request, _) async {
        if (request.url.path.endsWith('SHA256SUMS.txt')) {
          final body =
              '${serveBadChecksum ? badHash : goodHash}  Graphink-0.2.0-linux-x64.tar.gz\n';
          final bytes = utf8.encode(body);
          return http.StreamedResponse(Stream.value(bytes), 200);
        }
        return http.StreamedResponse(
          Stream.value(payload),
          200,
          contentLength: payload.length,
        );
      });

      final updater = AppUpdater(
        httpClient: mockClient,
        cacheDirProvider: () async => tempDir,
        platformOverride: 'linux',
      );

      const release = UpdateReleaseInfo(
        tagName: 'v0.2.0',
        version: '0.2.0',
        releaseNotes: '',
        htmlUrl: '',
        assetName: 'Graphink-0.2.0-linux-x64.tar.gz',
        assetDownloadUrl: 'https://example.com/Graphink-0.2.0-linux-x64.tar.gz',
        checksumsUrl: 'https://example.com/SHA256SUMS.txt',
      );

      // 1. Valid checksum succeeds and writes verified file.
      final progressLog = <double>[];
      final ok = await updater.downloadAndVerify(
        release,
        onProgress: progressLog.add,
      );
      expect(ok.checksumVerified, isTrue);
      expect(ok.sha256Hex, goodHash);
      expect(await ok.file.exists(), isTrue);
      expect(progressLog.last, 1.0);

      // 2. Corrupted checksum throws FormatException and removes file.
      serveBadChecksum = true;
      await expectLater(
        () => updater.downloadAndVerify(release),
        throwsFormatException,
      );
      expect(await ok.file.exists(), isFalse);
    });
  });
}
