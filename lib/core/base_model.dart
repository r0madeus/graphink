import 'dart:convert';
import 'dart:io';

import '../vault/models.dart';

enum BaseViewMode { table, kanban }

/// Obsidian-inspired `.base` definition: filters notes by folder/tag and renders
/// their YAML frontmatter properties as a live Table or Kanban board.
class BaseConfig {
  BaseConfig({
    this.name = 'Vault Base',
    this.folderFilter = '',
    this.tagFilter = '',
    this.groupBy = 'status',
    this.mode = BaseViewMode.table,
    List<String>? columns,
  }) : columns = columns ?? <String>['status', 'kind', 'tags'];

  String name;
  String folderFilter;
  String tagFilter;
  String groupBy;
  BaseViewMode mode;
  List<String> columns;

  /// Filters and returns matching notes from [allNotes].
  List<NoteDocument> query(List<NoteDocument> allNotes) {
    final cleanFolder = folderFilter.trim().toLowerCase();
    final cleanTag = tagFilter.trim().replaceFirst(RegExp(r'^#'), '').toLowerCase();
    return allNotes.where((note) {
      if (cleanFolder.isNotEmpty) {
        final f = note.folder.toLowerCase();
        if (f != cleanFolder && !f.startsWith('$cleanFolder/')) return false;
      }
      if (cleanTag.isNotEmpty) {
        if (!note.tags.any((t) => t.toLowerCase() == cleanTag)) return false;
      }
      return true;
    }).toList(growable: false);
  }

  /// Extracts a display string for property [key] on [note].
  static String propertyValue(NoteDocument note, String key) {
    if (key == 'folder') return note.folder.isEmpty ? '/' : note.folder;
    if (key == 'tags') return note.tags.map((t) => '#$t').join(' ');
    final raw = note.frontmatter[key];
    if (raw == null) return '';
    if (raw is List) return raw.map((e) => e.toString()).join(', ');
    return raw.toString();
  }

  String toJsonString() => const JsonEncoder.withIndent('  ').convert({
        'name': name,
        'folderFilter': folderFilter,
        'tagFilter': tagFilter,
        'groupBy': groupBy,
        'mode': mode.name,
        'columns': columns,
      });

  factory BaseConfig.fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return BaseConfig();
      return BaseConfig(
        name: decoded['name']?.toString() ?? 'Vault Base',
        folderFilter: decoded['folderFilter']?.toString() ?? '',
        tagFilter: decoded['tagFilter']?.toString() ?? '',
        groupBy: decoded['groupBy']?.toString() ?? 'status',
        mode: decoded['mode'] == 'kanban'
            ? BaseViewMode.kanban
            : BaseViewMode.table,
        columns: (decoded['columns'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            <String>['status', 'kind', 'tags'],
      );
    } catch (_) {
      return BaseConfig();
    }
  }

  static BaseConfig loadFromFile(File file) {
    if (!file.existsSync()) return BaseConfig();
    return BaseConfig.fromJsonString(file.readAsStringSync());
  }

  void saveToFile(File file) {
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('${toJsonString()}\n');
  }
}
