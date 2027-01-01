import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Reads/writes Locus's own `.locus/*.json` sidecar files inside a
/// vault. These are app state (layout, tabs, module settings), never notes.
class VaultStateStore {
  const VaultStateStore();

  static const String dirName = '.locus';
  static const String legacyDirName = '.graphink';

  /// One-time best-effort migration from the legacy `.graphink` sidecar
  /// directory to `.locus`. Existing `.locus` data is never overwritten.
  static Future<void> migrateLegacyDir(String vaultRoot) async {
    if (vaultRoot.trim().isEmpty) return;
    try {
      final legacy = Directory(p.join(vaultRoot, legacyDirName));
      final current = Directory(p.join(vaultRoot, dirName));
      if (await legacy.exists() && !await current.exists()) {
        await legacy.rename(current.path);
      }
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
    final file = fileFor(vaultRoot, fileName);
    try {
      if (!await file.exists()) return <String, dynamic>{};
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Corrupt sidecar state falls back to defaults without touching notes.
    }
    return <String, dynamic>{};
  }

  Future<String?> loadString(String vaultRoot, String fileName) async {
    if (vaultRoot.trim().isEmpty) return null;
    final file = fileFor(vaultRoot, fileName);
    try {
      if (!await file.exists()) return null;
      return await file.readAsString();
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
    await _writeAtomic(
      fileFor(vaultRoot, fileName),
      '${encoder.convert(data)}\n',
    );
  }

  Future<void> saveString(
    String vaultRoot,
    String fileName,
    String content,
  ) async {
    if (vaultRoot.trim().isEmpty) return;
    await _writeAtomic(fileFor(vaultRoot, fileName), content);
  }

  static final Map<String, Future<void>> _writeChains =
      <String, Future<void>>{};

  Future<void> _writeAtomic(File target, String content) {
    final key = target.absolute.path;
    final previous = _writeChains[key] ?? Future<void>.value();
    final next = previous.then((_) => _writeAtomicNow(target, content));
    _writeChains[key] = next;
    return next.whenComplete(() {
      if (identical(_writeChains[key], next)) {
        _writeChains.remove(key);
      }
    });
  }

  Future<void> _writeAtomicNow(File target, String content) async {
    try {
      await target.parent.create(recursive: true);
      final tmp = File(
        '${target.path}.tmp-${DateTime.now().microsecondsSinceEpoch}',
      );
      await tmp.writeAsString(content);
      if (await target.exists()) {
        await target.delete();
      }
      await tmp.rename(target.path);
    } catch (_) {
      // Ignore write failures in read-only or sandboxed vaults.
    }
  }
}
