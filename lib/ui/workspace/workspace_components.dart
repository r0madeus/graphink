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

/// Horizontal tab strip for a single workspace pane.
class WorkspaceTabStrip extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final activeId = leaf.activeTab?.id;
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space1),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(
          bottom: BorderSide(
            color: AppTokens.border,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          ?leading,
          if (isActivePane && (onBack != null || onForward != null)) ...[
            _TabNavButton(
              icon: LucideIcons.arrowLeft,
              tooltip: l10n.mobileBack,
              onTap: onBack,
            ),
            _TabNavButton(
              icon: LucideIcons.arrowRight,
              tooltip: l10n.mobileForward,
              onTap: onForward,
            ),
            const SizedBox(width: 2),
          ],
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: leaf.tabs.length,
              itemBuilder: (context, index) {
                final tab = leaf.tabs[index];
                return _WorkspaceTabItem(
                  session: session,
                  leaf: leaf,
                  tab: tab,
                  index: index,
                  selected: tab.id == activeId,
                  isActivePane: isActivePane,
                  l10n: l10n,
                  onActivate: onActivate,
                  onClose: onClose,
                );
              },
            ),
          ),
          Tooltip(
            message: l10n.newTab,
            child: InkWell(
              onTap: onNewTab,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              child: SizedBox(
                width: 30,
                height: 30,
                child: Icon(
                  LucideIcons.plus,
                  size: 14,
                  color: AppTokens.inkSecondary,
                ),
              ),
            ),
          ),
          ?trailing,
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
        child: SizedBox(
          width: 26,
          height: 26,
          child: Icon(
            icon,
            size: 13,
            color: enabled
                ? AppTokens.inkSecondary
                : AppTokens.inkMuted.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
  }
}

