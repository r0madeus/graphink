import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:locus/core/bridge/generated/api/update_api.dart' as update_bridge;
import 'package:locus/core/locus_core.dart';
import 'package:locus/update/app_updater.dart';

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
      final content = '# Locus release checksums\n'
          '$hashA  Locus-0.2.0-windows-x64.zip\n'
          '$hashB *Locus-0.2.0-android-arm64.apk\n';
      final parsed = AppUpdater.parseSha256Sums(content);
      expect(parsed['Locus-0.2.0-windows-x64.zip'], hashA);
      expect(parsed['Locus-0.2.0-android-arm64.apk'], 'b' * 64);
    });

    test('selectPlatformAsset picks the right asset per platform', () {
      const assets = <Object?>[
        {'name': 'Locus-0.2.0-windows-x64.zip'},
        {'name': 'Locus-0.2.0-linux-x64.AppImage'},
        {'name': 'Locus-0.2.0-android-arm64.apk'},
        {'name': 'SHA256SUMS.txt'},
      ];

      expect(
        AppUpdater.selectPlatformAsset(assets, 'android')?['name'],
        'Locus-0.2.0-android-arm64.apk',
      );
      expect(
        AppUpdater.selectPlatformAsset(assets, 'windows')?['name'],
        'Locus-0.2.0-windows-x64.zip',
      );
      expect(
        AppUpdater.selectPlatformAsset(
          const <Object?>[
            {'name': 'Locus-0.2.1-windows-x64.zip'},
            {'name': 'Locus-0.2.1-windows-x64-setup.exe'},
          ],
          'windows',
        )?['name'],
        'Locus-0.2.1-windows-x64-setup.exe',
      );
      expect(
        AppUpdater.selectPlatformAsset(assets, 'linux')?['name'],
        'Locus-0.2.0-linux-x64.AppImage',
      );
    });
  });

  group('AppUpdater network check and signed verification', () {
    const downloadBase =
        'https://github.com/r0madeus/locus/releases/download/v0.2.0';
    const tagUrl = 'https://github.com/r0madeus/locus/releases/tag/v0.2.0';

    test('checkForUpdates detects newer release and resolves signed manifest', () async {
      final mockClient = MockClient((request) async {
        expect(
          request.url.toString(),
          'https://api.github.com/repos/r0madeus/locus/releases/latest',
        );
        return http.Response(
          jsonEncode({
            'tag_name': 'v0.2.0',
            'body': 'Added 2-hop Context Lens.',
            'html_url': tagUrl,
            'assets': [
              {
                'name': 'Locus-0.2.0-android-arm64.apk',
                'browser_download_url':
                    '$downloadBase/Locus-0.2.0-android-arm64.apk',
              },
              {
                'name': 'SHA256SUMS.txt',
                'browser_download_url': '$downloadBase/SHA256SUMS.txt',
              },
              {
                'name': 'SHA256SUMS.txt.minisig',
                'browser_download_url': '$downloadBase/SHA256SUMS.txt.minisig',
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
      expect(result.release?.assetName, 'Locus-0.2.0-android-arm64.apk');
      expect(result.release?.checksumsUrl, '$downloadBase/SHA256SUMS.txt');
      expect(
        result.release?.checksumsSignatureUrl,
        '$downloadBase/SHA256SUMS.txt.minisig',
      );
    });

    test('downloadAndVerify verifies signature + SHA-256 and rejects mismatch', () async {
      final tempDir = await Directory.systemTemp.createTemp('locus_upd_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final payload = utf8.encode('locus-binary-payload-v0.2.0');
      final goodHash = sha256.convert(payload).toString();
      final badHash = '0' * 64;

      var serveBadChecksum = false;
      final requested = <String>[];
      final mockClient = MockClient.streaming((request, _) async {
        requested.add(request.url.toString());
        if (request.url.path.endsWith('SHA256SUMS.txt')) {
          final body =
              '${serveBadChecksum ? badHash : goodHash}  Locus-0.2.0-linux-x64.AppImage\n';
          final bytes = utf8.encode(body);
          return http.StreamedResponse(Stream.value(bytes), 200);
        }
        if (request.url.path.endsWith('SHA256SUMS.txt.minisig')) {
          return http.StreamedResponse(
            Stream.value(utf8.encode('fake-signature')),
            200,
          );
        }
        return http.StreamedResponse(
          Stream.value(payload),
          200,
          contentLength: payload.length,
        );
      });

      String? verifiedSums;
      String? verifiedSig;
      final updater = AppUpdater(
        httpClient: mockClient,
        cacheDirProvider: () async => tempDir,
        platformOverride: 'linux',
        signatureVerifier: (sums, signature) async {
          verifiedSums = sums;
          verifiedSig = signature;
        },
      );

      const release = UpdateReleaseInfo(
        tagName: 'v0.2.0',
        version: '0.2.0',
        releaseNotes: '',
        htmlUrl: tagUrl,
        assetName: 'Locus-0.2.0-linux-x64.AppImage',
        assetDownloadUrl: '$downloadBase/Locus-0.2.0-linux-x64.AppImage',
        checksumsUrl: '$downloadBase/SHA256SUMS.txt',
        checksumsSignatureUrl: '$downloadBase/SHA256SUMS.txt.minisig',
      );

      // 1. Valid signature + checksum succeeds and writes verified file.
      final progressLog = <double>[];
      final ok = await updater.downloadAndVerify(
        release,
        onProgress: progressLog.add,
      );
      expect(ok.checksumVerified, isTrue);
      expect(ok.signatureVerified, isTrue);
      expect(ok.sha256Hex, goodHash);
      expect(await ok.file.exists(), isTrue);
      expect(progressLog.last, 1.0);
      expect(verifiedSig, 'fake-signature');
      expect(verifiedSums, contains('Locus-0.2.0-linux-x64.AppImage'));

      // 2. Corrupted checksum throws FormatException and removes file.
      serveBadChecksum = true;
      await expectLater(
        () => updater.downloadAndVerify(release),
        throwsFormatException,
      );
      expect(await ok.file.exists(), isFalse);
      expect(requested.any((u) => u.endsWith('.minisig')), isTrue);
    });

    test('downloadAndVerify refuses invalid signature before downloading asset', () async {
      final tempDir = await Directory.systemTemp.createTemp('locus_upd_sig_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final requested = <String>[];
      final mockClient = MockClient((request) async {
        requested.add(request.url.toString());
        if (request.url.path.endsWith('.minisig')) {
          return http.Response('bad-signature', 200);
        }
        if (request.url.path.endsWith('SHA256SUMS.txt')) {
          return http.Response('${'a' * 64}  Locus-0.2.0-linux-x64.AppImage\n', 200);
        }
        return http.Response('payload', 200);
      });
      final updater = AppUpdater(
        httpClient: mockClient,
        cacheDirProvider: () async => tempDir,
        platformOverride: 'linux',
        signatureVerifier: (_, _) async =>
            throw const UpdateSignatureException(),
      );
      const release = UpdateReleaseInfo(
        tagName: 'v0.2.0',
        version: '0.2.0',
        releaseNotes: '',
        htmlUrl: tagUrl,
        assetName: 'Locus-0.2.0-linux-x64.AppImage',
        assetDownloadUrl: '$downloadBase/Locus-0.2.0-linux-x64.AppImage',
        checksumsUrl: '$downloadBase/SHA256SUMS.txt',
        checksumsSignatureUrl: '$downloadBase/SHA256SUMS.txt.minisig',
      );
      await expectLater(
        () => updater.downloadAndVerify(release),
        throwsA(isA<UpdateSignatureException>()),
      );
      expect(
        requested.any((u) => u.endsWith('Locus-0.2.0-linux-x64.AppImage')),
        isFalse,
      );
    });

    test('rejects unsigned manifests and unofficial download URLs', () async {
      final tempDir = await Directory.systemTemp.createTemp('locus_upd_url_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final updater = AppUpdater(
        httpClient: MockClient((_) async => http.Response('', 404)),
        cacheDirProvider: () async => tempDir,
        platformOverride: 'linux',
      );
      const unsigned = UpdateReleaseInfo(
        tagName: 'v0.2.0',
        version: '0.2.0',
        releaseNotes: '',
        htmlUrl: tagUrl,
        assetName: 'Locus-0.2.0-linux-x64.tar.gz',
        assetDownloadUrl: '$downloadBase/Locus-0.2.0-linux-x64.tar.gz',
        checksumsUrl: '$downloadBase/SHA256SUMS.txt',
      );
      await expectLater(
        () => updater.downloadAndVerify(unsigned),
        throwsA(isA<UpdateSignatureException>()),
      );
      const unofficial = UpdateReleaseInfo(
        tagName: 'v0.2.0',
        version: '0.2.0',
        releaseNotes: '',
        htmlUrl: tagUrl,
        assetName: 'Locus-0.2.0-linux-x64.tar.gz',
        assetDownloadUrl: 'https://evil.example/Locus-0.2.0-linux-x64.tar.gz',
        checksumsUrl: '$downloadBase/SHA256SUMS.txt',
        checksumsSignatureUrl: '$downloadBase/SHA256SUMS.txt.minisig',
      );
      await expectLater(
        () => updater.downloadAndVerify(unofficial),
        throwsFormatException,
      );
    });

    test('Rust core verifies real Minisign signature and rejects tampering', () async {
      await LocusCore.ensureInitialized();
      const sums = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef  Locus-0.12.0-linux-x64.tar.gz\n";
      const signature = "untrusted comment: signature from minisign secret key\nRUSSQ1EXc/zeZFeWQFg43ODnowbbMbYz3xuAI4BTIpb6giY33NmHlDVF+tL5LnbA7ak5cyKiRVfmIVy+sMJSGm7/Zu6JpXsDUwE=\ntrusted comment: timestamp:1798480454\tfile:test_sums.txt\thashed\nJjj0ZsUND4TFjp9eEh1qew1BsjWyFrX1iDc45ZpC0eYRasSSFD9Ehbxa5jqcZ3+RBV5G9xc04CnICpUX/119AA==\n";
      update_bridge.verifyUpdateChecksums(
        checksums: sums,
        signature: signature,
      );
      expect(
        () => update_bridge.verifyUpdateChecksums(
          checksums: sums.replaceFirst('0123456789abcdef', 'fedcba9876543210'),
          signature: signature,
        ),
        throwsA(anything),
      );
      expect(
        () => update_bridge.verifyUpdateChecksums(
          checksums: sums,
          signature: 'not-a-signature',
        ),
        throwsA(anything),
      );
    });
  });

  test('Flatpak disables update checks, downloads and installation', () async {
    var requests = 0;
    final updater = AppUpdater(
      httpClient: MockClient((_) async {
        requests++;
        return http.Response('should not be called', 500);
      }),
      versionProvider: () async => '0.17.0',
      platformOverride: 'linux',
      flatpakOverride: true,
    );
    expect(updater.runningInFlatpak, isTrue);

    final check = await updater.checkForUpdates();
    expect(check.hasUpdate, isFalse);
    expect(requests, 0);

    const release = UpdateReleaseInfo(
      tagName: 'v0.18.0',
      version: '0.18.0',
      releaseNotes: '',
      htmlUrl: 'https://github.com/r0madeus/locus/releases/tag/v0.18.0',
      assetName: 'Locus-0.18.0-linux-x64.AppImage',
      assetDownloadUrl:
          'https://github.com/r0madeus/locus/releases/download/v0.18.0/Locus-0.18.0-linux-x64.AppImage',
      checksumsUrl:
          'https://github.com/r0madeus/locus/releases/download/v0.18.0/SHA256SUMS.txt',
      checksumsSignatureUrl:
          'https://github.com/r0madeus/locus/releases/download/v0.18.0/SHA256SUMS.txt.minisig',
    );
    await expectLater(
      () => updater.downloadAndVerify(release),
      throwsA(isA<UnsupportedError>()),
    );

    final tempDir = await Directory.systemTemp.createTemp('locus_flatpak_');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });
    final file = File('${tempDir.path}/update.AppImage')
      ..writeAsStringSync('payload');
    expect(
      await updater.installDownloadedUpdate(file),
      UpdateInstallOutcome.unsupported,
    );
  });
}
