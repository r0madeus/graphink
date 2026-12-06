import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Lightweight JSON preferences store for Graphink.
///
/// Persists user settings (such as the last opened vault path) to the
/// platform-standard configuration directory. Uses `path_provider` on
/// Android/iOS and falls back gracefully to desktop environment paths.
class VaultPreferences {
  const VaultPreferences({this.fileOverride});

  static const String _appDirName = 'graphink';
  static const String _prefsFileName = 'prefs.json';
  static const String _lastVaultPathKey = 'lastVaultPath';
  static const String _localeKey = 'locale';

  final File? fileOverride;

  /// Resolves the preferences file path synchronously for desktop platforms,
  /// or returns the injected test override when provided.
  File? resolveFile({
    Map<String, String>? environment,
    String? operatingSystem,
  }) {
    if (fileOverride != null) return fileOverride;

    final env = environment ?? Platform.environment;
    final os = operatingSystem ?? Platform.operatingSystem;

    if (os == 'windows') {
      final appData = env['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return File(p.join(appData, _appDirName, _prefsFileName));
      }
      final userProfile = env['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        return File(
          p.join(userProfile, 'AppData', 'Roaming', _appDirName, _prefsFileName),
        );
      }
      return null;
    }

    if (os == 'macos') {
      final home = env['HOME'];
      if (home != null && home.isNotEmpty) {
        return File(
          p.join(
            home,
            'Library',
            'Application Support',
            _appDirName,
            _prefsFileName,
          ),
        );
      }
      return null;
    }

    // Linux and other POSIX environments.
    final xdgConfigHome = env['XDG_CONFIG_HOME'];
    if (xdgConfigHome != null && xdgConfigHome.isNotEmpty) {
      return File(p.join(xdgConfigHome, _appDirName, _prefsFileName));
    }

    final home = env['HOME'];
    if (home != null && home.isNotEmpty) {
      return File(p.join(home, '.config', _appDirName, _prefsFileName));
    }

    return null;
  }

  /// Resolves the preferences file asynchronously, using `path_provider`'s
  /// application support directory on Android/iOS and falling back gracefully
  /// to [resolveFile] on desktop or when platform plugins are unavailable.
  Future<File?> _resolveFileAsync() async {
    if (fileOverride != null) return fileOverride;

    if (Platform.isAndroid || Platform.isIOS) {
      try {
        final supportDir = await getApplicationSupportDirectory();
        return File(p.join(supportDir.path, _prefsFileName));
      } on MissingPluginException {
        // Fall through to desktop/env resolution in headless unit tests.
      } catch (_) {
        // Fall through gracefully if path_provider fails.
      }
    }

    return resolveFile();
  }

  /// Loads the last opened vault path, or returns `null` if unavailable,
  /// unset, or if the backing file is unreadable/corrupt.
  Future<String?> loadLastVaultPath() async {
    final file = await _resolveFileAsync();
    if (file == null) return null;

    try {
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;

      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;

      final value = decoded[_lastVaultPathKey];
      if (value is! String) return null;

      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    } catch (_) {
      return null;
    }
  }

  /// Saves [path] as the last opened vault path, or clears it when [path] is
  /// `null` or blank. Swallows I/O errors gracefully so sandboxes/tests never
  /// crash.
  Future<void> saveLastVaultPath(String? path) async {
    final file = await _resolveFileAsync();
    if (file == null) return;

    try {
      final data = <String, dynamic>{};
      if (await file.exists()) {
        try {
          final existingRaw = await file.readAsString();
          if (existingRaw.trim().isNotEmpty) {
            final decoded = jsonDecode(existingRaw);
            if (decoded is Map<String, dynamic>) {
              data.addAll(decoded);
            }
          }
        } catch (_) {
          // Recover cleanly from corrupt JSON by overwriting with fresh state.
        }
      }

      final normalized = path?.trim();
      if (normalized == null || normalized.isEmpty) {
        data.remove(_lastVaultPathKey);
      } else {
        data[_lastVaultPathKey] = normalized;
      }

      await file.parent.create(recursive: true);
      const encoder = JsonEncoder.withIndent('  ');
      await file.writeAsString('${encoder.convert(data)}\n');
    } catch (_) {
      // Ignore I/O failures in read-only or sandboxed environments.
    }
  }

  /// Loads the saved UI language code (e.g. `'tr'` or `'en'`), or `null` for
  /// system default.
  Future<String?> loadLocaleCode() async {
    final file = await _resolveFileAsync();
    if (file == null) return null;

    try {
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final value = decoded[_localeKey];
      if (value is! String) return null;
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    } catch (_) {
      return null;
    }
  }

  /// Persists the preferred UI language code, or clears it for system default.
  Future<void> saveLocaleCode(String? languageCode) async {
    final file = await _resolveFileAsync();
    if (file == null) return;

    try {
      final data = <String, dynamic>{};
      if (await file.exists()) {
        try {
          final existingRaw = await file.readAsString();
          if (existingRaw.trim().isNotEmpty) {
            final decoded = jsonDecode(existingRaw);
            if (decoded is Map<String, dynamic>) {
              data.addAll(decoded);
            }
          }
        } catch (_) {
          // Recover cleanly from corrupt JSON.
        }
      }

      final normalized = languageCode?.trim();
      if (normalized == null || normalized.isEmpty) {
        data.remove(_localeKey);
      } else {
        data[_localeKey] = normalized;
      }

      await file.parent.create(recursive: true);
      const encoder = JsonEncoder.withIndent('  ');
      await file.writeAsString('${encoder.convert(data)}\n');
    } catch (_) {
      // Ignore I/O failures in read-only or sandboxed environments.
    }
  }
}
