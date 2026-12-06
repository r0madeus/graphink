import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Platform bridge and helpers for mobile vault storage access and Android SAF
/// tree URI resolution.
class MobileVaultStorage {
  const MobileVaultStorage._();

  static const MethodChannel _channel = MethodChannel(
    'com.r0madeus.graphink/storage',
  );

  static const String _primaryStorageRoot = '/storage/emulated/0';
  static const String _appVaultFolderName = 'GraphinkVault';

  /// Ensures the app has storage access to read/write local vault folders.
  ///
  /// Returns `true` immediately on non-Android platforms. On Android, checks
  /// `hasStoragePermission` via the native storage channel and requests
  /// permission if not yet granted.
  static Future<bool> ensureStorageAccess() async {
    if (!Platform.isAndroid) return true;

    try {
      final hasPermission =
          await _channel.invokeMethod<bool>('hasStoragePermission') ?? false;
      if (hasPermission) return true;

      return await _channel.invokeMethod<bool>('requestStoragePermission') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Resolves [rawPath] to a filesystem path.
  ///
  /// If [rawPath] is an Android `content://` tree URI, attempts native
  /// resolution via `resolveTreeUriToPath` on Android and falls back to the
  /// pure-Dart [parseAndroidTreeUri] decoder. Non-`content://` paths are
  /// returned unchanged.
  static Future<String> resolveVaultPath(String rawPath) async {
    if (!rawPath.startsWith('content://')) {
      return rawPath;
    }

    if (Platform.isAndroid) {
      try {
        final resolved = await _channel.invokeMethod<String>(
          'resolveTreeUriToPath',
          <String, Object>{'uri': rawPath},
        );
        if (resolved != null &&
            resolved.isNotEmpty &&
            !resolved.startsWith('content://')) {
          return resolved;
        }
      } on MissingPluginException {
        // Fall through to pure-Dart decoder in headless/test environments.
      } on PlatformException {
        // Fall through to pure-Dart decoder.
      }
    }

    return parseAndroidTreeUri(rawPath);
  }

  /// Pure-Dart decoder for Android SAF external-storage tree URIs.
  ///
  /// Examples:
  /// - `content://com.android.externalstorage.documents/tree/primary%3ADocuments%2FVault`
  ///   -> `/storage/emulated/0/Documents/Vault`
  /// - `content://com.android.externalstorage.documents/tree/home%3AVault`
  ///   -> `/storage/emulated/0/Documents/Vault`
  /// - `content://com.android.externalstorage.documents/tree/1A2B-3C4D%3ANotes`
  ///   -> `/storage/1A2B-3C4D/Notes`
  ///
  /// Non-`content://` paths and unrecognized URIs are returned unchanged.
  static String parseAndroidTreeUri(String uri) {
    if (!uri.startsWith('content://')) {
      return uri;
    }

    final treeMarker = '/tree/';
    final treeIndex = uri.indexOf(treeMarker);
    if (treeIndex == -1) {
      return uri;
    }

    var encodedTreeId = uri.substring(treeIndex + treeMarker.length);

    // Strip any trailing /document/..., query parameters, or fragments.
    final docIndex = encodedTreeId.indexOf('/document/');
    if (docIndex != -1) {
      encodedTreeId = encodedTreeId.substring(0, docIndex);
    }
    final queryIndex = encodedTreeId.indexOf('?');
    if (queryIndex != -1) {
      encodedTreeId = encodedTreeId.substring(0, queryIndex);
    }
    final fragmentIndex = encodedTreeId.indexOf('#');
    if (fragmentIndex != -1) {
      encodedTreeId = encodedTreeId.substring(0, fragmentIndex);
    }

    if (encodedTreeId.isEmpty) {
      return uri;
    }

    String decodedTreeId;
    try {
      decodedTreeId = Uri.decodeComponent(encodedTreeId);
    } catch (_) {
      return uri;
    }

    if (decodedTreeId.startsWith('raw:')) {
      final rawPath = decodedTreeId.substring(4);
      return rawPath.isEmpty ? uri : rawPath;
    }

    final colonIndex = decodedTreeId.indexOf(':');
    if (colonIndex == -1) {
      return uri;
    }

    final volumeId = decodedTreeId.substring(0, colonIndex);
    final relativePath = _trimLeadingAndTrailingSlashes(
      decodedTreeId.substring(colonIndex + 1),
    );

    String basePath;
    if (volumeId.toLowerCase() == 'primary') {
      basePath = _primaryStorageRoot;
    } else if (volumeId.toLowerCase() == 'home') {
      basePath = '$_primaryStorageRoot/Documents';
    } else if (volumeId.isNotEmpty) {
      basePath = '/storage/$volumeId';
    } else {
      return uri;
    }

    return relativePath.isEmpty ? basePath : '$basePath/$relativePath';
  }

  /// Returns the app-private `GraphinkVault` directory inside the platform
  /// application documents directory, creating it if needed.
  static Future<String?> getOrCreateAppVaultDirectory() async {
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final vaultDir = Directory(p.join(docsDir.path, _appVaultFolderName));
      if (!await vaultDir.exists()) {
        await vaultDir.create(recursive: true);
      }
      return vaultDir.path;
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  static String _trimLeadingAndTrailingSlashes(String value) {
    var result = value;
    while (result.startsWith('/')) {
      result = result.substring(1);
    }
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }
}
