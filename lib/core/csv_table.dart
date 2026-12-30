import 'dart:io';

import 'package:path/path.dart' as p;

import 'base_model.dart';

/// Parsed CSV/TSV table used by the read-only `.csv` viewer and `.base`
/// conversion helper.
class CsvTable {
  const CsvTable({required this.rows});

  final List<List<String>> rows;

  bool get isEmpty => rows.isEmpty || rows.every((r) => r.isEmpty);
  List<String> get headers => rows.isEmpty ? const <String>[] : rows.first;
  List<List<String>> get dataRows =>
      rows.length <= 1 ? const <List<String>>[] : rows.sublist(1);

  /// Parses RFC 4180-style CSV with quoted fields, escaped quotes, embedded
  /// newlines and optional `,`/`;`/tab delimiter detection.
  static CsvTable parse(String raw) {
    if (raw.isEmpty) return const CsvTable(rows: <List<String>>[]);
    final delimiter = _detectDelimiter(raw);
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    var i = 0;
    while (i < raw.length) {
      final ch = raw[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < raw.length && raw[i + 1] == '"') {
            field.write('"');
            i += 2;
            continue;
          }
          inQuotes = false;
          i++;
          continue;
        }
        field.write(ch);
        i++;
        continue;
      }
      if (ch == '"' && field.isEmpty) {
        inQuotes = true;
        i++;
        continue;
      }
      if (ch == delimiter) {
        row.add(field.toString());
        field.clear();
        i++;
        continue;
      }
      if (ch == '\r' || ch == '\n') {
        if (ch == '\r' && i + 1 < raw.length && raw[i + 1] == '\n') i++;
        row.add(field.toString());
        field.clear();
        rows.add(row);
        row = <String>[];
        i++;
        continue;
      }
      field.write(ch);
      i++;
    }
    if (field.isNotEmpty || row.isNotEmpty) {
      row.add(field.toString());
      rows.add(row);
    }
    // Drop a trailing completely empty row from a final newline.
    while (rows.isNotEmpty &&
        rows.last.length == 1 &&
        rows.last.first.isEmpty) {
      rows.removeLast();
    }
    final width = rows.fold<int>(
      0,
      (max, r) => r.length > max ? r.length : max,
    );
    for (final r in rows) {
      while (r.length < width) {
        r.add('');
      }
    }
    return CsvTable(rows: rows);
  }

  static String _detectDelimiter(String raw) {
    final firstLine = raw.split(RegExp(r'\r?\n')).first;
    int countOutsideQuotes(String ch) {
      var count = 0;
      var quoted = false;
      for (final rune in firstLine.runes) {
        final c = String.fromCharCode(rune);
        if (c == '"') quoted = !quoted;
        if (!quoted && c == ch) count++;
      }
      return count;
    }

    final comma = countOutsideQuotes(',');
    final semicolon = countOutsideQuotes(';');
    final tab = countOutsideQuotes('\t');
    if (tab > comma && tab >= semicolon) return '\t';
    if (semicolon > comma) return ';';
    return ',';
  }

  /// Sanitizes header names into usable Bases/frontmatter columns.
  List<String> get baseColumns {
    final seen = <String>{};
    final out = <String>[];
    for (var i = 0; i < headers.length; i++) {
      var key = headers[i]
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9_\u00C0-\u024F]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      if (key.isEmpty) key = 'column_${i + 1}';
      var candidate = key;
      var n = 2;
      while (!seen.add(candidate)) {
        candidate = '${key}_$n';
        n++;
      }
      out.add(candidate);
    }
    return out;
  }

  BaseConfig toBaseConfig({String? name, String folderFilter = ''}) {
    return BaseConfig(
      name: name ?? 'CSV Base',
      folderFilter: folderFilter,
      tagFilter: '',
      groupBy: baseColumns.isEmpty ? 'status' : baseColumns.first,
      columns: baseColumns.isEmpty
          ? <String>['status', 'kind', 'tags']
          : baseColumns,
    );
  }

  /// Writes a sibling `.base` file next to the CSV source and returns it.
  File writeSiblingBase(File csvFile, {String folderFilter = ''}) {
    final stem = p.basenameWithoutExtension(csvFile.path);
    final baseFile = File(p.join(csvFile.parent.path, '$stem.base'));
    final config = toBaseConfig(name: stem, folderFilter: folderFilter);
    config.saveToFile(baseFile);
    return baseFile;
  }
}
