import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/vault_attachment_health.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/models.dart';
import 'workspace/note_hover_preview.dart';
import 'responsive_utils.dart';
import 'vault_switcher.dart';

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
  final FocusNode _treeFocusNode = FocusNode(debugLabel: 'file-explorer');
  final ScrollController _treeScrollController = ScrollController();
  final Set<String> _expanded = <String>{};
  final Set<String> _selectedPaths = <String>{};
  String? _selectionAnchor;
  String? _focusedKey;
  String? _lastAutoRevealedPath;
  bool _initializedReveal = false;
  List<
    ({String key, bool isFolder, int depth, NoteDocument? note, String? folder})
  >
  _visibleItems = const [];
  List<NoteDocument> _orderedNotes = const [];
  _ExplorerSort _sort = _ExplorerSort.nameAsc;
  bool _autoReveal = true;
  bool _showTrash = false;
  bool _trashLoading = false;
  final Set<String> _expandedSmart = <String>{};
  final Map<String, List<({String path, String title})>> _smartResults = {};
  final Set<String> _smartLoading = <String>{};

  @override
  void dispose() {
    _treeFocusNode.dispose();
    _treeScrollController.dispose();
    super.dispose();
  }

  void _scrollToIndex(int index) {
    if (!_treeScrollController.hasClients) return;
    final rowExtent = isTouchLayout(context) ? 46.0 : 32.0;
    final viewport = _treeScrollController.position.viewportDimension;
    final currentOffset = _treeScrollController.offset;
    final itemTop = index * rowExtent;
    final itemBottom = itemTop + rowExtent;
    if (itemTop < currentOffset) {
      _treeScrollController.jumpTo(
        itemTop.clamp(0.0, _treeScrollController.position.maxScrollExtent),
      );
    } else if (itemBottom > currentOffset + viewport) {
      _treeScrollController.jumpTo(
        (itemBottom - viewport).clamp(
          0.0,
          _treeScrollController.position.maxScrollExtent,
        ),
      );
    }
  }

  KeyEventResult _handleExplorerKey(FocusNode node, KeyEvent event) {
    if ((event is! KeyDownEvent && event is! KeyRepeatEvent) ||
        _visibleItems.isEmpty ||
        _showTrash) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final idx = _visibleItems.indexWhere((item) => item.key == _focusedKey);
    if (key == LogicalKeyboardKey.arrowDown) {
      final next = (idx + 1).clamp(0, _visibleItems.length - 1);
      setState(() => _focusedKey = _visibleItems[next].key);
      _scrollToIndex(next);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      final prev = idx <= 0 ? 0 : idx - 1;
      setState(() => _focusedKey = _visibleItems[prev].key);
      _scrollToIndex(prev);
      return KeyEventResult.handled;
    }
    if (idx < 0 || idx >= _visibleItems.length) return KeyEventResult.ignored;
    final current = _visibleItems[idx];
    if (key == LogicalKeyboardKey.arrowRight && current.isFolder) {
      if (!_expanded.contains(current.folder)) {
        setState(() => _expanded.add(current.folder!));
        return KeyEventResult.handled;
      }
    } else if (key == LogicalKeyboardKey.arrowLeft && current.isFolder) {
      if (_expanded.contains(current.folder)) {
        setState(() => _expanded.remove(current.folder));
        return KeyEventResult.handled;
      }
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (current.isFolder) {
        setState(() {
          if (_expanded.contains(current.folder)) {
            _expanded.remove(current.folder);
          } else {
            _expanded.add(current.folder!);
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
    bool allowEmpty = false,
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
    if (result == null) return null;
    final trimmed = result.trim();
    if (!allowEmpty && trimmed.isEmpty) return null;
    return trimmed;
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
      allowEmpty: true,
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
            style: AppTheme.destructiveButtonStyle(),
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
    final l10n = AppLocalizations.of(context)!;
    final attachments = controller.snapshot.isSample
        ? const <String>[]
        : VaultAttachmentHealth.attachmentsOnlyUsedByNote(
            note: note,
            notes: controller.snapshot.notes,
          );
    var includeAttachments =
        attachments.isNotEmpty &&
        controller.trashBehavior != TrashBehavior.permanent;
    if (controller.confirmDelete) {
      final isPermanent = controller.trashBehavior == TrashBehavior.permanent;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            backgroundColor: AppTokens.overlay,
            title: Text(l10n.confirmDeleteTitle(note.title)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isPermanent ? l10n.deletePermanently : l10n.confirmDeleteBody,
                  style: AppTheme.ui(size: AppTokens.textMeta),
                ),
                if (attachments.isNotEmpty) ...[
                  const SizedBox(height: AppTokens.space2),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: includeAttachments,
                    onChanged: (value) => setDialogState(
                      () => includeAttachments = value ?? false,
                    ),
                    title: Text(
                      l10n.deleteNoteAttachmentsOption(attachments.length),
                      style: AppTheme.ui(size: AppTokens.textMeta),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                style: AppTheme.destructiveButtonStyle(),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(
                  isPermanent
                      ? l10n.deletePermanently
                      : l10n.deleteToTrashCommand,
                ),
              ),
            ],
          ),
        ),
      );
      if (confirmed != true) return;
    } else {
      includeAttachments = false;
    }
    try {
      await controller.deleteNoteEntry(
        note.relativePath,
        includeLinkedAttachments: includeAttachments,
      );
      if (mounted) {
        setState(() {
          _selectedPaths.remove(note.relativePath);
        });
      }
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
    final noteKey = 'n:${note.relativePath}';
    if (!isTouchLayout(context)) {
      _treeFocusNode.requestFocus();
    }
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
          _focusedKey = noteKey;
          _selectedPaths
            ..clear()
            ..addAll(paths.sublist(start, end + 1));
        });
        return;
      }
    }
    if (toggle) {
      setState(() {
        _focusedKey = noteKey;
        if (_selectedPaths.contains(note.relativePath)) {
          _selectedPaths.remove(note.relativePath);
        } else {
          _selectedPaths.add(note.relativePath);
        }
        _selectionAnchor = note.relativePath;
      });
      return;
    }
    setState(() {
      _focusedKey = noteKey;
      _selectedPaths.clear();
      _selectionAnchor = null;
    });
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
      allowEmpty: true,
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
      if (mounted) {
        setState(() {
          final updated = <String>{};
          for (final entry in _expanded) {
            if (entry == folder) {
              updated.add(target);
            } else if (entry.startsWith('$folder/')) {
              updated.add('$target${entry.substring(folder.length)}');
            } else {
              updated.add(entry);
            }
          }
          _expanded
            ..clear()
            ..addAll(updated);
        });
      }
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
      _expanded.add(acc);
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
    final childFoldersMap = <String, List<String>>{};
    for (final folder in folders) {
      final slash = folder.lastIndexOf('/');
      final parent = slash == -1 ? '' : folder.substring(0, slash);
      (childFoldersMap[parent] ??= <String>[]).add(folder);
    }
    final ordered = <NoteDocument>[];
    void collect(String folder) {
      for (final note in notesByFolder[folder] ?? const <NoteDocument>[]) {
        ordered.add(note);
      }
      for (final child in childFoldersMap[folder] ?? const <String>[]) {
        collect(child);
      }
    }

    collect('');
    _orderedNotes = ordered;
    final selectedPath = controller.selectedNode?.note?.relativePath;
    if (!_initializedReveal) {
      _initializedReveal = true;
      _lastAutoRevealedPath = selectedPath;
      if (_autoReveal && selectedPath != null && selectedPath.isNotEmpty) {
        _expandAncestors(selectedPath);
      }
    } else if (_autoReveal &&
        selectedPath != null &&
        selectedPath.isNotEmpty &&
        selectedPath != _lastAutoRevealedPath) {
      _lastAutoRevealedPath = selectedPath;
      _expandAncestors(selectedPath);
    }

    final topLevelFolders = folders
        .where((folder) => !folder.contains('/'))
        .toList(growable: false);
    final allCollapsed =
        folders.isNotEmpty && folders.every((f) => !_expanded.contains(f));
    final vaultLabel = controller.snapshot.isSample
        ? l10n.filesTitle
        : p.basename(controller.snapshot.rootPath);
    final isTouch = isTouchLayout(context);

    return Container(
      width: widget.width,
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: widget.embedded
            ? null
            : Border(
                right: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Obsidian-style centered compact icon action bar.
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space2,
              vertical: AppTokens.space1 + 2,
            ),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
              ),
            ),
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: box.maxWidth),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _ExplorerActionIcon(
                        tooltip: l10n.newNoteDialogTitle,
                        icon: LucideIcons.squarePen,
                        isTouch: isTouch,
                        onTap: () => _newNote(''),
                      ),
                      _ExplorerActionIcon(
                        tooltip: l10n.newFolderCommand,
                        icon: LucideIcons.folderPlus,
                        isTouch: isTouch,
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
                            child: Text(
                              l10n.explorerSortNameAsc,
                              style: AppTheme.ui(size: AppTokens.textMeta),
                            ),
                          ),
                          CheckedPopupMenuItem<String>(
                            value: 'nameDesc',
                            checked: _sort == _ExplorerSort.nameDesc,
                            child: Text(
                              l10n.explorerSortNameDesc,
                              style: AppTheme.ui(size: AppTokens.textMeta),
                            ),
                          ),
                          CheckedPopupMenuItem<String>(
                            value: 'modifiedNew',
                            checked: _sort == _ExplorerSort.modifiedNew,
                            child: Text(
                              l10n.explorerSortModifiedNew,
                              style: AppTheme.ui(size: AppTokens.textMeta),
                            ),
                          ),
                          CheckedPopupMenuItem<String>(
                            value: 'modifiedOld',
                            checked: _sort == _ExplorerSort.modifiedOld,
                            child: Text(
                              l10n.explorerSortModifiedOld,
                              style: AppTheme.ui(size: AppTokens.textMeta),
                            ),
                          ),
                        ],
                        child: Container(
                          width: isTouch ? 44 : 30,
                          height: isTouch ? 44 : 30,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusSm,
                            ),
                          ),
                          child: Icon(
                            LucideIcons.arrowUpDown,
                            size: AppTokens.iconSm,
                            color: AppTokens.inkSecondary,
                          ),
                        ),
                      ),
                      _ExplorerActionIcon(
                        tooltip: l10n.explorerAutoReveal,
                        icon: LucideIcons.crosshair,
                        isTouch: isTouch,
                        onTap: () {
                          final selected =
                              controller.selectedNode?.note?.relativePath;
                          if (selected == null || selected.isEmpty) return;
                          setState(() {
                            _lastAutoRevealedPath = selected;
                            _expandAncestors(selected);
                          });
                        },
                      ),
                      _ExplorerActionIcon(
                        tooltip: allCollapsed
                            ? l10n.explorerExpandAll
                            : l10n.explorerCollapseAll,
                        icon: allCollapsed
                            ? LucideIcons.chevronsUpDown
                            : LucideIcons.chevronsDownUp,
                        isTouch: isTouch,
                        onTap: () => setState(() {
                          if (allCollapsed) {
                            _expanded
                              ..clear()
                              ..addAll(folders);
                          } else {
                            _expanded.clear();
                          }
                        }),
                      ),
                      _ExplorerActionIcon(
                        tooltip: _showTrash ? l10n.filesTitle : l10n.trashTitle,
                        icon: _showTrash
                            ? LucideIcons.folderClosed
                            : LucideIcons.trash2,
                        isTouch: isTouch,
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
                          isTouch: isTouch,
                          onTap: widget.onClose,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_selectedPaths.isNotEmpty && !_showTrash)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space3,
                vertical: AppTokens.space1 + 2,
              ),
              decoration: BoxDecoration(
                color: AppTokens.elevated,
                border: Border(
                  top: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
                  bottom: BorderSide(
                    color: AppTokens.borderSubtle,
                    width: 0.75,
                  ),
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
                        tabular: true,
                      ),
                    ),
                  ),
                  Tooltip(
                    message: l10n.toggleBookmarkCommand,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: _bookmarkSelected,
                      child: Padding(
                        padding: EdgeInsets.all(isTouch ? 15 : 4),
                        child: Icon(
                          LucideIcons.bookmark,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space1),
                  Tooltip(
                    message: l10n.moveSelected,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: _moveSelected,
                      child: Padding(
                        padding: EdgeInsets.all(isTouch ? 15 : 4),
                        child: Icon(
                          LucideIcons.folderOpen,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space1),
                  Tooltip(
                    message: l10n.trashSelected,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: _trashSelected,
                      child: Padding(
                        padding: EdgeInsets.all(isTouch ? 15 : 4),
                        child: Icon(
                          LucideIcons.trash2,
                          size: AppTokens.iconXs,
                          color: AppTokens.signalRec,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space1),
                  InkWell(
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    hoverColor: AppTokens.hoverBg,
                    onTap: () => setState(_selectedPaths.clear),
                    child: Padding(
                      padding: const EdgeInsets.all(AppTokens.space1),
                      child: Icon(
                        LucideIcons.x,
                        size: AppTokens.iconXs,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Column(
              children: [
                if (!_showTrash && controller.savedSearches.isNotEmpty)
                  _buildSmartFolders(l10n, isTouch),
                Expanded(
                  child: _showTrash
                      ? _buildTrash(l10n)
                      : controller.snapshot.isSample
                      ? Padding(
                          padding: const EdgeInsets.all(AppTokens.space4),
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
                          focusNode: _treeFocusNode,
                          onKeyEvent: _handleExplorerKey,
                          child: Builder(
                            builder: (context) {
                              final isTouch = isTouchLayout(context);
                              // O(F) parent -> direct children index (eliminates O(F^2) scans).
                              final childFoldersByParent =
                                  <String, List<String>>{};
                              for (final folder in folders) {
                                final slash = folder.lastIndexOf('/');
                                final parent = slash == -1
                                    ? ''
                                    : folder.substring(0, slash);
                                (childFoldersByParent[parent] ??= <String>[])
                                    .add(folder);
                              }
                              final visible =
                                  <
                                    ({
                                      String key,
                                      bool isFolder,
                                      int depth,
                                      NoteDocument? note,
                                      String? folder,
                                    })
                                  >[];
                              void flattenFolder(String folder, int depth) {
                                visible.add((
                                  key: 'f:$folder',
                                  isFolder: true,
                                  depth: depth,
                                  note: null,
                                  folder: folder,
                                ));
                                if (!_expanded.contains(folder)) return;
                                for (final child
                                    in childFoldersByParent[folder] ??
                                        const <String>[]) {
                                  flattenFolder(child, depth + 1);
                                }
                                for (final note
                                    in notesByFolder[folder] ??
                                        const <NoteDocument>[]) {
                                  visible.add((
                                    key: 'n:${note.relativePath}',
                                    isFolder: false,
                                    depth: depth + 1,
                                    note: note,
                                    folder: null,
                                  ));
                                }
                              }

                              for (final folder in topLevelFolders) {
                                flattenFolder(folder, 0);
                              }
                              for (final note
                                  in notesByFolder[''] ??
                                      const <NoteDocument>[]) {
                                visible.add((
                                  key: 'n:${note.relativePath}',
                                  isFolder: false,
                                  depth: 0,
                                  note: note,
                                  folder: null,
                                ));
                              }
                              _visibleItems = visible;
                              final rowExtent = isTouch ? 46.0 : 32.0;
                              return ListView.builder(
                                controller: _treeScrollController,
                                padding: const EdgeInsets.fromLTRB(
                                  0,
                                  AppTokens.space1,
                                  0,
                                  AppTokens.space3,
                                ),
                                itemCount: visible.length,
                                itemExtent: rowExtent,
                                cacheExtent: rowExtent * 10,
                                itemBuilder: (context, index) {
                                  final item = visible[index];
                                  if (item.isFolder) {
                                    return _buildFolderTile(
                                      item.folder!,
                                      item.depth,
                                      l10n,
                                      isTouch: isTouch,
                                    );
                                  }
                                  return _noteRow(
                                    item.note!,
                                    item.depth,
                                    l10n,
                                    isTouch: isTouch,
                                  );
                                },
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
          ),
          // Obsidian-style bottom vault switcher bar.
          if (widget.onOpenVault != null)
            Container(
              height: isTouch ? 48 : 40,
              decoration: BoxDecoration(
                color: AppTokens.surface,
                border: Border(
                  top: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
                ),
              ),
              child: Builder(
                builder: (buttonContext) => InkWell(
                  hoverColor: AppTokens.hoverBg,
                  onTap: () => unawaited(
                    showVaultSwitcherMenu(
                      anchorContext: buttonContext,
                      controller: controller,
                      l10n: l10n,
                      onOpenFolder: widget.onOpenVault ?? () {},
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space3,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.folderKanban,
                          size: AppTokens.iconSm,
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
                          size: AppTokens.iconXs,
                          color: AppTokens.inkMuted,
                        ),
                      ],
                    ),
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
    final isPermanent = controller.trashBehavior == TrashBehavior.permanent;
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
          height: 36,
          child: Text(
            l10n.newNoteDialogTitle,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        PopupMenuItem<String>(
          value: 'search',
          height: 36,
          child: Text(
            l10n.searchInFolder,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        PopupMenuItem<String>(
          value: 'rename',
          height: 36,
          child: Text(
            l10n.renameCommand,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'trash',
          height: 36,
          child: Text(
            isPermanent ? l10n.deletePermanently : l10n.deleteToTrashCommand,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.signalRec,
            ),
          ),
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
    final isPermanent = controller.trashBehavior == TrashBehavior.permanent;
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
          height: 36,
          child: Text(
            l10n.openInNewTab,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        PopupMenuItem<String>(
          value: 'openToRight',
          height: 36,
          child: Text(
            l10n.openToRight,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'rename',
          height: 36,
          child: Text(
            l10n.renameCommand,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        PopupMenuItem<String>(
          value: 'move',
          height: 36,
          child: Text(
            l10n.moveCommand,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        PopupMenuItem<String>(
          value: 'duplicate',
          height: 36,
          child: Text(
            l10n.duplicateCommand,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        PopupMenuItem<String>(
          value: 'copyPath',
          height: 36,
          child: Text(
            l10n.copyPathCommand,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        PopupMenuItem<String>(
          value: 'copyUrl',
          height: 36,
          child: Text(
            l10n.copyLocusUrlCommand,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        PopupMenuItem<String>(
          value: 'bookmark',
          height: 36,
          child: Text(
            l10n.toggleBookmarkCommand,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        PopupMenuItem<String>(
          value: 'reveal',
          height: 36,
          child: Text(
            l10n.revealInFilesystem,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        PopupMenuItem<String>(
          value: 'openDefault',
          height: 36,
          child: Text(
            l10n.openInDefaultApp,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'trash',
          height: 36,
          child: Text(
            isPermanent ? l10n.deletePermanently : l10n.deleteToTrashCommand,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.signalRec,
            ),
          ),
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
          'locus://open?vault=${Uri.encodeQueryComponent(controller.snapshot.rootPath)}&file=${Uri.encodeQueryComponent(note.relativePath)}',
        );
      case 'bookmark':
        await controller.toggleBookmark(note.relativePath);
      case 'trash':
        await _trashNote(note);
    }
  }

  Future<void> _toggleSmartFolder(String query) async {
    if (_expandedSmart.contains(query)) {
      setState(() => _expandedSmart.remove(query));
      return;
    }
    setState(() {
      _expandedSmart.add(query);
      _smartLoading.add(query);
    });
    try {
      final result = await controller.searchNotes(query, limit: 80);
      if (!mounted) return;
      final hits = result.hits
          .map(
            (hit) =>
                (path: hit.path, title: p.basenameWithoutExtension(hit.path)),
          )
          .toList(growable: false);
      setState(() {
        _smartResults[query] = hits;
        _smartLoading.remove(query);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _smartResults[query] = const [];
        _smartLoading.remove(query);
      });
    }
  }

  Widget _buildSmartFolders(AppLocalizations l10n, bool isTouch) {
    final saved = controller.savedSearches.take(8).toList(growable: false);
    return Container(
      constraints: const BoxConstraints(maxHeight: 220),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space3,
                vertical: AppTokens.space1,
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.folderSearch,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Text(
                    l10n.smartFoldersTitle,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            for (final query in saved) ...[
              InkWell(
                hoverColor: AppTokens.hoverBg,
                onTap: () => _toggleSmartFolder(query),
                child: SizedBox(
                  height: isTouch ? 42 : 30,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space3,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _expandedSmart.contains(query)
                              ? LucideIcons.chevronDown
                              : LucideIcons.chevronRight,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkMuted,
                        ),
                        const SizedBox(width: AppTokens.space1 + 2),
                        Expanded(
                          child: Text(
                            query,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: FontWeight.w500,
                              color: AppTokens.inkPrimary,
                            ),
                          ),
                        ),
                        InkWell(
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusXs,
                          ),
                          hoverColor: AppTokens.hoverBg,
                          onTap: () => controller.removeSavedSearch(query),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              LucideIcons.x,
                              size: AppTokens.iconXs,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_expandedSmart.contains(query))
                if (_smartLoading.contains(query))
                  const Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: AppTokens.space4,
                      vertical: AppTokens.space1,
                    ),
                    child: SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 1.5),
                    ),
                  )
                else
                  for (final hit in _smartResults[query] ?? const [])
                    InkWell(
                      hoverColor: AppTokens.hoverBg,
                      onTap: () =>
                          controller.openNoteByPath(hit.path, openDrawer: true),
                      child: SizedBox(
                        height: isTouch ? 40 : 28,
                        child: Padding(
                          padding: const EdgeInsets.only(
                            left: AppTokens.space5 + AppTokens.space1,
                            right: AppTokens.space3,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                LucideIcons.fileText,
                                size: AppTokens.iconXs,
                                color: AppTokens.inkMuted,
                              ),
                              const SizedBox(width: AppTokens.space2),
                              Expanded(
                                child: Text(
                                  hit.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.ui(
                                    size: AppTokens.textMeta,
                                    color: AppTokens.inkSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFolderTile(
    String folder,
    int depth,
    AppLocalizations l10n, {
    required bool isTouch,
  }) {
    final collapsed = !_expanded.contains(folder);
    final folderKey = 'f:$folder';
    final selected = _focusedKey == folderKey;
    final row = _ObsidianTreeRow(
      depth: depth,
      isFolder: true,
      isTouch: isTouch,
      selected: selected,
      leading: AnimatedRotation(
        turns: collapsed ? -0.25 : 0.0,
        duration: AppTokens.duration(
          AppTokens.motionMicro,
          reducedMotion: controller.reducedMotion,
        ),
        curve: AppTokens.curveStandard,
        child: Icon(
          LucideIcons.chevronDown,
          size: AppTokens.iconXs,
          color: AppTokens.inkMuted,
        ),
      ),
      icon: Icon(
        collapsed ? LucideIcons.folderClosed : LucideIcons.folderOpen,
        size: AppTokens.iconSm,
        color: selected ? AppTokens.accentPrimary : AppTokens.inkMuted,
      ),
      label: p.basename(folder),
      onTap: () {
        if (!isTouch) _treeFocusNode.requestFocus();
        setState(() {
          _focusedKey = folderKey;
          if (collapsed) {
            _expanded.add(folder);
          } else {
            _expanded.remove(folder);
          }
        });
      },
      onContextMenu: (pos) => _showFolderMenu(context, pos, folder, l10n),
      actionsTooltip: l10n.actionsLabel,
    );
    if (isTouch) return row;
    return DragTarget<NoteDocument>(
      onWillAcceptWithDetails: (details) => details.data.folder != folder,
      onAcceptWithDetails: (details) => _moveNoteToFolder(details.data, folder),
      builder: (context, candidates, rejected) => candidates.isEmpty
          ? row
          : DecoratedBox(
              decoration: BoxDecoration(
                color: AppTokens.activeBg,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              child: row,
            ),
    );
  }

  Widget _noteRow(
    NoteDocument note,
    int depth,
    AppLocalizations l10n, {
    required bool isTouch,
  }) {
    final selected =
        controller.selectedNodeId == note.id ||
        _focusedKey == 'n:${note.relativePath}';
    final multiSelected = _selectedPaths.contains(note.relativePath);
    final bookmarked = controller.isBookmarked(note.relativePath);
    final row = _ObsidianTreeRow(
      depth: depth,
      isFolder: false,
      isTouch: isTouch,
      selected: selected,
      multiSelected: multiSelected,
      icon: multiSelected
          ? Icon(
              LucideIcons.check,
              size: AppTokens.iconXs,
              color: AppTokens.accentPrimary,
            )
          : (controller.noteIconFor(note.relativePath)?.trim().isNotEmpty ??
                false)
          ? Text(
              controller.noteIconFor(note.relativePath)!.trim(),
              maxLines: 1,
              style: const TextStyle(fontSize: 13, height: 1.0),
            )
          : Icon(
              LucideIcons.fileText,
              size: AppTokens.iconSm,
              color: selected ? AppTokens.accentPrimary : AppTokens.inkMuted,
            ),
      trailing: bookmarked
          ? Padding(
              padding: const EdgeInsets.only(left: AppTokens.space1),
              child: Icon(
                LucideIcons.bookmark,
                size: AppTokens.iconXs,
                color: AppTokens.inkMuted,
              ),
            )
          : null,
      label: note.title,
      onTap: () {
        _handleNoteTap(note);
        if (isTouch && _selectedPaths.isEmpty) {
          widget.onClose();
        }
      },
      onContextMenu: (pos) =>
          _showNoteMenu(context, pos, note, bookmarked, l10n),
      actionsTooltip: l10n.actionsLabel,
    );
    // Skip Draggable and hover preview on touch screens to keep dense folders
    // butter-smooth and prevent scroll gesture contention.
    if (isTouch) return row;
    return Draggable<NoteDocument>(
      data: note,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: AppTokens.overlay,
            border: Border.all(color: AppTokens.borderSubtle, width: 1),
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            boxShadow: AppTheme.floatingShadow(),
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
        padding: const EdgeInsets.all(AppTokens.space4),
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
              hoverColor: AppTokens.hoverBg,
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
                    bottom: BorderSide(
                      color: AppTokens.borderSubtle,
                      width: 0.75,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.fileText,
                      size: AppTokens.iconSm,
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
    this.isTouch = false,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool isTouch;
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
            duration: AppTokens.duration(
              AppTokens.motionMicro,
              reducedMotion: MediaQuery.disableAnimationsOf(context),
            ),
            width: widget.isTouch ? 44 : 30,
            height: widget.isTouch ? 44 : 30,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: widget.active
                  ? AppTokens.activeBg
                  : _hovered
                  ? AppTokens.hoverBg
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: Icon(
              widget.icon,
              size: AppTokens.iconSm,
              color: widget.active
                  ? AppTokens.accentPrimary
                  : _hovered
                  ? AppTokens.inkPrimary
                  : AppTokens.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Obsidian-style compact 30px file/folder tree row with vertical indent guides,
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
    this.icon,
    this.trailing,
    this.selected = false,
    this.multiSelected = false,
    this.isTouch = false,
  });

  final int depth;
  final bool isFolder;
  final Widget? leading;
  final Widget? icon;
  final Widget? trailing;
  final String label;
  final VoidCallback onTap;
  final ValueChanged<Offset> onContextMenu;
  final String actionsTooltip;
  final bool selected;
  final bool multiSelected;
  final bool isTouch;

  @override
  State<_ObsidianTreeRow> createState() => _ObsidianTreeRowState();
}

class _ObsidianTreeRowState extends State<_ObsidianTreeRow> {
  bool _hovered = false;

  static const double _indentStep = 16.0;
  static const double _baseLeft = 8.0;

  @override
  Widget build(BuildContext context) {
    final bgColor = widget.multiSelected
        ? AppTokens.activeBg
        : widget.selected
        ? AppTokens.activeBg
        : _hovered
        ? AppTokens.hoverBg
        : Colors.transparent;

    final textColor = widget.selected || widget.multiSelected || _hovered
        ? AppTokens.inkPrimary
        : AppTokens.inkSecondary;

    final leftPad = _baseLeft + widget.depth * _indentStep;
    final rowHeight = widget.isTouch ? 44.0 : 30.0;

    final body = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onSecondaryTapDown: (details) =>
          widget.onContextMenu(details.globalPosition),
      onLongPressStart: widget.isTouch
          ? (details) => widget.onContextMenu(details.globalPosition)
          : null,
      child: CustomPaint(
        painter: widget.depth > 0
            ? _TreeGuidesPainter(
                depth: widget.depth,
                baseLeft: AppTokens.space2 + _baseLeft + 7.0,
                indentStep: _indentStep,
                color: AppTokens.borderSubtle,
              )
            : null,
        child: Container(
          height: rowHeight,
          margin: const EdgeInsets.symmetric(
            horizontal: AppTokens.space2,
            vertical: 1,
          ),
          padding: EdgeInsets.only(left: leftPad, right: AppTokens.space2),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          child: Row(
            children: [
              SizedBox(
                width: widget.isTouch ? 20 : 16,
                height: widget.isTouch ? 20 : 16,
                child: Center(child: widget.leading),
              ),
              if (widget.icon != null) ...[
                const SizedBox(width: AppTokens.space1),
                SizedBox(
                  width: widget.isTouch ? 20 : 16,
                  height: widget.isTouch ? 20 : 16,
                  child: Center(child: widget.icon),
                ),
              ],
              const SizedBox(width: AppTokens.space1 + 2),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: widget.isTouch ? 14.5 : 13,
                    color: textColor,
                    weight: widget.isFolder || widget.selected
                        ? FontWeight.w500
                        : FontWeight.w400,
                    height: 1.2,
                  ),
                ),
              ),
              if (widget.trailing != null && !(!widget.isTouch && _hovered))
                widget.trailing!,
              if (!widget.isTouch && _hovered)
                Tooltip(
                  message: widget.actionsTooltip,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) =>
                        widget.onContextMenu(details.globalPosition),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: Icon(
                        LucideIcons.moreHorizontal,
                        size: AppTokens.iconXs,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (widget.isTouch) return body;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: body,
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
