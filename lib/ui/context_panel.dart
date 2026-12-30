import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/bridge/generated/api/note_api.dart' as note_bridge;
import '../graph/graph_models.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/models.dart';
import 'responsive_utils.dart';

enum _PanelTab {
  backlinks,
  outgoing,
  unlinked,
  outline,
  properties,
  tags,
  localGraph,
}

/// Side panel showing backlinks, outgoing links, unlinked mentions, outline,
/// frontmatter properties, tags and local graph neighbours for the selected note.
class ContextPanelOverlay extends StatefulWidget {
  const ContextPanelOverlay({
    required this.controller,
    required this.onClose,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;

  @override
  State<ContextPanelOverlay> createState() => _ContextPanelOverlayState();
}

class _ContextPanelOverlayState extends State<ContextPanelOverlay> {
  _PanelTab _tab = _PanelTab.backlinks;
  String? _loadedPath;
  int _generation = 0;
  List<note_bridge.BacklinkEntry> _backlinks = const [];
  List<note_bridge.OutgoingLinkEntry> _outgoing = const [];
  List<note_bridge.UnlinkedMentionEntry> _unlinked = const [];
  List<note_bridge.OutlineEntry> _outline = const [];
  List<note_bridge.TagCount> _tags = const [];
  bool _tagsLoaded = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _syncSelection();
  }

  @override
  void didUpdateWidget(covariant ContextPanelOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    _syncSelection();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    _syncSelection();
  }

  void _syncSelection() {
    final path = widget.controller.selectedNode?.note?.relativePath;
    if (path == null) {
      if (_loadedPath != null) {
        _loadedPath = null;
        _tagsLoaded = false;
      }
      return;
    }
    if (_loadedPath == path) return;
    _loadedPath = path;
    unawaited(_load(path));
  }

  Future<void> _load(String path) async {
    final generation = ++_generation;
    final controller = widget.controller;
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        controller.backlinksFor(path),
        controller.outgoingLinksFor(path),
        controller.unlinkedMentionsFor(path),
        controller.outlineFor(path),
        controller.tagsWithCounts(),
      ]);
      if (!mounted || generation != _generation) return;
      setState(() {
        _backlinks = results[0] as List<note_bridge.BacklinkEntry>;
        _outgoing = results[1] as List<note_bridge.OutgoingLinkEntry>;
        _unlinked = results[2] as List<note_bridge.UnlinkedMentionEntry>;
        _outline = results[3] as List<note_bridge.OutlineEntry>;
        _tags = results[4] as List<note_bridge.TagCount>;
        _tagsLoaded = true;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _backlinks = const [];
        _outgoing = const [];
        _unlinked = const [];
        _outline = const [];
        _tagsLoaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final node = controller.selectedNode;
    final note = node?.note;
    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(280.0, 540.0),
        constraints: const BoxConstraints(maxHeight: 620),
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          border: Border.all(color: AppTokens.borderSubtle, width: 1),
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          boxShadow: AppTheme.elevatedShadow(),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space4,
                AppTokens.space3,
                AppTokens.space3,
                AppTokens.space3,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.contextPanelTitle,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    iconSize: AppTokens.iconSm,
                    padding: EdgeInsets.zero,
                    style: IconButton.styleFrom(
                      tapTargetSize: isTouchLayout(context)
                          ? MaterialTapTargetSize.padded
                          : MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      ),
                      hoverColor: AppTokens.hoverBg,
                    ),
                    constraints: BoxConstraints(
                      minWidth: isTouchLayout(context) ? 44 : 32,
                      minHeight: isTouchLayout(context) ? 44 : 32,
                    ),
                    onPressed: widget.onClose,
                    icon: Icon(LucideIcons.x, color: AppTokens.inkMuted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppTokens.borderSubtle),
            if (note == null || node == null)
              Padding(
                padding: const EdgeInsets.all(AppTokens.space4),
                child: Text(
                  l10n.panelNoNote,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkMuted,
                  ),
                ),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.space4,
                  AppTokens.space4,
                  AppTokens.space4,
                  AppTokens.space2,
                ),
                child: Text(
                  note.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: AppTokens.textSection,
                    weight: FontWeight.w700,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.space4,
                  0,
                  AppTokens.space4,
                  AppTokens.space3,
                ),
                child: Wrap(
                  spacing: AppTokens.space1,
                  runSpacing: AppTokens.space1,
                  children: [
                    _tabChip(l10n.panelBacklinks, _PanelTab.backlinks),
                    _tabChip(l10n.panelOutgoing, _PanelTab.outgoing),
                    _tabChip(l10n.panelUnlinked, _PanelTab.unlinked),
                    _tabChip(l10n.panelOutline, _PanelTab.outline),
                    _tabChip(l10n.panelProperties, _PanelTab.properties),
                    _tabChip(l10n.panelTags, _PanelTab.tags),
                    _tabChip(l10n.panelLocalGraph, _PanelTab.localGraph),
                  ],
                ),
              ),
              Divider(height: 1, color: AppTokens.borderSubtle),
              Flexible(child: _buildTab(l10n, controller, node, note)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tabChip(String label, _PanelTab tab) {
    final active = _tab == tab;
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      hoverColor: AppTokens.hoverBg,
      onTap: () => setState(() => _tab = tab),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: active ? AppTokens.activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        child: Text(
          label,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: active ? AppTokens.accentPrimary : AppTokens.inkSecondary,
            weight: active ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _empty(String label) {
    return Padding(
      padding: const EdgeInsets.all(AppTokens.space4),
      child: Text(
        label,
        style: AppTheme.ui(size: AppTokens.textMeta, color: AppTokens.inkMuted),
      ),
    );
  }

  Widget _tile({
    required String title,
    String? subtitle,
    String? trailing,
    VoidCallback? onTap,
    VoidCallback? onDelete,
  }) {
    return InkWell(
      onTap: onTap,
      hoverColor: AppTokens.hoverBg,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space4,
          vertical: AppTokens.space3,
        ),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(size: AppTokens.textBody),
                  ),
                  if (subtitle != null && subtitle.trim().isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null)
              Text(
                trailing,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                  tabular: true,
                ),
              ),
            if (onDelete != null)
              IconButton(
                tooltip: AppLocalizations.of(context)?.removeProperty,
                iconSize: AppTokens.iconSm,
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                  tapTargetSize: isTouchLayout(context)
                      ? MaterialTapTargetSize.padded
                      : MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  ),
                  hoverColor: AppTokens.hoverBg,
                ),
                constraints: BoxConstraints(
                  minWidth: isTouchLayout(context) ? 44 : 32,
                  minHeight: isTouchLayout(context) ? 44 : 32,
                ),
                onPressed: onDelete,
                icon: Icon(LucideIcons.trash2, color: AppTokens.inkMuted),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTab(
    AppLocalizations l10n,
    WorkspaceController controller,
    GraphNode node,
    NoteDocument note,
  ) {
    switch (_tab) {
      case _PanelTab.backlinks:
        if (_backlinks.isEmpty) return _empty(l10n.panelEmpty);
        return ListView(
          shrinkWrap: true,
          children: [
            for (final entry in _backlinks)
              _tile(
                title: entry.sourceTitle,
                subtitle: entry.context.isNotEmpty
                    ? entry.context
                    : l10n.backlinkFrom(entry.sourcePath),
                trailing: entry.relationType,
                onTap: () {
                  widget.onClose();
                  controller.openNoteByPath(entry.sourcePath);
                },
              ),
          ],
        );
      case _PanelTab.outgoing:
        if (_outgoing.isEmpty) return _empty(l10n.panelEmpty);
        return ListView(
          shrinkWrap: true,
          children: [
            for (final entry in _outgoing)
              _tile(
                title: entry.resolvedPath ?? entry.target,
                subtitle: entry.resolvedPath == null
                    ? l10n.panelUnresolved
                    : (entry.context.isNotEmpty ? entry.context : entry.target),
                trailing: entry.relationType,
                onTap: entry.resolvedPath == null
                    ? null
                    : () {
                        widget.onClose();
                        controller.openNoteByPath(entry.resolvedPath!);
                      },
              ),
          ],
        );
      case _PanelTab.unlinked:
        if (_unlinked.isEmpty) return _empty(l10n.panelEmpty);
        return ListView(
          shrinkWrap: true,
          children: [
            for (final entry in _unlinked)
              _tile(
                title: entry.title,
                subtitle: entry.lineText,
                trailing: entry.path,
                onTap: () {
                  widget.onClose();
                  controller.openNoteByPath(entry.path);
                },
              ),
          ],
        );
      case _PanelTab.outline:
        if (_outline.isEmpty) return _empty(l10n.panelEmpty);
        return ListView(
          shrinkWrap: true,
          children: [
            for (final entry in _outline)
              InkWell(
                hoverColor: AppTokens.hoverBg,
                onTap: () {
                  widget.onClose();
                  controller.selectNode(node.id, openDrawer: true);
                  controller.requestJumpToHeading(entry.text);
                },
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppTokens.space4 + (entry.level - 1).clamp(0, 5) * 12.0,
                    AppTokens.space2 + 2,
                    AppTokens.space4,
                    AppTokens.space2 + 2,
                  ),
                  child: Text(
                    entry.text,
                    style: AppTheme.ui(
                      size: entry.level <= 1
                          ? AppTokens.textBody
                          : AppTokens.textMeta,
                      weight: entry.level <= 1
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: entry.level <= 2
                          ? AppTokens.inkPrimary
                          : AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ),
          ],
        );
      case _PanelTab.properties:
        return _buildProperties(l10n, controller, note);
      case _PanelTab.tags:
        if (!_tagsLoaded) {
          return const Padding(
            padding: EdgeInsets.all(AppTokens.space4),
            child: Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        if (_tags.isEmpty) return _empty(l10n.panelEmpty);
        return ListView(
          shrinkWrap: true,
          children: [
            for (final tag in _tags)
              _tile(
                title: '#${tag.tag}',
                onTap: () => controller.toggleTagFilter(tag.tag),
                trailing: controller.activeTag == tag.tag
                    ? '${tag.count} · ${l10n.tagFilterHint}'
                    : '${tag.count}',
              ),
          ],
        );
      case _PanelTab.localGraph:
        final neighbors = controller.graph.neighborsOf(node.id).toList();
        if (neighbors.isEmpty) return _empty(l10n.panelEmpty);
        final nodes =
            neighbors
                .map((id) => controller.graph.nodes[id])
                .whereType<GraphNode>()
                .toList()
              ..sort((a, b) => b.degree.compareTo(a.degree));
        return ListView(
          shrinkWrap: true,
          children: [
            for (final neighbor in nodes)
              _tile(
                title: neighbor.label,
                subtitle: neighbor.isGhost ? l10n.missingNoteBanner : null,
                trailing: '${neighbor.degree}',
                onTap: neighbor.isGhost
                    ? null
                    : () {
                        widget.onClose();
                        controller.selectNode(neighbor.id);
                      },
              ),
          ],
        );
    }
  }

  String _formatPropertyValue(Object? value) {
    if (value == null) return '';
    if (value is List) return value.map((item) => '$item').join(', ');
    return '$value';
  }

  Widget _buildProperties(
    AppLocalizations l10n,
    WorkspaceController controller,
    NoteDocument note,
  ) {
    final entries = note.frontmatter.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      children: [
        if (entries.isEmpty)
          _empty(l10n.panelEmpty)
        else
          for (final entry in entries)
            _tile(
              title: entry.key,
              subtitle: _formatPropertyValue(entry.value),
              onTap: () =>
                  _editPropertyDialog(controller, entry.key, entry.value),
              onDelete: () => controller.removeSelectedNoteProperty(entry.key),
            ),
        Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => _addPropertyDialog(controller),
              icon: const Icon(LucideIcons.plus, size: AppTokens.iconSm),
              label: Text(l10n.addProperty),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _editPropertyDialog(
    WorkspaceController controller,
    String key,
    Object? currentValue,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final textController = TextEditingController(
      text: _formatPropertyValue(currentValue),
    );
    final isList = currentValue is List;
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(key),
        content: TextField(
          controller: textController,
          autofocus: true,
          maxLines: 2,
          decoration: InputDecoration(labelText: l10n.propertyValue),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(textController.text),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 500),
      textController.dispose,
    );
    if (saved == null) return;
    if (isList) {
      final items = saved
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList();
      await controller.setSelectedNoteProperty(key, items);
    } else if (currentValue is bool) {
      await controller.setSelectedNoteProperty(
        key,
        saved.trim().toLowerCase() == 'true',
      );
    } else if (currentValue is num) {
      await controller.setSelectedNoteProperty(
        key,
        num.tryParse(saved.trim()) ?? saved.trim(),
      );
    } else {
      await controller.setSelectedNoteProperty(key, saved.trim());
    }
  }

  Future<void> _addPropertyDialog(WorkspaceController controller) async {
    final l10n = AppLocalizations.of(context)!;
    final keyController = TextEditingController();
    final valueController = TextEditingController();
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.newPropertyDialogTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey<String>('add-property-key'),
              controller: keyController,
              autofocus: true,
              decoration: InputDecoration(labelText: l10n.propertyKey),
            ),
            const SizedBox(height: AppTokens.space2),
            TextField(
              key: const ValueKey<String>('add-property-value'),
              controller: valueController,
              decoration: InputDecoration(labelText: l10n.propertyValue),
              onSubmitted: (_) => Navigator.of(
                context,
              ).pop((keyController.text.trim(), valueController.text.trim())),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context)
                .pop((keyController.text.trim(), valueController.text.trim())),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 500),
      keyController.dispose,
    );
    Future<void>.delayed(
      const Duration(milliseconds: 500),
      valueController.dispose,
    );
    if (result == null || result.$1.isEmpty) return;
    await controller.setSelectedNoteProperty(result.$1, result.$2);
  }
}
