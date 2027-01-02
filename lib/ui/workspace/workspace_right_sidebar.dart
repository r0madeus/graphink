part of 'workspace_sidebars.dart';

/// Right sidebar with Backlinks / Outgoing / Outline / Tags / Properties
/// plus module/plugin contributed panels.
class WorkspaceRightSidebar extends StatefulWidget {
  const WorkspaceRightSidebar({
    required this.controller,
    required this.session,
    required this.l10n,
    this.extraPanels = const <SidebarPanelContribution>[],
    super.key,
  });

  final WorkspaceController controller;
  final WorkspaceSession session;
  final AppLocalizations l10n;
  final List<SidebarPanelContribution> extraPanels;

  @override
  State<WorkspaceRightSidebar> createState() => _WorkspaceRightSidebarState();
}

class _WorkspaceRightSidebarState extends State<WorkspaceRightSidebar> {
  String? _activeExtraPanelId;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final session = widget.session;
    final l10n = widget.l10n;
    final panel = session.state.rightSidebarPanel;
    final node = controller.selectedNode;
    final activeExtra = _activeExtraPanelId == null
        ? null
        : widget.extraPanels
              .where((item) => item.id == _activeExtraPanelId)
              .firstOrNull;
    final pinnedPath = session.state.pinnedSidebarNotePath;
    final pinnedNote = pinnedPath == null
        ? null
        : controller.snapshot.notes
              .where((note) => note.relativePath == pinnedPath)
              .cast<dynamic>()
              .firstOrNull;
    final touch = isTouchLayout(context);
    return Container(
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(
          left: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
        ),
      ),
      child: Column(
        children: [
          if (pinnedNote != null)
            Expanded(
              flex: 4,
              child: Column(
                children: [
                  Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space3,
                    ),
                    decoration: BoxDecoration(
                      color: AppTokens.elevated.withValues(alpha: 0.7),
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
                          LucideIcons.bookmark,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkSecondary,
                        ),
                        const SizedBox(width: AppTokens.space1 + 2),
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
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusSm,
                          ),
                          hoverColor: AppTokens.hoverBg,
                          onTap: session.closePinnedSidebarNote,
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
          if (pinnedNote != null)
            Divider(height: 1, color: AppTokens.borderSubtle),
          Container(
            height: touch
                ? AppTokens.mobileTopBarHeight
                : AppTokens.topBarHeight,
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.space1),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
              ),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _RightPanelTab(
                    icon: LucideIcons.link2,
                    tooltip: l10n.panelBacklinks,
                    touch: touch,
                    selected:
                        activeExtra == null &&
                        panel == WorkspaceRightPanel.backlinks,
                    onTap: () {
                      setState(() => _activeExtraPanelId = null);
                      session.setRightPanel(WorkspaceRightPanel.backlinks);
                    },
                  ),
                  _RightPanelTab(
                    icon: LucideIcons.fileText,
                    tooltip: l10n.panelFootnotes,
                    touch: touch,
                    selected:
                        activeExtra == null &&
                        panel == WorkspaceRightPanel.footnotes,
                    onTap: () {
                      setState(() => _activeExtraPanelId = null);
                      session.setRightPanel(WorkspaceRightPanel.footnotes);
                    },
                  ),
                  _RightPanelTab(
                    icon: LucideIcons.arrowUpRight,
                    tooltip: l10n.panelOutgoing,
                    touch: touch,
                    selected:
                        activeExtra == null &&
                        panel == WorkspaceRightPanel.outgoing,
                    onTap: () {
                      setState(() => _activeExtraPanelId = null);
                      session.setRightPanel(WorkspaceRightPanel.outgoing);
                    },
                  ),
                  _RightPanelTab(
                    icon: LucideIcons.listTree,
                    tooltip: l10n.panelOutline,
                    touch: touch,
                    selected:
                        activeExtra == null &&
                        panel == WorkspaceRightPanel.outline,
                    onTap: () {
                      setState(() => _activeExtraPanelId = null);
                      session.setRightPanel(WorkspaceRightPanel.outline);
                    },
                  ),
                  _RightPanelTab(
                    icon: LucideIcons.hash,
                    tooltip: l10n.panelTags,
                    touch: touch,
                    selected:
                        activeExtra == null &&
                        panel == WorkspaceRightPanel.tags,
                    onTap: () {
                      setState(() => _activeExtraPanelId = null);
                      session.setRightPanel(WorkspaceRightPanel.tags);
                    },
                  ),
                  _RightPanelTab(
                    icon: LucideIcons.slidersHorizontal,
                    tooltip: l10n.panelProperties,
                    touch: touch,
                    selected:
                        activeExtra == null &&
                        panel == WorkspaceRightPanel.properties,
                    onTap: () {
                      setState(() => _activeExtraPanelId = null);
                      session.setRightPanel(WorkspaceRightPanel.properties);
                    },
                  ),
                  for (final extra in widget.extraPanels)
                    _RightPanelTab(
                      icon: extra.icon,
                      tooltip: extra.labelBuilder(l10n),
                      touch: touch,
                      selected: activeExtra?.id == extra.id,
                      onTap: () =>
                          setState(() => _activeExtraPanelId = extra.id),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: activeExtra != null
                ? activeExtra.builder(context, l10n)
                : panel == WorkspaceRightPanel.tags
                ? _TagsPanel(controller: controller, l10n: l10n)
                : node == null
                ? _SidebarMessage(text: l10n.panelNoNote)
                : _buildPanel(node, panel),
          ),
        ],
      ),
    );
  }

  Widget _buildPanel(GraphNode node, WorkspaceRightPanel panel) {
    final controller = widget.controller;
    final l10n = widget.l10n;
    switch (panel) {
      case WorkspaceRightPanel.backlinks:
        return _BacklinksPanel(controller: controller, node: node, l10n: l10n);
      case WorkspaceRightPanel.footnotes:
        return _FootnotesPanel(controller: controller, node: node, l10n: l10n);
      case WorkspaceRightPanel.outgoing:
        return _OutgoingPanel(controller: controller, node: node, l10n: l10n);
      case WorkspaceRightPanel.outline:
        return _OutlinePanel(controller: controller, node: node, l10n: l10n);
      case WorkspaceRightPanel.tags:
        return _TagsPanel(controller: controller, l10n: l10n);
      case WorkspaceRightPanel.properties:
        if (node.note == null) return _SidebarMessage(text: l10n.panelEmpty);
        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppTokens.space2),
          child: NotePropertiesPanel(controller: controller, node: node),
        );
    }
  }
}

