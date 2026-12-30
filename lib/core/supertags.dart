import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../vault/models.dart';
import '../vault/note_editor_ops.dart';

/// Lightweight tag-bound YAML schema (Tana/Capacities-style "supertags").
///
/// Definitions live in plain JSON at `.locus/supertags.json`; adding a known
/// tag can pre-create the configured empty frontmatter fields. Built-in
/// defaults cover common Turkish PKM tags and can be overridden per tag.
class SupertagService {
  SupertagService._();

  static const Map<String, List<String>> defaultSchemas =
      <String, List<String>>{
        'kitap': <String>['yazar', 'puan', 'durum'],
        'dava': <String>['esas_no', 'mahkeme', 'durum'],
        'toplanti': <String>['tarih', 'katilimcilar', 'kararlar'],
        'toplantı': <String>['tarih', 'katilimcilar', 'kararlar'],
        'ders': <String>['hoca', 'donem', 'hafta'],
        'makale': <String>['yazar', 'dergi', 'yil'],
        'movie': <String>['yil', 'puan', 'durum'],
        'film': <String>['yil', 'puan', 'durum'],
      };

  static String _storePath(String vaultRoot) =>
      p.join(vaultRoot, '.locus', 'supertags.json');

  static Map<String, List<String>> normalize(Map<String, dynamic> raw) {
    final out = <String, List<String>>{};
    for (final entry in raw.entries) {
      final tag = entry.key
          .trim()
          .replaceFirst(RegExp(r'^#+'), '')
          .toLowerCase();
      if (tag.isEmpty) continue;
      final fields = <String>[];
      final value = entry.value;
      if (value is List) {
        for (final item in value) {
          final field = item.toString().trim();
          if (field.isNotEmpty && !fields.contains(field)) fields.add(field);
        }
      } else if (value is String) {
        for (final part in value.split(',')) {
          final field = part.trim();
          if (field.isNotEmpty && !fields.contains(field)) fields.add(field);
        }
      }
      if (fields.isNotEmpty) out[tag] = fields;
    }
    return out;
  }

  static Map<String, List<String>> parse(String jsonText) {
    try {
      final decoded = jsonDecode(jsonText);
      if (decoded is Map<String, dynamic>) {
        final schemas = decoded['schemas'];
        if (schemas is Map<String, dynamic>) return normalize(schemas);
        return normalize(decoded);
      }
    } catch (_) {}
    return <String, List<String>>{};
  }

  static String encode(Map<String, List<String>> schemas) {
    return const JsonEncoder.withIndent('  ')
        .convert(<String, dynamic>{'version': 1, 'schemas': schemas});
  }

  /// Loads built-in defaults merged with the vault's `.locus/supertags.json`
  /// overrides (vault definitions win for the same tag).
  static Map<String, List<String>> load(String vaultRoot) {
    final merged = <String, List<String>>{
      for (final entry in defaultSchemas.entries)
        entry.key: List<String>.of(entry.value),
    };
    if (vaultRoot.trim().isEmpty) return merged;
    final file = File(_storePath(vaultRoot));
    if (!file.existsSync()) return merged;
    try {
      final stored = parse(file.readAsStringSync());
      for (final entry in stored.entries) {
        merged[entry.key] = List<String>.of(entry.value);
      }
    } catch (_) {}
    return merged;
  }

  static Future<void> save(
    String vaultRoot,
    Map<String, List<String>> schemas,
  ) async {
    if (vaultRoot.trim().isEmpty) return;
    final file = File(_storePath(vaultRoot));
    await file.parent.create(recursive: true);
    await file.writeAsString('${encode(schemas)}\n', flush: true);
  }

  static List<String> fieldsForTags(
    Iterable<String> tags,
    Map<String, List<String>> schemas,
  ) {
    final out = <String>[];
    for (final raw in tags) {
      final tag = raw.trim().replaceFirst(RegExp(r'^#+'), '').toLowerCase();
      final fields = schemas[tag];
      if (fields == null) continue;
      for (final field in fields) {
        if (!out.contains(field)) out.add(field);
      }
    }
    return out;
  }

  static List<String> missingFieldsForNote(
    NoteDocument note,
    Map<String, List<String>> schemas,
  ) {
    final fields = fieldsForTags(note.tags, schemas);
    final existing = note.frontmatter.keys.map((k) => k.toLowerCase()).toSet();
    return fields
        .where((field) => !existing.contains(field.toLowerCase()))
        .toList(growable: false);
  }

  /// Adds each missing field as an empty YAML property without touching the
  /// note body or existing values.
  static String applyMissingFields(String rawContent, Iterable<String> fields) {
    var updated = rawContent;
    for (final field in fields) {
      final clean = field.trim();
      if (clean.isEmpty) continue;
      updated = NoteEditorOps.setFrontmatterProperty(
        rawContent: updated,
        key: clean,
        value: '',
      );
    }
    return updated;
  }
}
