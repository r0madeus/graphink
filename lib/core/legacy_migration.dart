import 'dart:io';

import 'package:path/path.dart' as p;

/// Best-effort one-time migrations from legacy Graphink on-disk locations to
/// the renamed Locus locations. Existing user data is moved/copied, never
/// deleted, and failures are ignored so startup is never blocked.
class LegacyMigration {
  const LegacyMigration._();

  static const String legacyAppDirName = 'graphink';
  static const String appDirName = 'locus';
  static const String legacyPackageId = 'com.r0madeus.graphink';
  static const String packageId = 'com.r0madeus.locus';

  /// Moves or merges [legacyPath] into [targetPath] when it exists.
  ///
  /// Returns `true` when at least one entry was migrated. Existing files in
  /// [targetPath] are never overwritten.
  static bool moveDirIfNeededSync(String legacyPath, String targetPath) {
    try {
      final legacy = Directory(legacyPath);
      if (!legacy.existsSync()) return false;
      final target = Directory(targetPath);
      if (p.equals(legacy.path, target.path)) return false;

      if (!target.existsSync()) {
        target.parent.createSync(recursive: true);
        try {
          legacy.renameSync(targetPath);
          return true;
        } on FileSystemException {
          _copyDirSync(legacy, target);
          return true;
        }
      }

      var movedAny = false;
      for (final entity in legacy.listSync(followLinks: false)) {
        final name = p.basename(entity.path);
        final destPath = p.join(target.path, name);
        if (FileSystemEntity.typeSync(destPath, followLinks: false) !=
            FileSystemEntityType.notFound) {
          continue;
        }
        target.createSync(recursive: true);
        try {
          if (entity is Directory) {
            Directory(entity.path).renameSync(destPath);
          } else if (entity is File) {
            entity.renameSync(destPath);
          } else {
            continue;
          }
        } on FileSystemException {
          if (entity is Directory) {
            _copyDirSync(Directory(entity.path), Directory(destPath));
          } else if (entity is File) {
            entity.copySync(destPath);
          }
        }
        movedAny = true;
      }
      return movedAny;
    } catch (_) {
      return false;
    }
  }

  static void _copyDirSync(Directory src, Directory dst) {
    dst.createSync(recursive: true);
    for (final entity in src.listSync(followLinks: false)) {
      final name = p.basename(entity.path);
      final targetPath = p.join(dst.path, name);
      if (entity is Directory) {
        _copyDirSync(entity, Directory(targetPath));
      } else if (entity is File) {
        entity.copySync(targetPath);
      }
    }
  }

  /// Migrates legacy desktop app data, cache and preferences directories to
  /// their Locus names. Safe to call repeatedly; no-op on mobile.
  static void migrateDesktopAppDirs({
    Map<String, String>? environment,
    String? operatingSystem,
  }) {
    try {
      final env = environment ?? Platform.environment;
      final os = operatingSystem ?? Platform.operatingSystem;
      final home = env['HOME'] ?? env['USERPROFILE'];

      if (os == 'windows') {
        final appData = env['APPDATA'];
        if (appData != null && appData.isNotEmpty) {
          moveDirIfNeededSync(
            p.join(appData, legacyAppDirName),
            p.join(appData, appDirName),
          );
        }
        final localAppData = env['LOCALAPPDATA'];
        if (localAppData != null && localAppData.isNotEmpty) {
          moveDirIfNeededSync(
            p.join(localAppData, legacyAppDirName),
            p.join(localAppData, appDirName),
          );
        }
        return;
      }

      if (os == 'macos') {
        if (home == null || home.isEmpty) return;
        moveDirIfNeededSync(
          p.join(home, 'Library', 'Application Support', legacyAppDirName),
          p.join(home, 'Library', 'Application Support', appDirName),
        );
        moveDirIfNeededSync(
          p.join(home, 'Library', 'Caches', legacyAppDirName),
          p.join(home, 'Library', 'Caches', appDirName),
        );
        return;
      }

      // Linux and other POSIX desktops.
      final dataHome = env['XDG_DATA_HOME'] ??
          (home == null || home.isEmpty ? null : p.join(home, '.local', 'share'));
      final cacheHome = env['XDG_CACHE_HOME'] ??
          (home == null || home.isEmpty ? null : p.join(home, '.cache'));
      final configHome = env['XDG_CONFIG_HOME'] ??
          (home == null || home.isEmpty ? null : p.join(home, '.config'));

      if (dataHome != null && dataHome.isNotEmpty) {
        moveDirIfNeededSync(
          p.join(dataHome, legacyPackageId),
          p.join(dataHome, packageId),
        );
        moveDirIfNeededSync(
          p.join(dataHome, packageId, legacyAppDirName),
          p.join(dataHome, packageId, appDirName),
        );
        moveDirIfNeededSync(
          p.join(dataHome, legacyAppDirName),
          p.join(dataHome, appDirName),
        );
      }
      if (cacheHome != null && cacheHome.isNotEmpty) {
        moveDirIfNeededSync(
          p.join(cacheHome, legacyPackageId),
          p.join(cacheHome, packageId),
        );
        moveDirIfNeededSync(
          p.join(cacheHome, packageId, legacyAppDirName),
          p.join(cacheHome, packageId, appDirName),
        );
        moveDirIfNeededSync(
          p.join(cacheHome, legacyAppDirName),
          p.join(cacheHome, appDirName),
        );
      }
      if (configHome != null && configHome.isNotEmpty) {
        moveDirIfNeededSync(
          p.join(configHome, legacyAppDirName),
          p.join(configHome, appDirName),
        );
      }
    } catch (_) {
      // Migration is best-effort; startup continues with fresh paths.
    }
  }
}