class _WorkspaceTabItem extends StatelessWidget {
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
    final selectedValue = await showMenu<String>(
      context: context,
      position: position,
      color: AppTokens.overlay,
      items: <PopupMenuEntry<String>>[
        _menuItem('new', LucideIcons.plus, l10n.tabMenuNewTab),
        _menuItem('close', LucideIcons.x, l10n.tabMenuClose),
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
          LucideIcons.bookmark,
          tab.pinned ? l10n.tabMenuUnpin : l10n.tabMenuPin,
        ),
      ],
    );
    if (selectedValue == null) return;
    switch (selectedValue) {
      case 'new':
        session.openView(WorkspaceViewKind.note, paneId: leaf.id);
      case 'close':
        onClose(tab);
      case 'splitRight':
        session.splitPane(
          leaf.id,
          SplitAxis.horizontal,
          notePath: tab.notePath,
        );
      case 'splitDown':
        session.splitPane(leaf.id, SplitAxis.vertical, notePath: tab.notePath);
      case 'stack':
        session.toggleStacked(leaf.id);
      case 'pin':
        session.togglePin(leaf.id, tab.id);
    }
  }

  PopupMenuItem<String> _menuItem(String value, IconData icon, String label) {
    return PopupMenuItem<String>(
      value: value,
      height: 34,
      child: Row(
        children: [
          Icon(icon, size: 14, color: AppTokens.inkSecondary),
          const SizedBox(width: AppTokens.space2),
          Text(label, style: AppTheme.ui(size: AppTokens.textMeta)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = workspaceViewTitle(l10n, tab);
    final child = Semantics(
      button: true,
      selected: selected,
      label: title,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onActivate(tab),
        onSecondaryTap: () => _showMenu(context),
        onLongPress: () => _showMenu(context),
        child: DragTarget<WorkspaceTabDragData>(
          onWillAcceptWithDetails: (details) =>
              details.data.tabId != tab.id && details.data.paneId == leaf.id,
          onAcceptWithDetails: (details) {
            final fromIndex = leaf.tabs.indexWhere(
              (item) => item.id == details.data.tabId,
            );
            if (fromIndex != -1) {
              session.reorderTab(leaf.id, fromIndex, index);
            }
          },
          builder: (context, candidates, rejected) {
            final acceptHover = candidates.isNotEmpty;
            return AnimatedContainer(
              duration: AppTokens.duration(
              AppTokens.motionMicro,
              reducedMotion: MediaQuery.disableAnimationsOf(context),
            ),
              curve: AppTokens.curveStandard,
              constraints: const BoxConstraints(minWidth: 84, maxWidth: 196),
              margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2 + 2),
              decoration: BoxDecoration(
                color: selected
                    ? AppTokens.canvas
                    : acceptHover
                    ? AppTokens.elevated.withValues(alpha: 0.7)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                border: selected
                    ? Border.all(
                        color: isActivePane
                            ? AppTokens.border
                            : AppTokens.border.withValues(alpha: 0.6),
                        width: 1,
                      )
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    workspaceViewIcon(tab),
                    size: 13,
                    color: selected ? AppTokens.inkPrimary : AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space1 + 2),
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: selected ? FontWeight.w600 : FontWeight.w400,
                        color: selected
                            ? AppTokens.inkPrimary
                            : AppTokens.inkSecondary,
                      ),
                    ),
                  ),
                  if (tab.pinned) ...[
                    const SizedBox(width: AppTokens.space1),
                    Icon(
                      LucideIcons.bookmark,
                      size: 10,
                      color: AppTokens.inkMuted,
                    ),
                  ],
                  const SizedBox(width: AppTokens.space1),
                  Tooltip(
                    message: l10n.closeTab,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                      onTap: () => onClose(tab),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          LucideIcons.x,
                          size: 11,
                          color: AppTokens.inkMuted,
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
    );
    return Draggable<WorkspaceTabDragData>(
      data: WorkspaceTabDragData(leaf.id, tab.id),
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AppTokens.overlay,
            border: Border.all(color: AppTokens.borderStrong, width: 1),
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
          ),
          child: Text(title, style: AppTheme.ui(size: AppTokens.textMeta)),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: child),
      child: child,
    );
  }
}

/// Recursive renderer for a v2 workspace pane tree with resizable splits.
class WorkspacePaneTree extends StatelessWidget {
  const WorkspacePaneTree({super.key, 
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
            final available = (total - 5).clamp(1.0, double.infinity);
            final firstExtent = available * current.ratio;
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
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: isRow
                      ? (details) => session.setPaneRatio(
                          current,
                          current.ratio + details.delta.dx / available,
                        )
                      : null,
                  onVerticalDragUpdate: isRow
                      ? null
                      : (details) => session.setPaneRatio(
                          current,
                          current.ratio + details.delta.dy / available,
                        ),
                  child: MouseRegion(
                    cursor: isRow
                        ? SystemMouseCursors.resizeColumn
                        : SystemMouseCursors.resizeRow,
                    child: Container(
                      width: isRow ? 5 : null,
                      height: isRow ? null : 5,
                      color: AppTokens.border,
                    ),
                  ),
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
  final VoidCallback? onVaultProfile;
  final bool Function(String moduleId)? isModuleEnabled;
  final List<RibbonActionContribution> extraActions;

  bool _enabled(String moduleId) => isModuleEnabled?.call(moduleId) ?? true;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(right: BorderSide(color: AppTokens.border, width: 1)),
      ),
      child: Column(
        children: [
          const SizedBox(height: AppTokens.space2),
          _RibbonButton(
            icon: leftSidebarVisible
                ? LucideIcons.layoutPanelLeft
                : LucideIcons.folderClosed,
            tooltip: l10n.toggleLeftSidebar,
            active: leftSidebarVisible,
            onTap: onToggleLeft,
          ),
          if (_enabled('files'))
            _RibbonButton(
              icon: LucideIcons.files,
              tooltip: l10n.ribbonFiles,
              onTap: onFiles,
            ),
          if (_enabled('search'))
            _RibbonButton(
              icon: LucideIcons.search,
              tooltip: l10n.ribbonSearch,
              onTap: onSearch,
            ),
          if (_enabled('bookmarks'))
            _RibbonButton(
              icon: LucideIcons.bookmark,
              tooltip: l10n.ribbonBookmarks,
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
          if (_enabled('graph') || extraActions.isNotEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppTokens.space1),
              child: SizedBox(width: 24, child: Divider(height: 1)),
            ),
          if (_enabled('graph')) ...[
            _RibbonButton(
              icon: LucideIcons.network,
              tooltip: l10n.ribbonGraph,
              onTap: onGraph,
            ),
            _RibbonButton(
              icon: LucideIcons.table2,
              tooltip: l10n.ribbonRelations,
              onTap: onRelationQuery,
            ),
          ],
          for (final action in extraActions)
            _RibbonButton(
              icon: action.icon,
              tooltip: action.tooltipBuilder(l10n),
              active: action.isActive?.call() ?? false,
              onTap: action.onTap,
            ),
          const Spacer(),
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
          const SizedBox(height: AppTokens.space2),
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
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppTokens.duration(
              AppTokens.motionMicro,
              reducedMotion: MediaQuery.disableAnimationsOf(context),
            ),
            curve: AppTokens.curveStandard,
            width: 32,
            height: 32,
            margin: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(
              color: active ? AppTokens.elevated : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: Icon(
              icon,
              size: 16,
              color: active ? AppTokens.inkPrimary : AppTokens.inkSecondary,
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
  final VoidCallback? onToggleRightSidebar;
  final bool noteOpen;
  final VoidCallback? onToggleNote;
  final List<StatusBarItemContribution> extraItems;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(top: BorderSide(color: AppTokens.border, width: 1)),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.bookOpen, size: 12, color: AppTokens.inkMuted),
          const SizedBox(width: AppTokens.space1),
          Flexible(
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
          if (noteLabel != null) ...[
            const SizedBox(width: AppTokens.space2),
            Text(
              '· $noteLabel',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkSecondary,
              ),
            ),
          ],
          const Spacer(),
          for (final item in extraItems) ...[
            Tooltip(
              message: item.tooltipBuilder?.call(l10n) ?? item.textBuilder(l10n),
              child: InkWell(
                onTap: item.onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    item.textBuilder(l10n),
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
          Text(
            l10n.statusBacklinks(backlinks),
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              color: AppTokens.inkMuted,
            ),
          ),
          const SizedBox(width: AppTokens.space3),
          Text(
            modeLabel,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              color: AppTokens.inkMuted,
            ),
          ),
          const SizedBox(width: AppTokens.space3),
          Text(
            l10n.wordCountOnly(words),
            style: AppTheme.mono(
              size: AppTokens.textKicker,
              color: AppTokens.inkMuted,
            ),
          ),
          if (onToggleNote != null) ...[
            const SizedBox(width: AppTokens.space2),
            Tooltip(
              message: noteOpen
                  ? l10n.hideNotePanelTooltip
                  : l10n.showNotePanelTooltip,
              child: InkWell(
                onTap: onToggleNote,
                child: Icon(
                  LucideIcons.fileText,
                  size: 12,
                  color: noteOpen ? AppTokens.inkPrimary : AppTokens.inkMuted,
                ),
              ),
            ),
          ],
          if (onToggleRightSidebar != null) ...[
            const SizedBox(width: AppTokens.space2),
            Tooltip(
              message: l10n.toggleRightSidebar,
              child: InkWell(
                onTap: onToggleRightSidebar,
                child: Icon(
                  LucideIcons.panelRight,
                  size: 12,
                  color: AppTokens.inkMuted,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Drag handle used to resize left/right sidebars.
class WorkspaceResizeHandle extends StatelessWidget {
  const WorkspaceResizeHandle({
    required this.onDrag,
    this.onDoubleTap,
    super.key,
  });

  final ValueChanged<double> onDrag;
  final VoidCallback? onDoubleTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (details) => onDrag(details.delta.dx),
      onDoubleTap: onDoubleTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: Container(width: 5, color: AppTokens.border),
      ),
    );
  }
}