class _OutgoingPanel extends StatefulWidget {
  const _OutgoingPanel({
    required this.controller,
    required this.node,
    required this.l10n,
  });

  final WorkspaceController controller;
  final GraphNode node;
  final AppLocalizations l10n;

  @override
  State<_OutgoingPanel> createState() => _OutgoingPanelState();
}

class _OutgoingPanelState extends State<_OutgoingPanel> {
  String? _loadedNodeId;
  DateTime? _loadedScannedAt;
  int _seq = 0;
  List<({String title, String? subtitle, VoidCallback onTap})> _items =
      const [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant _OutgoingPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_loadedNodeId != widget.node.id ||
        _loadedScannedAt != widget.controller.snapshot.scannedAt) {
      _refresh();
    }
  }

  List<({String title, String? subtitle, VoidCallback onTap})> _fallback() {
    final controller = widget.controller;
    final edges =
        controller.graph.outgoing[widget.node.id] ?? const <GraphEdge>[];
    return [
      for (final edge in edges)
        (
          title: controller.graph.nodes[edge.targetId]?.label ?? edge.targetId,
          subtitle: edge.displayLabel,
          onTap: () => controller.selectNode(edge.targetId),
        ),
    ];
  }

  void _refresh() {
    final controller = widget.controller;
    final node = widget.node;
    _loadedNodeId = node.id;
    _loadedScannedAt = controller.snapshot.scannedAt;
    final seq = ++_seq;
    _items = _fallback();

    final note = node.note;
    if (!controller.snapshot.isSample && note != null && !note.isInMemory) {
      unawaited(
        controller
            .outgoingLinksFor(note.relativePath)
            .then((entries) {
              if (!mounted || seq != _seq) return;
              if (entries.isEmpty && _items.isNotEmpty) return;
              setState(() {
                _items = [
                  for (final entry in entries)
                    (
                      title: entry.alias?.isNotEmpty == true
                          ? entry.alias!
                          : entry.target,
                      subtitle: entry.relationType,
                      onTap: () {
                        if (entry.resolvedPath != null) {
                          controller.openNoteByPath(
                            entry.resolvedPath!,
                            openDrawer: true,
                          );
                        } else {
                          controller.navigateToWikilink(entry.target);
                        }
                      },
                    ),
                ];
              });
            })
            .catchError((_) {}),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return _SidebarMessage(text: widget.l10n.panelEmpty);
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
      children: [
        for (final item in _items)
          _PanelRow(
            title: item.title,
            subtitle: item.subtitle,
            onTap: item.onTap,
          ),
      ],
    );
  }
}

