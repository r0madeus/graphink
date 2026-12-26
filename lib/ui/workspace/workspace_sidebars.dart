import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../../core/workspace_v2.dart';
import '../../graph/graph_models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/workspace_controller.dart';
import '../../state/workspace_session.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';
import '../file_explorer.dart';

/// Left sidebar with Files / Search / Bookmarks tabs.
class WorkspaceLeftSidebar extends StatelessWidget {
  const WorkspaceLeftSidebar({
    required this.controller,
    required this.session,
    required this.l10n,
    required this.onOpenVault,
    this.onOpenInNewTab,
    this.onOpenToRight,
  });

  final WorkspaceController controller;
  final WorkspaceSession session;
  final AppLocalizations l10n;
  final VoidCallback onOpenVault;
  final ValueChanged<String>? onOpenInNewTab;
  final ValueChanged<String>? onOpenToRight;

  @override
  Widget build(BuildContext context) {
    final section = session.state.leftSidebarSection;
    return Container(
      decoration: const BoxDecoration(
        color: AppTokens.surface,
        border: Border(right: BorderSide(color: AppTokens.border, width: 1)),
      ),
      child: Column(
        children: [
          Container(
            height: 34,
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppTokens.border, width: 1),
              ),
            ),
            child: Row(
              children: [
                _SidebarTab(
                  icon: LucideIcons.files,
                  label: l10n.sidebarFiles,
                  selected: section == WorkspaceLeftSection.files,
                  onTap: () =>
                      session.setLeftSection(WorkspaceLeftSection.files),
                ),
                _SidebarTab(
                  icon: LucideIcons.search,
                  label: l10n.sidebarSearch,
                  selected: section == WorkspaceLeftSection.search,
                  onTap: () =>
                      session.setLeftSection(WorkspaceLeftSection.search),
                ),
                _SidebarTab(
                  icon: LucideIcons.bookmark,
                  label: l10n.sidebarBookmarks,
                  selected: section == WorkspaceLeftSection.bookmarks,
                  onTap: () =>
                      session.setLeftSection(WorkspaceLeftSection.bookmarks),
                ),
              ],
            ),
          ),
          Expanded(child: _buildContent(context, section)),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context, WorkspaceLeftSection section) {
    switch (section) {
      case WorkspaceLeftSection.files:
        return FileExplorerSidebar(
          controller: controller,
          width: double.infinity,
          onClose: () => session.toggleLeftSidebar(visible: false),
          onOpenVault: onOpenVault,
          onOpenInNewTab: onOpenInNewTab,
          onOpenToRight: onOpenToRight,
        );
      case WorkspaceLeftSection.search:
        return WorkspaceSearchSidebar(controller: controller, l10n: l10n);
      case WorkspaceLeftSection.bookmarks:
        return WorkspaceBookmarksSidebar(controller: controller, l10n: l10n);
    }
  }
}

class _SidebarTab extends StatelessWidget {
  const _SidebarTab({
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
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 42,
          height: 34,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? AppTokens.inkPrimary : Colors.transparent,
                width: 1.5,
              ),
            ),
          ),
          child: Icon(
            icon,
            size: 15,
            color: selected ? AppTokens.inkPrimary : AppTokens.inkMuted,
          ),
        ),
      ),
    );
  }
}

class WorkspaceSearchSidebar extends StatefulWidget {
  const WorkspaceSearchSidebar({
    required this.controller,
    required this.l10n,
    super.key,
  });

  final WorkspaceController controller;
  final AppLocalizations l10n;

  @override
  State<WorkspaceSearchSidebar> createState() => _WorkspaceSearchSidebarState();
}

