import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../../core/module.dart';
import '../../core/workspace_v2.dart';
import '../../graph/graph_models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/workspace_controller.dart';
import '../../state/workspace_session.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';
import '../file_explorer.dart';
import '../search_overlay.dart';
import '../vault_switcher.dart';
import 'note_hover_preview.dart';
import 'note_properties.dart';
import '../responsive_utils.dart';

part 'workspace_search_sidebar.dart';
part 'workspace_right_sidebar.dart';

/// Left sidebar with Files / Search / Bookmarks tabs and contributed panels.
class WorkspaceLeftSidebar extends StatefulWidget {
  const WorkspaceLeftSidebar({
    required this.controller,
    required this.session,
    required this.l10n,
    required this.onOpenVault,
    this.onOpenInNewTab,
    this.onOpenToRight,
    this.isModuleEnabled,
    this.extraPanels = const <SidebarPanelContribution>[],
    this.showMobileNavigation = false,
    this.onOpenView,
    this.onOpenOverlay,
    super.key,
  });

  final WorkspaceController controller;
  final WorkspaceSession session;
  final AppLocalizations l10n;
  final VoidCallback onOpenVault;
  final ValueChanged<String>? onOpenInNewTab;
  final ValueChanged<String>? onOpenToRight;
  final bool Function(String moduleId)? isModuleEnabled;
  final List<SidebarPanelContribution> extraPanels;
  final bool showMobileNavigation;
  final ValueChanged<WorkspaceViewKind>? onOpenView;
  final ValueChanged<WorkspaceOverlay>? onOpenOverlay;

  @override
  State<WorkspaceLeftSidebar> createState() => _WorkspaceLeftSidebarState();
}

class _WorkspaceLeftSidebarState extends State<WorkspaceLeftSidebar> {
  String? _activeExtraPanelId;

  bool _enabled(String moduleId) =>
      widget.isModuleEnabled?.call(moduleId) ?? true;

  @override
  Widget build(BuildContext context) {
    final section = widget.session.state.leftSidebarSection;
    final l10n = widget.l10n;
    final activeExtra = _activeExtraPanelId == null
        ? null
        : widget.extraPanels
              .where((panel) => panel.id == _activeExtraPanelId)
              .firstOrNull;
    final subtleBorder = AppTokens.borderSubtle;
    return Container(
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(right: BorderSide(color: subtleBorder, width: 0.75)),
      ),
      child: Column(
        children: [
          Container(
            height: widget.showMobileNavigation
                ? AppTokens.mobileTopBarHeight
                : AppTokens.topBarHeight,
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: subtleBorder, width: 0.75),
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
                      if (_enabled('files'))
                        _SidebarTab(
                          icon: LucideIcons.folderClosed,
                          label: l10n.sidebarFiles,
                          touch: widget.showMobileNavigation,
                          selected:
                              activeExtra == null &&
                              section == WorkspaceLeftSection.files,
                          onTap: () {
                            setState(() => _activeExtraPanelId = null);
                            widget.session.setLeftSection(
                              WorkspaceLeftSection.files,
                            );
                          },
                        ),
                      if (_enabled('search'))
                        _SidebarTab(
                          icon: LucideIcons.search,
                          label: l10n.sidebarSearch,
                          touch: widget.showMobileNavigation,
                          selected:
                              activeExtra == null &&
                              section == WorkspaceLeftSection.search,
                          onTap: () {
                            setState(() => _activeExtraPanelId = null);
                            widget.session.setLeftSection(
                              WorkspaceLeftSection.search,
                            );
                          },
                        ),
                      if (_enabled('bookmarks'))
                        _SidebarTab(
                          icon: LucideIcons.bookmark,
                          label: l10n.sidebarBookmarks,
                          touch: widget.showMobileNavigation,
                          selected:
                              activeExtra == null &&
                              section == WorkspaceLeftSection.bookmarks,
                          onTap: () {
                            setState(() => _activeExtraPanelId = null);
                            widget.session.setLeftSection(
                              WorkspaceLeftSection.bookmarks,
                            );
                          },
                        ),
                      for (final panel in widget.extraPanels)
                        _SidebarTab(
                          icon: panel.icon,
                          label: panel.labelBuilder(l10n),
                          touch: widget.showMobileNavigation,
                          selected: activeExtra?.id == panel.id,
                          onTap: () =>
                              setState(() => _activeExtraPanelId = panel.id),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (widget.showMobileNavigation && widget.onOpenView != null)
            _buildMobileModuleStrip(l10n, subtleBorder),
          Expanded(
            child: activeExtra != null
                ? activeExtra.builder(context, l10n)
                : _buildContent(context, section),
          ),
          if (widget.showMobileNavigation && widget.onOpenOverlay != null)
            _buildMobileUtilityFooter(l10n, subtleBorder)
          else if (!widget.showMobileNavigation)
            _buildDesktopVaultFooter(l10n, subtleBorder),
        ],
      ),
    );
  }

