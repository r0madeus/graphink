import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/commands.dart';
import '../core/module.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/models.dart';

class PaletteEntry {
  const PaletteEntry({
    required this.id,
    required this.title,
    this.subtitle,
    this.trailing,
    this.pinned = false,
    this.submenu,
    this.onTogglePin,
    this.onShiftSelect,
    this.onCtrlSelect,
    required this.onSelect,
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? trailing;
  final bool pinned;
  final List<PaletteEntry>? submenu;
  final Future<void> Function()? onTogglePin;
  final VoidCallback? onShiftSelect;
  final VoidCallback? onCtrlSelect;
  final VoidCallback onSelect;
}

/// Keyboard-first palette panel used by command palette, quick switcher,
/// template picker and bookmark list.
class PaletteOverlay extends StatefulWidget {
  const PaletteOverlay({
    required this.title,
    required this.hint,
    required this.emptyLabel,
    required this.load,
    required this.onClose,
    this.width = 560,
    this.maxHeight = 460,
    super.key,
  });

  final String title;
  final String hint;
  final String emptyLabel;
  final FutureOr<List<PaletteEntry>> Function(String query) load;
  final VoidCallback onClose;
  final double width;
  final double maxHeight;

  @override
  State<PaletteOverlay> createState() => _PaletteOverlayState();
}

class _PaletteOverlayState extends State<PaletteOverlay> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode(debugLabel: 'palette');
  final ScrollController _scrollController = ScrollController();
  List<PaletteEntry> _entries = const <PaletteEntry>[];
  List<PaletteEntry> _rootEntries = const <PaletteEntry>[];
  bool _inSubmenu = false;
  int _selected = 0;
  bool _loading = false;
  int _generation = 0;
  String _lastQuery = '';
  Timer? _debounce;

  static const double _estimatedRowHeight = 46.0;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
    _load('');
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    final result = _onKey(_focusNode, event);
    return result == KeyEventResult.handled;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    _debounce?.cancel();
    _scrollController.dispose();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scrollToSelected() {
    if (!_scrollController.hasClients || _entries.isEmpty) return;
    final viewport = _scrollController.position.viewportDimension;
    final currentOffset = _scrollController.offset;
    final itemTop = _selected * _estimatedRowHeight;
    final itemBottom = itemTop + _estimatedRowHeight;
    if (itemTop < currentOffset) {
      _scrollController.jumpTo(itemTop.clamp(0.0, _scrollController.position.maxScrollExtent));
    } else if (itemBottom > currentOffset + viewport) {
      _scrollController.jumpTo(
        (itemBottom - viewport).clamp(0.0, _scrollController.position.maxScrollExtent),
      );
    }
  }

  Future<void> _load(String query) async {
    final generation = ++_generation;
    final queryChanged = query != _lastQuery;
    _lastQuery = query;
    if (mounted) setState(() => _loading = true);
    List<PaletteEntry> entries = const <PaletteEntry>[];
    try {
      entries = await Future<List<PaletteEntry>>.value(widget.load(query));
    } catch (_) {
      entries = const <PaletteEntry>[];
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _rootEntries = entries;
      _entries = entries;
      _inSubmenu = false;
      _selected = entries.isEmpty
          ? 0
          : (queryChanged ? 0 : _selected.clamp(0, entries.length - 1));
      _loading = false;
    });
    if (queryChanged && _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _onQueryChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 120), () => _load(query));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (_inSubmenu) {
        setState(() {
          _inSubmenu = false;
          _entries = _rootEntries;
          _selected = 0;
        });
      } else {
        widget.onClose();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft && _inSubmenu) {
      setState(() {
        _inSubmenu = false;
        _entries = _rootEntries;
        _selected = 0;
      });
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight && _entries.isNotEmpty) {
      final sel = _controller.selection;
      final atEnd =
          _controller.text.isEmpty ||
          !sel.isValid ||
          (sel.isCollapsed && sel.baseOffset >= _controller.text.length);
      final entry = _entries[_selected];
      if (atEnd &&
          !_inSubmenu &&
          entry.submenu != null &&
          entry.submenu!.isNotEmpty) {
        setState(() {
          _inSubmenu = true;
          _entries = entry.submenu!;
          _selected = 0;
        });
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      if (_entries.isNotEmpty) {
        setState(() => _selected = (_selected + 1) % _entries.length);
        _scrollToSelected();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      if (_entries.isNotEmpty) {
        setState(
          () => _selected = (_selected - 1 + _entries.length) % _entries.length,
        );
        _scrollToSelected();
      }
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        _entries.isNotEmpty) {
      final entry = _entries[_selected];
      final keyboard = HardwareKeyboard.instance;
      if (keyboard.isShiftPressed) {
        if (entry.onShiftSelect != null) {
          entry.onShiftSelect!();
        } else if (entry.onTogglePin != null) {
          unawaited(entry.onTogglePin!().then((_) => _load(_controller.text)));
        } else {
          entry.onSelect();
        }
      } else if ((keyboard.isControlPressed || keyboard.isMetaPressed) &&
          entry.onCtrlSelect != null) {
        entry.onCtrlSelect!();
      } else {
        entry.onSelect();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _kbdCap(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppTokens.elevated,
        border: Border.all(color: AppTokens.borderSubtle, width: 1),
        borderRadius: BorderRadius.circular(AppTokens.radiusXs),
      ),
      child: Text(
        label,
        style: AppTheme.mono(
          size: AppTokens.textKicker,
          color: AppTokens.inkSecondary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(
          240.0,
          widget.width,
        ),
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          border: Border.all(color: AppTokens.borderSubtle, width: 1),
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          boxShadow: AppTheme.elevatedShadow(),
        ),
        clipBehavior: Clip.antiAlias,
        child: Focus(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          weight: FontWeight.w600,
                          color: AppTokens.inkPrimary,
                        ),
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      child: InkWell(
                        onTap: widget.onClose,
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                        hoverColor: AppTokens.hoverBg,
                        child: SizedBox(
                          width: 30,
                          height: 30,
                          child: Center(
                            child: Icon(
                              LucideIcons.x,
                              size: AppTokens.iconSm,
                              color: AppTokens.inkSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppTokens.borderSubtle),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.search,
                      size: AppTokens.iconSm,
                      color: AppTokens.inkMuted,
                    ),
                    const SizedBox(width: AppTokens.space3),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        autofocus: true,
                        onChanged: _onQueryChanged,
                        style: AppTheme.ui(
                          size: AppTokens.textBody,
                          color: AppTokens.inkPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: widget.hint,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          hintStyle: AppTheme.ui(
                            size: AppTokens.textBody,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppTokens.borderSubtle),
              Flexible(
                child: _loading && _entries.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(AppTokens.space5),
                        child: Center(
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    : _entries.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(AppTokens.space5),
                        child: Text(
                          widget.emptyLabel,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        shrinkWrap: true,
                        itemCount: _entries.length,
                        padding: const EdgeInsets.symmetric(
                          vertical: AppTokens.space2,
                        ),
                        itemBuilder: (context, index) {
                          final entry = _entries[index];
                          final selected = index == _selected;
                          return Container(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 1,
                            ),
                            child: Material(
                              color: selected
                                  ? AppTokens.activeBg
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusSm,
                              ),
                              child: InkWell(
                                onTap: entry.onSelect,
                                borderRadius: BorderRadius.circular(
                                  AppTokens.radiusSm,
                                ),
                                hoverColor: AppTokens.hoverBg,
                                onHover: (hovered) {
                                  if (hovered && _selected != index) {
                                    setState(() => _selected = index);
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 9,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              entry.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTheme.ui(
                                                size: AppTokens.textBody,
                                                weight: selected
                                                    ? FontWeight.w500
                                                    : FontWeight.w400,
                                                color: AppTokens.inkPrimary,
                                              ),
                                            ),
                                            if (entry.subtitle != null)
                                              Text(
                                                entry.subtitle!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTheme.ui(
                                                  size: AppTokens.textMeta,
                                                  color: AppTokens.inkMuted,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (entry.submenu != null &&
                                          entry.submenu!.isNotEmpty) ...[
                                        const SizedBox(width: AppTokens.space2),
                                        Icon(
                                          LucideIcons.chevronRight,
                                          size: AppTokens.iconSm,
                                          color: AppTokens.inkMuted,
                                        ),
                                      ],
                                      if (entry.onTogglePin != null) ...[
                                        const SizedBox(width: AppTokens.space1),
                                        InkWell(
                                          borderRadius: BorderRadius.circular(
                                            AppTokens.radiusXs,
                                          ),
                                          hoverColor: AppTokens.hoverBg,
                                          onTap: () async {
                                            await entry.onTogglePin!();
                                            await _load(_controller.text);
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.all(4),
                                            child: Icon(
                                              entry.pinned
                                                  ? LucideIcons.bookmarkCheck
                                                  : LucideIcons.bookmark,
                                              size: AppTokens.iconSm,
                                              color: entry.pinned
                                                  ? AppTokens.accentPrimary
                                                  : AppTokens.inkMuted,
                                            ),
                                          ),
                                        ),
                                      ],
                                      if (entry.trailing != null &&
                                          entry.trailing!.isNotEmpty) ...[
                                        const SizedBox(width: AppTokens.space2),
                                        _kbdCap(entry.trailing!),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              Divider(height: 1, color: AppTokens.borderSubtle),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    _kbdCap('↑↓'),
                    const SizedBox(width: AppTokens.space2),
                    _kbdCap('Enter'),
                    const SizedBox(width: AppTokens.space2),
                    _kbdCap('Esc'),
                    const Spacer(),
                    if (_inSubmenu) _kbdCap('←'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Builds the command-palette entries from the shared [CommandRegistry].
class CommandPaletteOverlay extends StatelessWidget {
  const CommandPaletteOverlay({
    required this.registry,
    required this.controller,
    required this.onClose,
    super.key,
  });

  final ModuleRegistry registry;
  final WorkspaceController controller;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PaletteOverlay(
      title: l10n.commandPaletteTitle,
      hint: l10n.commandPaletteHint,
      emptyLabel: l10n.commandPaletteEmpty,
      onClose: onClose,
      load: (query) {
        final commands = registry.commands
            .search(query, l10n)
            .where((command) => command.callback != null)
            .toList(growable: false);
        final byId = <String, AppCommand>{
          for (final command in registry.commands.commands) command.id: command,
        };
        final ordered = <AppCommand>[];
        final seen = <String>{};
        for (final id in controller.pinnedCommandIds) {
          final command = byId[id];
          if (command == null || command.callback == null) continue;
          if (query.trim().isNotEmpty && !commands.contains(command)) continue;
          if (seen.add(id)) ordered.add(command);
        }
        if (query.trim().isEmpty) {
          for (final id in controller.recentCommandIds) {
            final command = byId[id];
            if (command == null || command.callback == null) continue;
            if (seen.add(id)) ordered.add(command);
          }
        }
        for (final command in commands) {
          if (seen.add(command.id)) ordered.add(command);
        }
        PaletteEntry entryFor(AppCommand command) {
          return PaletteEntry(
            id: command.id,
            title: command.label(l10n),
            subtitle: command.group(l10n),
            pinned: controller.isCommandPinned(command.id),
            onTogglePin: () => controller.togglePinnedCommand(command.id),
            trailing: registry.keybindings
                .bindingsFor(command.id)
                .map(KeyChord.format)
                .join(', '),
            onSelect: () {
              unawaited(controller.rememberCommand(command.id));
              final before = controller.overlay;
              Future<void>.sync(() => command.callback!.call());
              if (controller.overlay == before) {
                onClose();
              }
            },
          );
        }

        return ordered.map(entryFor).toList(growable: false);
      },
    );
  }
}

class QuickSwitcherOverlay extends StatelessWidget {
  const QuickSwitcherOverlay({
    required this.controller,
    required this.onClose,
    this.onOpenInNewTab,
    this.onOpenToRight,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;
  final ValueChanged<String>? onOpenInNewTab;
  final ValueChanged<String>? onOpenToRight;

  Future<void> _openNote(
    String path, {
    bool newTab = false,
    bool right = false,
  }) async {
    onClose();
    if (newTab && onOpenInNewTab != null) {
      onOpenInNewTab!(path);
      return;
    }
    if (right && onOpenToRight != null) {
      onOpenToRight!(path);
      return;
    }
    await controller.openNoteByPath(path, openDrawer: true);
  }

  Future<void> _createExact(BuildContext context, String rawName) async {
    final name = rawName.trim();
    if (name.isEmpty) return;
    onClose();
    await controller.createNote(
      title: name,
      folder: controller.defaultNewNoteFolder,
    );
  }

  Future<String?> _prompt(
    BuildContext context, {
    required String title,
    required String label,
    String initial = '',
  }) async {
    final text = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(title),
        content: TextField(
          controller: text,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(text.text),
            child: Text(AppLocalizations.of(context)!.confirmLabel),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 500), text.dispose);
    if (result == null || result.trim().isEmpty) return null;
    return result.trim();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    Future<void> renameFile(String path) async {
      final newName = await _prompt(
        context,
        title: l10n.renameDialogTitleExisting,
        label: l10n.nameLabel,
        initial: p.basenameWithoutExtension(path),
      );
      if (newName == null) return;
      final fileName = newName.toLowerCase().endsWith('.md')
          ? newName
          : '$newName.md';
      final parent = p.dirname(path);
      final target = parent == '.' || parent.isEmpty
          ? fileName
          : '$parent/$fileName';
      if (target == path) return;
      onClose();
      await controller.renameEntry(path, target);
    }

    Future<void> deleteFile(String path) async {
      final isPermanent = controller.trashBehavior == TrashBehavior.permanent;
      if (controller.confirmDelete) {
        final result = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: AppTokens.overlay,
            title: Text(
              l10n.confirmDeleteTitle(p.basenameWithoutExtension(path)),
            ),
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
                  isPermanent
                      ? l10n.deletePermanently
                      : l10n.deleteToTrashCommand,
                ),
              ),
            ],
          ),
        );
        if (result != true) return;
      }
      onClose();
      await controller.deleteEntry(path);
    }

    List<PaletteEntry> fileMenu(String path, String title) => [
      PaletteEntry(
        id: '$path:newTab',
        title: l10n.openInNewTab,
        onSelect: () => _openNote(path, newTab: true),
      ),
      PaletteEntry(
        id: '$path:right',
        title: l10n.openToRight,
        onSelect: () => _openNote(path, right: true),
      ),
      PaletteEntry(
        id: '$path:rename',
        title: l10n.renameCommand,
        onSelect: () => renameFile(path),
      ),
      PaletteEntry(
        id: '$path:delete',
        title: controller.trashBehavior == TrashBehavior.permanent
            ? l10n.deletePermanently
            : l10n.deleteToTrashCommand,
        onSelect: () => deleteFile(path),
      ),
      PaletteEntry(
        id: '$path:bookmark',
        title: l10n.toggleBookmarkCommand,
        onSelect: () async {
          onClose();
          await controller.toggleBookmark(path);
        },
      ),
      PaletteEntry(
        id: '$path:copy',
        title: l10n.copyPathCommand,
        onSelect: () async {
          await Clipboard.setData(ClipboardData(text: path));
          onClose();
        },
      ),
    ];

    return PaletteOverlay(
      title: l10n.quickSwitcherTitle,
      hint: l10n.quickSwitcherHint,
      emptyLabel: l10n.quickSwitcherEmpty,
      onClose: onClose,
      load: (query) async {
        final trimmed = query.trim();
        final trimmedLower = trimmed.toLowerCase();
        final results = await controller.quickSwitch(trimmed);
        final entries = <PaletteEntry>[];
        final seenPaths = <String>{};
        var hasExactMatch = false;
        void addEntry(String path, String title) {
          if (!seenPaths.add(path)) return;
          if (trimmedLower.isNotEmpty &&
              (title.toLowerCase() == trimmedLower ||
                  p.basenameWithoutExtension(path).toLowerCase() ==
                      trimmedLower)) {
            hasExactMatch = true;
          }
          entries.add(
            PaletteEntry(
              id: path,
              title: title,
              subtitle: path,
              submenu: fileMenu(path, title),
              onShiftSelect: () => _createExact(context, trimmed),
              onCtrlSelect: () => _openNote(path, newTab: true),
              onSelect: () => _openNote(path),
            ),
          );
        }

        if (trimmed.isEmpty) {
          final byPath = <String, NoteDocument>{
            for (final note in controller.snapshot.notes)
              note.relativePath: note,
          };
          for (final path in controller.recentNotePaths) {
            final note = byPath[path];
            if (note != null) addEntry(note.relativePath, note.title);
          }
        }
        for (final entry in results) {
          addEntry(entry.path, entry.title);
        }
        if (trimmed.isNotEmpty && !hasExactMatch) {
          entries.add(
            PaletteEntry(
              id: 'create:$trimmed',
              title: l10n.quickCreate(trimmed),
              subtitle: l10n.newNoteDialogTitle,
              onShiftSelect: () => _createExact(context, trimmed),
              onSelect: () => _createExact(context, trimmed),
            ),
          );
        }
        return entries;
      },
    );
  }
}

class BookmarksOverlay extends StatelessWidget {
  const BookmarksOverlay({
    required this.controller,
    required this.onClose,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PaletteOverlay(
      title: l10n.openBookmarksCommand,
      hint: l10n.searchSidebarHint,
      emptyLabel: l10n.bookmarksEmpty,
      onClose: onClose,
      load: (query) {
        final q = query.trim().toLowerCase();
        final byPath = <String, NoteDocument>{
          for (final note in controller.snapshot.notes) note.relativePath: note,
        };
        final entries = <PaletteEntry>[
          for (final search in controller.savedSearches)
            if (q.isEmpty || search.toLowerCase().contains(q))
              PaletteEntry(
                id: 'search:$search',
                title: search,
                subtitle: l10n.searchSaved,
                onSelect: () {
                  onClose();
                  controller.openSearchOverlay(query: search);
                },
              ),
          for (final path in controller.bookmarkPaths)
            if (q.isEmpty ||
                (byPath[path]?.title ?? path).toLowerCase().contains(q) ||
                path.toLowerCase().contains(q))
              PaletteEntry(
                id: path,
                title: byPath[path]?.title ?? path,
                subtitle: path,
                onSelect: () {
                  onClose();
                  controller.openNoteByPath(path);
                },
              ),
        ];
        return entries;
      },
    );
  }
}

class TemplateChooserOverlay extends StatelessWidget {
  const TemplateChooserOverlay({
    required this.controller,
    required this.onChoose,
    required this.onClose,
    super.key,
  });

  final WorkspaceController controller;
  final ValueChanged<NoteDocument> onChoose;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PaletteOverlay(
      title: l10n.templateChooserTitle,
      hint: l10n.searchSidebarHint,
      emptyLabel: l10n.templateEmpty(controller.templatesFolder),
      onClose: onClose,
      load: (query) {
        final q = query.trim().toLowerCase();
        return controller
            .templateNotes()
            .where(
              (note) =>
                  q.isEmpty ||
                  note.title.toLowerCase().contains(q) ||
                  note.relativePath.toLowerCase().contains(q),
            )
            .map(
              (note) => PaletteEntry(
                id: note.relativePath,
                title: note.title,
                subtitle: note.relativePath,
                onSelect: () => onChoose(note),
              ),
            )
            .toList(growable: false);
      },
    );
  }
}
