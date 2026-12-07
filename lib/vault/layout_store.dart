import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:path/path.dart' as p;

/// Persists user-arranged spatial node coordinates to `<vault>/.graphink/layout.json`.
///
/// Storing coordinates in a hidden sidecar directory keeps Markdown files 100%
/// clean for Obsidian and avoids noisy git diffs while preserving spatial
/// memory across restarts and synced vaults.
class VaultLayoutStore {
  const VaultLayoutStore();

  static const String dirName = '.graphink';
  static const String fileName = 'layout.json';

  static File layoutFileFor(String vaultRoot) {
    return File(p.join(vaultRoot, dirName, fileName));
  }

  /// Loads pinned node coordinates keyed by canonical node ID.
  Future<Map<String, Offset>> loadPinnedPositions(String vaultRoot) async {
    if (vaultRoot.trim().isEmpty) return const <String, Offset>{};
    final file = layoutFileFor(vaultRoot);
    try {
      if (!await file.exists()) return const <String, Offset>{};
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return const <String, Offset>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const <String, Offset>{};
      final pinned = decoded['pinned'];
      if (pinned is! Map) return const <String, Offset>{};

      final result = <String, Offset>{};
      for (final entry in pinned.entries) {
        final key = entry.key?.toString();
        final value = entry.value;
        if (key == null || key.isEmpty || value is! List || value.length < 2) {
          continue;
        }
        final dx = (value[0] as num?)?.toDouble();
        final dy = (value[1] as num?)?.toDouble();
        if (dx != null && dy != null && dx.isFinite && dy.isFinite) {
          result[key] = Offset(dx, dy);
        }
      }
      return result;
    } catch (_) {
      return const <String, Offset>{};
    }
  }

  /// Saves pinned node coordinates to `<vault>/.graphink/layout.json`.
  Future<void> savePinnedPositions(
    String vaultRoot,
    Map<String, Offset> positions,
  ) async {
    if (vaultRoot.trim().isEmpty) return;
    final file = layoutFileFor(vaultRoot);
    try {
      if (positions.isEmpty) {
        if (await file.exists()) {
          await file.delete();
        }
        return;
      }

      final sortedKeys = positions.keys.toList()..sort();
      final pinnedMap = <String, List<double>>{
        for (final k in sortedKeys)
          k: <double>[
            double.parse(positions[k]!.dx.toStringAsFixed(1)),
            double.parse(positions[k]!.dy.toStringAsFixed(1)),
          ],
      };

      await file.parent.create(recursive: true);
      const encoder = JsonEncoder.withIndent('  ');
      final payload = <String, Object>{
        'version': 1,
        'pinned': pinnedMap,
      };
      await file.writeAsString('${encoder.convert(payload)}\n');
    } catch (_) {
      // Ignore write failures in read-only or sandboxed vaults.
    }
  }
}
