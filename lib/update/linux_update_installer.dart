import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// In-app updater helper for Linux AppImage releases.
///
/// The downloaded AppImage is copied into a sibling staging file next to the
/// running `$APPIMAGE` so the final swap is an atomic rename on the same
/// filesystem. A detached shell helper waits for the current process to exit,
/// swaps the AppImage file (with rollback on failure), clears stale AppImage
/// mount environment variables, and relaunches it.
class LinuxUpdateInstaller {
  const LinuxUpdateInstaller._();

  static const List<int> _elfMagic = <int>[0x7F, 0x45, 0x4C, 0x46];

  /// Resolves the running AppImage path from the `APPIMAGE` environment
  /// variable, following symlinks when possible. Returns `null` when not
  /// running from an AppImage.
  static String? resolveAppImagePath([Map<String, String>? environment]) {
    final env = environment ?? Platform.environment;
    final raw = env['APPIMAGE']?.trim();
    if (raw == null || raw.isEmpty) return null;
    try {
      return File(raw).resolveSymbolicLinksSync();
    } catch (_) {
      return p.normalize(raw);
    }
  }

  /// Whether [appImagePath] points to an existing AppImage inside a writable
  /// directory that can be replaced in place. Returns false for dev/debug
  /// runs, read-only installs, and missing files so the caller can fall back
  /// to manual installation.
  static bool canSelfUpdateSync([String? appImagePath]) {
    try {
      final path = appImagePath ?? resolveAppImagePath();
      if (path == null || path.isEmpty) return false;
      final file = File(path);
      if (!file.existsSync()) return false;
      final parent = p.dirname(path);
      final probe = File(
        p.join(
          parent,
          '.locus-update-probe-${DateTime.now().microsecondsSinceEpoch}',
        ),
      );
      probe.writeAsStringSync('');
      probe.deleteSync();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Validates [downloadedPath] as an ELF executable, copies it to a sibling
  /// staging file next to [targetAppImagePath] on the same filesystem, and
  /// marks it executable. Removes the staged file on failure.
  static Future<File> stageAppImage({
    required String downloadedPath,
    required String targetAppImagePath,
  }) async {
    final source = File(downloadedPath);
    if (!await source.exists()) {
      throw FileSystemException(
        'Downloaded AppImage not found.',
        downloadedPath,
      );
    }
    final raf = await source.open();
    final List<int> header;
    try {
      header = await raf.read(_elfMagic.length);
    } finally {
      await raf.close();
    }
    final isElf =
        header.length == _elfMagic.length &&
        header[0] == _elfMagic[0] &&
        header[1] == _elfMagic[1] &&
        header[2] == _elfMagic[2] &&
        header[3] == _elfMagic[3];
    if (!isElf) {
      throw const FormatException(
        'Downloaded update is not a valid Linux AppImage executable.',
      );
    }

    final parent = p.dirname(targetAppImagePath);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final staged = File(p.join(parent, '.locus-update-$stamp.AppImage'));
    try {
      await source.copy(staged.path);
      final chmod = await Process.run('chmod', <String>['+x', staged.path]);
      if (chmod.exitCode != 0) {
        throw ProcessException(
          'chmod',
          <String>['+x', staged.path],
          chmod.stderr.toString(),
          chmod.exitCode,
        );
      }
      return staged;
    } catch (_) {
      try {
        if (await staged.exists()) await staged.delete();
      } catch (_) {}
      rethrow;
    }
  }

  /// Builds the shell script that swaps `$1` ([targetAppImagePath]) with `$2`
  /// ([stagedAppImagePath]) and optionally relaunches `$1`.
  static String buildSwapScript({
    required bool relaunch,
    int delaySeconds = 1,
  }) {
    final lines = <String>[
      if (delaySeconds > 0) 'sleep $delaySeconds',
      r'old="$1"; new="$2"; backup="${old}.bak.$$"',
      r'if mv "$old" "$backup" && mv "$new" "$old"; then',
      r'  rm -f "$backup"',
      if (relaunch) ...<String>[
        '  unset APPDIR APPIMAGE ARGV0 OWD',
        r'  exec "$old"',
      ] else
        '  exit 0',
      'fi',
      r'if [ -f "$backup" ] && [ ! -f "$old" ]; then mv "$backup" "$old"; fi',
      r'rm -f "$new"',
      'exit 1',
    ];
    return lines.join('\n');
  }

  /// Spawns the detached swap-and-relaunch helper after the current process
  /// exits. [delaySeconds] lets GApplication release its single-instance name.
  static Future<void> spawnSwapAndRelaunch({
    required String targetAppImagePath,
    required String stagedAppImagePath,
    int delaySeconds = 1,
  }) async {
    final script = buildSwapScript(
      relaunch: true,
      delaySeconds: delaySeconds,
    );
    await Process.start(
      '/bin/sh',
      <String>['-c', script, '_', targetAppImagePath, stagedAppImagePath],
      mode: ProcessStartMode.detached,
    );
  }

  /// Runs the swap synchronously without relaunching; used by tests.
  @visibleForTesting
  static Future<ProcessResult> swapForTesting({
    required String targetAppImagePath,
    required String stagedAppImagePath,
  }) {
    return Process.run('/bin/sh', <String>[
      '-c',
      buildSwapScript(relaunch: false, delaySeconds: 0),
      '_',
      targetAppImagePath,
      stagedAppImagePath,
    ]);
  }

  /// Opens the folder containing a downloaded asset for manual installation.
  static Future<void> openDownloadFolder(String filePath) async {
    await Process.start(
      'xdg-open',
      <String>[p.dirname(filePath)],
      mode: ProcessStartMode.detached,
    );
  }
}
