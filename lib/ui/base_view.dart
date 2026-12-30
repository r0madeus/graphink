import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/base_model.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/models.dart';
import '../vault/note_editor_ops.dart';
import 'responsive_utils.dart';

/// Obsidian-inspired Bases view rendering vault notes as a live filterable,
/// sortable Table or Property-grouped Kanban board persisted in a `.base` file.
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
  final List<String> _extraKanbanColumns = <String>[];
  String _sortColumn = '__title__';
  bool _sortAscending = true;
  Timer? _saveDebounce;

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
    _loadConfig();
    _folderCtrl = TextEditingController(text: _config.folderFilter);
    _tagCtrl = TextEditingController(text: _config.tagFilter);
    _groupCtrl = TextEditingController(text: _config.groupBy);
  }

  void _loadConfig() {
    final file = _baseFile;
    _config = (file != null && file.existsSync())
        ? BaseConfig.loadFromFile(file)
        : BaseConfig();
  }

  @override
  void didUpdateWidget(covariant BasesWorkspaceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.baseRelativePath != widget.baseRelativePath ||
        oldWidget.controller != widget.controller) {
      _saveDebounce?.cancel();
      _loadConfig();
      _folderCtrl.text = _config.folderFilter;
      _tagCtrl.text = _config.tagFilter;
      _groupCtrl.text = _config.groupBy;
      _extraKanbanColumns.clear();
    }
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _folderCtrl.dispose();
    _tagCtrl.dispose();
    _groupCtrl.dispose();
    super.dispose();
  }

  void _scheduleSave() {
    _saveDebounce?.cancel();
    final file = _baseFile;
    if (file == null) return;
    _saveDebounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        await file.parent.create(recursive: true);
        await file.writeAsString('${_config.toJsonString()}\n');
      } catch (_) {}
    });
  }

  Future<void> _moveCardToColumn(
    NoteDocument note,
    String columnValue,
    String unassignedLabel,
  ) async {
    final propKey = _config.groupBy.trim().isEmpty
        ? 'status'
        : _config.groupBy.trim();
    final clearProp =
        columnValue == unassignedLabel || columnValue == 'Unassigned';
    final root = widget.controller.snapshot.rootPath;
    if (!widget.controller.snapshot.isSample && root.isNotEmpty) {
      final file = File(p.join(root, note.relativePath));
      if (await file.exists()) {
        final raw = await file.readAsString();
        final updated = clearProp
            ? NoteEditorOps.removeFrontmatterProperty(
                rawContent: raw,
                key: propKey,
              )
            : NoteEditorOps.setFrontmatterProperty(
                rawContent: raw,
                key: propKey,
                value: columnValue,
              );
        await file.writeAsString(updated);
        await widget.controller.reloadCurrentVault();
        return;
      }
    }
    // Sample vault fallback: update through controller without opening drawer.
    await widget.controller.openNoteByPath(note.relativePath, openDrawer: false);
    await widget.controller.setSelectedNoteProperty(
      propKey,
      clearProp ? '' : columnValue,
    );
  }

  Future<void> _addKanbanColumn(AppLocalizations l10n) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.basesAddColumn),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          onSubmitted: (v) => Navigator.of(dialogContext).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(ctrl.text),
            child: Text(l10n.confirmLabel),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), ctrl.dispose);
    if (name == null || name.trim().isEmpty || !mounted) return;
    setState(() {
      if (!_extraKanbanColumns.contains(name.trim())) {
        _extraKanbanColumns.add(name.trim());
      }
    });
  }

  Future<void> _createNoteInBase(AppLocalizations l10n) async {
    final ctrl = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.basesNewNote),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          onSubmitted: (v) => Navigator.of(dialogContext).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(ctrl.text),
            child: Text(l10n.confirmLabel),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), ctrl.dispose);
    if (title == null || title.trim().isEmpty || !mounted) return;
    final tag = _config.tagFilter.trim().replaceFirst('#', '');
    final initialBody = tag.isEmpty ? '' : '#$tag\n\n';
    await widget.controller.createNote(
      title: title.trim(),
      folder: _config.folderFilter.trim().isEmpty
          ? null
          : _config.folderFilter.trim(),
      initialBody: initialBody,
      openDrawer: true,
    );
  }

  void _toggleSort(String column) {
    setState(() {
      if (_sortColumn == column) {
        _sortAscending = !_sortAscending;
      } else {
        _sortColumn = column;
        _sortAscending = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final notes = _config.query(widget.controller.snapshot.notes).toList();
        notes.sort((a, b) {
          final va = _sortColumn == '__title__'
              ? a.title.toLowerCase()
              : BaseConfig.propertyValue(a, _sortColumn).toLowerCase();
          final vb = _sortColumn == '__title__'
              ? b.title.toLowerCase()
              : BaseConfig.propertyValue(b, _sortColumn).toLowerCase();
          final cmp = va.compareTo(vb);
          return _sortAscending ? cmp : -cmp;
        });

        return Column(
          children: [
            Container(
              height: AppTokens.topBarHeight,
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
              decoration: BoxDecoration(
                color: AppTokens.surface,
                border: Border(
                  bottom: BorderSide(
                    color: AppTokens.borderSubtle,
                    width: 0.75,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.database,
                            size: AppTokens.iconSm,
                            color: AppTokens.inkMuted,
                          ),
                          const SizedBox(width: AppTokens.space2),
                          Text(
                            _config.name,
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: AppTokens.space3),
                          SizedBox(
                            width: 112,
                            height: 28,
                            child: TextField(
                              controller: _folderCtrl,
                              style: AppTheme.ui(size: AppTokens.textKicker),
                              decoration: const InputDecoration(
                                hintText: 'Folder…',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                              ),
                              onChanged: (v) {
                                setState(() => _config.folderFilter = v);
                                _scheduleSave();
                              },
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 100,
                            height: 28,
                            child: TextField(
                              controller: _tagCtrl,
                              style: AppTheme.ui(size: AppTokens.textKicker),
                              decoration: const InputDecoration(
                                hintText: '#tag…',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                              ),
                              onChanged: (v) {
                                setState(() => _config.tagFilter = v);
                                _scheduleSave();
                              },
                            ),
                          ),
                          if (_config.mode == BaseViewMode.kanban) ...[
                            const SizedBox(width: 6),
                            SizedBox(
                              width: 96,
                              height: 28,
                              child: TextField(
                                controller: _groupCtrl,
                                style: AppTheme.ui(size: AppTokens.textKicker),
                                decoration: const InputDecoration(
                                  hintText: 'Group by…',
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                ),
                                onChanged: (v) {
                                  setState(() => _config.groupBy = v);
                                  _scheduleSave();
                                },
                              ),
                            ),
                            const SizedBox(width: 6),
                            _ModeToggleChip(
                              icon: LucideIcons.plus,
                              label: l10n.basesAddColumn,
                              selected: false,
                              onTap: () => _addKanbanColumn(l10n),
                            ),
                          ],
                          const SizedBox(width: 6),
                          _ModeToggleChip(
                            icon: LucideIcons.filePlus,
                            label: l10n.basesNewNote,
                            selected: false,
                            onTap: () => _createNoteInBase(l10n),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Text(
                    '${notes.length}',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: AppTokens.inkMuted,
                      tabular: true,
                    ),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  _ModeToggleChip(
                    icon: LucideIcons.table2,
                    label: 'Table',
                    selected: _config.mode == BaseViewMode.table,
                    onTap: () {
                      setState(() => _config.mode = BaseViewMode.table);
                      _scheduleSave();
                    },
                  ),
                  const SizedBox(width: AppTokens.space1),
                  _ModeToggleChip(
                    icon: LucideIcons.kanban,
                    label: 'Kanban',
                    selected: _config.mode == BaseViewMode.kanban,
                    onTap: () {
                      setState(() => _config.mode = BaseViewMode.kanban);
                      _scheduleSave();
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: _config.mode == BaseViewMode.table
                  ? _buildTable(notes)
                  : _buildKanban(notes, l10n),
            ),
          ],
        );
      },
    );
  }

  Widget _tableHeaderCell(String label, String sortKey, {int flex = 2}) {
    final active = _sortColumn == sortKey;
    return Expanded(
      flex: flex,
      child: InkWell(
        onTap: () => _toggleSort(sortKey),
        hoverColor: AppTokens.hoverBg,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: active ? FontWeight.w700 : FontWeight.w600,
                    color: active ? AppTokens.inkPrimary : AppTokens.inkMuted,
                  ),
                ),
              ),
              if (active) ...[
                const SizedBox(width: AppTokens.space1),
                Icon(
                  _sortAscending
                      ? LucideIcons.arrowUp
                      : LucideIcons.arrowDown,
                  size: AppTokens.iconXs,
                  color: AppTokens.inkPrimary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTable(List<NoteDocument> notes) {
    if (notes.isEmpty) {
      return Center(
        child: Text(
          'No matching notes.',
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkMuted,
          ),
        ),
      );
    }
    return Column(
      children: [
        Container(
          color: AppTokens.surface,
          child: Row(
            children: [
              _tableHeaderCell('Note', '__title__', flex: 3),
              for (final col in _config.columns) _tableHeaderCell(col, col),
            ],
          ),
        ),
        Divider(height: 1, color: AppTokens.borderSubtle),
        Expanded(
          child: ListView.separated(
            itemCount: notes.length,
            separatorBuilder: (_, _) =>
                Divider(height: 1, color: AppTokens.borderSubtle),
            itemBuilder: (context, index) {
              final note = notes[index];
              return InkWell(
                onTap: () => widget.controller.openNoteByPath(
                  note.relativePath,
                  openDrawer: true,
                ),
                hoverColor: AppTokens.hoverBg,
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Text(
                          note.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            weight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                    for (final col in _config.columns)
                      Expanded(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Text(
                            BaseConfig.propertyValue(note, col),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkSecondary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildKanban(List<NoteDocument> notes, AppLocalizations l10n) {
    final touch = isTouchLayout(context);
    final unassigned = l10n.basesUnassigned;
    final key = _config.groupBy.trim().isEmpty
        ? 'status'
        : _config.groupBy.trim();
    final buckets = <String, List<NoteDocument>>{unassigned: <NoteDocument>[]};
    for (final extra in _extraKanbanColumns) {
      buckets.putIfAbsent(extra, () => <NoteDocument>[]);
    }
    for (final note in notes) {
      final val = BaseConfig.propertyValue(note, key).trim();
      final bucket = val.isEmpty ? unassigned : val;
      buckets.putIfAbsent(bucket, () => <NoteDocument>[]).add(note);
    }
    final columnNames = buckets.keys.toList();
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(AppTokens.space4),
      itemCount: columnNames.length,
      separatorBuilder: (_, _) => const SizedBox(width: AppTokens.space3),
      itemBuilder: (context, idx) {
        final col = columnNames[idx];
        final items = buckets[col]!;
        return DragTarget<NoteDocument>(
          onAcceptWithDetails: (details) =>
              _moveCardToColumn(details.data, col, unassigned),
          builder: (context, hover, _) => Container(
            width: 256,
            padding: const EdgeInsets.all(AppTokens.space3),
            decoration: BoxDecoration(
              color: AppTokens.surface,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              border: Border.all(
                color: hover.isNotEmpty
                    ? AppTokens.accentPrimary
                    : AppTokens.borderSubtle,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space1,
                    vertical: AppTokens.space1 + 2,
                  ),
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
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight: FontWeight.w600,
                          color: AppTokens.inkMuted,
                          tabular: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppTokens.space1),
                Expanded(
                  child: ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppTokens.space2),
                    itemBuilder: (context, i) {
                      final note = items[i];
                      final card = Material(
                        color: AppTokens.elevated,
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                        child: InkWell(
                          onTap: () => widget.controller.openNoteByPath(
                            note.relativePath,
                            openDrawer: true,
                          ),
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusSm,
                          ),
                          hoverColor: AppTokens.hoverBg,
                          child: Container(
                            padding: const EdgeInsets.all(AppTokens.space3),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusSm,
                              ),
                              border: Border.all(color: AppTokens.borderSubtle),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: AppTokens.shadowColor.withValues(
                                    alpha: AppTokens.shadowColor.a * 0.4,
                                  ),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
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
                                  const SizedBox(height: AppTokens.space1),
                                  Text(
                                    note.tags
                                        .take(3)
                                        .map((t) => '#$t')
                                        .join(' '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.ui(
                                      size: AppTokens.textKicker,
                                      color: AppTokens.inkMuted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                      final feedback = Material(
                        color: Colors.transparent,
                        child: SizedBox(width: 232, child: card),
                      );
                      final whenDragging = Opacity(opacity: 0.4, child: card);
                      if (touch) {
                        return LongPressDraggable<NoteDocument>(
                          data: note,
                          feedback: feedback,
                          childWhenDragging: whenDragging,
                          child: card,
                        );
                      }
                      return Draggable<NoteDocument>(
                        data: note,
                        feedback: feedback,
                        childWhenDragging: whenDragging,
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
    final fg = selected ? AppTokens.accentPrimary : AppTokens.inkSecondary;
    return Material(
      color: selected
          ? AppTokens.activeBg
          : AppTokens.elevated.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space2 + 2,
            vertical: AppTokens.space1 + 1,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AppTokens.iconXs, color: fg),
              const SizedBox(width: AppTokens.space1 + 2),
              Text(
                label,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
