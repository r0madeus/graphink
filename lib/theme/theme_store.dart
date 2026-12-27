import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'graphink_palette.dart';

/// Discovers, imports, and deletes custom JSON themes stored inside
/// `<vault>/.graphink/themes/*.json`.
class ThemeStore {
  const ThemeStore();

  Directory _themesDir(String vaultRoot) =>
      Directory(p.join(vaultRoot, '.graphink', 'themes'));

  /// Lists all valid custom JSON themes in [vaultRoot]. Malformed files are
  /// skipped so a broken theme never prevents startup.
  Future<List<GraphinkPalette>> listCustomThemes(String vaultRoot) async {
    if (vaultRoot.trim().isEmpty) return const <GraphinkPalette>[];
    final dir = _themesDir(vaultRoot);
    if (!await dir.exists()) return const <GraphinkPalette>[];
    final out = <GraphinkPalette>[];
    final seen = <String>{
      for (final builtIn in GraphinkPalette.builtIns) builtIn.id,
    };
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      if (!entity.path.toLowerCase().endsWith('.json')) continue;
      try {
        final raw = await entity.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        final fallbackId = p
            .basenameWithoutExtension(entity.path)
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9_-]'), '-');
        final palette = GraphinkPalette.fromJson(
          Map<String, dynamic>.from(decoded),
          fallbackId: fallbackId,
        );
        if (seen.add(palette.id)) {
          out.add(palette);
        }
      } catch (_) {
        // Ignore malformed custom theme files.
      }
    }
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  /// Validates a `.json` theme file at [sourcePath] and installs it into
  /// `<vault>/.graphink/themes/<id>.json`.
  Future<GraphinkPalette> importThemeFile(
    String vaultRoot,
    String sourcePath,
  ) async {
    if (vaultRoot.trim().isEmpty) {
      throw StateError('Cannot import a theme without an open disk vault');
    }
    final file = File(sourcePath);
    if (!await file.exists()) {
      throw FileSystemException('Theme file not found', sourcePath);
    }
    final raw = await file.readAsString();
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('Theme JSON must be an object');
    }
    final fallbackId = p
        .basenameWithoutExtension(sourcePath)
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '-');
    final palette = GraphinkPalette.fromJson(
      Map<String, dynamic>.from(decoded),
      fallbackId: fallbackId,
    );
    if (GraphinkPalette.builtIns.any((b) => b.id == palette.id)) {
      throw FormatException(
        'Theme id "${palette.id}" conflicts with a built-in theme',
      );
    }
    final dir = _themesDir(vaultRoot);
    await dir.create(recursive: true);
    final dest = File(p.join(dir.path, '${palette.id}.json'));
    const encoder = JsonEncoder.withIndent('  ');
    await dest.writeAsString('${encoder.convert(palette.toJson())}\n');
    return palette;
  }

  /// Removes a custom theme file by [themeId].
  Future<bool> deleteCustomTheme(String vaultRoot, String themeId) async {
    if (vaultRoot.trim().isEmpty) return false;
    if (!RegExp(r'^[a-z0-9][a-z0-9_-]*$').hasMatch(themeId)) return false;
    if (GraphinkPalette.builtIns.any((b) => b.id == themeId)) return false;
    final file = File(p.join(_themesDir(vaultRoot).path, '$themeId.json'));
    if (!await file.exists()) return false;
    await file.delete();
    return true;
  }
}
