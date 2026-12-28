import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// In-app updater helper for Linux tar.gz releases.
///
/// The downloaded archive is extracted into a staging directory next to the
/// running bundle so the final swap is an atomic rename on the same
/// filesystem. A detached shell helper waits for the current process to exit,
/// swaps the bundle directory (with rollback on failure), and relaunches it.
class LinuxUpdateInstaller {
  const LinuxUpdateInstaller._();

  /// Expected executable name inside a Linux release bundle.
  static const String executableName = 'locus';

  /// Resolves the running executable path, following symlinks.
  static String resolveExecutablePath([String? executablePath]) {
    final raw = executablePath ?? Platform.resolvedExecutable;
    try {
      return File(raw).resolveSymbolicLinksSync();
    } catch (_) {
      return p.normalize(raw);
    }
  }

  /// Whether the running copy is a writable release bundle that can replace
  /// itself in place. Returns false for dev/debug builds, read-only installs
  /// and unsupported layouts so the caller can fall back to manual install.
  static bool canSelfUpdateSync([String? executablePath]) {
    try {
      final exe = resolveExecutablePath(executablePath);
      final bundleDir = p.dirname(exe);
      if (!File(p.join(bundleDir, 'lib', 'libapp.so')).existsSync()) {
        return false;
      }
      final parent = p.dirname(bundleDir);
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

  /// Extracts [archivePath] into a new sibling staging directory of the
  /// running bundle and validates the bundle contents. Returns the staging
  /// directory; removes it on failure.
  static Future<Directory> stageArchive({
    required String archivePath,
    required String executablePath,
  }) async {
    final exe = resolveExecutablePath(executablePath);
    final bundleDir = p.dirname(exe);
    final parent = p.dirname(bundleDir);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final staging = Directory(p.join(parent, '.locus-update-$stamp'));
    await staging.create(recursive: false);
    try {
      final tar = await Process.run('tar', <String>[
        '-xzf',
        archivePath,
        '--no-same-owner',
        '-C',
        staging.path,
      ]);
      if (tar.exitCode != 0) {
        throw ProcessException(
          'tar',
          <String>['-xzf', archivePath],
          tar.stderr.toString(),
          tar.exitCode,
        );
      }
      final stagedExe = File(p.join(staging.path, p.basename(exe)));
      if (!await stagedExe.exists()) {
        throw const FormatException(
          'Update archive is missing the Locus executable.',
        );
      }
      if (!await File(p.join(staging.path, 'lib', 'libapp.so')).exists()) {
        throw const FormatException(
          'Update archive is not a complete Locus bundle.',
        );
      }
      final chmod = await Process.run('chmod', <String>['+x', stagedExe.path]);
      if (chmod.exitCode != 0) {
        throw ProcessException(
          'chmod',
          <String>['+x', stagedExe.path],
          chmod.stderr.toString(),
          chmod.exitCode,
        );
      }
      return staging;
    } catch (_) {
      try {
        await staging.delete(recursive: true);
      } catch (_) {}
      rethrow;
    }
  }

  /// Builds the shell script that swaps `$1` ([bundleDir]) with `$2`
  /// ([stagingDir]) and optionally relaunches `$1/$3` (executable name).
  static String buildSwapScript({
    required bool relaunch,
    int delaySeconds = 1,
  }) {
    final lines = <String>[
      if (delaySeconds > 0) 'sleep $delaySeconds',
      r'old="$1"; new="$2"; exe="$3"; backup="${old}.bak.$$"',
      r'if mv "$old" "$backup" && mv "$new" "$old"; then',
      r'  rm -rf "$backup"',
      if (relaunch) r'  exec "$old/$exe"' else '  exit 0',
      'fi',
      r'if [ -d "$backup" ] && [ ! -d "$old" ]; then mv "$backup" "$old"; fi',
      r'rm -rf "$new"',
      'exit 1',
    ];
    return lines.join('\n');
  }

  /// Spawns the detached swap-and-relaunch helper after the current process
  /// exits. [delaySeconds] lets GApplication release its single-instance name.
  static Future<void> spawnSwapAndRelaunch({
    required String executablePath,
    required String stagingDir,
    int delaySeconds = 1,
  }) async {
    final exe = resolveExecutablePath(executablePath);
    final bundleDir = p.dirname(exe);
    final script = buildSwapScript(
      relaunch: true,
      delaySeconds: delaySeconds,
    );
    await Process.start(
      '/bin/sh',
      <String>['-c', script, '_', bundleDir, stagingDir, p.basename(exe)],
      mode: ProcessStartMode.detached,
    );
  }

  /// Runs the swap synchronously without relaunching; used by tests.
  @visibleForTesting
  static Future<ProcessResult> swapForTesting({
    required String bundleDir,
    required String stagingDir,
  }) {
    return Process.run('/bin/sh', <String>[
      '-c',
      buildSwapScript(relaunch: false, delaySeconds: 0),
      '_',
      bundleDir,
      stagingDir,
      executableName,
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
