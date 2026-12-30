import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../../core/file_viewer_registry.dart';
import '../../core/workspace_layout.dart' show SplitAxis;
import '../../core/module.dart';
import '../../core/workspace_v2.dart';
import '../../l10n/app_localizations.dart';
import '../../state/workspace_session.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';

class WorkspaceTabDragData {
  const WorkspaceTabDragData(this.paneId, this.tabId);
  final String paneId;
  final String tabId;
}

String workspaceViewTitle(AppLocalizations l10n, WorkspaceTabV2 tab) {
  switch (tab.kind) {
    case WorkspaceViewKind.graph:
      return l10n.ribbonGraph;
    case WorkspaceViewKind.note:
      final path = tab.notePath ?? '';
      if (path.isEmpty) return l10n.newTab;
      return p.basenameWithoutExtension(path);
    case WorkspaceViewKind.search:
      return l10n.ribbonSearch;
    case WorkspaceViewKind.bookmarks:
      return l10n.ribbonBookmarks;
    case WorkspaceViewKind.relationQuery:
      return l10n.relationQueryTitle;
    case WorkspaceViewKind.canvas:
      return 'Canvas';
    case WorkspaceViewKind.base:
      return 'Bases';
    case WorkspaceViewKind.quickNotes:
      return l10n.quickNotesTitle;
    case WorkspaceViewKind.rss:
      return l10n.rssTitle;
    case WorkspaceViewKind.fileViewer:
      final path = tab.notePath ?? '';
      if (path.isEmpty) return 'File';
      return p.basename(path);
    case WorkspaceViewKind.plugin:
      final key = tab.viewKey ?? '';
      if (key.isEmpty) return l10n.pluginsTitle;
      final parts = key.split(':');
      return parts.length >= 2 ? parts.sublist(1).join(':') : key;
  }
}

IconData workspaceViewIcon(WorkspaceTabV2 tab) {
  switch (tab.kind) {
    case WorkspaceViewKind.graph:
      return LucideIcons.network;
    case WorkspaceViewKind.note:
      return LucideIcons.fileText;
    case WorkspaceViewKind.search:
      return LucideIcons.search;
    case WorkspaceViewKind.bookmarks:
      return LucideIcons.bookmark;
    case WorkspaceViewKind.relationQuery:
      return LucideIcons.table2;
    case WorkspaceViewKind.canvas:
      return LucideIcons.layoutDashboard;
    case WorkspaceViewKind.base:
      return LucideIcons.database;
    case WorkspaceViewKind.quickNotes:
      return LucideIcons.stickyNote;
    case WorkspaceViewKind.rss:
      return LucideIcons.rss;
    case WorkspaceViewKind.fileViewer:
      final reg = FileViewerRegistry.instance.viewerForPath(tab.notePath ?? '');
      return reg?.icon ?? LucideIcons.file;
    case WorkspaceViewKind.plugin:
      return LucideIcons.puzzle;
  }
}

/// Horizontal tab strip for a single workspace pane (40px unified height).
class WorkspaceTabStrip extends StatefulWidget {
  const WorkspaceTabStrip({
    super.key,
    required this.session,
    required this.leaf,
    required this.isActivePane,
    required this.l10n,
    required this.onActivate,
    required this.onClose,
    required this.onNewTab,
    this.onBack,
    this.onForward,
    this.leading,
    this.trailing,
  });

  final WorkspaceSession session;
  final WorkspacePaneLeafV2 leaf;
  final bool isActivePane;
  final AppLocalizations l10n;
  final ValueChanged<WorkspaceTabV2> onActivate;
  final ValueChanged<WorkspaceTabV2> onClose;
  final VoidCallback onNewTab;
  final VoidCallback? onBack;
  final VoidCallback? onForward;
  final Widget? leading;
  final Widget? trailing;

  @override
  State<WorkspaceTabStrip> createState() => _WorkspaceTabStripState();
}

class _WorkspaceTabStripState extends State<WorkspaceTabStrip> {
  final ScrollController _tabScroll = ScrollController();

