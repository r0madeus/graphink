import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/models.dart';

enum _ExplorerSort { nameAsc, nameDesc, modifiedNew, modifiedOld }

/// Left sidebar file explorer with vault file operations and trash view.
class FileExplorerSidebar extends StatefulWidget {
  const FileExplorerSidebar({
    required this.controller,
    required this.onClose,
    this.onOpenVault,
    this.width = 290,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;
  final VoidCallback? onOpenVault;
  final double width;

  @override
  State<FileExplorerSidebar> createState() => _FileExplorerSidebarState();
}

class _FileExplorerSidebarState extends State<FileExplorerSidebar> {
  final Set<String> _collapsed = <String>{};
  _ExplorerSort _sort = _ExplorerSort.nameAsc;
  bool _autoReveal = true;
  bool _showTrash = false;
  bool _trashLoading = false;

  WorkspaceController get controller => widget.controller;

  Future<void> _reloadTrash() async {
    setState(() => _trashLoading = true);
    await controller.loadTrashEntries();
    if (mounted) setState(() => _trashLoading = false);
  }

  Future<String?> _promptText({
    required String title,
    required String label,
    String initial = '',
    String? hint,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final textController = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(title),
        content: TextField(
          controller: textController,
          autofocus: true,
          decoration: InputDecoration(labelText: label, hintText: hint),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(textController.text),
            child: Text(l10n.confirmLabel),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 500),
      textController.dispose,
    );
    if (result == null || result.trim().isEmpty) return null;
    return result.trim();
  }

  void _showError(Object error) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(
          '${l10n.errorTitle}: $error',
          style: AppTheme.ui(size: AppTokens.textMeta),
        ),
      ),
    );
  }

  Future<void> _newNote(String folder) async {
    final l10n = AppLocalizations.of(context)!;
    final title = await _promptText(
      title: l10n.newNoteDialogTitle,
      label: l10n.nameLabel,
    );
    if (title == null) return;
    try {
      await controller.createNote(title: title, folder: folder);
    } catch (err) {
      _showError(err);
    }
  }

  Future<void> _newFolder() async {
    final l10n = AppLocalizations.of(context)!;
    final name = await _promptText(
      title: l10n.newFolderDialogTitle,
      label: l10n.nameLabel,
      hint: l10n.folderPathHint,
    );
    if (name == null) return;
    try {
      await controller.createFolder(name);
    } catch (err) {
      _showError(err);
    }
  }

  Future<void> _renameNote(NoteDocument note) async {
    final l10n = AppLocalizations.of(context)!;
    final currentName = p.basename(note.relativePath);
    final newName = await _promptText(
      title: l10n.renameDialogTitle,
      label: l10n.nameLabel,
      initial: currentName,
    );
    if (newName == null || newName == currentName) return;
    final fileName = newName.toLowerCase().endsWith('.md')
        ? newName
        : '$newName.md';
    final folder = note.folder;
    final target = folder.isEmpty ? fileName : '$folder/$fileName';
    try {
      await controller.renameEntry(note.relativePath, target);
    } catch (err) {
      _showError(err);
    }
  }

  Future<void> _moveNote(NoteDocument note) async {
    final l10n = AppLocalizations.of(context)!;
    final folder = await _promptText(
      title: l10n.moveDialogTitle,
      label: l10n.nameLabel,
      hint: l10n.folderPathHint,
      initial: note.folder,
    );
    if (folder == null) return;
    final cleanFolder = folder
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'^/+|/+$'), '');
    final fileName = p.basename(note.relativePath);
    final target = cleanFolder.isEmpty ? fileName : '$cleanFolder/$fileName';
    if (target == note.relativePath) return;
    try {
      await controller.renameEntry(note.relativePath, target);
    } catch (err) {
      _showError(err);
    }
  }

  Future<void> _trashNote(NoteDocument note) async {
    try {
      await controller.trashEntry(note.relativePath);
    } catch (err) {
      _showError(err);
    }
  }

  Future<void> _renameFolder(String folder) async {
    final l10n = AppLocalizations.of(context)!;
    final newName = await _promptText(
      title: l10n.renameDialogTitle,
      label: l10n.nameLabel,
      initial: p.basename(folder),
    );
    if (newName == null) return;
    final parent = p.dirname(folder);
    final target = parent == '.' || parent.isEmpty
        ? newName
        : '$parent/$newName';
    if (target == folder) return;
    try {
      await controller.renameEntry(folder, target);
    } catch (err) {
      _showError(err);
    }
  }

  Future<void> _trashFolder(String folder) async {
    try {
      await controller.trashEntry(folder);
    } catch (err) {
      _showError(err);
    }
  }

  Future<void> _duplicateNote(NoteDocument note) async {
    try {
      await controller.duplicateNote(note.relativePath);
    } catch (err) {
      _showError(err);
    }
  }

  Future<void> _copyText(String text) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(
          l10n.copyPathDone,
          style: AppTheme.ui(size: AppTokens.textMeta),
        ),
      ),
    );
  }

  Future<void> _moveNoteToFolder(NoteDocument note, String folder) async {
    final cleanFolder = folder.replaceAll('\\', '/').trim();
    if (cleanFolder == note.folder) return;
    final fileName = p.basename(note.relativePath);
    final target = cleanFolder.isEmpty ? fileName : '$cleanFolder/$fileName';
    try {
      await controller.renameEntry(note.relativePath, target);
    } catch (err) {
      _showError(err);
    }
  }

  void _expandAncestors(String relativePath) {
    final parts = relativePath.split('/');
    if (parts.length <= 1) return;
    var acc = '';
    for (var i = 0; i < parts.length - 1; i++) {
      acc = acc.isEmpty ? parts[i] : '$acc/${parts[i]}';
      _collapsed.remove(acc);
    }
  }

  List<String> _sortedFolders(List<String> folders) {
    final sorted = List<String>.of(folders);
    sorted.sort((a, b) {
      final result = p
          .basename(a)
          .toLowerCase()
          .compareTo(p.basename(b).toLowerCase());
      return _sort == _ExplorerSort.nameDesc ? -result : result;
    });
    return sorted;
  }

  List<NoteDocument> _sortedNotes(List<NoteDocument> notes) {
    final sorted = List<NoteDocument>.of(notes);
    sorted.sort((a, b) {
      switch (_sort) {
        case _ExplorerSort.nameAsc:
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        case _ExplorerSort.nameDesc:
          return b.title.toLowerCase().compareTo(a.title.toLowerCase());
        case _ExplorerSort.modifiedNew:
          return b.modifiedAt.compareTo(a.modifiedAt);
        case _ExplorerSort.modifiedOld:
          return a.modifiedAt.compareTo(b.modifiedAt);
      }
    });
    return sorted;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final notes = controller.snapshot.notes;
    final folderSet = <String>{...controller.vaultFolders};
    for (final note in notes) {
      final parts = note.folder
          .split('/')
          .where((part) => part.isNotEmpty)
          .toList();
      var acc = '';
      for (final part in parts) {
        acc = acc.isEmpty ? part : '$acc/$part';
        folderSet.add(acc);
      }
    }
    final folders = _sortedFolders(folderSet.toList());
    final notesByFolder = <String, List<NoteDocument>>{};
    for (final note in notes) {
      notesByFolder.putIfAbsent(note.folder, () => <NoteDocument>[]).add(note);
    }
    for (final entry in notesByFolder.entries) {
      notesByFolder[entry.key] = _sortedNotes(entry.value);
    }
    final selectedPath = controller.selectedNode?.note?.relativePath;
    if (_autoReveal && selectedPath != null && selectedPath.isNotEmpty) {
      _expandAncestors(selectedPath);
    }

    return Container(
      width: widget.width,
      decoration: const BoxDecoration(
        color: AppTokens.surface,
        border: Border(right: BorderSide(color: AppTokens.border, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.space3,
              AppTokens.space2,
              AppTokens.space1,
              AppTokens.space2,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _showTrash ? l10n.trashTitle : l10n.filesTitle,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: _showTrash ? l10n.filesTitle : l10n.trashTitle,
                  iconSize: 15,
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() => _showTrash = !_showTrash);
                    if (_showTrash) _reloadTrash();
                  },
                  icon: Icon(
                    _showTrash ? LucideIcons.files : LucideIcons.trash2,
                    color: AppTokens.inkMuted,
                  ),
                ),
                IconButton(
                  tooltip: l10n.newNoteDialogTitle,
                  iconSize: 15,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _newNote(''),
                  icon: const Icon(
                    LucideIcons.filePlus,
                    color: AppTokens.inkSecondary,
                  ),
                ),
                IconButton(
                  tooltip: l10n.newFolderCommand,
                  iconSize: 15,
                  visualDensity: VisualDensity.compact,
                  onPressed: _newFolder,
                  icon: const Icon(
                    LucideIcons.folderPlus,
                    color: AppTokens.inkSecondary,
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: l10n.explorerSortTooltip,
                  padding: EdgeInsets.zero,
                  iconSize: 15,
                  icon: const Icon(
                    LucideIcons.slidersHorizontal,
                    color: AppTokens.inkSecondary,
                  ),
                  onSelected: (action) {
                    setState(() {
                      switch (action) {
                        case 'nameAsc':
                          _sort = _ExplorerSort.nameAsc;
                        case 'nameDesc':
                          _sort = _ExplorerSort.nameDesc;
                        case 'modifiedNew':
                          _sort = _ExplorerSort.modifiedNew;
                        case 'modifiedOld':
                          _sort = _ExplorerSort.modifiedOld;
                        case 'expandAll':
                          _collapsed.clear();
                        case 'collapseAll':
                          _collapsed
                            ..clear()
                            ..addAll(folders);
                        case 'autoReveal':
                          _autoReveal = !_autoReveal;
                      }
                    });
                  },
                  itemBuilder: (context) => <PopupMenuEntry<String>>[
                    CheckedPopupMenuItem<String>(
                      value: 'nameAsc',
                      checked: _sort == _ExplorerSort.nameAsc,
                      child: Text(l10n.explorerSortNameAsc),
                    ),
                    CheckedPopupMenuItem<String>(
                      value: 'nameDesc',
                      checked: _sort == _ExplorerSort.nameDesc,
                      child: Text(l10n.explorerSortNameDesc),
                    ),
                    CheckedPopupMenuItem<String>(
                      value: 'modifiedNew',
                      checked: _sort == _ExplorerSort.modifiedNew,
                      child: Text(l10n.explorerSortModifiedNew),
                    ),
                    CheckedPopupMenuItem<String>(
                      value: 'modifiedOld',
                      checked: _sort == _ExplorerSort.modifiedOld,
                      child: Text(l10n.explorerSortModifiedOld),
                    ),
                    const PopupMenuDivider(height: 1),
                    PopupMenuItem<String>(
                      value: 'expandAll',
                      height: 34,
                      child: Text(l10n.explorerExpandAll),
                    ),
                    PopupMenuItem<String>(
                      value: 'collapseAll',
                      height: 34,
                      child: Text(l10n.explorerCollapseAll),
                    ),
                    CheckedPopupMenuItem<String>(
                      value: 'autoReveal',
                      checked: _autoReveal,
                      child: Text(l10n.explorerAutoReveal),
                    ),
                  ],
                ),
                IconButton(
                  tooltip: l10n.close,
                  iconSize: 15,
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onClose,
                  icon: const Icon(LucideIcons.x, color: AppTokens.inkMuted),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppTokens.border),
          Expanded(
            child: _showTrash
                ? _buildTrash(l10n)
                : controller.snapshot.isSample
                ? Padding(
                    padding: const EdgeInsets.all(AppTokens.space3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.explorerNoVault,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                        if (widget.onOpenVault != null) ...[
                          const SizedBox(height: AppTokens.space3),
                          OutlinedButton(
                            onPressed: widget.onOpenVault,
                            child: Text(l10n.openFolder),
                          ),
                        ],
                      ],
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppTokens.space1,
                    ),
                    children: [
                      for (final note
                          in notesByFolder[''] ?? const <NoteDocument>[])
                        _noteRow(note, 0, l10n),
                      for (final folder in folders)
                        ..._folderRows(folder, folders, notesByFolder, l10n),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  List<Widget> _folderRows(
    String folder,
    List<String> allFolders,
    Map<String, List<NoteDocument>> notesByFolder,
    AppLocalizations l10n,
  ) {
    final depth = folder.split('/').length - 1;
    final collapsed = _collapsed.contains(folder);
    final widgets = <Widget>[
      DragTarget<NoteDocument>(
        onWillAcceptWithDetails: (details) => details.data.folder != folder,
        onAcceptWithDetails: (details) =>
            _moveNoteToFolder(details.data, folder),
        builder: (context, candidates, rejected) => Container(
          color: candidates.isNotEmpty
              ? AppTokens.elevated
              : Colors.transparent,
          child: InkWell(
            onTap: () => setState(() {
              if (collapsed) {
                _collapsed.remove(folder);
              } else {
                _collapsed.add(folder);
              }
            }),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppTokens.space2 + depth * 12.0,
                AppTokens.space2,
                AppTokens.space1,
                AppTokens.space2,
              ),
              child: Row(
                children: [
                  Icon(
                    collapsed
                        ? LucideIcons.chevronRight
                        : LucideIcons.chevronDown,
                    size: 13,
                    color: AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space1),
                  Expanded(
                    child: Text(
                      p.basename(folder),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.inkSecondary,
                        weight: FontWeight.w500,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    iconSize: 13,
                    tooltip: l10n.actionsLabel,
                    icon: const Icon(
                      LucideIcons.moreHorizontal,
                      color: AppTokens.inkMuted,
                    ),
                    onSelected: (action) {
                      switch (action) {
                        case 'newNote':
                          _newNote(folder);
                        case 'rename':
                          _renameFolder(folder);
                        case 'trash':
                          _trashFolder(folder);
                      }
                    },
                    itemBuilder: (context) => <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'newNote',
                        height: 34,
                        child: Text(l10n.newNoteDialogTitle),
                      ),
                      PopupMenuItem<String>(
                        value: 'rename',
                        height: 34,
                        child: Text(l10n.renameCommand),
                      ),
                      PopupMenuItem<String>(
                        value: 'trash',
                        height: 34,
                        child: Text(l10n.deleteToTrashCommand),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
    if (collapsed) return widgets;
    for (final note in notesByFolder[folder] ?? const <NoteDocument>[]) {
      widgets.add(_noteRow(note, depth + 1, l10n));
    }
    for (final child in allFolders) {
      if (child.startsWith('$folder/') &&
          !child.substring(folder.length + 1).contains('/')) {
        widgets.addAll(_folderRows(child, allFolders, notesByFolder, l10n));
      }
    }
    return widgets;
  }

  Widget _noteRow(NoteDocument note, int depth, AppLocalizations l10n) {
    final selected = controller.selectedNodeId == note.id;
    final bookmarked = controller.isBookmarked(note.relativePath);
    final row = InkWell(
      onTap: () {
        controller.openNoteByPath(note.relativePath);
      },
      child: Container(
        color: selected ? AppTokens.elevated : Colors.transparent,
        padding: EdgeInsets.fromLTRB(
          AppTokens.space3 + depth * 12.0,
          AppTokens.space1,
          AppTokens.space1,
          AppTokens.space1,
        ),
        child: Row(
          children: [
            Icon(
              bookmarked ? LucideIcons.bookmark : LucideIcons.fileText,
              size: 14,
              color: selected ? AppTokens.inkPrimary : AppTokens.inkMuted,
            ),
            const SizedBox(width: AppTokens.space2),
            Expanded(
              child: Text(
                note.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textBody,
                  color: selected
                      ? AppTokens.inkPrimary
                      : AppTokens.inkSecondary,
                  weight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              iconSize: 13,
              tooltip: l10n.actionsLabel,
              icon: const Icon(
                LucideIcons.moreHorizontal,
                color: AppTokens.inkMuted,
              ),
              onSelected: (action) {
                switch (action) {
                  case 'rename':
                    _renameNote(note);
                  case 'move':
                    _moveNote(note);
                  case 'duplicate':
                    _duplicateNote(note);
                  case 'copyPath':
                    _copyText(note.relativePath);
                  case 'copyUrl':
                    _copyText(
                      'graphink://open?vault=${Uri.encodeQueryComponent(controller.snapshot.rootPath)}&file=${Uri.encodeQueryComponent(note.relativePath)}',
                    );
                  case 'bookmark':
                    controller.toggleBookmark(note.relativePath);
                  case 'trash':
                    _trashNote(note);
                }
              },
              itemBuilder: (context) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'rename',
                  height: 34,
                  child: Text(l10n.renameCommand),
                ),
                PopupMenuItem<String>(
                  value: 'move',
                  height: 34,
                  child: Text(l10n.moveCommand),
                ),
                PopupMenuItem<String>(
                  value: 'duplicate',
                  height: 34,
                  child: Text(l10n.duplicateCommand),
                ),
                PopupMenuItem<String>(
                  value: 'copyPath',
                  height: 34,
                  child: Text(l10n.copyPathCommand),
                ),
                PopupMenuItem<String>(
                  value: 'copyUrl',
                  height: 34,
                  child: Text(l10n.copyGraphinkUrlCommand),
                ),
                PopupMenuItem<String>(
                  value: 'bookmark',
                  height: 34,
                  child: Text(
                    bookmarked
                        ? l10n.toggleBookmarkCommand
                        : l10n.toggleBookmarkCommand,
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'trash',
                  height: 34,
                  child: Text(l10n.deleteToTrashCommand),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return Draggable<NoteDocument>(
      data: note,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: AppTokens.overlay,
            border: Border.all(color: AppTokens.borderStrong, width: 1),
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
          ),
          child: Text(note.title, style: AppTheme.ui(size: AppTokens.textMeta)),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: row),
      child: row,
    );
  }

  Widget _buildTrash(AppLocalizations l10n) {
    if (_trashLoading) {
      return const Center(
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    final entries = controller.trashEntries;
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AppTokens.space3),
        child: Text(
          l10n.trashEmpty,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkMuted,
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _reloadTrash,
      child: ListView(
        children: [
          for (final path in entries)
            InkWell(
              onTap: () async {
                await controller.restoreTrashEntry(path);
                await _reloadTrash();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space3,
                  vertical: AppTokens.space2,
                ),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AppTokens.border, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.fileText,
                      size: 14,
                      color: AppTokens.inkMuted,
                    ),
                    const SizedBox(width: AppTokens.space2),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.basename(path),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ui(size: AppTokens.textMeta),
                          ),
                          Text(
                            path.startsWith('.trash/')
                                ? path.substring('.trash/'.length)
                                : path,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await controller.restoreTrashEntry(path);
                        await _reloadTrash();
                      },
                      child: Text(
                        l10n.restoreCommand,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
