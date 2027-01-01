import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/note_preview.dart';
import '../core/workspace_v2.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../state/workspace_session.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/models.dart';
import 'workspace/workspace_components.dart';
import 'responsive_utils.dart';

/// Full-screen Chrome-Mobile-style 2-column grid tab switcher with live
/// content preview cards, active tab highlight, swipe-to-dismiss, pin toggle,
/// and quick new-tab creation.
class MobileTabSwitcherScreen extends StatelessWidget {
  const MobileTabSwitcherScreen({
    super.key,
    required this.controller,
    required this.session,
    required this.onSelectTab,
    required this.onCloseTab,
    required this.onNewTab,
  });

  final WorkspaceController controller;
  final WorkspaceSession session;
  final Future<void> Function(WorkspacePaneLeafV2 leaf, WorkspaceTabV2 tab)
  onSelectTab;
  final Future<void> Function(WorkspacePaneLeafV2 leaf, WorkspaceTabV2 tab)
  onCloseTab;
  final VoidCallback onNewTab;

  /// Opens the tab switcher as a full-screen animated route.
  static Future<void> show({
    required BuildContext context,
    required WorkspaceController controller,
    required WorkspaceSession session,
    required Future<void> Function(WorkspacePaneLeafV2 leaf, WorkspaceTabV2 tab)
    onSelectTab,
    required Future<void> Function(WorkspacePaneLeafV2 leaf, WorkspaceTabV2 tab)
    onCloseTab,
    required VoidCallback onNewTab,
  }) {
    final duration = AppTokens.duration(
      AppTokens.motionModal,
      reducedMotion: controller.reducedMotion,
    );
    return Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        transitionDuration: duration,
        reverseTransitionDuration: duration,
        pageBuilder: (_, _, _) => MobileTabSwitcherScreen(
          controller: controller,
          session: session,
          onSelectTab: onSelectTab,
          onCloseTab: onCloseTab,
          onNewTab: onNewTab,
        ),
        transitionsBuilder: (_, animation, _, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: AppTokens.curveEmphasized,
          );
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppTokens.canvas,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([controller, session]),
          builder: (context, _) {
            final leaves = session.state.leaves.toList();
            final tabs = <({WorkspacePaneLeafV2 leaf, WorkspaceTabV2 tab})>[
              for (final leaf in leaves)
                for (final tab in leaf.tabs) (leaf: leaf, tab: tab),
            ];
            final activePaneId = session.state.activePaneId;

            return Column(
              children: [
                _buildTopBar(context, l10n, tabs),
                Divider(height: 1, color: AppTokens.borderSubtle),
                Expanded(
                  child: tabs.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.layers,
                                size: AppTokens.iconLg,
                                color: AppTokens.inkMuted,
                              ),
                              const SizedBox(height: AppTokens.space3),
                              FilledButton.icon(
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  onNewTab();
                                },
                                icon: const Icon(
                                  LucideIcons.plus,
                                  size: AppTokens.iconSm,
                                ),
                                label: Text(l10n.newTab),
                              ),
                            ],
                          ),
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = constraints.maxWidth >= 720 ? 3 : 2;
                            return GridView.builder(
                              padding: const EdgeInsets.all(AppTokens.space3),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: cols,
                                    crossAxisSpacing: AppTokens.space3,
                                    mainAxisSpacing: AppTokens.space3,
                                    childAspectRatio: 0.92,
                                  ),
                              itemCount: tabs.length,
                              itemBuilder: (context, index) {
                                final entry = tabs[index];
                                final isActive =
                                    entry.leaf.id == activePaneId &&
                                    entry.tab.id == entry.leaf.activeTabId;
                                return _ChromeTabCard(
                                  key: ValueKey('mobile-tab-${entry.tab.id}'),
                                  controller: controller,
                                  l10n: l10n,
                                  tab: entry.tab,
                                  isActive: isActive,
                                  onTap: () async {
                                    Navigator.of(context).pop();
                                    await onSelectTab(entry.leaf, entry.tab);
                                  },
                                  onClose: () {
                                    unawaited(
                                      onCloseTab(entry.leaf, entry.tab),
                                    );
                                  },
                                  onTogglePin: () {
                                    session.togglePin(
                                      entry.leaf.id,
                                      entry.tab.id,
                                    );
                                  },
                                );
                              },
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    AppLocalizations l10n,
    List<({WorkspacePaneLeafV2 leaf, WorkspaceTabV2 tab})> tabs,
  ) {
    return Container(
      height: AppTokens.mobileTopBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
      color: AppTokens.surface,
      child: Row(
        children: [
          IconButton(
            tooltip: l10n.newTab,
            onPressed: () {
              Navigator.of(context).pop();
              onNewTab();
            },
            icon: Icon(
              LucideIcons.plus,
              size: AppTokens.iconMd,
              color: AppTokens.inkPrimary,
            ),
          ),
          const SizedBox(width: AppTokens.space1),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    l10n.tabsTitle,
                    style: AppTheme.ui(
                      size: AppTokens.textSection,
                      weight: FontWeight.w700,
                      color: AppTokens.inkPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                Container(
                  constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTokens.elevated,
                    borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                    border: Border.all(color: AppTokens.borderSubtle, width: 1),
                  ),
                  child: Text(
                    '${tabs.length}',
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
          PopupMenuButton<String>(
            icon: Icon(
              LucideIcons.ellipsisVertical,
              size: AppTokens.iconMd,
              color: AppTokens.inkSecondary,
            ),
            onSelected: (value) async {
              if (value == 'closeAll') {
                final closable = tabs
                    .where((entry) => !entry.tab.pinned)
                    .toList(growable: false);
                for (final entry in closable) {
                  await onCloseTab(entry.leaf, entry.tab);
                }
              }
            },
            itemBuilder: (context) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'closeAll',
                child: Text(l10n.tabMenuCloseAll),
              ),
            ],
          ),
          IconButton(
            tooltip: l10n.close,
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(
              LucideIcons.x,
              size: AppTokens.iconMd,
              color: AppTokens.inkPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChromeTabCard extends StatelessWidget {
  const _ChromeTabCard({
    super.key,
    required this.controller,
    required this.l10n,
    required this.tab,
    required this.isActive,
    required this.onTap,
    required this.onClose,
    required this.onTogglePin,
  });

  final WorkspaceController controller;
  final AppLocalizations l10n;
  final WorkspaceTabV2 tab;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onClose;
  final VoidCallback onTogglePin;

  NoteDocument? _resolveNote() {
    final path = tab.notePath;
    if (path == null || path.isEmpty) return null;
    for (final note in controller.snapshot.notes) {
      if (note.relativePath == path) return note;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final title = workspaceViewTitle(l10n, tab);
    final card = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        boxShadow: AppTheme.floatingShadow(),
      ),
      child: Material(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onTogglePin,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              border: Border.all(
                color: isActive
                    ? AppTokens.accentPrimary
                    : AppTokens.borderSubtle,
                width: isActive ? 1.5 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Chrome-style tab card header strip.
                Container(
                  height: 46,
                  padding: const EdgeInsets.only(left: 10, right: 2),
                  color: isActive ? AppTokens.activeBg : AppTokens.elevated,
                  child: Row(
                    children: [
                      Icon(
                        workspaceViewIcon(tab),
                        size: AppTokens.iconSm,
                        color: isActive
                            ? AppTokens.accentPrimary
                            : AppTokens.inkSecondary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            weight: FontWeight.w600,
                            color: AppTokens.inkPrimary,
                          ),
                        ),
                      ),
                      if (tab.pinned)
                        SizedBox(
                          width: kMinTouchTarget,
                          height: kMinTouchTarget,
                          child: InkWell(
                            onTap: onTogglePin,
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusMd,
                            ),
                            child: Center(
                              child: Tooltip(
                                message: l10n.tabMenuUnpin,
                                child: Icon(
                                  LucideIcons.pin,
                                  size: AppTokens.iconSm,
                                  color: AppTokens.accentPrimary,
                                ),
                              ),
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          width: kMinTouchTarget,
                          height: kMinTouchTarget,
                          child: InkWell(
                            onTap: onClose,
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusMd,
                            ),
                            child: Center(
                              child: Tooltip(
                                message: l10n.closeTab,
                                child: Icon(
                                  LucideIcons.x,
                                  size: AppTokens.iconSm,
                                  color: AppTokens.inkMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Divider(height: 1, color: AppTokens.borderSubtle),
                // Live miniature preview surface.
                Expanded(
                  child: Container(
                    color: AppTokens.canvas,
                    padding: const EdgeInsets.all(10),
                    child: _buildPreviewBody(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (tab.pinned) return card;

    final dismissBg = Container(
      decoration: BoxDecoration(
        color: AppTokens.signalRec.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(color: AppTokens.signalRec.withValues(alpha: 0.45)),
      ),
      alignment: Alignment.center,
      child: Icon(
        LucideIcons.x,
        size: AppTokens.iconLg,
        color: AppTokens.signalRec,
      ),
    );

    return Dismissible(
      key: ValueKey('dismiss-tab-${tab.id}'),
      direction: DismissDirection.horizontal,
      background: dismissBg,
      secondaryBackground: dismissBg,
      onDismissed: (_) => onClose(),
      child: card,
    );
  }

  Widget _buildPreviewBody() {
    switch (tab.kind) {
      case WorkspaceViewKind.note:
        final note = _resolveNote();
        if (note == null) {
          return _centeredBadgePreview(LucideIcons.filePlus, l10n.newTab, null);
        }
        final snippet = notePreviewText(note.body, maxLength: 180);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (note.folder.isNotEmpty) ...[
              Text(
                note.folder,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: 6),
            ],
            Expanded(
              child: Text(
                snippet.isEmpty ? '—' : snippet,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkSecondary,
                  height: 1.45,
                ),
              ),
            ),
          ],
        );
      case WorkspaceViewKind.home:
        return _centeredBadgePreview(LucideIcons.house, l10n.homeTitle, null);
      case WorkspaceViewKind.calendar:
        return _centeredBadgePreview(
          LucideIcons.calendarDays,
          l10n.calendarTitle,
          null,
        );
      case WorkspaceViewKind.graph:
        final nodeCount = controller.snapshot.notes.length;
        return _centeredBadgePreview(
          LucideIcons.network,
          l10n.ribbonGraph,
          '$nodeCount ${l10n.filesTitle.toLowerCase()}',
        );
      case WorkspaceViewKind.quickNotes:
        return _centeredBadgePreview(
          LucideIcons.stickyNote,
          l10n.quickNotesTitle,
          null,
        );
      case WorkspaceViewKind.rss:
        return _centeredBadgePreview(LucideIcons.rss, l10n.rssTitle, null);
      case WorkspaceViewKind.fileViewer:
        final path = tab.notePath ?? '';
        final ext = p.extension(path).toUpperCase();
        return _centeredBadgePreview(
          workspaceViewIcon(tab),
          path.isEmpty ? 'File' : p.basename(path),
          ext.isEmpty ? null : ext.substring(1),
        );
      case WorkspaceViewKind.canvas:
        return _centeredBadgePreview(
          LucideIcons.layoutDashboard,
          'Canvas',
          null,
        );
      case WorkspaceViewKind.base:
        return _centeredBadgePreview(LucideIcons.database, 'Bases', null);
      case WorkspaceViewKind.search:
        return _centeredBadgePreview(
          LucideIcons.search,
          l10n.ribbonSearch,
          null,
        );
      case WorkspaceViewKind.bookmarks:
        return _centeredBadgePreview(
          LucideIcons.bookmark,
          l10n.ribbonBookmarks,
          null,
        );
      case WorkspaceViewKind.relationQuery:
        return _centeredBadgePreview(
          LucideIcons.table2,
          l10n.relationQueryTitle,
          null,
        );
      case WorkspaceViewKind.sketch:
        return _centeredBadgePreview(
          LucideIcons.pencilRuler,
          l10n.sketchTitle,
          null,
        );
      case WorkspaceViewKind.plugin:
        return _centeredBadgePreview(
          LucideIcons.puzzle,
          workspaceViewTitle(l10n, tab),
          null,
        );
    }
  }

  Widget _centeredBadgePreview(IconData icon, String label, String? subtitle) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppTokens.surface,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              border: Border.all(color: AppTokens.borderSubtle),
            ),
            child: Icon(
              icon,
              size: AppTokens.iconMd,
              color: AppTokens.inkSecondary,
            ),
          ),
          const SizedBox(height: AppTokens.space2),
          Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              weight: FontWeight.w600,
              color: AppTokens.inkSecondary,
            ),
          ),
          if (subtitle != null && subtitle.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
                tabular: true,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
