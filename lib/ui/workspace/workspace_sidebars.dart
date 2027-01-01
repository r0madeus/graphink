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
      if (_enabled('calendar'))
        (
          kind: WorkspaceViewKind.calendar,
          icon: LucideIcons.calendarDays,
          label: l10n.calendarTitle,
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

enum _SearchSort { relevance, fileName, modifiedNew, modifiedOld }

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
  List<({String path, String title, String snippet, int line})> _results =
      const [];
  bool _searching = false;
  bool _matchCase = false;
  bool _regex = false;
  bool _collapse = false;
  final Set<String> _collapsedPaths = <String>{};
  bool _showExplain = false;
  _SearchSort _sort = _SearchSort.relevance;
  String _lastRunQuery = '';
  double _tookMs = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  String _effectiveQuery(String raw) {
    final query = raw.trim();
    if (query.isEmpty) return query;
    if (_regex) {
      if (query.startsWith('/')) return query;
      return _matchCase ? '/$query/' : '/$query/i';
    }
    if (_matchCase &&
        !RegExp(
          r'(?:^|\s)(?:match-case|ignore-case):',
          caseSensitive: false,
        ).hasMatch(query)) {
      if (!query.contains(' ') && !query.contains(':')) {
        return 'match-case:$query';
      }
      if (!query.contains(':')) {
        final escaped = query.replaceAll('"', r'\"');
        return 'match-case:"$escaped"';
      }
      final parts = query.split(RegExp(r'\s+'));
      return parts
          .map((part) {
            if (part.isEmpty ||
                part.contains(':') ||
                part.startsWith('[') ||
                part.startsWith('-') ||
                part.startsWith('/') ||
                part.toUpperCase() == 'OR') {
              return part;
            }
            return 'match-case:$part';
          })
          .join(' ');
    }
    return query;
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () => _run(value));
    setState(() {});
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
    setState(() {
      _searching = true;
      _lastRunQuery = _effectiveQuery(query);
    });
    try {
      final response = await widget.controller.searchNotes(
        _effectiveQuery(query),
        limit: 200,
      );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _searching = false;
        _tookMs = response.tookMs;
        _results = response.hits
            .map(
              (hit) => (
                path: hit.path,
                title: hit.path,
                snippet: hit.lineText.trim(),
                line: hit.line,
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

  List<({String path, String title, String snippet, int line})>
  _sortedResults() {
    final results =
        List<({String path, String title, String snippet, int line})>.of(
          _results,
        );
    if (_sort == _SearchSort.relevance) return results;
    final modifiedByPath =
        (_sort == _SearchSort.modifiedNew || _sort == _SearchSort.modifiedOld)
        ? <String, DateTime>{
            for (final note in widget.controller.snapshot.notes)
              note.relativePath: note.modifiedAt,
          }
        : const <String, DateTime>{};
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    results.sort((a, b) {
      switch (_sort) {
        case _SearchSort.relevance:
          return 0;
        case _SearchSort.fileName:
          return p
              .basename(a.path.toLowerCase())
              .compareTo(p.basename(b.path.toLowerCase()));
        case _SearchSort.modifiedNew:
        case _SearchSort.modifiedOld:
          final result = (modifiedByPath[b.path] ?? epoch).compareTo(
            modifiedByPath[a.path] ?? epoch,
          );
          return _sort == _SearchSort.modifiedNew ? result : -result;
      }
    });
    return results;
  }

  Map<String, List<({String path, String title, String snippet, int line})>>
  _groupedResults() {
    final grouped =
        <
          String,
          List<({String path, String title, String snippet, int line})>
        >{};
    for (final result in _sortedResults()) {
      grouped.putIfAbsent(result.path, () => []).add(result);
    }
    return grouped;
  }

  List<({String token, String kind})> _explainTokens(AppLocalizations l10n) {
    final raw = _lastRunQuery.trim();
    if (raw.isEmpty) return const [];
    final tokens = <String>[];
    final buffer = StringBuffer();
    var inQuote = false;
    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (ch == '"') {
        inQuote = !inQuote;
        buffer.write(ch);
        continue;
      }
      if (!inQuote && (ch == ' ' || ch == '(' || ch == ')')) {
        final token = buffer.toString().trim();
        if (token.isNotEmpty) tokens.add(token);
        buffer.clear();
        continue;
      }
      buffer.write(ch);
    }
    final tail = buffer.toString().trim();
    if (tail.isNotEmpty) tokens.add(tail);
    final explained = <({String token, String kind})>[];
    for (final token in tokens) {
      String kind = l10n.searchExplainTerm;
      if (token.toUpperCase() == 'OR') {
        kind = l10n.searchExplainOr;
      } else if (token.startsWith('-') && token.length > 1) {
        kind = l10n.searchExplainNegation;
      } else if (token.startsWith('/') || _regex) {
        kind = l10n.searchExplainRegex;
      } else if (token.startsWith('"')) {
        kind = l10n.searchExplainPhrase;
      } else if (token.startsWith('[')) {
        kind = l10n.searchExplainProperty;
      } else if (RegExp(
        r'^task(-todo|-done)?:',
        caseSensitive: false,
      ).hasMatch(token)) {
        kind = l10n.searchExplainTask;
      } else if (RegExp(
        r'^(path|file|tag|content|line|section|block|match-case|ignore-case):',
        caseSensitive: false,
      ).hasMatch(token)) {
        kind = l10n.searchExplainFilter;
      }
      explained.add((token: token, kind: kind));
    }
    return explained;
  }

  List<TextSpan> _highlightSnippet(String text, String query, TextStyle base) {
    final terms = GlobalSearchOverlay.highlightTerms(query);
    if (terms.isEmpty) return <TextSpan>[TextSpan(text: text, style: base)];
    final pattern = RegExp(
      terms.map(RegExp.escape).join('|'),
      caseSensitive: _matchCase,
      unicode: true,
    );
    final spans = <TextSpan>[];
    var cursor = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(text: text.substring(cursor, match.start), style: base),
        );
      }
      spans.add(
        TextSpan(
          text: text.substring(match.start, match.end),
          style: base.copyWith(
            color: AppTokens.inkPrimary,
            fontWeight: FontWeight.w600,
            backgroundColor: AppTokens.highlightBg,
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor), style: base));
    }
    return spans;
  }

  Future<void> _copyResults() async {
    final l10n = widget.l10n;
    final text = _sortedResults()
        .map((result) => '${result.path}: ${result.snippet}')
        .join('\n');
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

  void _useQuery(String query) {
    _query.text = query;
    _query.selection = TextSelection.collapsed(offset: query.length);
    _debounce?.cancel();
    _run(query);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final queryText = _query.text.trim();
    final grouped = _groupedResults();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppTokens.space2),
          child: Column(
            children: [
              TextField(
                controller: _query,
                onChanged: _onChanged,
                onSubmitted: (value) {
                  widget.controller.addSearchHistory(value);
                  _run(value);
                },
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l10n.searchSidebarHint,
                  prefixIcon: const Icon(
                    LucideIcons.search,
                    size: AppTokens.iconXs,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.space1 + 2),
              Row(
                children: [
                  _SearchToggle(
                    label: 'Aa',
                    tooltip: l10n.searchMatchCase,
                    active: _matchCase,
                    onTap: () {
                      setState(() => _matchCase = !_matchCase);
                      _run(_query.text);
                    },
                  ),
                  _SearchToggle(
                    label: '.*',
                    tooltip: l10n.searchRegex,
                    active: _regex,
                    onTap: () {
                      setState(() => _regex = !_regex);
                      _run(_query.text);
                    },
                  ),
                  _SearchToggle(
                    icon: _collapse
                        ? LucideIcons.chevronsUpDown
                        : LucideIcons.chevronsDownUp,
                    tooltip: l10n.searchCollapse,
                    active: _collapse,
                    onTap: () => setState(() {
                      _collapse = !_collapse;
                      _collapsedPaths.clear();
                      if (_collapse) {
                        _collapsedPaths.addAll(grouped.keys);
                      }
                    }),
                  ),
                  _SearchToggle(
                    icon: LucideIcons.compass,
                    tooltip: l10n.searchExplain,
                    active: _showExplain,
                    onTap: () => setState(() => _showExplain = !_showExplain),
                  ),
                  const Spacer(),
                  PopupMenuButton<_SearchSort>(
                    tooltip: l10n.explorerSortTooltip,
                    padding: EdgeInsets.zero,
                    iconSize: AppTokens.iconSm,
                    style: IconButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      minimumSize: const Size(28, 28),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      ),
                      hoverColor: AppTokens.hoverBg,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    icon: Icon(
                      LucideIcons.slidersHorizontal,
                      color: AppTokens.inkMuted,
                    ),
                    onSelected: (value) => setState(() => _sort = value),
                    itemBuilder: (context) => [
                      for (final option in _SearchSort.values)
                        CheckedPopupMenuItem<_SearchSort>(
                          value: option,
                          checked: _sort == option,
                          child: Text(switch (option) {
                            _SearchSort.relevance => l10n.searchSortRelevance,
                            _SearchSort.fileName => l10n.searchSortFileName,
                            _SearchSort.modifiedNew =>
                              l10n.searchSortModifiedNew,
                            _SearchSort.modifiedOld =>
                              l10n.searchSortModifiedOld,
                          }, style: AppTheme.ui(size: AppTokens.textMeta)),
                        ),
                    ],
                  ),
                  Tooltip(
                    message: l10n.searchSave,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: queryText.isEmpty
                          ? null
                          : () => widget.controller.saveSearch(queryText),
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Icon(
                          LucideIcons.bookmark,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ),
                  ),
                  Tooltip(
                    message: l10n.searchCopy,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: _results.isEmpty ? null : _copyResults,
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Icon(
                          LucideIcons.files,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_showExplain && _lastRunQuery.isNotEmpty) ...[
                const SizedBox(height: AppTokens.space2),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppTokens.space3),
                  decoration: BoxDecoration(
                    color: AppTokens.canvas,
                    border: Border.all(color: AppTokens.borderSubtle, width: 1),
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.searchExplainTitle,
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight: FontWeight.w600,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: AppTokens.space1),
                      for (final entry in _explainTokens(l10n))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '• ${entry.token} — ${entry.kind}',
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Divider(height: 1, color: AppTokens.borderSubtle),
        Expanded(
          child: queryText.isEmpty
              ? _buildHistory(l10n)
              : _searching && _results.isEmpty
              ? const Center(
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 1.5),
                  ),
                )
              : _results.isEmpty
              ? _SidebarMessage(text: l10n.searchNoResults)
              : ListView(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppTokens.space1,
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space3,
                        vertical: AppTokens.space1 + 2,
                      ),
                      child: Text(
                        l10n.searchResultsCount(
                          _results.length,
                          _tookMs.toStringAsFixed(1),
                        ),
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkMuted,
                          tabular: true,
                        ),
                      ),
                    ),
                    for (final entry in grouped.entries) ...[
                      _SearchFileHeader(
                        path: entry.key,
                        count: entry.value.length,
                        collapsed: _collapsedPaths.contains(entry.key),
                        onTap: () {
                          setState(() {
                            if (!_collapsedPaths.remove(entry.key)) {
                              _collapsedPaths.add(entry.key);
                            }
                            _collapse =
                                grouped.isNotEmpty &&
                                _collapsedPaths.length == grouped.length;
                          });
                        },
                        onOpen: () => widget.controller.openNoteByPath(
                          entry.key,
                          openDrawer: true,
                        ),
                      ),
                      if (!_collapsedPaths.contains(entry.key))
                        for (final hit in entry.value)
                          NoteHoverPreview(
                            controller: widget.controller,
                            notePath: hit.path,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppTokens.space2,
                                vertical: 1,
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  AppTokens.radiusSm,
                                ),
                                hoverColor: AppTokens.hoverBg,
                                onTap: () {
                                  widget.controller.addSearchHistory(queryText);
                                  widget.controller.openNoteByPath(
                                    hit.path,
                                    openDrawer: true,
                                    line: hit.line,
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppTokens.space2 + 2,
                                    vertical: 7,
                                  ),
                                  child: RichText(
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    text: TextSpan(
                                      children: _highlightSnippet(
                                        hit.snippet.isEmpty
                                            ? entry.key
                                            : hit.snippet,
                                        queryText,
                                        AppTheme.ui(
                                          size: AppTokens.textMeta,
                                          color: AppTokens.inkSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildHistory(AppLocalizations l10n) {
    final saved = widget.controller.savedSearches;
    final history = widget.controller.searchHistory;
    if (saved.isEmpty && history.isEmpty) {
      return _SidebarMessage(text: l10n.searchEmptyHint);
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space2),
      children: [
        if (saved.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space1,
            ),
            child: Text(
              l10n.searchSaved,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: AppTokens.inkSecondary,
              ),
            ),
          ),
          for (final query in saved)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space2,
                vertical: 1,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: () => _useQuery(query),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space2 + 2,
                          vertical: 7,
                        ),
                        child: Text(
                          query,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                        ),
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    hoverColor: AppTokens.hoverBg,
                    onTap: () => widget.controller.removeSavedSearch(query),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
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
          const SizedBox(height: AppTokens.space3),
        ],
        if (history.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space1,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.searchHistory,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  hoverColor: AppTokens.hoverBg,
                  onTap: widget.controller.clearSearchHistory,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space1 + 2,
                      vertical: 2,
                    ),
                    child: Text(
                      l10n.clearHistory,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (final query in history)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space2,
                vertical: 1,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                hoverColor: AppTokens.hoverBg,
                onTap: () => _useQuery(query),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2 + 2,
                    vertical: 7,
                  ),
                  child: Text(
                    query,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _SearchToggle extends StatelessWidget {
  const _SearchToggle({
    this.label,
    this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  final String? label;
  final IconData? icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.only(right: AppTokens.space1),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: active ? AppTokens.activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: icon != null
                ? Icon(
                    icon,
                    size: AppTokens.iconXs,
                    color: active
                        ? AppTokens.accentPrimary
                        : AppTokens.inkMuted,
                  )
                : Text(
                    label ?? '',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: active
                          ? AppTokens.accentPrimary
                          : AppTokens.inkMuted,
                      tabular: true,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _SearchFileHeader extends StatelessWidget {
  const _SearchFileHeader({
    required this.path,
    required this.count,
    required this.collapsed,
    required this.onTap,
    required this.onOpen,
  });

  final String path;
  final int count;
  final bool collapsed;
  final VoidCallback onTap;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space2,
        AppTokens.space2,
        AppTokens.space2,
        1,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space2 + 2,
            vertical: 6,
          ),
          child: Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                hoverColor: AppTokens.hoverBg,
                onTap: onTap,
                child: Icon(
                  collapsed
                      ? LucideIcons.chevronRight
                      : LucideIcons.chevronDown,
                  size: AppTokens.iconXs,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(width: AppTokens.space1 + 2),
              Expanded(
                child: Text(
                  p.basenameWithoutExtension(path),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              Text(
                '$count',
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w600,
                  color: AppTokens.inkMuted,
                  tabular: true,
                ),
              ),
            ],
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