  @override
  void dispose() {
    _tabScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeId = widget.leaf.activeTab?.id;
    return Container(
      height: AppTokens.topBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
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
          if (widget.leading != null) widget.leading!,
          if (widget.isActivePane) ...[
            _TabNavButton(
              icon: LucideIcons.arrowLeft,
              tooltip: widget.l10n.mobileBack,
              onTap: widget.onBack,
            ),
            _TabNavButton(
              icon: LucideIcons.arrowRight,
              tooltip: widget.l10n.mobileForward,
              onTap: widget.onForward,
            ),
            const SizedBox(width: 2),
          ],
          Expanded(
            child: Listener(
              onPointerSignal: (signal) {
                if (signal is PointerScrollEvent && _tabScroll.hasClients) {
                  final delta = signal.scrollDelta.dy != 0
                      ? signal.scrollDelta.dy
                      : signal.scrollDelta.dx;
                  final target = (_tabScroll.offset + delta).clamp(
                    0.0,
                    _tabScroll.position.maxScrollExtent,
                  );
                  _tabScroll.jumpTo(target);
                }
              },
              child: ListView.builder(
                controller: _tabScroll,
                scrollDirection: Axis.horizontal,
                itemCount: widget.leaf.tabs.length,
                itemBuilder: (context, index) {
                  final tab = widget.leaf.tabs[index];
                  return _WorkspaceTabItem(
                    session: widget.session,
                    leaf: widget.leaf,
                    tab: tab,
                    index: index,
                    selected: tab.id == activeId,
                    isActivePane: widget.isActivePane,
                    l10n: widget.l10n,
                    onActivate: widget.onActivate,
                    onClose: widget.onClose,
                  );
                },
              ),
            ),
          ),
          Tooltip(
            message: widget.l10n.newTab,
            child: InkWell(
              onTap: widget.onNewTab,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              child: SizedBox(
                width: 30,
                height: 30,
                child: Icon(
                  LucideIcons.plus,
                  size: AppTokens.iconXs,
                  color: AppTokens.inkSecondary,
                ),
              ),
            ),
          ),
          if (widget.leaf.tabs.length > 1)
            PopupMenuButton<String>(
              tooltip: widget.l10n.tabMenuStack,
              padding: EdgeInsets.zero,
              iconSize: AppTokens.iconXs,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              icon: Icon(
                LucideIcons.chevronDown,
                size: AppTokens.iconXs,
                color: AppTokens.inkMuted,
              ),
              onSelected: (tabId) {
                final tab = widget.leaf.tabs
                    .where((t) => t.id == tabId)
                    .firstOrNull;
                if (tab != null) widget.onActivate(tab);
              },
              itemBuilder: (context) => [
                for (final t in widget.leaf.tabs)
                  PopupMenuItem<String>(
                    value: t.id,
                    height: 36,
                    child: Row(
                      children: [
                        Icon(
                          workspaceViewIcon(t),
                          size: AppTokens.iconSm,
                          color: t.id == activeId
                              ? AppTokens.accentPrimary
                              : AppTokens.inkSecondary,
                        ),
                        const SizedBox(width: AppTokens.space2 + 2),
                        Expanded(
                          child: Text(
                            workspaceViewTitle(widget.l10n, t),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: t.id == activeId
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (t.pinned)
                          Icon(
                            LucideIcons.pin,
                            size: AppTokens.iconXs,
                            color: AppTokens.inkMuted,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          if (widget.trailing != null) widget.trailing!,
        ],
      ),
    );
  }
}

class _TabNavButton extends StatelessWidget {
  const _TabNavButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: SizedBox(
          width: 30,
          height: 30,
          child: Icon(
            icon,
            size: AppTokens.iconXs,
            color: enabled
                ? AppTokens.inkSecondary
                : AppTokens.inkMuted.withValues(alpha: 0.35),
          ),
        ),
      ),
    );
  }
}

class _WorkspaceTabItem extends StatefulWidget {
  const _WorkspaceTabItem({
    required this.session,
    required this.leaf,
    required this.tab,
    required this.index,
    required this.selected,
    required this.isActivePane,
    required this.l10n,
    required this.onActivate,
    required this.onClose,
  });

  final WorkspaceSession session;
  final WorkspacePaneLeafV2 leaf;
  final WorkspaceTabV2 tab;
  final int index;
  final bool selected;
  final bool isActivePane;
  final AppLocalizations l10n;
  final ValueChanged<WorkspaceTabV2> onActivate;
  final ValueChanged<WorkspaceTabV2> onClose;

  @override
  State<_WorkspaceTabItem> createState() => _WorkspaceTabItemState();
}

class _WorkspaceTabItemState extends State<_WorkspaceTabItem> {
  bool _hovered = false;

  Future<void> _showMenu(BuildContext context) async {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    final box = context.findRenderObject() as RenderBox?;
    if (overlay == null || box == null) return;
    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        box.localToGlobal(Offset.zero, ancestor: overlay),
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );
    final tab = widget.tab;
    final leaf = widget.leaf;
    final l10n = widget.l10n;
    final selectedValue = await showMenu<String>(
      context: context,
      position: position,
      color: AppTokens.overlay,
      items: <PopupMenuEntry<String>>[
        _menuItem('new', LucideIcons.plus, l10n.tabMenuNewTab),
        _menuItem('duplicate', LucideIcons.copy, l10n.duplicateCommand),
        if (!tab.pinned) _menuItem('close', LucideIcons.x, l10n.tabMenuClose),
        if (leaf.tabs.length > 1)
          _menuItem('closeOthers', LucideIcons.x, l10n.tabMenuCloseAll),
        const PopupMenuDivider(height: 1),
        _menuItem('splitRight', LucideIcons.columns2, l10n.tabMenuSplitRight),
        _menuItem('splitDown', LucideIcons.rows2, l10n.tabMenuSplitDown),
        _menuItem(
          'stack',
          LucideIcons.layoutGrid,
          leaf.stacked ? l10n.tabMenuUnstack : l10n.tabMenuStack,
        ),
        const PopupMenuDivider(height: 1),
        _menuItem(
          'pin',
          LucideIcons.pin,
          tab.pinned ? l10n.tabMenuUnpin : l10n.tabMenuPin,
        ),
      ],
    );
    if (selectedValue == null) return;
    switch (selectedValue) {
      case 'new':
        widget.session.openNote(null, paneId: leaf.id, inNewTab: true);
      case 'duplicate':
        widget.session.duplicateTab(leaf.id, tab.id);
      case 'close':
        widget.onClose(tab);
      case 'closeOthers':
        widget.session.closeOtherTabs(leaf.id, tab.id);
      case 'splitRight':
        widget.session.splitPaneWithTab(leaf.id, SplitAxis.horizontal, tab);
      case 'splitDown':
        widget.session.splitPaneWithTab(leaf.id, SplitAxis.vertical, tab);
      case 'stack':
        widget.session.toggleStacked(leaf.id);
      case 'pin':
        widget.session.togglePin(leaf.id, tab.id);
    }
  }

  PopupMenuItem<String> _menuItem(String value, IconData icon, String label) {
    return PopupMenuItem<String>(
      value: value,
      height: 36,
      child: Row(
        children: [
          Icon(icon, size: AppTokens.iconSm, color: AppTokens.inkSecondary),
          const SizedBox(width: AppTokens.space2 + 2),
          Text(label, style: AppTheme.ui(size: AppTokens.textMeta)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    final leaf = widget.leaf;
    final selected = widget.selected;
    final title = workspaceViewTitle(widget.l10n, tab);
    final child = Semantics(
      button: true,
      selected: selected,
      label: title,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Listener(
          onPointerDown: (event) {
            if (event.buttons == kMiddleMouseButton && !tab.pinned) {
              widget.onClose(tab);
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.onActivate(tab),
            onSecondaryTap: () => _showMenu(context),
            onLongPress: () => _showMenu(context),
            child: DragTarget<WorkspaceTabDragData>(
              onWillAcceptWithDetails: (details) =>
                  details.data.tabId != tab.id,
              onAcceptWithDetails: (details) {
                if (details.data.paneId == leaf.id) {
                  final fromIndex = leaf.tabs.indexWhere(
                    (item) => item.id == details.data.tabId,
                  );
                  if (fromIndex != -1) {
                    widget.session.reorderTab(leaf.id, fromIndex, widget.index);
                  }
                } else {
                  widget.session.moveTab(
                    details.data.paneId,
                    details.data.tabId,
                    leaf.id,
                    insertIndex: widget.index,
                  );
                }
              },
              builder: (context, candidates, rejected) {
                final acceptHover = candidates.isNotEmpty;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      constraints: const BoxConstraints(
                        minWidth: 92,
                        maxWidth: 204,
                      ),
                      margin: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 5,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space3,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppTokens.canvas
                            : acceptHover
                            ? AppTokens.activeBg
                            : _hovered
                            ? AppTokens.hoverBg
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                        border: selected
                            ? Border.all(
                                color: AppTokens.borderSubtle,
                                width: 0.75,
                              )
                            : null,
                        boxShadow: selected
                            ? <BoxShadow>[
                                BoxShadow(
                                  color: AppTokens.shadowColor.withValues(
                                    alpha: AppTokens.shadowColor.a * 0.4,
                                  ),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            workspaceViewIcon(tab),
                            size: AppTokens.iconXs,
                            color: selected && widget.isActivePane
                                ? AppTokens.accentPrimary
                                : selected
                                ? AppTokens.inkPrimary
                                : AppTokens.inkMuted,
                          ),
                          const SizedBox(width: AppTokens.space1 + 2),
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.ui(
                                size: AppTokens.textMeta,
                                weight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: selected
                                    ? AppTokens.inkPrimary
                                    : AppTokens.inkSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppTokens.space1),
                          if (tab.pinned)
                            Tooltip(
                              message: widget.l10n.tabMenuUnpin,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  AppTokens.radiusXs,
                                ),
                                onTap: () =>
                                    widget.session.togglePin(leaf.id, tab.id),
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Icon(
                                    LucideIcons.pin,
                                    size: AppTokens.iconXs,
                                    color: AppTokens.accentPrimary,
                                  ),
                                ),
                              ),
                            )
                          else
                            Opacity(
                              opacity: selected || _hovered ? 1.0 : 0.45,
                              child: Tooltip(
                                message: widget.l10n.closeTab,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(
                                    AppTokens.radiusXs,
                                  ),
                                  hoverColor: AppTokens.hoverBg,
                                  onTap: () => widget.onClose(tab),
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: Icon(
                                      LucideIcons.x,
                                      size: AppTokens.iconXs,
                                      color: AppTokens.inkMuted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (acceptHover)
                      Positioned(
                        left: 0,
                        top: 6,
                        bottom: 6,
                        child: Container(
                          width: 2,
                          decoration: BoxDecoration(
                            color: AppTokens.accentPrimary,
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusXs,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    return Draggable<WorkspaceTabDragData>(
      data: WorkspaceTabDragData(leaf.id, tab.id),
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
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                workspaceViewIcon(tab),
                size: AppTokens.iconXs,
                color: AppTokens.accentPrimary,
              ),
              const SizedBox(width: AppTokens.space1 + 2),
              Text(title, style: AppTheme.ui(size: AppTokens.textMeta)),
            ],
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.38, child: child),
      child: child,
    );
  }
}

/// Recursive renderer for a v2 workspace pane tree with crisp 1px hairline
/// resizable splits.
class WorkspacePaneTree extends StatelessWidget {
  const WorkspacePaneTree({
    super.key,
    required this.session,
    required this.node,
    required this.leafBuilder,
  });

  final WorkspaceSession session;
  final WorkspacePaneNodeV2 node;
  final Widget Function(BuildContext, WorkspacePaneLeafV2, bool isActive)
  leafBuilder;

  @override
  Widget build(BuildContext context) {
    final current = node;
    switch (current) {
      case WorkspacePaneLeafV2():
        return leafBuilder(
          context,
          current,
          session.state.activeLeaf.id == current.id,
        );
      case WorkspacePaneSplitV2():
        final isRow = current.axis == SplitAxis.horizontal;
        return LayoutBuilder(
          builder: (context, constraints) {
            final total = isRow ? constraints.maxWidth : constraints.maxHeight;
            const handleExtent = 5.0;
            final available = (total - handleExtent).clamp(1.0, double.infinity);
            final minPane = isRow ? 180.0 : 120.0;
            final minRatio = (minPane / available).clamp(0.15, 0.45);
            final ratio = current.ratio.clamp(minRatio, 1.0 - minRatio);
            final firstExtent = available * ratio;
            return Flex(
              direction: isRow ? Axis.horizontal : Axis.vertical,
              children: [
                SizedBox(
                  width: isRow ? firstExtent : null,
                  height: isRow ? null : firstExtent,
                  child: WorkspacePaneTree(
                    session: session,
                    node: current.first,
                    leafBuilder: leafBuilder,
                  ),
                ),
                _ObsidianSplitDivider(
                  isVerticalLine: isRow,
                  onDrag: (delta) => session.setPaneRatio(
                    current,
                    current.ratio + delta / available,
                  ),
                  onDoubleTap: () => session.setPaneRatio(current, 0.5),
                ),
                Expanded(
                  child: WorkspacePaneTree(
                    session: session,
                    node: current.second,
                    leafBuilder: leafBuilder,
                  ),
                ),
              ],
            );
          },
        );
    }
  }
}

class _ObsidianSplitDivider extends StatefulWidget {
  const _ObsidianSplitDivider({
    required this.isVerticalLine,
    required this.onDrag,
    this.onDoubleTap,
    this.onDragStart,
    this.onDragEnd,
  });

  final bool isVerticalLine;
  final ValueChanged<double> onDrag;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onDragStart;
  final VoidCallback? onDragEnd;

  @override
  State<_ObsidianSplitDivider> createState() => _ObsidianSplitDividerState();
}

class _ObsidianSplitDividerState extends State<_ObsidianSplitDivider> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _dragging;
    final lineThickness = active ? 2.0 : 0.75;
    final lineColor = active ? AppTokens.accentPrimary : AppTokens.borderSubtle;
    return MouseRegion(
      cursor: widget.isVerticalLine
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: widget.onDoubleTap,
        onHorizontalDragStart: widget.isVerticalLine
            ? (_) {
                setState(() => _dragging = true);
                widget.onDragStart?.call();
              }
            : null,
        onHorizontalDragUpdate: widget.isVerticalLine
            ? (details) => widget.onDrag(details.delta.dx)
            : null,
        onHorizontalDragEnd: widget.isVerticalLine
            ? (_) {
                setState(() => _dragging = false);
                widget.onDragEnd?.call();
              }
            : null,
        onHorizontalDragCancel: widget.isVerticalLine
            ? () {
                setState(() => _dragging = false);
                widget.onDragEnd?.call();
              }
            : null,
        onVerticalDragStart: widget.isVerticalLine
            ? null
            : (_) {
                setState(() => _dragging = true);
                widget.onDragStart?.call();
              },
        onVerticalDragUpdate: widget.isVerticalLine
            ? null
            : (details) => widget.onDrag(details.delta.dy),
        onVerticalDragEnd: widget.isVerticalLine
            ? null
            : (_) {
                setState(() => _dragging = false);
                widget.onDragEnd?.call();
              },
        onVerticalDragCancel: widget.isVerticalLine
            ? null
            : () {
                setState(() => _dragging = false);
                widget.onDragEnd?.call();
              },
        child: SizedBox(
          width: widget.isVerticalLine ? 5 : null,
          height: widget.isVerticalLine ? null : 5,
          child: Center(
            child: AnimatedContainer(
              duration: AppTokens.duration(
                AppTokens.motionMicro,
                reducedMotion: MediaQuery.disableAnimationsOf(context),
              ),
              width: widget.isVerticalLine ? lineThickness : double.infinity,
              height: widget.isVerticalLine ? double.infinity : lineThickness,
              color: lineColor,
            ),
          ),
        ),
      ),
    );
  }
}

/// Vertical ribbon of common commands (left edge, Obsidian-style).
class WorkspaceRibbon extends StatelessWidget {
  const WorkspaceRibbon({
    required this.l10n,
    required this.leftSidebarVisible,
    required this.rightSidebarVisible,
    required this.onToggleLeft,
    required this.onToggleRight,
    required this.onFiles,
    required this.onSearch,
    required this.onBookmarks,
    required this.onQuickSwitcher,
    required this.onCommandPalette,
    required this.onGraph,
    required this.onRelationQuery,
    required this.onSettings,
    required this.onPlugins,
    this.activeLeftSection,
    this.activeViewKind,
    this.onVaultProfile,
    this.isModuleEnabled,
    this.extraActions = const <RibbonActionContribution>[],
    super.key,
  });

  final AppLocalizations l10n;
  final bool leftSidebarVisible;
  final bool rightSidebarVisible;
  final VoidCallback onToggleLeft;
  final VoidCallback onToggleRight;
  final VoidCallback onFiles;
  final VoidCallback onSearch;
  final VoidCallback onBookmarks;
  final VoidCallback onQuickSwitcher;
  final VoidCallback onCommandPalette;
  final VoidCallback onGraph;
  final VoidCallback onRelationQuery;
  final VoidCallback onSettings;
  final VoidCallback onPlugins;
  final WorkspaceLeftSection? activeLeftSection;
  final WorkspaceViewKind? activeViewKind;
  final VoidCallback? onVaultProfile;
  final bool Function(String moduleId)? isModuleEnabled;
  final List<RibbonActionContribution> extraActions;

  bool _enabled(String moduleId) => isModuleEnabled?.call(moduleId) ?? true;

  @override
  Widget build(BuildContext context) {
    final sortedExtras = extraActions
        .where((a) => _enabled(a.moduleId))
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));

    return Container(
      width: AppTokens.ribbonWidth,
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(
          right: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: AppTokens.space1),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _RibbonButton(
                    icon: LucideIcons.panelLeft,
                    tooltip: l10n.toggleLeftSidebar,
                    active: leftSidebarVisible,
                    onTap: onToggleLeft,
                  ),
                  if (_enabled('files'))
                    _RibbonButton(
                      icon: LucideIcons.files,
                      tooltip: l10n.ribbonFiles,
                      active:
                          leftSidebarVisible &&
                          activeLeftSection == WorkspaceLeftSection.files,
                      onTap: onFiles,
                    ),
                  if (_enabled('search'))
                    _RibbonButton(
                      icon: LucideIcons.search,
                      tooltip: l10n.ribbonSearch,
                      active:
                          leftSidebarVisible &&
                          activeLeftSection == WorkspaceLeftSection.search,
                      onTap: onSearch,
                    ),
                  if (_enabled('bookmarks'))
                    _RibbonButton(
                      icon: LucideIcons.bookmark,
                      tooltip: l10n.ribbonBookmarks,
                      active:
                          leftSidebarVisible &&
                          activeLeftSection == WorkspaceLeftSection.bookmarks,
                      onTap: onBookmarks,
                    ),
                  if (_enabled('search'))
                    _RibbonButton(
                      icon: LucideIcons.zap,
                      tooltip: l10n.ribbonQuickSwitcher,
                      onTap: onQuickSwitcher,
                    ),
                  if (_enabled('command-palette'))
                    _RibbonButton(
                      icon: LucideIcons.terminal,
                      tooltip: l10n.ribbonCommands,
                      onTap: onCommandPalette,
                    ),
                  if (_enabled('graph') || sortedExtras.isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppTokens.space1),
                      child: SizedBox(width: 22, child: Divider(height: 1)),
                    ),
                  if (_enabled('graph')) ...[
                    _RibbonButton(
                      icon: LucideIcons.network,
                      tooltip: l10n.ribbonGraph,
                      active: activeViewKind == WorkspaceViewKind.graph,
                      onTap: onGraph,
                    ),
                    _RibbonButton(
                      icon: LucideIcons.table2,
                      tooltip: l10n.ribbonRelations,
                      active: activeViewKind == WorkspaceViewKind.relationQuery,
                      onTap: onRelationQuery,
                    ),
                  ],
                  for (final action in sortedExtras)
                    _RibbonButton(
                      icon: action.icon,
                      tooltip: action.tooltipBuilder(l10n),
                      active: action.isActive?.call() ?? false,
                      onTap: action.onTap,
                    ),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppTokens.space1),
            child: SizedBox(width: 22, child: Divider(height: 1)),
          ),
          _RibbonButton(
            icon: LucideIcons.panelRight,
            tooltip: l10n.toggleRightSidebar,
            active: rightSidebarVisible,
            onTap: onToggleRight,
          ),
          if (onVaultProfile != null)
            _RibbonButton(
              icon: LucideIcons.bookOpen,
              tooltip: l10n.vaultManagerTitle,
              onTap: onVaultProfile!,
            ),
          _RibbonButton(
            icon: LucideIcons.puzzle,
            tooltip: l10n.ribbonPlugins,
            onTap: onPlugins,
          ),
          _RibbonButton(
            icon: LucideIcons.settings,
            tooltip: l10n.ribbonSettings,
            onTap: onSettings,
          ),
          const SizedBox(height: AppTokens.space1),
        ],
      ),
    );
  }
}

class _RibbonButton extends StatelessWidget {
  const _RibbonButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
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
            width: 36,
            height: 36,
            margin: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(
              color: active ? AppTokens.activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: Icon(
              icon,
              size: AppTokens.iconMd,
              color: active ? AppTokens.accentPrimary : AppTokens.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom status strip. Displays active note, mode, backlinks and word count.
class WorkspaceStatusBar extends StatelessWidget {
  const WorkspaceStatusBar({
    required this.l10n,
    required this.vaultLabel,
    required this.noteLabel,
    required this.backlinks,
    required this.words,
    required this.modeLabel,
    this.showNoteMetrics = true,
    this.rightSidebarVisible = false,
    this.onTapBacklinks,
    this.onTapMode,
    this.onToggleRightSidebar,
    this.noteOpen = false,
    this.onToggleNote,
    this.extraItems = const <StatusBarItemContribution>[],
    super.key,
  });

  final AppLocalizations l10n;
  final String vaultLabel;
  final String? noteLabel;
  final int backlinks;
  final int words;
  final String modeLabel;
  final bool showNoteMetrics;
  final bool rightSidebarVisible;
  final VoidCallback? onTapBacklinks;
  final VoidCallback? onTapMode;
  final VoidCallback? onToggleRightSidebar;
  final bool noteOpen;
  final VoidCallback? onToggleNote;
  final List<StatusBarItemContribution> extraItems;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: AppTokens.statusBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(
          top: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
        ),
      ),
      child: Row(
        children: [
          Icon(
            LucideIcons.bookOpen,
            size: AppTokens.iconXs,
            color: AppTokens.inkMuted,
          ),
          const SizedBox(width: AppTokens.space1 + 2),
          Flexible(
            flex: 2,
            child: Text(
              vaultLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
          ),
          if (showNoteMetrics && noteLabel != null) ...[
            const SizedBox(width: AppTokens.space2),
            Flexible(
              flex: 3,
              child: Text(
                '· $noteLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkSecondary,
                ),
              ),
            ),
          ],
          const Spacer(),
          for (final item in extraItems) ...[
            Tooltip(
              message: item.tooltipBuilder?.call(l10n) ?? item.textBuilder(l10n),
              child: InkWell(
                onTap: item.onTap,
                borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                hoverColor: AppTokens.hoverBg,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    item.textBuilder(l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppTokens.space2),
          ],
          if (showNoteMetrics) ...[
            InkWell(
              onTap: onTapBacklinks,
              borderRadius: BorderRadius.circular(AppTokens.radiusXs),
              hoverColor: AppTokens.hoverBg,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                child: Text(
                  l10n.statusBacklinks(backlinks),
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                    tabular: true,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppTokens.space2),
            InkWell(
              onTap: onTapMode,
              borderRadius: BorderRadius.circular(AppTokens.radiusXs),
              hoverColor: AppTokens.hoverBg,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                child: Text(
                  modeLabel,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppTokens.space2),
            Text(
              l10n.wordCountOnly(words),
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
                tabular: true,
              ),
            ),
          ],
          if (onToggleRightSidebar != null) ...[
            const SizedBox(width: AppTokens.space2),
            Tooltip(
              message: l10n.toggleRightSidebar,
              child: InkWell(
                onTap: onToggleRightSidebar,
                borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                hoverColor: AppTokens.hoverBg,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    LucideIcons.panelRight,
                    size: AppTokens.iconXs,
                    color: rightSidebarVisible
                        ? AppTokens.accentPrimary
                        : AppTokens.inkMuted,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Crisp 1px hairline drag handle used to resize left/right sidebars.
class WorkspaceResizeHandle extends StatelessWidget {
  const WorkspaceResizeHandle({
    required this.onDrag,
    this.onDoubleTap,
    this.onDragStart,
    this.onDragEnd,
    super.key,
  });

  final ValueChanged<double> onDrag;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onDragStart;
  final VoidCallback? onDragEnd;

  @override
  Widget build(BuildContext context) {
    return _ObsidianSplitDivider(
      isVerticalLine: true,
      onDrag: onDrag,
      onDoubleTap: onDoubleTap,
      onDragStart: onDragStart,
      onDragEnd: onDragEnd,
    );
  }
}