class _WorkspaceSearchSidebarState extends State<WorkspaceSearchSidebar> {
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;
  int _requestId = 0;
  List<({String path, String title, String snippet})> _results = const [];
  bool _searching = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () => _run(value));
  }

  Future<void> _run(String raw) async {
    final query = raw.trim();
    final requestId = ++_requestId;
    if (query.isEmpty) {
      if (mounted) {
        setState(() {
          _results = const [];
          _searching = false;
        });
      }
      return;
    }
    setState(() => _searching = true);
    try {
      final response = await widget.controller.searchNotes(query, limit: 50);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _searching = false;
        _results = response.hits
            .map(
              (hit) => (
                path: hit.path,
                title: hit.path,
                snippet: hit.lineText.trim(),
              ),
            )
            .toList(growable: false);
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _searching = false;
        _results = const [];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppTokens.space2),
          child: TextField(
            controller: _query,
            onChanged: _onChanged,
            style: AppTheme.ui(size: AppTokens.textMeta),
            decoration: InputDecoration(
              isDense: true,
              hintText: l10n.searchSidebarHint,
              prefixIcon: const Icon(LucideIcons.search, size: 14),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 30,
                minHeight: 30,
              ),
            ),
          ),
        ),
        Expanded(
          child: _query.text.trim().isEmpty
              ? _SidebarMessage(text: l10n.searchEmptyHint)
              : _searching && _results.isEmpty
              ? const Center(
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 1.5),
                  ),
                )
              : _results.isEmpty
              ? _SidebarMessage(text: l10n.relationQueryEmpty)
              : ListView.builder(
                  itemCount: _results.length,
                  itemBuilder: (context, index) {
                    final result = _results[index];
                    return InkWell(
                      onTap: () => widget.controller.openNoteByPath(
                        result.path,
                        openDrawer: true,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space3,
                          vertical: AppTokens.space2,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.basenameWithoutExtension(result.title),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.ui(
                                size: AppTokens.textMeta,
                                weight: FontWeight.w600,
                              ),
                            ),
                            if (result.snippet.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                result.snippet,
                                maxLines: 2,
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
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class WorkspaceBookmarksSidebar extends StatelessWidget {
  const WorkspaceBookmarksSidebar({
    required this.controller,
    required this.l10n,
  });

  final WorkspaceController controller;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final paths = controller.bookmarkPaths;
    if (paths.isEmpty) {
      return _SidebarMessage(text: l10n.bookmarksEmpty);
    }
    return ListView.builder(
      itemCount: paths.length,
      itemBuilder: (context, index) {
        final path = paths[index];
        return InkWell(
          onTap: () => controller.openNoteByPath(path, openDrawer: true),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space2,
            ),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.bookmark,
                  size: 13,
                  color: AppTokens.inkMuted,
                ),
                const SizedBox(width: AppTokens.space2),
                Expanded(
                  child: Text(
                    p.basenameWithoutExtension(path),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(size: AppTokens.textMeta),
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

/// Right sidebar with Backlinks / Outgoing / Outline / Tags / Properties.
class WorkspaceRightSidebar extends StatelessWidget {
  const WorkspaceRightSidebar({
    required this.controller,
    required this.session,
    required this.l10n,
  });

  final WorkspaceController controller;
  final WorkspaceSession session;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final panel = session.state.rightSidebarPanel;
    final node = controller.selectedNode;
    final pinnedPath = session.state.pinnedSidebarNotePath;
    final pinnedNote = pinnedPath == null
        ? null
        : controller.snapshot.notes
              .where((note) => note.relativePath == pinnedPath)
              .cast<dynamic>()
              .firstOrNull;
    return Container(
      decoration: const BoxDecoration(
        color: AppTokens.surface,
        border: Border(left: BorderSide(color: AppTokens.border, width: 1)),
      ),
      child: Column(
        children: [
          if (pinnedNote != null)
            Expanded(
              flex: 4,
              child: Column(
                children: [
                  Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space2,
                    ),
                    decoration: const BoxDecoration(
                      color: AppTokens.elevated,
                      border: Border(
                        bottom: BorderSide(color: AppTokens.border, width: 1),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.bookmark,
                          size: 12,
                          color: AppTokens.inkSecondary,
                        ),
                        const SizedBox(width: AppTokens.space1),
                        Expanded(
                          child: Text(
                            l10n.pinnedNoteTitle,
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              weight: FontWeight.w600,
                              color: AppTokens.inkSecondary,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: session.closePinnedSidebarNote,
                          child: const Icon(
                            LucideIcons.x,
                            size: 12,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppTokens.space3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pinnedNote.title as String,
                            style: AppTheme.ui(
                              size: AppTokens.textSection,
                              weight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: AppTokens.space2),
                          SelectableText(
                            pinnedNote.body as String,
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              color: AppTokens.inkSecondary,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (pinnedNote != null) const Divider(height: 1),
          Container(
            height: 34,
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppTokens.border, width: 1),
              ),
            ),
            child: Row(
              children: [
                _RightPanelTab(
                  icon: LucideIcons.link2,
                  tooltip: l10n.panelBacklinks,
                  selected: panel == WorkspaceRightPanel.backlinks,
                  onTap: () =>
                      session.setRightPanel(WorkspaceRightPanel.backlinks),
                ),
                _RightPanelTab(
                  icon: LucideIcons.arrowUpRight,
                  tooltip: l10n.panelOutgoing,
                  selected: panel == WorkspaceRightPanel.outgoing,
                  onTap: () =>
                      session.setRightPanel(WorkspaceRightPanel.outgoing),
                ),
                _RightPanelTab(
                  icon: LucideIcons.files,
                  tooltip: l10n.panelOutline,
                  selected: panel == WorkspaceRightPanel.outline,
                  onTap: () =>
                      session.setRightPanel(WorkspaceRightPanel.outline),
                ),
                _RightPanelTab(
                  icon: LucideIcons.folder,
                  tooltip: l10n.panelTags,
                  selected: panel == WorkspaceRightPanel.tags,
                  onTap: () => session.setRightPanel(WorkspaceRightPanel.tags),
                ),
                _RightPanelTab(
                  icon: LucideIcons.slidersHorizontal,
                  tooltip: l10n.panelProperties,
                  selected: panel == WorkspaceRightPanel.properties,
                  onTap: () =>
                      session.setRightPanel(WorkspaceRightPanel.properties),
                ),
              ],
            ),
          ),
          Expanded(
            child: node == null
                ? _SidebarMessage(text: l10n.panelNoNote)
                : _buildPanel(node, panel),
          ),
        ],
      ),
    );
  }

  Widget _buildPanel(GraphNode node, WorkspaceRightPanel panel) {
    switch (panel) {
      case WorkspaceRightPanel.backlinks:
        final edges = controller.graph.incoming[node.id] ?? const <GraphEdge>[];
        if (edges.isEmpty) return _SidebarMessage(text: l10n.panelEmpty);
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
          children: [
            for (final edge in edges)
              _PanelRow(
                title:
                    controller.graph.nodes[edge.sourceId]?.label ??
                    edge.sourceId,
                subtitle: edge.displayLabel,
                onTap: () => controller.selectNode(edge.sourceId),
              ),
          ],
        );
      case WorkspaceRightPanel.outgoing:
        final edges = controller.graph.outgoing[node.id] ?? const <GraphEdge>[];
        if (edges.isEmpty) return _SidebarMessage(text: l10n.panelEmpty);
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
          children: [
            for (final edge in edges)
              _PanelRow(
                title:
                    controller.graph.nodes[edge.targetId]?.label ??
                    edge.targetId,
                subtitle: edge.displayLabel,
                onTap: () => controller.selectNode(edge.targetId),
              ),
          ],
        );
      case WorkspaceRightPanel.outline:
        final headings = _headings(node.note?.body ?? '');
        if (headings.isEmpty) return _SidebarMessage(text: l10n.panelEmpty);
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
          children: [
            for (final heading in headings)
              Padding(
                padding: EdgeInsets.only(
                  left: AppTokens.space2 + (heading.level - 1) * 12.0,
                  right: AppTokens.space2,
                  top: 4,
                  bottom: 4,
                ),
                child: Text(
                  heading.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    weight: heading.level == 1
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: AppTokens.inkSecondary,
                  ),
                ),
              ),
          ],
        );
      case WorkspaceRightPanel.tags:
        final tags = controller.graph.tags.toList()..sort();
        if (tags.isEmpty) return _SidebarMessage(text: l10n.panelEmpty);
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
          children: [
            for (final tag in tags)
              _PanelRow(
                title: '#$tag',
                onTap: () => controller.toggleTagFilter(tag),
              ),
          ],
        );
      case WorkspaceRightPanel.properties:
        final props = node.note?.frontmatter.entries.toList() ?? const [];
        if (props.isEmpty) return _SidebarMessage(text: l10n.panelEmpty);
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
          children: [
            for (final entry in props)
              _PanelRow(title: entry.key, subtitle: '${entry.value}'),
          ],
        );
    }
  }

  static List<({int level, String text})> _headings(String body) {
    final result = <({int level, String text})>[];
    for (final line in body.split('\n')) {
      final match = RegExp(r'^(#{1,6})\s+(.+)$').firstMatch(line.trim());
      if (match == null) continue;
      result.add((level: match.group(1)!.length, text: match.group(2)!));
    }
    return result;
  }
}

class _RightPanelTab extends StatelessWidget {
  const _RightPanelTab({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 38,
          height: 34,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? AppTokens.inkPrimary : Colors.transparent,
                width: 1.5,
              ),
            ),
          ),
          child: Icon(
            icon,
            size: 15,
            color: selected ? AppTokens.inkPrimary : AppTokens.inkMuted,
          ),
        ),
      ),
    );
  }
}

class _PanelRow extends StatelessWidget {
  const _PanelRow({required this.title, this.subtitle, this.onTap});

  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: AppTokens.space2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                maxLines: 2,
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
    );
  }
}

class _SidebarMessage extends StatelessWidget {
  const _SidebarMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.space4),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkMuted,
            height: 1.4,
          ),
        ),
      ),
    );
  }
}