  Widget _buildDesktopVaultFooter(AppLocalizations l10n, Color subtleBorder) {
    final vaultLabel = widget.controller.snapshot.isSample
        ? 'Locus'
        : p.basename(widget.controller.snapshot.rootPath);
    void openOverlay(WorkspaceOverlay overlay) {
      if (widget.onOpenOverlay != null) {
        widget.onOpenOverlay!(overlay);
      } else if (overlay == WorkspaceOverlay.vaultManager) {
        widget.onOpenVault();
      }
    }

    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: subtleBorder, width: 0.75)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Tooltip(
              message: l10n.vaultManagerTitle,
              child: Builder(
                builder: (buttonContext) => InkWell(
                  onTap: () => unawaited(
                    showVaultSwitcherMenu(
                      anchorContext: buttonContext,
                      controller: widget.controller,
                      l10n: l10n,
                      onOpenFolder: widget.onOpenVault,
                    ),
                  ),
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  hoverColor: AppTokens.hoverBg,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space2,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.folderGit2,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkSecondary,
                        ),
                        const SizedBox(width: AppTokens.space2),
                        Expanded(
                          child: Text(
                            vaultLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              weight: FontWeight.w500,
                              color: AppTokens.inkSecondary,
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
          ),
          Tooltip(
            message: l10n.settingsTitle,
            child: InkWell(
              onTap: () => openOverlay(WorkspaceOverlay.settings),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              child: SizedBox(
                width: 30,
                height: 30,
                child: Icon(
                  LucideIcons.settings,
                  size: AppTokens.iconXs,
                  color: AppTokens.inkSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileModuleStrip(AppLocalizations l10n, Color subtleBorder) {
    final activeKind = widget.session.state.activeLeaf.activeTab?.kind;
    final items = <({WorkspaceViewKind kind, IconData icon, String label})>[
      if (_enabled('home'))
        (
          kind: WorkspaceViewKind.home,
          icon: LucideIcons.house,
          label: l10n.homeTitle,
        ),
      if (_enabled('quick-notes'))
        (
          kind: WorkspaceViewKind.quickNotes,
          icon: LucideIcons.stickyNote,
          label: l10n.quickNotesTitle,
        ),
      if (_enabled('rss-reader'))
        (
          kind: WorkspaceViewKind.rss,
          icon: LucideIcons.rss,
          label: l10n.rssTitle,
        ),
      (
        kind: WorkspaceViewKind.graph,
        icon: LucideIcons.gitFork,
        label: l10n.ribbonGraph,
      ),
      (
        kind: WorkspaceViewKind.canvas,
        icon: LucideIcons.layoutDashboard,
        label: 'Canvas',
      ),
      if (_enabled('sketch'))
        (
          kind: WorkspaceViewKind.sketch,
          icon: LucideIcons.pencilRuler,
          label: l10n.sketchTitle,
        ),
      (kind: WorkspaceViewKind.base, icon: LucideIcons.table2, label: 'Bases'),
    ];
    return Container(
      height: AppTokens.mobileTopBarHeight,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: subtleBorder, width: 0.75)),
      ),
      child: ListView.separated(
        key: const ValueKey<String>('mobile-module-strip'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space2,
          vertical: AppTokens.space1,
        ),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppTokens.space1),
        itemBuilder: (context, index) {
          final item = items[index];
          final selected =
              !widget.controller.isDrawerOpen && activeKind == item.kind;
          return InkWell(
            onTap: () => widget.onOpenView?.call(item.kind),
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            hoverColor: AppTokens.hoverBg,
            child: Container(
              constraints: const BoxConstraints(minHeight: kMinTouchTarget),
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
              decoration: BoxDecoration(
                color: selected ? AppTokens.activeBg : Colors.transparent,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    item.icon,
                    size: AppTokens.iconSm,
                    color: selected
                        ? AppTokens.accentPrimary
                        : AppTokens.inkSecondary,
                  ),
                  const SizedBox(width: AppTokens.space1 + 2),
                  Text(
                    item.label,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? AppTokens.inkPrimary
                          : AppTokens.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMobileUtilityFooter(AppLocalizations l10n, Color subtleBorder) {
    final vaultLabel = widget.controller.snapshot.isSample
        ? 'Locus'
        : p.basename(widget.controller.snapshot.rootPath);
    return Container(
      height: AppTokens.mobileTopBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: subtleBorder, width: 0.75)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () =>
                  widget.onOpenOverlay?.call(WorkspaceOverlay.vaultManager),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.folderGit2,
                      size: AppTokens.iconSm,
                      color: AppTokens.inkSecondary,
                    ),
                    const SizedBox(width: AppTokens.space2),
                    Expanded(
                      child: Text(
                        vaultLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          weight: FontWeight.w500,
                          color: AppTokens.inkPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.pluginsTitle,
            iconSize: AppTokens.iconMd,
            style: IconButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              hoverColor: AppTokens.hoverBg,
            ),
            constraints: const BoxConstraints(
              minWidth: kMinTouchTarget,
              minHeight: kMinTouchTarget,
            ),
            padding: EdgeInsets.zero,
            onPressed: () =>
                widget.onOpenOverlay?.call(WorkspaceOverlay.plugins),
            icon: Icon(LucideIcons.puzzle, color: AppTokens.inkSecondary),
          ),
          IconButton(
            tooltip: l10n.settingsTitle,
            iconSize: AppTokens.iconMd,
            style: IconButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              hoverColor: AppTokens.hoverBg,
            ),
            constraints: const BoxConstraints(
              minWidth: kMinTouchTarget,
              minHeight: kMinTouchTarget,
            ),
            padding: EdgeInsets.zero,
            onPressed: () =>
                widget.onOpenOverlay?.call(WorkspaceOverlay.settings),
            icon: Icon(LucideIcons.settings, color: AppTokens.inkSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context, WorkspaceLeftSection section) {
    final index = switch (section) {
      WorkspaceLeftSection.files => 0,
      WorkspaceLeftSection.search => 1,
      WorkspaceLeftSection.bookmarks => 2,
    };
    return IndexedStack(
      index: index,
      children: [
        FileExplorerSidebar(
          controller: widget.controller,
          width: double.infinity,
          embedded: true,
          onClose: () => widget.session.toggleLeftSidebar(visible: false),
          // WorkspaceLeftSidebar provides the single vault switcher row in
          // both desktop and mobile footers; avoid a duplicate vault row here.
          onOpenVault: null,
          onOpenInNewTab: widget.onOpenInNewTab,
          onOpenToRight: widget.onOpenToRight,
        ),
        WorkspaceSearchSidebar(
          controller: widget.controller,
          l10n: widget.l10n,
        ),
        WorkspaceBookmarksSidebar(
          controller: widget.controller,
          l10n: widget.l10n,
        ),
      ],
    );
  }
}

class _SidebarTab extends StatelessWidget {
  const _SidebarTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.touch = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool touch;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Padding(
        padding: const EdgeInsets.only(right: 2),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          child: AnimatedContainer(
            duration: AppTokens.duration(
              AppTokens.motionMicro,
              reducedMotion: MediaQuery.disableAnimationsOf(context),
            ),
            curve: AppTokens.curveStandard,
            width: touch ? kMinTouchTarget : 34,
            height: touch ? kMinTouchTarget : 30,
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

class WorkspaceBookmarksSidebar extends StatelessWidget {
  const WorkspaceBookmarksSidebar({
    required this.controller,
    required this.l10n,
    this.onSelectSearch,
    super.key,
  });

  final WorkspaceController controller;
  final AppLocalizations l10n;
  final ValueChanged<String>? onSelectSearch;

  @override
  Widget build(BuildContext context) {
    final paths = controller.bookmarkPaths;
    final searches = controller.savedSearches;
    if (paths.isEmpty && searches.isEmpty) {
      return _SidebarMessage(text: l10n.bookmarksEmpty);
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
      children: [
        for (final path in paths)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space2,
              vertical: 1,
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              onTap: () => controller.openNoteByPath(path, openDrawer: true),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2 + 2,
                  vertical: 7,
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.bookmark,
                      size: AppTokens.iconXs,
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
            ),
          ),
        if (searches.isNotEmpty) ...[
          if (paths.isNotEmpty)
            Divider(height: 1, color: AppTokens.borderSubtle),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.space3,
              AppTokens.space3,
              AppTokens.space3,
              AppTokens.space1,
            ),
            child: Text(
              l10n.searchSaved,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: AppTokens.inkMuted,
              ),
            ),
          ),
          for (final query in searches)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space2,
                vertical: 1,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                hoverColor: AppTokens.hoverBg,
                onTap: () {
                  if (onSelectSearch != null) {
                    onSelectSearch!(query);
                  } else {
                    controller.addSearchHistory(query);
                    controller.openSearchOverlay(query: query);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2 + 2,
                    vertical: 7,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.search,
                        size: AppTokens.iconXs,
                        color: AppTokens.inkMuted,
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Expanded(
                        child: Text(
                          query,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}