class _OutlinePanel extends StatefulWidget {
  const _OutlinePanel({
    required this.controller,
    required this.node,
    required this.l10n,
  });

  final WorkspaceController controller;
  final GraphNode node;
  final AppLocalizations l10n;

  @override
  State<_OutlinePanel> createState() => _OutlinePanelState();
}

class _OutlinePanelState extends State<_OutlinePanel> {
  String? _loadedNodeId;
  DateTime? _loadedScannedAt;
  int _seq = 0;
  List<({int level, String text})> _headings = const [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant _OutlinePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_loadedNodeId != widget.node.id ||
        _loadedScannedAt != widget.controller.snapshot.scannedAt) {
      _refresh();
    }
  }

  static List<({int level, String text})> _parseHeadingsFallback(String body) {
    final result = <({int level, String text})>[];
    var inCodeFence = false;
    for (final line in body.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inCodeFence = !inCodeFence;
        continue;
      }
      if (inCodeFence) continue;
      final match = RegExp(r'^(#{1,6})\s+(.+)$').firstMatch(trimmed);
      if (match == null) continue;
      result.add((level: match.group(1)!.length, text: match.group(2)!));
    }
    return result;
  }

  void _refresh() {
    final controller = widget.controller;
    final node = widget.node;
    _loadedNodeId = node.id;
    _loadedScannedAt = controller.snapshot.scannedAt;
    final seq = ++_seq;
    _headings = _parseHeadingsFallback(node.note?.body ?? '');

    final note = node.note;
    if (!controller.snapshot.isSample && note != null && !note.isInMemory) {
      unawaited(
        controller
            .outlineFor(note.relativePath)
            .then((entries) {
              if (!mounted || seq != _seq) return;
              setState(() {
                _headings = [
                  for (final entry in entries)
                    (level: entry.level, text: entry.text),
                ];
              });
            })
            .catchError((_) {}),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_headings.isEmpty) return _SidebarMessage(text: widget.l10n.panelEmpty);
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
      children: [
        for (final heading in _headings)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space2,
              vertical: 1,
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              onTap: () {
                widget.controller.selectNode(widget.node.id, openDrawer: true);
                widget.controller.requestJumpToHeading(heading.text);
              },
              child: Padding(
                padding: EdgeInsets.only(
                  left: AppTokens.space2 + 2 + (heading.level - 1) * 12.0,
                  right: AppTokens.space2 + 2,
                  top: 7,
                  bottom: 7,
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
            ),
          ),
      ],
    );
  }
}

class _TagsPanel extends StatefulWidget {
  const _TagsPanel({required this.controller, required this.l10n});

  final WorkspaceController controller;
  final AppLocalizations l10n;

  @override
  State<_TagsPanel> createState() => _TagsPanelState();
}

