import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/legacy_migration.dart';

/// Lightweight JSON preferences store for Locus.
///
/// Persists user settings (such as the last opened vault path) to the
/// platform-standard configuration directory. Uses `path_provider` on
/// Android/iOS and falls back gracefully to desktop environment paths.
class VaultPreferences {
  const VaultPreferences({this.fileOverride});

  static const String _appDirName = 'locus';
  static const String _prefsFileName = 'prefs.json';
  static const String _lastVaultPathKey = 'lastVaultPath';
  static const String _recentVaultPathsKey = 'recentVaultPaths';
  static const String _excludedFoldersKey = 'excludedFoldersByVault';
  static const String _localeKey = 'locale';
  static const String _themeIdKey = 'themeId';
  static const String _onboardingSeenKey = 'onboardingSeen';
  static const String _insightsDeviceIdKey = 'insightsDeviceId';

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
    LegacyMigration.migrateDesktopAppDirs(
      environment: env,
      operatingSystem: os,
    );

    if (os == 'windows') {
      final appData = env['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return File(p.join(appData, _appDirName, _prefsFileName));
      }
      final userProfile = env['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        return File(
          p.join(
            userProfile,
            'AppData',
            'Roaming',
            _appDirName,
            _prefsFileName,
          ),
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

  Future<Map<String, dynamic>> _readData() async {
    final file = await _resolveFileAsync();
    if (file == null) return <String, dynamic>{};

    try {
      if (!await file.exists()) return <String, dynamic>{};
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Recover cleanly from corrupt JSON.
    }
    return <String, dynamic>{};
  }

  Future<void> _updateData(
    void Function(Map<String, dynamic> data) mutate,
  ) async {
    final file = await _resolveFileAsync();
    if (file == null) return;

    try {
      final data = await _readData();
      mutate(data);
      await file.parent.create(recursive: true);
      const encoder = JsonEncoder.withIndent('  ');
      await file.writeAsString('${encoder.convert(data)}\n');
    } catch (_) {
      // Ignore I/O failures in read-only or sandboxed environments.
    }
  }

  /// Returns a stable anonymous six-character device id for local insights
  /// `.locus/insights/<deviceId>.jsonl` files, creating and persisting it on
  /// first use. Contains no hostname, account or hardware identifier.
  Future<String> loadOrCreateInsightsDeviceId() async {
    final data = await _readData();
    final existing = data[_insightsDeviceIdKey]?.toString().trim() ?? '';
    if (RegExp(r'^[a-z0-9]{6}$').hasMatch(existing)) return existing;
    const alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    final generated = List<String>.generate(
      6,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
    await _updateData((data) {
      data[_insightsDeviceIdKey] = generated;
    });
    return generated;
  }

  /// Loads the last opened vault path, or returns `null` if unavailable,
  /// unset, or if the backing file is unreadable/corrupt.
  Future<bool> loadOnboardingSeen() async {
    final data = await _readData();
    return data[_onboardingSeenKey] == true;
  }

  Future<void> saveOnboardingSeen(bool seen) async {
    await _updateData((data) {
      data[_onboardingSeenKey] = seen;
    });
  }

  Future<String?> loadLastVaultPath() async {
    final data = await _readData();
    final value = data[_lastVaultPathKey];
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Saves [path] as the last opened vault path, or clears it when [path] is
  /// `null` or blank. Also keeps [recentVaultPaths] up to date.
  Future<void> saveLastVaultPath(String? path, {int maxRecent = 5}) async {
    final normalized = path?.trim();
    await _updateData((data) {
      if (normalized == null || normalized.isEmpty) {
        data.remove(_lastVaultPathKey);
      } else {
        data[_lastVaultPathKey] = normalized;
        final existing = <String>[
          if (data[_recentVaultPathsKey] is List)
            for (final item in data[_recentVaultPathsKey] as List)
              if (item is String && item.trim().isNotEmpty) item.trim(),
        ];
        existing.removeWhere((p0) => p0 == normalized);
        existing.insert(0, normalized);
        if (existing.length > maxRecent) {
          existing.removeRange(maxRecent, existing.length);
        }
        data[_recentVaultPathsKey] = existing;
      }
    });
  }

  /// Loads up to 5 recently opened vault paths (most recent first).
  Future<List<String>> loadRecentVaultPaths() async {
    final data = await _readData();
    final raw = data[_recentVaultPathsKey];
    final result = <String>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is String && item.trim().isNotEmpty) {
          final clean = item.trim();
          if (!result.contains(clean)) {
            result.add(clean);
          }
        }
      }
    }
    final last = data[_lastVaultPathKey];
    if (last is String &&
        last.trim().isNotEmpty &&
        !result.contains(last.trim())) {
      result.insert(0, last.trim());
    }
    return result;
  }

  /// Replaces the persisted recent vault path list.
  Future<void> saveRecentVaultPaths(List<String> paths) async {
    final cleaned = <String>[];
    for (final path in paths) {
      final trimmed = path.trim();
      if (trimmed.isNotEmpty && !cleaned.contains(trimmed)) {
        cleaned.add(trimmed);
      }
    }
    await _updateData((data) {
      if (cleaned.isEmpty) {
        data.remove(_recentVaultPathsKey);
      } else {
        data[_recentVaultPathsKey] = cleaned;
      }
    });
  }

  /// Loads user-excluded folder prefixes for [vaultPath].
  Future<Set<String>> loadExcludedFolders(String vaultPath) async {
    if (vaultPath.trim().isEmpty) return const <String>{};
    final data = await _readData();
    final map = data[_excludedFoldersKey];
    if (map is! Map) return const <String>{};
    final raw = map[vaultPath];
    if (raw is! List) return const <String>{};
    return raw
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet();
  }

  /// Persists user-excluded folder prefixes for [vaultPath].
  Future<void> saveExcludedFolders(
    String vaultPath,
    Set<String> folders,
  ) async {
    if (vaultPath.trim().isEmpty) return;
    final sorted =
        folders.map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
          ..sort();
    await _updateData((data) {
      final rawMap = data[_excludedFoldersKey];
      final map = rawMap is Map
          ? Map<String, dynamic>.from(rawMap)
          : <String, dynamic>{};
      if (sorted.isEmpty) {
        map.remove(vaultPath);
      } else {
        map[vaultPath] = sorted;
      }
      if (map.isEmpty) {
        data.remove(_excludedFoldersKey);
      } else {
        data[_excludedFoldersKey] = map;
      }
    });
  }

  /// Loads the saved UI language code (e.g. `'tr'` or `'en'`), or `null` for
  /// system default.
  Future<String?> loadLocaleCode() async {
    final data = await _readData();
    final value = data[_localeKey];
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Persists the preferred UI language code, or clears it for system default.
  Future<void> saveLocaleCode(String? languageCode) async {
    final normalized = languageCode?.trim();
    await _updateData((data) {
      if (normalized == null || normalized.isEmpty) {
        data.remove(_localeKey);
      } else {
        data[_localeKey] = normalized;
      }
    });
  }

  /// Loads the saved theme id (e.g. `'neomodern-dark'`, `'paper-light'`,
  /// `'system'`, or a custom theme id), or `null` if unset.
  Future<String?> loadThemeId() async {
    final data = await _readData();
    final value = data[_themeIdKey];
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Persists the selected theme id.
  Future<void> saveThemeId(String? themeId) async {
    final normalized = themeId?.trim();
    await _updateData((data) {
      if (normalized == null || normalized.isEmpty) {
        data.remove(_themeIdKey);
      } else {
        data[_themeIdKey] = normalized;
      }
    });
  }
}
