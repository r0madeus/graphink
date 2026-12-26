import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
    required this.onSelect,
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? trailing;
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
  List<PaletteEntry> _entries = const <PaletteEntry>[];
  int _selected = 0;
  bool _loading = false;
  int _generation = 0;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _load(String query) async {
    final generation = ++_generation;
    if (mounted) setState(() => _loading = true);
    List<PaletteEntry> entries = const <PaletteEntry>[];
    try {
      entries = await Future<List<PaletteEntry>>.value(widget.load(query));
    } catch (_) {
      entries = const <PaletteEntry>[];
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _entries = entries;
      _selected = entries.isEmpty ? 0 : _selected.clamp(0, entries.length - 1);
      _loading = false;
    });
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
      widget.onClose();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      if (_entries.isNotEmpty) {
        setState(() => _selected = (_selected + 1) % _entries.length);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      if (_entries.isNotEmpty) {
        setState(
          () => _selected = (_selected - 1 + _entries.length) % _entries.length,
        );
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter && _entries.isNotEmpty) {
      _entries[_selected].onSelect();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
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
          border: Border.all(color: AppTokens.borderStrong, width: 1),
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        child: Focus(
          onKeyEvent: _onKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.space3,
                  AppTokens.space2,
                  AppTokens.space3,
                  AppTokens.space2,
                ),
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
                    const Icon(
                      LucideIcons.x,
                      size: 14,
                      color: AppTokens.inkMuted,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppTokens.border),
              Padding(
                padding: const EdgeInsets.all(AppTokens.space3),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.search,
                      size: 15,
                      color: AppTokens.inkMuted,
                    ),
                    const SizedBox(width: AppTokens.space2),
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
              const Divider(height: 1, color: AppTokens.border),
              Flexible(
                child: _loading && _entries.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(AppTokens.space4),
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
                        padding: const EdgeInsets.all(AppTokens.space4),
                        child: Text(
                          widget.emptyLabel,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: _entries.length,
                        padding: const EdgeInsets.symmetric(
                          vertical: AppTokens.space1,
                        ),
                        itemBuilder: (context, index) {
                          final entry = _entries[index];
                          final selected = index == _selected;
                          return InkWell(
                            onTap: entry.onSelect,
                            onHover: (_) {
                              if (_selected != index) {
                                setState(() => _selected = index);
                              }
                            },
                            child: Container(
                              color: selected
                                  ? AppTokens.elevated
                                  : Colors.transparent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppTokens.space3,
                                vertical: AppTokens.space2,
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
                                  if (entry.trailing != null) ...[
                                    const SizedBox(width: AppTokens.space2),
                                    Text(
                                      entry.trailing!,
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
                        },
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
      load: (query) => registry.commands
          .search(query, l10n)
          .where((command) => command.callback != null)
          .map(
            (command) => PaletteEntry(
              id: command.id,
              title: command.label(l10n),
              subtitle: command.group(l10n),
              trailing: registry.keybindings
                  .bindingsFor(command.id)
                  .map(KeyChord.format)
                  .join(', '),
              onSelect: () {
                final before = controller.overlay;
                Future<void>.sync(() => command.callback!.call());
                if (controller.overlay == before) {
                  onClose();
                }
              },
            ),
          )
          .toList(growable: false),
    );
  }
}

class QuickSwitcherOverlay extends StatelessWidget {
  const QuickSwitcherOverlay({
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
      title: l10n.quickSwitcherTitle,
      hint: l10n.quickSwitcherHint,
      emptyLabel: l10n.quickSwitcherEmpty,
      onClose: onClose,
      load: (query) async {
        final entries = await controller.quickSwitch(query);
        return entries
            .map(
              (entry) => PaletteEntry(
                id: entry.path,
                title: entry.title,
                subtitle: entry.path,
                onSelect: () {
                  onClose();
                  controller.openNoteByPath(entry.path);
                },
              ),
            )
            .toList(growable: false);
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
      hint: l10n.quickSwitcherHint,
      emptyLabel: l10n.bookmarksEmpty,
      onClose: onClose,
      load: (query) {
        final q = query.trim().toLowerCase();
        final byPath = <String, NoteDocument>{
          for (final note in controller.snapshot.notes) note.relativePath: note,
        };
        return controller.bookmarkPaths
            .where((path) {
              if (q.isEmpty) return true;
              final title = byPath[path]?.title ?? path;
              return title.toLowerCase().contains(q) ||
                  path.toLowerCase().contains(q);
            })
            .map((path) {
              final note = byPath[path];
              return PaletteEntry(
                id: path,
                title: note?.title ?? path,
                subtitle: path,
                onSelect: () {
                  onClose();
                  controller.openNoteByPath(path);
                },
              );
            })
            .toList(growable: false);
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
      hint: l10n.quickSwitcherHint,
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