class _TagsPanelState extends State<_TagsPanel> {
  DateTime? _loadedScannedAt;
  int _seq = 0;
  List<({String tag, int count})> _tags = const [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant _TagsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_loadedScannedAt != widget.controller.snapshot.scannedAt) {
      _refresh();
    }
  }

  List<({String tag, int count})> _fallback() {
    final counts = <String, int>{};
    for (final note in widget.controller.snapshot.notes) {
      for (final tag in note.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final keys = counts.keys.toList()..sort();
    return [for (final key in keys) (tag: key, count: counts[key]!)];
  }

  void _refresh() {
    final controller = widget.controller;
    _loadedScannedAt = controller.snapshot.scannedAt;
    final seq = ++_seq;
    _tags = _fallback();

    if (!controller.snapshot.isSample) {
      unawaited(
        controller
            .tagsWithCounts()
            .then((entries) {
              if (!mounted || seq != _seq) return;
              setState(() {
                _tags = [
                  for (final entry in entries)
                    (tag: entry.tag, count: entry.count),
                ];
              });
            })
            .catchError((_) {}),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_tags.isEmpty) return _SidebarMessage(text: widget.l10n.panelEmpty);
    final activeTag = widget.controller.activeTag;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
      children: [
        for (final entry in _tags)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space2,
              vertical: 1,
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              onTap: () => widget.controller.toggleTagFilter(entry.tag),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2 + 2,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: activeTag == entry.tag
                      ? AppTokens.activeBg
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '#${entry.tag}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          weight: activeTag == entry.tag
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: activeTag == entry.tag
                              ? AppTokens.accentPrimary
                              : AppTokens.inkPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppTokens.space2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTokens.elevated.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusFull,
                        ),
                      ),
                      child: Text(
                        '${entry.count}',
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight: FontWeight.w600,
                          color: AppTokens.inkMuted,
                          tabular: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _FootnotesPanel extends StatelessWidget {
  const _FootnotesPanel({
    required this.controller,
    required this.node,
    required this.l10n,
  });

  final WorkspaceController controller;
  final GraphNode node;
  final AppLocalizations l10n;

  List<({String id, String text, int line})> _parse(String body) {
    final result = <({String id, String text, int line})>[];
    final defRe = RegExp(r'^\s*\[\^([^\]]+)\]:\s*(.+)$');
    var inFence = false;
    final lines = body.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trimLeft();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inFence = !inFence;
        continue;
      }
      if (inFence) continue;
      final match = defRe.firstMatch(lines[i]);
      if (match != null) {
        result.add((
          id: match.group(1)!.trim(),
          text: match.group(2)!.trim(),
          line: i,
        ));
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final footnotes = _parse(node.note?.body ?? '');
    if (footnotes.isEmpty) {
      return _SidebarMessage(text: l10n.panelEmpty);
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
      children: [
        for (final footnote in footnotes)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space2,
              vertical: 1,
            ),
            child: InkWell(
              key: ValueKey<String>('footnote-${footnote.id}'),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              onTap: () {
                controller.selectNode(node.id, openDrawer: true);
                controller.requestJumpToLine(footnote.line + 1);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: AppTokens.space2,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '[${footnote.id}] ',
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        weight: FontWeight.w600,
                        color: AppTokens.accentPrimary,
                        tabular: true,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        footnote.text,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkSecondary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _BacklinksPanel extends StatefulWidget {
  const _BacklinksPanel({
    required this.controller,
    required this.node,
    required this.l10n,
  });

  final WorkspaceController controller;
  final GraphNode node;
  final AppLocalizations l10n;

  @override
  State<_BacklinksPanel> createState() => _BacklinksPanelState();
}

class _BacklinksPanelState extends State<_BacklinksPanel> {
  final TextEditingController _filterController = TextEditingController();
  String _filter = '';
  String? _loadedNodeId;
  DateTime? _loadedScannedAt;
  List<GraphNode> _unlinked = const <GraphNode>[];
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _refreshUnlinked();
  }

  @override
  void didUpdateWidget(covariant _BacklinksPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_loadedNodeId != widget.node.id) {
      _filter = '';
      _filterController.clear();
      _refreshUnlinked();
    } else if (_loadedScannedAt != widget.controller.snapshot.scannedAt) {
      _refreshUnlinked();
    }
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  void _refreshUnlinked() {
    final controller = widget.controller;
    final node = widget.node;
    _loadedNodeId = node.id;
    _loadedScannedAt = controller.snapshot.scannedAt;
    final seq = ++_requestSeq;

    final note = node.note;
    if (!controller.snapshot.isSample && note != null && !note.isInMemory) {
      unawaited(
        controller
            .unlinkedMentionsFor(note.relativePath)
            .then((mentions) {
              if (!mounted || seq != _requestSeq) return;
              final byPath = <String, GraphNode>{
                for (final item in controller.graph.nodes.values)
                  if (item.note != null) item.note!.relativePath: item,
              };
              final seen = <String>{};
              final resolved = <GraphNode>[];
              for (final mention in mentions) {
                final candidate = byPath[mention.path];
                if (candidate != null && seen.add(candidate.id)) {
                  resolved.add(candidate);
                }
              }
              setState(() => _unlinked = resolved);
            })
            .catchError((_) {
              if (!mounted || seq != _requestSeq) return;
              setState(
                () => _unlinked = _computeUnlinkedFallback(controller, node),
              );
            }),
      );
      return;
    }

    _unlinked = _computeUnlinkedFallback(controller, node);
  }

  static List<GraphNode> _computeUnlinkedFallback(
    WorkspaceController controller,
    GraphNode node,
  ) {
    final edges = controller.graph.incoming[node.id] ?? const <GraphEdge>[];
    final incomingSources = edges.map((edge) => edge.sourceId).toSet();
    final needles = <String>{
      if (node.label.trim().length >= 2) node.label.trim().toLowerCase(),
      for (final alias in node.note?.aliases ?? const <String>[])
        if (alias.trim().length >= 2) alias.trim().toLowerCase(),
    };
    if (needles.isEmpty) return const <GraphNode>[];

    final unlinked = <GraphNode>[];
    for (final candidate in controller.graph.nodes.values) {
      if (candidate.id == node.id ||
          candidate.isGhost ||
          incomingSources.contains(candidate.id)) {
        continue;
      }
      final outgoing = controller.graph.outgoing[candidate.id] ?? const [];
      if (outgoing.any((edge) => edge.targetId == node.id)) continue;
      final body = candidate.note?.body.toLowerCase() ?? '';
      if (body.isNotEmpty && needles.any(body.contains)) {
        unlinked.add(candidate);
      }
    }
    return unlinked;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final node = widget.node;
    final l10n = widget.l10n;
    final edges = controller.graph.incoming[node.id] ?? const <GraphEdge>[];
    final unlinked = _unlinked;
    final query = _filter.trim().toLowerCase();
    final filteredEdges = query.isEmpty
        ? edges
        : edges
              .where(
                (edge) =>
                    (controller.graph.nodes[edge.sourceId]?.label
                            .toLowerCase()
                            .contains(query) ??
                        false) ||
                    (edge.rawType?.toLowerCase().contains(query) ?? false),
              )
              .toList(growable: false);
    final filteredUnlinked = query.isEmpty
        ? unlinked
        : unlinked
              .where(
                (candidate) => candidate.label.toLowerCase().contains(query),
              )
              .toList(growable: false);
    if (edges.isEmpty && unlinked.isEmpty) {
      return _SidebarMessage(text: l10n.panelEmpty);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppTokens.space2),
          child: TextField(
            controller: _filterController,
            onChanged: (value) => setState(() => _filter = value),
            style: AppTheme.ui(size: AppTokens.textKicker),
            decoration: InputDecoration(
              isDense: true,
              hintText: l10n.relationQueryFilterHint,
              prefixIcon: const Icon(
                LucideIcons.search,
                size: AppTokens.iconXs,
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 28,
                minHeight: 28,
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: AppTokens.space2),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.space3,
                  AppTokens.space1,
                  AppTokens.space3,
                  AppTokens.space1,
                ),
                child: Text(
                  '${l10n.panelBacklinks} (${filteredEdges.length})',
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: FontWeight.w600,
                    color: AppTokens.inkSecondary,
                    tabular: true,
                  ),
                ),
              ),
              for (final edge in filteredEdges)
                _PanelRow(
                  title:
                      controller.graph.nodes[edge.sourceId]?.label ??
                      edge.sourceId,
                  subtitle: edge.note?.isNotEmpty == true
                      ? '${edge.displayLabel} — ${edge.note}'
                      : edge.displayLabel,
                  onTap: () => controller.selectNode(edge.sourceId),
                ),
              if (filteredUnlinked.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTokens.space3,
                    AppTokens.space3,
                    AppTokens.space3,
                    AppTokens.space1,
                  ),
                  child: Text(
                    '${l10n.panelUnlinked} (${filteredUnlinked.length})',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: AppTokens.inkSecondary,
                      tabular: true,
                    ),
                  ),
                ),
                for (final candidate in filteredUnlinked)
                  _PanelRow(
                    title: candidate.label,
                    subtitle: candidate.note?.relativePath,
                    onTap: () => controller.selectNode(candidate.id),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RightPanelTab extends StatelessWidget {
  const _RightPanelTab({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    this.touch = false,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  final bool touch;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.only(right: 1),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppTokens.duration(
              AppTokens.motionMicro,
              reducedMotion: MediaQuery.disableAnimationsOf(context),
            ),
            curve: AppTokens.curveStandard,
            width: touch ? 36 : 32,
            height: touch ? kMinTouchTarget : 32,
            decoration: BoxDecoration(
              color: selected ? AppTokens.activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: Icon(
              icon,
              size: AppTokens.iconSm,
              color: selected ? AppTokens.accentPrimary : AppTokens.inkMuted,
            ),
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
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space2,
        vertical: 1,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space2 + 2,
            vertical: 7,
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
