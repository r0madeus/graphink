import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/base_model.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/models.dart';

/// Obsidian-inspired Bases view rendering vault notes as a live filterable
/// Table or Property-grouped Kanban board persisted in a `.base` file.
class BasesWorkspaceView extends StatefulWidget {
  const BasesWorkspaceView({
    required this.controller,
    this.baseRelativePath = 'Vault.base',
    super.key,
  });

  final WorkspaceController controller;
  final String baseRelativePath;

  @override
  State<BasesWorkspaceView> createState() => _BasesWorkspaceViewState();
}

class _BasesWorkspaceViewState extends State<BasesWorkspaceView> {
  late BaseConfig _config;
  late TextEditingController _folderCtrl;
  late TextEditingController _tagCtrl;
  late TextEditingController _groupCtrl;

  File? get _baseFile {
    if (widget.controller.snapshot.isSample ||
        widget.controller.snapshot.rootPath.isEmpty) {
      return null;
    }
    return File(
      p.join(widget.controller.snapshot.rootPath, widget.baseRelativePath),
    );
  }

  @override
  void initState() {
    super.initState();
    final file = _baseFile;
    _config = (file != null && file.existsSync())
        ? BaseConfig.loadFromFile(file)
        : BaseConfig();
    _folderCtrl = TextEditingController(text: _config.folderFilter);
    _tagCtrl = TextEditingController(text: _config.tagFilter);
    _groupCtrl = TextEditingController(text: _config.groupBy);
  }

  @override
  void dispose() {
    _folderCtrl.dispose();
    _tagCtrl.dispose();
    _groupCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final file = _baseFile;
    if (file != null) _config.saveToFile(file);
  }

  Future<void> _moveCardToColumn(NoteDocument note, String columnValue) async {
    await widget.controller.openNoteByPath(note.relativePath, openDrawer: false);
    await widget.controller.setSelectedNoteProperty(
      _config.groupBy.trim().isEmpty ? 'status' : _config.groupBy.trim(),
      columnValue == 'Unassigned' ? '' : columnValue,
    );
  }

