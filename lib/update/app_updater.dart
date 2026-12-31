import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/bridge/generated/api/update_api.dart' as update_bridge;
import '../core/locus_core.dart';
import 'linux_update_installer.dart';

/// Metadata for a GitHub Release discovered by [AppUpdater].
class UpdateReleaseInfo {
  const UpdateReleaseInfo({
    required this.tagName,
    required this.version,
    required this.releaseNotes,
    required this.htmlUrl,
    required this.assetName,
    required this.assetDownloadUrl,
    this.checksumsUrl,
    this.checksumsSignatureUrl,
  });

  final String tagName;
  final String version;
  final String releaseNotes;
  final String htmlUrl;
  final String assetName;
  final String assetDownloadUrl;
  final String? checksumsUrl;
  final String? checksumsSignatureUrl;
}

/// Result of checking GitHub Releases against the currently installed version.
class UpdateCheckResult {
  const UpdateCheckResult({
    required this.currentVersion,
    required this.hasUpdate,
    this.release,
  });

  final String currentVersion;
  final bool hasUpdate;
  final UpdateReleaseInfo? release;
}

/// Result of downloading and verifying a release asset.
class UpdateDownloadResult {
  const UpdateDownloadResult({
    required this.file,
    required this.sha256Hex,
    required this.checksumVerified,
    required this.signatureVerified,
  });

  final File file;
  final String sha256Hex;
  final bool checksumVerified;
  final bool signatureVerified;
}

/// Outcome of handing a verified update artifact to the platform installer.
enum UpdateInstallOutcome {
  /// Installer/swap helper was launched and the app is about to exit.
  restarting,

  /// System package installer was opened (Android).
  installerOpened,

  /// Downloaded file needs manual installation; its folder was opened.
  manualFallback,

  /// In-app installation is not available for this file/platform.
  unsupported,
}

/// Thrown when the Minisign signature of `SHA256SUMS.txt` is missing/invalid.
class UpdateSignatureException implements Exception {
  const UpdateSignatureException([
    this.message = 'The update signature could not be verified.',
  ]);

  final String message;

  @override
  String toString() => message;
}

/// Thrown when the user cancels an in-progress update download.
class UpdateCancelledException implements Exception {
  const UpdateCancelledException([this.message = 'Update download cancelled.']);

  final String message;

  @override
  String toString() => message;
}

typedef UpdateSignatureVerifier =
    Future<void> Function(String checksums, String signature);

/// GitHub Releases in-app updater with Minisign-signed checksum verification,
/// streaming SHA-256 checks, and platform-native install handoff.
class AppUpdater {
  AppUpdater({
    this.repository = 'r0madeus/locus',
    http.Client? httpClient,
    this._versionProvider,
    this._cacheDirProvider,
    this._platformOverride,
    this._flatpakOverride,
    UpdateSignatureVerifier? signatureVerifier,
  }) : _client = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       _signatureVerifier =
           signatureVerifier ?? _defaultSignatureVerifier;

  /// Only release assets from this prefix are accepted for download.
  static const String releaseDownloadPrefix =
      'https://github.com/r0madeus/locus/releases/download/';

  /// Allowed prefix for Locus release pages.
  static const String releasePagePrefix =
      'https://github.com/r0madeus/locus/releases/';

  /// Allows unit tests to intercept process exit after a self-update.
  static void Function(int code) exitProcess = exit;

  /// Whether Locus is running inside a Flatpak sandbox.
  ///
  /// Flatpak builds are updated by Flathub, so the in-app GitHub updater must
  /// not check for, download, or install release assets there.
  static bool get isFlatpak =>
      Platform.isLinux &&
      (Platform.environment['FLATPAK_ID']?.isNotEmpty == true ||
          File('/.flatpak-info').existsSync());

  final String repository;
  final http.Client _client;
  final bool _ownsClient;
  final Future<String> Function()? _versionProvider;
  final Future<Directory> Function()? _cacheDirProvider;
  final String? _platformOverride;
  final bool? _flatpakOverride;
  final UpdateSignatureVerifier _signatureVerifier;

  bool get runningInFlatpak => _flatpakOverride ?? isFlatpak;

  static const MethodChannel _channel =
      MethodChannel('com.r0madeus.locus/storage');

  static Future<void> _defaultSignatureVerifier(
    String checksums,
    String signature,
  ) async {
    await LocusCore.ensureInitialized();
    try {
      update_bridge.verifyUpdateChecksums(
        checksums: checksums,
        signature: signature,
      );
    } on UpdateSignatureException {
      rethrow;
    } catch (err) {
      throw UpdateSignatureException('Update signature verification failed: $err');
    }
  }

