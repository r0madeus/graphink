import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/models.dart';
import 'workspace/note_hover_preview.dart';

enum _ExplorerSort { nameAsc, nameDesc, modifiedNew, modifiedOld }

/// Left sidebar file explorer with vault file operations and trash view.
class FileExplorerSidebar extends StatefulWidget {
  const FileExplorerSidebar({
    required this.controller,
    required this.onClose,
    this.onOpenVault,
    this.onOpenInNewTab,
    this.onOpenToRight,
    this.width = 290,
    this.embedded = false,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;
  final VoidCallback? onOpenVault;
  final ValueChanged<String>? onOpenInNewTab;
  final ValueChanged<String>? onOpenToRight;
  final double width;
  final bool embedded;

  @override
  State<FileExplorerSidebar> createState() => _FileExplorerSidebarState();
}

class _FileExplorerSidebarState extends State<FileExplorerSidebar> {
  final Set<String> _collapsed = <String>{};
  final Set<String> _selectedPaths = <String>{};
  String? _selectionAnchor;
  String? _focusedKey;
  List<({String key, bool isFolder, NoteDocument? note, String? folder})>
      _visibleItems = const [];
  List<NoteDocument> _orderedNotes = const [];
  _ExplorerSort _sort = _ExplorerSort.nameAsc;
  bool _autoReveal = true;
  bool _showTrash = false;
  bool _trashLoading = false;

  KeyEventResult _handleExplorerKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || _visibleItems.isEmpty || _showTrash) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final idx = _visibleItems.indexWhere((item) => item.key == _focusedKey);
    if (key == LogicalKeyboardKey.arrowDown) {
      final next = (idx + 1).clamp(0, _visibleItems.length - 1);
      setState(() => _focusedKey = _visibleItems[next].key);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      final prev = idx <= 0 ? 0 : idx - 1;
      setState(() => _focusedKey = _visibleItems[prev].key);
      return KeyEventResult.handled;
    }
    if (idx < 0 || idx >= _visibleItems.length) return KeyEventResult.ignored;
    final current = _visibleItems[idx];
    if (key == LogicalKeyboardKey.arrowRight && current.isFolder) {
      if (_collapsed.contains(current.folder)) {
        setState(() => _collapsed.remove(current.folder));
        return KeyEventResult.handled;
      }
    } else if (key == LogicalKeyboardKey.arrowLeft && current.isFolder) {
      if (!_collapsed.contains(current.folder)) {
        setState(() => _collapsed.add(current.folder!));
        return KeyEventResult.handled;
      }
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (current.isFolder) {
        setState(() {
          if (_collapsed.contains(current.folder)) {
            _collapsed.remove(current.folder);
          } else {
            _collapsed.add(current.folder!);
          }
        });
      } else if (current.note != null) {
        _handleNoteTap(current.note!);
      }
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.f2) {
      if (current.isFolder && current.folder != null) {
        _renameFolder(current.folder!);
      } else if (current.note != null) {
        _renameNote(current.note!);
      }
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.delete) {
      if (current.isFolder && current.folder != null) {
        _trashFolder(current.folder!);
      } else if (current.note != null) {
        _trashNote(current.note!);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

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

  Future<bool> _confirmDelete(String name) async {
    if (!controller.confirmDelete) return true;
    final l10n = AppLocalizations.of(context)!;
    final isPermanent = controller.trashBehavior == TrashBehavior.permanent;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.confirmDeleteTitle(name)),
        content: Text(
          isPermanent ? l10n.deletePermanently : l10n.confirmDeleteBody,
          style: AppTheme.ui(size: AppTokens.textMeta),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              isPermanent ? l10n.deletePermanently : l10n.deleteToTrashCommand,
            ),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _trashNote(NoteDocument note) async {
    if (!await _confirmDelete(note.title)) return;
    try {
      await controller.deleteEntry(note.relativePath);
      _selectedPaths.remove(note.relativePath);
    } catch (err) {
      _showError(err);
    }
  }

  Future<void> _openInNewTab(NoteDocument note) async {
    final callback = widget.onOpenInNewTab;
    if (callback != null) {
      callback(note.relativePath);
    } else {
      await controller.openNoteByPath(note.relativePath, openDrawer: true);
    }
  }

  Future<void> _openToRight(NoteDocument note) async {
    final callback = widget.onOpenToRight;
    if (callback != null) {
      callback(note.relativePath);
    } else {
      await controller.openNoteByPath(note.relativePath, openDrawer: true);
    }
  }

  Future<void> _runSystemCommand(List<String> command, String path) async {
    try {
      await Process.run(command.first, [...command.skip(1), path]);
    } catch (err) {
      _showError(err);
    }
  }

  Future<void> _revealInFilesystem(NoteDocument note) async {
    final target = p.dirname(note.absolutePath);
    if (Platform.isWindows) {
      await _runSystemCommand(['explorer'], target);
    } else if (Platform.isMacOS) {
      await _runSystemCommand(['open'], target);
    } else if (Platform.isLinux) {
      await _runSystemCommand(['xdg-open'], target);
    }
  }

  Future<void> _openInDefaultApp(NoteDocument note) async {
    if (note.absolutePath.isEmpty) return;
    if (Platform.isWindows) {
      await _runSystemCommand(['cmd', '/c', 'start', ''], note.absolutePath);
    } else if (Platform.isMacOS) {
      await _runSystemCommand(['open'], note.absolutePath);
    } else if (Platform.isLinux) {
      await _runSystemCommand(['xdg-open'], note.absolutePath);
    }
  }

  void _handleNoteTap(NoteDocument note) {
    final keyboard = HardwareKeyboard.instance;
    final shift = keyboard.isShiftPressed;
    final toggle =
        keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed;
    if (shift && _selectionAnchor != null) {
      final paths = _orderedNotes.map((n) => n.relativePath).toList();
      final a = paths.indexOf(_selectionAnchor!);
      final b = paths.indexOf(note.relativePath);
      if (a != -1 && b != -1) {
        final start = a < b ? a : b;
        final end = a < b ? b : a;
        setState(() {
          _selectedPaths
            ..clear()
            ..addAll(paths.sublist(start, end + 1));
        });
        return;
      }
    }
    if (toggle) {
      setState(() {
        if (_selectedPaths.contains(note.relativePath)) {
          _selectedPaths.remove(note.relativePath);
        } else {
          _selectedPaths.add(note.relativePath);
        }
        _selectionAnchor = note.relativePath;
      });
      return;
    }
    if (_selectedPaths.isNotEmpty) {
      setState(() {
        _selectedPaths.clear();
        _selectionAnchor = null;
      });
    }
    controller.openNoteByPath(note.relativePath);
  }

  Future<void> _trashSelected() async {
    if (_selectedPaths.isEmpty) return;
    final paths = _selectedPaths.toList();
    if (!await _confirmDelete(
      AppLocalizations.of(context)!.selectedCount(paths.length),
    )) {
      return;
    }
    try {
      for (final path in paths) {
        await controller.deleteEntry(path);
      }
      if (mounted) setState(_selectedPaths.clear);
    } catch (err) {
      _showError(err);
    }
  }

  Future<void> _moveSelected() async {
    if (_selectedPaths.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    final folder = await _promptText(
      title: l10n.moveDialogTitle,
      label: l10n.nameLabel,
      hint: l10n.folderPathHint,
    );
    if (folder == null) return;
    final cleanFolder = folder
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'^/+|/+$'), '');
    try {
      for (final path in _selectedPaths.toList()) {
        final fileName = p.basename(path);
        final target = cleanFolder.isEmpty
            ? fileName
            : '$cleanFolder/$fileName';
        if (target != path) {
          await controller.renameEntry(path, target);
        }
      }
      if (mounted) setState(_selectedPaths.clear);
    } catch (err) {
      _showError(err);
    }
  }

  Future<void> _bookmarkSelected() async {
    for (final path in _selectedPaths.toList()) {
      if (!controller.isBookmarked(path)) {
        await controller.toggleBookmark(path);
      }
    }
    if (mounted) setState(_selectedPaths.clear);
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
    if (!await _confirmDelete(p.basename(folder))) return;
    try {
      await controller.deleteEntry(folder);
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
    final ordered = <NoteDocument>[];
    void collect(String folder) {
      for (final note in notesByFolder[folder] ?? const <NoteDocument>[]) {
        ordered.add(note);
      }
      for (final child in folders) {
        final isChild = folder.isEmpty
            ? !child.contains('/')
            : child.startsWith('$folder/') &&
                  !child.substring(folder.length + 1).contains('/');
        if (isChild) collect(child);
      }
    }

    collect('');
    _orderedNotes = ordered;
    final selectedPath = controller.selectedNode?.note?.relativePath;
    if (_autoReveal && selectedPath != null && selectedPath.isNotEmpty) {
      _expandAncestors(selectedPath);
    }

    final topLevelFolders = folders
        .where((folder) => !folder.contains('/'))
        .toList(growable: false);
    final allCollapsed =
        folders.isNotEmpty && folders.every(_collapsed.contains);
    final vaultLabel = controller.snapshot.isSample
        ? l10n.filesTitle
        : p.basename(controller.snapshot.rootPath);

    return Container(
      width: widget.width,
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: widget.embedded
            ? null
            : Border(right: BorderSide(color: AppTokens.border, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Obsidian-style centered compact icon action bar.
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _ExplorerActionIcon(
                  tooltip: l10n.newNoteDialogTitle,
                  icon: LucideIcons.squarePen,
                  onTap: () => _newNote(''),
                ),
                _ExplorerActionIcon(
                  tooltip: l10n.newFolderCommand,
                  icon: LucideIcons.folderPlus,
                  onTap: _newFolder,
                ),
                PopupMenuButton<String>(
                  tooltip: l10n.explorerSortTooltip,
                  padding: EdgeInsets.zero,
                  position: PopupMenuPosition.under,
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
                  ],
                  child: SizedBox(
                    width: 28,
                    height: 26,
                    child: Icon(
                      LucideIcons.arrowUpDown,
                      size: 14,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
                _ExplorerActionIcon(
                  tooltip: l10n.explorerAutoReveal,
                  icon: LucideIcons.crosshair,
                  active: _autoReveal,
                  onTap: () => setState(() => _autoReveal = !_autoReveal),
                ),
                _ExplorerActionIcon(
                  tooltip: allCollapsed
                      ? l10n.explorerExpandAll
                      : l10n.explorerCollapseAll,
                  icon: allCollapsed
                      ? LucideIcons.chevronsUpDown
                      : LucideIcons.chevronsDownUp,
                  onTap: () => setState(() {
                    if (allCollapsed) {
                      _collapsed.clear();
                    } else {
                      _collapsed
                        ..clear()
                        ..addAll(folders);
                    }
                  }),
                ),
                _ExplorerActionIcon(
                  tooltip: _showTrash ? l10n.filesTitle : l10n.trashTitle,
                  icon: _showTrash ? LucideIcons.folderClosed : LucideIcons.trash2,
                  active: _showTrash,
                  onTap: () {
                    setState(() => _showTrash = !_showTrash);
                    if (_showTrash) _reloadTrash();
                  },
                ),
                if (!widget.embedded)
                  _ExplorerActionIcon(
                    tooltip: l10n.close,
                    icon: LucideIcons.x,
                    onTap: widget.onClose,
                  ),
              ],
            ),
          ),
          if (_selectedPaths.isNotEmpty && !_showTrash)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space2,
                vertical: AppTokens.space1,
              ),
              decoration: BoxDecoration(
                color: AppTokens.elevated,
                border: Border(
                  top: BorderSide(color: AppTokens.border, width: 1),
                  bottom: BorderSide(color: AppTokens.border, width: 1),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.selectedCount(_selectedPaths.length),
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkSecondary,
                      ),
                    ),
                  ),
                  Tooltip(
                    message: l10n.toggleBookmarkCommand,
                    child: InkWell(
                      onTap: _bookmarkSelected,
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Icon(
                          LucideIcons.bookmark,
                          size: 13,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space1),
                  Tooltip(
                    message: l10n.moveSelected,
                    child: InkWell(
                      onTap: _moveSelected,
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Icon(
                          LucideIcons.folderOpen,
                          size: 13,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space1),
                  Tooltip(
                    message: l10n.trashSelected,
                    child: InkWell(
                      onTap: _trashSelected,
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Icon(
                          LucideIcons.trash2,
                          size: 13,
                          color: AppTokens.signalRec,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space1),
                  InkWell(
                    onTap: () => setState(_selectedPaths.clear),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Icon(
                        LucideIcons.x,
                        size: 13,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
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
                : Focus(
                    onKeyEvent: _handleExplorerKey,
                    child: Builder(
                      builder: (context) {
                        final visible = <({
                          String key,
                          bool isFolder,
                          NoteDocument? note,
                          String? folder,
                        })>[];
                        final rows = <Widget>[];
                        for (final folder in topLevelFolders) {
                          rows.addAll(
                            _folderRows(
                              folder,
                              folders,
                              notesByFolder,
                              l10n,
                              visible,
                            ),
                          );
                        }
                        for (final note
                            in notesByFolder[''] ?? const <NoteDocument>[]) {
                          visible.add((
                            key: 'n:${note.relativePath}',
                            isFolder: false,
                            note: note,
                            folder: null,
                          ));
                          rows.add(_noteRow(note, 0, l10n));
                        }
                        _visibleItems = visible;
                        return ListView(
                          padding: const EdgeInsets.fromLTRB(
                            0,
                            2,
                            0,
                            AppTokens.space3,
                          ),
                          children: rows,
                        );
                      },
                    ),
                  ),
          ),
          // Obsidian-style bottom vault switcher bar.
          if (widget.onOpenVault != null)
            Container(
              height: 36,
              decoration: BoxDecoration(
                color: AppTokens.surface,
                border: Border(
                  top: BorderSide(color: AppTokens.border, width: 1),
                ),
              ),
              child: InkWell(
                onTap: widget.onOpenVault,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space3,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.folderKanban,
                        size: 14,
                        color: AppTokens.inkMuted,
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Expanded(
                        child: Text(
                          vaultLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            color: AppTokens.inkSecondary,
                            weight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Icon(
                        LucideIcons.chevronsUpDown,
                        size: 13,
                        color: AppTokens.inkMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showFolderMenu(
    BuildContext context,
    Offset globalPosition,
    String folder,
    AppLocalizations l10n,
  ) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        globalPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'newNote',
          height: 32,
          child: Text(l10n.newNoteDialogTitle),
        ),
        PopupMenuItem<String>(
          value: 'search',
          height: 32,
          child: Text(l10n.searchInFolder),
        ),
        PopupMenuItem<String>(
          value: 'rename',
          height: 32,
          child: Text(l10n.renameCommand),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'trash',
          height: 32,
          child: Text(l10n.deleteToTrashCommand),
        ),
      ],
    );
    if (action == null) return;
    switch (action) {
      case 'newNote':
        await _newNote(folder);
      case 'search':
        controller.openSearchOverlay(query: 'path:"$folder"');
      case 'rename':
        await _renameFolder(folder);
      case 'trash':
        await _trashFolder(folder);
    }
  }

  Future<void> _showNoteMenu(
    BuildContext context,
    Offset globalPosition,
    NoteDocument note,
    bool bookmarked,
    AppLocalizations l10n,
  ) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        globalPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'openNewTab',
          height: 32,
          child: Text(l10n.openInNewTab),
        ),
        PopupMenuItem<String>(
          value: 'openToRight',
          height: 32,
          child: Text(l10n.openToRight),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'rename',
          height: 32,
          child: Text(l10n.renameCommand),
        ),
        PopupMenuItem<String>(
          value: 'move',
          height: 32,
          child: Text(l10n.moveCommand),
        ),
        PopupMenuItem<String>(
          value: 'duplicate',
          height: 32,
          child: Text(l10n.duplicateCommand),
        ),
        PopupMenuItem<String>(
          value: 'copyPath',
          height: 32,
          child: Text(l10n.copyPathCommand),
        ),
        PopupMenuItem<String>(
          value: 'copyUrl',
          height: 32,
          child: Text(l10n.copyGraphinkUrlCommand),
        ),
        PopupMenuItem<String>(
          value: 'bookmark',
          height: 32,
          child: Text(l10n.toggleBookmarkCommand),
        ),
        PopupMenuItem<String>(
          value: 'reveal',
          height: 32,
          child: Text(l10n.revealInFilesystem),
        ),
        PopupMenuItem<String>(
          value: 'openDefault',
          height: 32,
          child: Text(l10n.openInDefaultApp),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'trash',
          height: 32,
          child: Text(l10n.deleteToTrashCommand),
        ),
      ],
    );
    if (action == null) return;
    switch (action) {
      case 'openNewTab':
        await _openInNewTab(note);
      case 'openToRight':
        await _openToRight(note);
      case 'reveal':
        await _revealInFilesystem(note);
      case 'openDefault':
        await _openInDefaultApp(note);
      case 'rename':
        await _renameNote(note);
      case 'move':
        await _moveNote(note);
      case 'duplicate':
        await _duplicateNote(note);
      case 'copyPath':
        await _copyText(note.relativePath);
      case 'copyUrl':
        await _copyText(
          'graphink://open?vault=${Uri.encodeQueryComponent(controller.snapshot.rootPath)}&file=${Uri.encodeQueryComponent(note.relativePath)}',
        );
      case 'bookmark':
        await controller.toggleBookmark(note.relativePath);
      case 'trash':
        await _trashNote(note);
    }
  }

  List<Widget> _folderRows(
    String folder,
    List<String> allFolders,
    Map<String, List<NoteDocument>> notesByFolder,
    AppLocalizations l10n,
    List<({String key, bool isFolder, NoteDocument? note, String? folder})>
        visible,
  ) {
    final depth = folder.split('/').length - 1;
    final collapsed = _collapsed.contains(folder);
    final folderKey = 'f:$folder';
    visible.add((key: folderKey, isFolder: true, note: null, folder: folder));
    final widgets = <Widget>[
      DragTarget<NoteDocument>(
        onWillAcceptWithDetails: (details) => details.data.folder != folder,
        onAcceptWithDetails: (details) =>
            _moveNoteToFolder(details.data, folder),
        builder: (context, candidates, rejected) => _ObsidianTreeRow(
          depth: depth,
          isFolder: true,
          selected: _focusedKey == folderKey,
          isDropTarget: candidates.isNotEmpty,
          leading: AnimatedRotation(
            turns: collapsed ? -0.25 : 0.0,
            duration: AppTokens.duration(
              AppTokens.motionMicro,
              reducedMotion: controller.reducedMotion,
            ),
            curve: AppTokens.curveStandard,
            child: Icon(
              LucideIcons.chevronDown,
              size: 12,
              color: AppTokens.inkMuted,
            ),
          ),
          label: p.basename(folder),
          onTap: () => setState(() {
            _focusedKey = folderKey;
            if (collapsed) {
              _collapsed.remove(folder);
            } else {
              _collapsed.add(folder);
            }
          }),
          onContextMenu: (pos) => _showFolderMenu(context, pos, folder, l10n),
          actionsTooltip: l10n.actionsLabel,
        ),
      ),
    ];
    if (collapsed) return widgets;
    // Obsidian order inside folder: child folders first, then notes.
    for (final child in allFolders) {
      if (child.startsWith('$folder/') &&
          !child.substring(folder.length + 1).contains('/')) {
        widgets.addAll(
          _folderRows(child, allFolders, notesByFolder, l10n, visible),
        );
      }
    }
    for (final note in notesByFolder[folder] ?? const <NoteDocument>[]) {
      visible.add((
        key: 'n:${note.relativePath}',
        isFolder: false,
        note: note,
        folder: null,
      ));
      widgets.add(_noteRow(note, depth + 1, l10n));
    }
    return widgets;
  }

  Widget _noteRow(NoteDocument note, int depth, AppLocalizations l10n) {
    final selected =
        controller.selectedNodeId == note.id ||
        _focusedKey == 'n:${note.relativePath}';
    final multiSelected = _selectedPaths.contains(note.relativePath);
    final bookmarked = controller.isBookmarked(note.relativePath);
    final row = _ObsidianTreeRow(
      depth: depth,
      isFolder: false,
      selected: selected,
      multiSelected: multiSelected,
      leading: multiSelected
          ? Icon(LucideIcons.check, size: 12, color: AppTokens.inkPrimary)
          : bookmarked
          ? Icon(LucideIcons.bookmark, size: 11, color: AppTokens.inkMuted)
          : null,
      label: note.title,
      onTap: () => _handleNoteTap(note),
      onContextMenu: (pos) =>
          _showNoteMenu(context, pos, note, bookmarked, l10n),
      actionsTooltip: l10n.actionsLabel,
    );
    return Draggable<NoteDocument>(
      data: note,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: AppTokens.overlay,
            border: Border.all(color: AppTokens.borderStrong, width: 1),
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          child: Text(note.title, style: AppTheme.ui(size: AppTokens.textMeta)),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: row),
      child: NoteHoverPreview(
        controller: controller,
        notePath: note.relativePath,
        child: row,
      ),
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
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AppTokens.border, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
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

class _ExplorerActionIcon extends StatefulWidget {
  const _ExplorerActionIcon({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  State<_ExplorerActionIcon> createState() => _ExplorerActionIconState();
}

class _ExplorerActionIconState extends State<_ExplorerActionIcon> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: AppTokens.motionMicro,
            width: 28,
            height: 26,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: widget.active
                  ? AppTokens.elevated
                  : _hovered
                  ? AppTokens.elevated.withValues(alpha: 0.65)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: Icon(
              widget.icon,
              size: 14,
              color: (widget.active || _hovered)
                  ? AppTokens.inkPrimary
                  : AppTokens.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Obsidian-style compact 28px file/folder tree row with vertical indent guides,
/// rounded pill selection/hover, right-click menu and hover-only actions button.
class _ObsidianTreeRow extends StatefulWidget {
  const _ObsidianTreeRow({
    required this.depth,
    required this.isFolder,
    required this.label,
    required this.onTap,
    required this.onContextMenu,
    required this.actionsTooltip,
    this.leading,
    this.selected = false,
    this.multiSelected = false,
    this.isDropTarget = false,
  });

  final int depth;
  final bool isFolder;
  final Widget? leading;
  final String label;
  final VoidCallback onTap;
  final ValueChanged<Offset> onContextMenu;
  final String actionsTooltip;
  final bool selected;
  final bool multiSelected;
  final bool isDropTarget;

  @override
  State<_ObsidianTreeRow> createState() => _ObsidianTreeRowState();
}

class _ObsidianTreeRowState extends State<_ObsidianTreeRow> {
  bool _hovered = false;

  static const double _indentStep = 16.0;
  static const double _baseLeft = 10.0;

  @override
  Widget build(BuildContext context) {
    final bgColor = widget.isDropTarget
        ? AppTokens.borderStrong.withValues(alpha: 0.5)
        : widget.multiSelected
        ? AppTokens.borderStrong.withValues(alpha: 0.45)
        : widget.selected
        ? AppTokens.elevated
        : _hovered
        ? AppTokens.elevated.withValues(alpha: 0.55)
        : Colors.transparent;

    final textColor = widget.selected || widget.multiSelected || _hovered
        ? AppTokens.inkPrimary
        : AppTokens.inkSecondary;

    // Align note text cleanly with folder labels: folders have a 16px chevron
    // slot; notes reserve the same slot only when they show a leading icon or
    // sit at root/inside a folder so hierarchy lines stay crisp.
    final leftPad =
        _baseLeft + widget.depth * _indentStep + (widget.isFolder ? 0.0 : 16.0);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTapDown: (details) =>
            widget.onContextMenu(details.globalPosition),
        child: CustomPaint(
          painter: widget.depth > 0
              ? _TreeGuidesPainter(
                  depth: widget.depth,
                  baseLeft: _baseLeft + 6.0,
                  indentStep: _indentStep,
                  color: AppTokens.border.withValues(alpha: 0.85),
                )
              : null,
          child: Container(
            height: 28,
            margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            padding: EdgeInsets.only(left: leftPad - 6, right: 4),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: Row(
              children: [
                if (widget.isFolder)
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: Center(child: widget.leading),
                  )
                else if (widget.leading != null) ...[
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: Center(child: widget.leading),
                  ),
                  const SizedBox(width: 4),
                ],
                if (widget.isFolder) const SizedBox(width: 3),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: 13,
                      color: textColor,
                      weight: widget.isFolder || widget.selected
                          ? FontWeight.w500
                          : FontWeight.w400,
                      height: 1.2,
                    ),
                  ),
                ),
                if (_hovered)
                  Tooltip(
                    message: widget.actionsTooltip,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (details) =>
                          widget.onContextMenu(details.globalPosition),
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: Icon(
                          LucideIcons.moreHorizontal,
                          size: 13,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TreeGuidesPainter extends CustomPainter {
  const _TreeGuidesPainter({
    required this.depth,
    required this.baseLeft,
    required this.indentStep,
    required this.color,
  });

  final int depth;
  final double baseLeft;
  final double indentStep;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var i = 0; i < depth; i++) {
      final x = baseLeft + i * indentStep + 0.5;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TreeGuidesPainter oldDelegate) =>
      oldDelegate.depth != depth ||
      oldDelegate.color != color ||
      oldDelegate.baseLeft != baseLeft ||
      oldDelegate.indentStep != indentStep;
}