  @override
  Widget build(BuildContext context) {
    final notes = _config.query(widget.controller.snapshot.notes);
    return Column(
      children: [
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
          decoration: BoxDecoration(
            color: AppTokens.surface,
            border: Border(bottom: BorderSide(color: AppTokens.border)),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.database, size: 14, color: AppTokens.inkMuted),
              const SizedBox(width: 6),
              Text(
                _config.name,
                style: AppTheme.ui(size: AppTokens.textMeta, weight: FontWeight.w600),
              ),
              const SizedBox(width: AppTokens.space3),
              SizedBox(
                width: 120,
                height: 28,
                child: TextField(
                  controller: _folderCtrl,
                  style: AppTheme.ui(size: AppTokens.textKicker),
                  decoration: const InputDecoration(
                    hintText: 'Folder…',
                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  ),
                  onChanged: (v) {
                    setState(() => _config.folderFilter = v);
                    _save();
                  },
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 110,
                height: 28,
                child: TextField(
                  controller: _tagCtrl,
                  style: AppTheme.ui(size: AppTokens.textKicker),
                  decoration: const InputDecoration(
                    hintText: '#tag…',
                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  ),
                  onChanged: (v) {
                    setState(() => _config.tagFilter = v);
                    _save();
                  },
                ),
              ),
              if (_config.mode == BaseViewMode.kanban) ...[
                const SizedBox(width: 6),
                SizedBox(
                  width: 100,
                  height: 28,
                  child: TextField(
                    controller: _groupCtrl,
                    style: AppTheme.ui(size: AppTokens.textKicker),
                    decoration: const InputDecoration(
                      hintText: 'Group by…',
                      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    ),
                    onChanged: (v) {
                      setState(() => _config.groupBy = v);
                      _save();
                    },
                  ),
                ),
              ],
              const Spacer(),
              Text(
                '${notes.length}',
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              _ModeToggleChip(
                icon: LucideIcons.table2,
                label: 'Table',
                selected: _config.mode == BaseViewMode.table,
                onTap: () {
                  setState(() => _config.mode = BaseViewMode.table);
                  _save();
                },
              ),
              const SizedBox(width: 4),
              _ModeToggleChip(
                icon: LucideIcons.kanban,
                label: 'Kanban',
                selected: _config.mode == BaseViewMode.kanban,
                onTap: () {
                  setState(() => _config.mode = BaseViewMode.kanban);
                  _save();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: _config.mode == BaseViewMode.table
              ? _buildTable(notes)
              : _buildKanban(notes),
        ),
      ],
    );
  }

  Widget _buildTable(List<NoteDocument> notes) {
    if (notes.isEmpty) {
      return Center(
        child: Text(
          'No matching notes.',
          style: AppTheme.ui(size: AppTokens.textMeta, color: AppTokens.inkMuted),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTokens.space3),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 34,
          dataRowMinHeight: 34,
          dataRowMaxHeight: 40,
          border: TableBorder.all(color: AppTokens.border, width: 1),
          columns: [
            DataColumn(
              label: Text(
                'Note',
                style: AppTheme.ui(size: AppTokens.textKicker, weight: FontWeight.w600),
              ),
            ),
            for (final col in _config.columns)
              DataColumn(
                label: Text(
                  col,
                  style: AppTheme.ui(size: AppTokens.textKicker, weight: FontWeight.w600),
                ),
              ),
          ],
          rows: [
            for (final note in notes)
              DataRow(
                cells: [
                  DataCell(
                    Text(
                      note.title,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: FontWeight.w500,
                      ),
                    ),
                    onTap: () => widget.controller.openNoteByPath(
                      note.relativePath,
                      openDrawer: true,
                    ),
                  ),
                  for (final col in _config.columns)
                    DataCell(
                      Text(
                        BaseConfig.propertyValue(note, col),
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildKanban(List<NoteDocument> notes) {
    final key = _config.groupBy.trim().isEmpty ? 'status' : _config.groupBy.trim();
    final buckets = <String, List<NoteDocument>>{'Unassigned': <NoteDocument>[]};
    for (final note in notes) {
      final val = BaseConfig.propertyValue(note, key).trim();
      final bucket = val.isEmpty ? 'Unassigned' : val;
      buckets.putIfAbsent(bucket, () => <NoteDocument>[]).add(note);
    }
    final columnNames = buckets.keys.toList();
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(AppTokens.space3),
      itemCount: columnNames.length,
      separatorBuilder: (_, _) => const SizedBox(width: AppTokens.space3),
      itemBuilder: (context, idx) {
        final col = columnNames[idx];
        final items = buckets[col]!;
        return DragTarget<NoteDocument>(
          onAcceptWithDetails: (details) => _moveCardToColumn(details.data, col),
          builder: (context, hover, _) => Container(
            width: 240,
            padding: const EdgeInsets.all(AppTokens.space2),
            decoration: BoxDecoration(
              color: AppTokens.surface,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              border: Border.all(
                color: hover.isNotEmpty ? AppTokens.accentPrimary : AppTokens.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          col,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${items.length}',
                        style: AppTheme.mono(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final note = items[i];
                      final card = InkWell(
                        onTap: () => widget.controller.openNoteByPath(
                          note.relativePath,
                          openDrawer: true,
                        ),
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTokens.elevated,
                            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                            border: Border.all(color: AppTokens.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                note.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.ui(
                                  size: AppTokens.textMeta,
                                  weight: FontWeight.w500,
                                ),
                              ),
                              if (note.tags.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  note.tags.take(3).map((t) => '#$t').join(' '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.mono(
                                    size: AppTokens.textKicker,
                                    color: AppTokens.inkMuted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                      return Draggable<NoteDocument>(
                        data: note,
                        feedback: Material(
                          color: Colors.transparent,
                          child: SizedBox(width: 220, child: card),
                        ),
                        childWhenDragging: Opacity(opacity: 0.4, child: card),
                        child: card,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ModeToggleChip extends StatelessWidget {
  const _ModeToggleChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? AppTokens.elevated : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: Border.all(
            color: selected ? AppTokens.borderStrong : AppTokens.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: AppTokens.inkSecondary),
            const SizedBox(width: 4),
            Text(label, style: AppTheme.ui(size: AppTokens.textKicker)),
          ],
        ),
      ),
    );
  }
}
