import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'bridge/generated/api/sidecar_api.dart' as sidecar_bridge;
import 'locus_core.dart';

/// Reads/writes Locus's own `.locus/*.json` sidecar files inside a
/// vault. These are app state (layout, tabs, module settings), never notes.
///
/// All file I/O and atomic writes are performed by the Rust core.
class VaultStateStore {
  const VaultStateStore();

  static const String dirName = '.locus';
  static const String legacyDirName = '.graphink';

  /// One-time best-effort migration from the legacy `.graphink` sidecar
  /// directory to `.locus`. Existing `.locus` data is never overwritten.
  static Future<void> migrateLegacyDir(String vaultRoot) async {
    if (vaultRoot.trim().isEmpty) return;
    try {
      if (!LocusCore.isInitialized) {
        await LocusCore.ensureInitialized();
      }
      sidecar_bridge.sidecarMigrateLegacy(vaultRoot: vaultRoot);
    } catch (_) {
      // Keep legacy data untouched if the directory cannot be moved.
    }
  }

  File fileFor(String vaultRoot, String fileName) =>
      File(p.join(vaultRoot, dirName, fileName));

  Future<Map<String, dynamic>> loadMap(
    String vaultRoot,
    String fileName,
  ) async {
    if (vaultRoot.trim().isEmpty) return <String, dynamic>{};
    try {
      final raw = await _read(vaultRoot, fileName);
      if (raw == null || raw.trim().isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Corrupt sidecar state falls back to defaults without touching notes.
    }
    return <String, dynamic>{};
  }

  Future<String?> loadString(String vaultRoot, String fileName) async {
    if (vaultRoot.trim().isEmpty) return null;
    try {
      return await _read(vaultRoot, fileName);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveMap(
    String vaultRoot,
    String fileName,
    Map<String, dynamic> data,
  ) async {
    if (vaultRoot.trim().isEmpty) return;
    const encoder = JsonEncoder.withIndent('  ');
    await saveString(vaultRoot, fileName, '${encoder.convert(data)}\n');
  }

  Future<void> saveString(
    String vaultRoot,
    String fileName,
    String content,
  ) async {
    if (vaultRoot.trim().isEmpty) return;
    final key = '$vaultRoot\u0000$fileName';
    final previous = _writeChains[key] ?? Future<void>.value();
    final next = previous.then((_) async {
      try {
        if (!LocusCore.isInitialized) {
          await LocusCore.ensureInitialized();
        }
        sidecar_bridge.sidecarWrite(
          vaultRoot: vaultRoot,
          fileName: fileName,
          content: content,
        );
      } catch (_) {
        // Ignore write failures in read-only or sandboxed vaults.
      }
    });
    _writeChains[key] = next;
    await next.whenComplete(() {
      if (identical(_writeChains[key], next)) {
        _writeChains.remove(key);
      }
    });
  }

  Future<String?> _read(String vaultRoot, String fileName) async {
    if (!LocusCore.isInitialized) {
      await LocusCore.ensureInitialized();
    }
    return sidecar_bridge.sidecarRead(vaultRoot: vaultRoot, fileName: fileName);
  }

  static final Map<String, Future<void>> _writeChains =
      <String, Future<void>>{};
}