  String get _platformKey {
    if (_platformOverride != null) return _platformOverride;
    if (Platform.isAndroid) return 'android';
    if (Platform.isWindows) return 'windows';
    if (Platform.isLinux) return 'linux';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isIOS) return 'ios';
    return 'unknown';
  }

  /// Resolves the installed semantic version string (e.g. `1.0.0`).
  Future<String> getCurrentVersion() async {
    if (_versionProvider != null) {
      return _versionProvider();
    }
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.trim().isNotEmpty) {
        return info.version.trim();
      }
    } catch (_) {
      // Fallback when platform plugin is unavailable (e.g. unit tests).
    }
    return '0.1.0';
  }

  /// Compares two semantic version strings (ignoring leading `v` and `+build`).
  static bool isNewerVersion(String remote, String current) {
    final r = _parseSemVer(remote);
    final c = _parseSemVer(current);
    for (var i = 0; i < 3; i++) {
      if (r[i] != c[i]) return r[i] > c[i];
    }
    // Stable release beats prerelease of the same base version.
    final remotePre = remote.contains('-');
    final currentPre = current.contains('-');
    if (!remotePre && currentPre) return true;
    return false;
  }

  static List<int> _parseSemVer(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    final plusIdx = cleaned.indexOf('+');
    if (plusIdx != -1) cleaned = cleaned.substring(0, plusIdx);
    final dashIdx = cleaned.indexOf('-');
    if (dashIdx != -1) cleaned = cleaned.substring(0, dashIdx);

    final parts = cleaned.split('.');
    return List<int>.generate(3, (i) {
      if (i >= parts.length) return 0;
      return int.tryParse(parts[i]) ?? 0;
    });
  }

  /// Parses `SHA256SUMS.txt` (`<hex>  <filename>`) into a filename -> sha256 map.
  static Map<String, String> parseSha256Sums(String content) {
    final result = <String, String>{};
    for (final rawLine in content.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final match = RegExp(r'^([0-9a-fA-F]{64})\s+\*?(.+)$').firstMatch(line);
      if (match != null) {
        result[match.group(2)!.trim()] = match.group(1)!.toLowerCase();
      }
    }
    return result;
  }

  /// Selects the best matching release asset for the active platform.
  static Map<String, Object?>? selectPlatformAsset(
    List<Object?> assets,
    String platform,
  ) {
    final typed = assets.whereType<Map<String, Object?>>().toList();
    Map<String, Object?>? findBySuffix(List<String> suffixes) {
      for (final suffix in suffixes) {
        for (final asset in typed) {
          final name = (asset['name'] as String? ?? '').toLowerCase();
          if (name.endsWith(suffix)) return asset;
        }
      }
      return null;
    }

    return switch (platform) {
      'android' => findBySuffix(const <String>['-android-arm64.apk', '.apk']),
      'windows' => findBySuffix(
        const <String>[
          '-windows-x64-setup.exe',
          '_x64-setup.exe',
          '.exe',
          '-windows-x64.zip',
          '.zip',
        ],
      ),
      'linux' => findBySuffix(
        const <String>['-linux-x64.appimage', '.appimage'],
      ),
      _ => null,
    };
  }

  /// Checks GitHub Releases `/releases/latest` for a newer version.
  Future<UpdateCheckResult> checkForUpdates() async {
    final currentVersion = await getCurrentVersion();
    if (runningInFlatpak) {
      return UpdateCheckResult(
        currentVersion: currentVersion,
        hasUpdate: false,
      );
    }
    final uri = Uri.parse(
      'https://api.github.com/repos/$repository/releases/latest',
    );
    final response = await _client.get(
      uri,
      headers: <String, String>{
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'Locus/$currentVersion',
      },
    );

    if (response.statusCode == 404) {
      return UpdateCheckResult(
        currentVersion: currentVersion,
        hasUpdate: false,
      );
    }
    if (response.statusCode != 200) {
      throw HttpException(
        'GitHub release check failed (HTTP ${response.statusCode})',
        uri: uri,
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Invalid GitHub release JSON response');
    }
    if (decoded['draft'] == true || decoded['prerelease'] == true) {
      return UpdateCheckResult(
        currentVersion: currentVersion,
        hasUpdate: false,
      );
    }

    final tagName = (decoded['tag_name'] as String? ?? '').trim();
    if (tagName.isEmpty) {
      return UpdateCheckResult(
        currentVersion: currentVersion,
        hasUpdate: false,
      );
    }

    final remoteVersion =
        tagName.startsWith('v') ? tagName.substring(1) : tagName;
    if (!isNewerVersion(remoteVersion, currentVersion)) {
      return UpdateCheckResult(
        currentVersion: currentVersion,
        hasUpdate: false,
      );
    }

    final rawAssets = (decoded['assets'] as List<Object?>?) ?? const <Object?>[];
    final chosenAsset = selectPlatformAsset(rawAssets, _platformKey);
    if (chosenAsset == null) {
      return UpdateCheckResult(
        currentVersion: currentVersion,
        hasUpdate: false,
      );
    }

    String? checksumsUrl;
    String? signatureUrl;
    for (final item in rawAssets.whereType<Map<String, Object?>>()) {
      final name = (item['name'] as String? ?? '').trim();
      if (name == 'SHA256SUMS.txt') {
        checksumsUrl = item['browser_download_url'] as String?;
      } else if (name == 'SHA256SUMS.txt.minisig') {
        signatureUrl = item['browser_download_url'] as String?;
      }
    }

    final release = UpdateReleaseInfo(
      tagName: tagName,
      version: remoteVersion,
      releaseNotes: (decoded['body'] as String? ?? '').trim(),
      htmlUrl: (decoded['html_url'] as String? ?? '').trim(),
      assetName: (chosenAsset['name'] as String? ?? '').trim(),
      assetDownloadUrl:
          (chosenAsset['browser_download_url'] as String? ?? '').trim(),
      checksumsUrl: checksumsUrl,
      checksumsSignatureUrl: signatureUrl,
    );

    return UpdateCheckResult(
      currentVersion: currentVersion,
      hasUpdate: true,
      release: release,
    );
  }

  void _requireOfficialReleaseUrl(String url, String label) {
    if (!url.startsWith(releaseDownloadPrefix)) {
      throw FormatException(
        'Refusing to download $label from an unofficial URL.',
      );
    }
  }

  Future<String> _fetchSignedChecksums(UpdateReleaseInfo release) async {
    final checksumsUrl = release.checksumsUrl;
    final signatureUrl = release.checksumsSignatureUrl;
    if (checksumsUrl == null ||
        checksumsUrl.isEmpty ||
        signatureUrl == null ||
        signatureUrl.isEmpty) {
      throw const UpdateSignatureException(
        'This release has no signed checksum manifest.',
      );
    }
    _requireOfficialReleaseUrl(checksumsUrl, 'SHA256SUMS.txt');
    _requireOfficialReleaseUrl(signatureUrl, 'SHA256SUMS.txt.minisig');

    final sumResponse = await _client.get(Uri.parse(checksumsUrl));
    if (sumResponse.statusCode != 200) {
      throw HttpException(
        'Failed to fetch SHA256SUMS.txt (HTTP ${sumResponse.statusCode})',
      );
    }
    final sigResponse = await _client.get(Uri.parse(signatureUrl));
    if (sigResponse.statusCode != 200) {
      throw HttpException(
        'Failed to fetch SHA256SUMS.txt.minisig '
        '(HTTP ${sigResponse.statusCode})',
      );
    }

    try {
      await _signatureVerifier(sumResponse.body, sigResponse.body);
    } on UpdateSignatureException {
      rethrow;
    } catch (err) {
      throw UpdateSignatureException(
        'Update signature verification failed: $err',
      );
    }
    return sumResponse.body;
  }

  /// Downloads [release]'s platform asset with streaming progress. Requires a
  /// valid Minisign signature for `SHA256SUMS.txt` before trusting the checksum
  /// list, then verifies the asset's SHA-256 from that signed list.
  Future<UpdateDownloadResult> downloadAndVerify(
    UpdateReleaseInfo release, {
    void Function(double progress)? onProgress,
    void Function(int receivedBytes, int totalBytes)? onBytesProgress,
    bool Function()? isCancelled,
  }) async {
    if (runningInFlatpak) {
      throw UnsupportedError(
        'In-app update downloads are disabled inside Flatpak; use Flathub.',
      );
    }
    _requireOfficialReleaseUrl(release.assetDownloadUrl, release.assetName);
    final signedSums = await _fetchSignedChecksums(release);
    if (isCancelled?.call() == true) {
      throw const UpdateCancelledException();
    }
    final sums = parseSha256Sums(signedSums);
    final expectedSha256 = sums[release.assetName];
    if (expectedSha256 == null) {
      throw FormatException(
        'No SHA-256 entry found for ${release.assetName} in SHA256SUMS.txt',
      );
    }

    final baseDir = _cacheDirProvider != null
        ? await _cacheDirProvider()
        : await getTemporaryDirectory();
    final updateDir = Directory(p.join(baseDir.path, 'locus_updates'));
    if (!await updateDir.exists()) {
      await updateDir.create(recursive: true);
    }
    final targetFile = File(p.join(updateDir.path, release.assetName));

    final request = http.Request('GET', Uri.parse(release.assetDownloadUrl));
    final streamed = await _client.send(request);
    if (streamed.statusCode != 200) {
      throw HttpException(
        'Update download failed (HTTP ${streamed.statusCode})',
      );
    }

    final totalBytes = streamed.contentLength ?? 0;
    var receivedBytes = 0;

    final sink = targetFile.openWrite();
    final digestSink = _DigestCaptureSink();
    final shaInput = sha256.startChunkedConversion(digestSink);

    try {
      await for (final chunk in streamed.stream) {
        if (isCancelled?.call() == true) {
          throw const UpdateCancelledException();
        }
        sink.add(chunk);
        shaInput.add(chunk);
        receivedBytes += chunk.length;
        onBytesProgress?.call(receivedBytes, totalBytes);
        if (totalBytes > 0 && onProgress != null) {
          onProgress((receivedBytes / totalBytes).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      await sink.close();
      shaInput.close();
    } catch (_) {
      await sink.close();
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      rethrow;
    }

    final actualSha = digestSink.digest.toString().toLowerCase();
    if (actualSha != expectedSha256) {
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      throw FormatException(
        'SHA-256 checksum mismatch for ${release.assetName}: '
        'expected $expectedSha256, got $actualSha',
      );
    }

    onProgress?.call(1.0);
    return UpdateDownloadResult(
      file: targetFile,
      sha256Hex: actualSha,
      checksumVerified: true,
      signatureVerified: true,
    );
  }

  /// Hands off a verified downloaded asset to the platform installer.
  Future<UpdateInstallOutcome> installDownloadedUpdate(File file) async {
    if (!await file.exists()) return UpdateInstallOutcome.unsupported;
    if (runningInFlatpak) return UpdateInstallOutcome.unsupported;

    if (Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>(
          'installApk',
          <String, Object?>{'path': file.path},
        );
        return (ok ?? false)
            ? UpdateInstallOutcome.installerOpened
            : UpdateInstallOutcome.unsupported;
      } catch (_) {
        return UpdateInstallOutcome.unsupported;
      }
    }

    if (Platform.isWindows) {
      final lower = file.path.toLowerCase();
      if (lower.endsWith('.exe')) {
        await Process.start(
          file.path,
          const <String>[],
          mode: ProcessStartMode.detached,
        );
        _scheduleExit();
        return UpdateInstallOutcome.restarting;
      }
      if (lower.endsWith('.zip')) {
        await Process.start(
          'explorer.exe',
          <String>['/select,', file.path],
          mode: ProcessStartMode.detached,
        );
        return UpdateInstallOutcome.manualFallback;
      }
      return UpdateInstallOutcome.unsupported;
    }

    if (Platform.isLinux) {
      final lower = file.path.toLowerCase();
      if (lower.endsWith('.appimage')) {
        final appImagePath = LinuxUpdateInstaller.resolveAppImagePath();
        if (appImagePath != null &&
            LinuxUpdateInstaller.canSelfUpdateSync(appImagePath)) {
          try {
            final staged = await LinuxUpdateInstaller.stageAppImage(
              downloadedPath: file.path,
              targetAppImagePath: appImagePath,
            );
            await LinuxUpdateInstaller.spawnSwapAndRelaunch(
              targetAppImagePath: appImagePath,
              stagedAppImagePath: staged.path,
            );
            _scheduleExit();
            return UpdateInstallOutcome.restarting;
          } catch (_) {
            // Fall back to manual install below.
          }
        }
        await LinuxUpdateInstaller.openDownloadFolder(file.path);
        return UpdateInstallOutcome.manualFallback;
      }
      await LinuxUpdateInstaller.openDownloadFolder(file.path);
      return UpdateInstallOutcome.manualFallback;
    }

    return UpdateInstallOutcome.unsupported;
  }

  /// Kept for backwards compatibility with older call sites/tests.
  Future<bool> launchInstaller(File file) async {
    final outcome = await installDownloadedUpdate(file);
    return outcome == UpdateInstallOutcome.restarting ||
        outcome == UpdateInstallOutcome.installerOpened;
  }

  void _scheduleExit() {
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      exitProcess(0);
    });
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

class _DigestCaptureSink implements Sink<Digest> {
  late Digest digest;

  @override
  void add(Digest data) {
    digest = data;
  }

  @override
  void close() {}
}
