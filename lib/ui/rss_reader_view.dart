import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/media_service.dart';
import '../core/rss/rss.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'locus_ui.dart';
import 'responsive_utils.dart';
import 'rss_reader_dialogs.dart';

/// Filter scope for the RSS article list.
enum RssListFilter { all, unread, starred }

/// Rendering mode in the article reading pane.
enum RssRenderMode {
  /// Default: Rich HTML rendered via pure-Flutter [HtmlWidget] (closest to
  /// original layout, theme-aware, script-safe, no heavy WebView).
  richHtml,

  /// Clean Markdown preview showing how the article will look in the vault.
  markdown,
}

/// Responsive RSS Reader view:
/// - Desktop (`>= 960px`): 3-column (Feeds/Folders -> Articles -> Reader)
/// - Tablet (`640..959px`): 2-column (Feed selector + Articles -> Reader)
/// - Mobile (`< 640px`): 2-level flow (Article list <-> Full-screen Reader)
class RssReaderView extends StatefulWidget {
  const RssReaderView({
    super.key,
    required this.service,
    this.onOpenSavedNote,
    this.onQuoteToNote,
    this.onOpenExternalUrl,
    this.onPlayAudio,
    this.onUnreadCountChanged,
    this.initialItemId,
  });

  final RssService service;

  /// Called when the user clicks "Open note" for an archived article.
  final ValueChanged<String>? onOpenSavedNote;

  /// Called when the user sends a formatted quote snippet to the active note.
  final Future<void> Function(String markdownQuote)? onQuoteToNote;

  /// Optional handler to open an article URL in the system browser.
  final Future<void> Function(String url)? onOpenExternalUrl;

  /// Optional handler to play a podcast `<enclosure>` audio URL.
  final Future<void> Function(RssItem item, RssEnclosure enclosure)?
  onPlayAudio;

  /// Notifies host (e.g. status bar module) whenever unread count changes.
  final ValueChanged<int>? onUnreadCountChanged;

  /// Optional item to open directly (e.g. from a Home RSS highlight).
  final String? initialItemId;

  @override
  State<RssReaderView> createState() => _RssReaderViewState();
}

class _RssReaderViewState extends State<RssReaderView> {
  List<RssFeed> _feeds = const <RssFeed>[];
  List<RssItem> _allItems = const <RssItem>[];
  Map<String, RssItemState> _states = const <String, RssItemState>{};

  RssListFilter _filter = RssListFilter.all;
  String? _selectedFeedId;
  String? _selectedFolder;
  String _searchQuery = '';
  RssItem? _selectedItem;
  RssRenderMode _renderMode = RssRenderMode.richHtml;

  bool _loading = true;
  bool _refreshing = false;
  bool _fetchingFullText = false;
  bool _savingNote = false;
  String? _statusMessage;

  final _searchCtrl = TextEditingController();
  final ScrollController _readerScrollCtrl = ScrollController();
  final Map<String, String> _markdownCache = <String, String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_loadFromStore());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _readerScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadFromStore() async {
    final feeds = await widget.service.store.loadFeeds();
    final states = await widget.service.store.loadMergedItemStates();
    final combined = <RssItem>[];
    for (final feed in feeds) {
      combined.addAll(await widget.service.store.loadFeedItems(feed.id));
    }
    combined.sort((a, b) {
      final aDate =
          a.publishedAt ??
          a.fetchedAt ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final bDate =
          b.publishedAt ??
          b.fetchedAt ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return bDate.compareTo(aDate);
    });

    if (!mounted) return;
    RssItem? updatedSelection;
    if (_selectedItem != null) {
      for (final item in combined) {
        if (item.id == _selectedItem!.id) {
          updatedSelection = item;
          break;
        }
      }
    }

    final initialId = widget.initialItemId;
    if (updatedSelection == null && initialId != null && initialId.isNotEmpty) {
      for (final item in combined) {
        if (item.id == initialId) {
          updatedSelection = item;
          break;
        }
      }
    }
    setState(() {
      _feeds = feeds;
      _allItems = combined;
      _states = states;
      _selectedItem = updatedSelection;
      _loading = false;
    });
    _notifyUnreadCount();
    if (updatedSelection != null &&
        updatedSelection.id == widget.initialItemId &&
        _states[updatedSelection.id]?.isRead != true) {
      await _selectItem(updatedSelection);
    }
  }

  void _notifyUnreadCount() {
    final unread = _allItems.where((item) {
      final st = _states[item.id];
      return st == null || (!st.isRead && !st.isHidden);
    }).length;
    widget.onUnreadCountChanged?.call(unread);
  }

  RssFeed? _feedFor(String feedId) {
    for (final f in _feeds) {
      if (f.id == feedId) return f;
    }
    return null;
  }

  List<RssItem> get _filteredItems {
    final q = _searchQuery.trim().toLowerCase();
    return _allItems
        .where((item) {
          final st = _states[item.id] ?? const RssItemState();
          if (st.isHidden) return false;
          if (_selectedFeedId != null && item.feedId != _selectedFeedId) {
            return false;
          }
          if (_selectedFolder != null) {
            final feed = _feedFor(item.feedId);
            if ((feed?.folder ?? '') != _selectedFolder) return false;
          }
          if (_filter == RssListFilter.unread && st.isRead) return false;
          if (_filter == RssListFilter.starred && !st.isStarred) return false;
          if (q.isNotEmpty) {
            final hay = '${item.title}\n${item.summary}\n${item.author ?? ''}'
                .toLowerCase();
            if (!hay.contains(q)) return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  int _unreadCountForFeed(String feedId) {
    return _allItems.where((item) {
      if (item.feedId != feedId) return false;
      final st = _states[item.id];
      return st == null || (!st.isRead && !st.isHidden);
    }).length;
  }

  Future<void> _refreshAll() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _statusMessage = null;
    });
    try {
      final results = await widget.service.refreshAll();
      final newTotal = results.fold<int>(0, (acc, r) => acc + r.newItemCount);
      final errCount = results.where((r) => !r.isOk).length;
      await _loadFromStore();
      if (!mounted) return;
      setState(() {
        _statusMessage = errCount > 0
            ? '+$newTotal (${results.length - errCount}/${results.length} OK)'
            : '+$newTotal';
      });
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _handleAddFeed() async {
    final input = await showRssAddFeedDialog(
      context,
      defaultTargetFolder: widget.service.config.defaultTargetFolder,
    );
    if (input == null || !mounted) return;
    setState(() {
      _refreshing = true;
      _statusMessage = null;
    });
    try {
      final feed = await widget.service.addFeed(
        input.url,
        folder: input.folder,
        autoSaveMode: input.autoSaveMode,
        targetFolder: input.targetFolder,
        fetchFullText: input.fetchFullText,
        downloadImages: input.downloadImages,
      );
      await _loadFromStore();
      if (!mounted) return;
      setState(() {
        _selectedFeedId = feed.id;
        _selectedFolder = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = e.toString());
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _handleManageRules() async {
    final current = await widget.service.store.loadRules();
    if (!mounted) return;
    final updated = await showRssRulesDialog(context, initialRules: current);
    if (updated == null) return;
    await widget.service.store.saveRules(updated);
  }

  Future<void> _handleOpml() async {
    final exported = await widget.service.exportOpml();
    if (!mounted) return;
    final xml = await showRssOpmlDialog(context, currentOpmlExport: exported);
    if (xml == null || xml.trim().isEmpty) return;
    final added = await widget.service.importOpml(xml);
    await _loadFromStore();
    if (!mounted) return;
    setState(() => _statusMessage = '+$added OPML');
  }

  Future<void> _markAllVisibleRead() async {
    final unread = _filteredItems
        .where((item) => !(_states[item.id]?.isRead ?? false))
        .toList(growable: false);
    for (final item in unread) {
      await widget.service.setRead(item.id, isRead: true);
    }
    await _loadFromStore();
  }

  Future<void> _refreshSingleFeed(RssFeed feed) async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _statusMessage = null;
    });
    try {
      final res = await widget.service.refreshFeed(feed.id);
      await _loadFromStore();
      if (!mounted) return;
      setState(() => _statusMessage = '+${res.newItemCount}');
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _deleteFeed(RssFeed feed) async {
    await widget.service.removeFeed(feed.id);
    if (!mounted) return;
    if (_selectedFeedId == feed.id) {
      _selectedFeedId = null;
    }
    if (_selectedItem?.feedId == feed.id) {
      _selectedItem = null;
    }
    await _loadFromStore();
  }

  Future<void> _selectItem(RssItem item) async {
    setState(() => _selectedItem = item);
    if (_readerScrollCtrl.hasClients) {
      _readerScrollCtrl.jumpTo(0);
    }
    final st = _states[item.id];
    if (st == null || !st.isRead) {
      await widget.service.setRead(item.id, isRead: true);
      final updatedStates = Map<String, RssItemState>.from(_states);
      updatedStates[item.id] = (st ?? const RssItemState()).copyWith(
        isRead: true,
      );
      if (!mounted) return;
      setState(() => _states = updatedStates);
      _notifyUnreadCount();
    }
  }

  Future<void> _toggleRead(RssItem item) async {
    final current = _states[item.id]?.isRead ?? false;
    await widget.service.setRead(item.id, isRead: !current);
    final updatedStates = Map<String, RssItemState>.from(_states);
    updatedStates[item.id] = (_states[item.id] ?? const RssItemState())
        .copyWith(isRead: !current);
    if (!mounted) return;
    setState(() => _states = updatedStates);
    _notifyUnreadCount();
  }

  Future<void> _toggleStarred(RssItem item) async {
    final current = _states[item.id]?.isStarred ?? false;
    final feed = _feedFor(item.feedId);
    final savedPath = await widget.service.setStarred(
      item,
      isStarred: !current,
      feed: feed,
    );
    final updatedStates = Map<String, RssItemState>.from(_states);
    updatedStates[item.id] = (_states[item.id] ?? const RssItemState())
        .copyWith(
          isStarred: !current,
          savedNotePath: savedPath ?? _states[item.id]?.savedNotePath,
        );
    if (!mounted) return;
    setState(() => _states = updatedStates);
  }

  Future<void> _fetchFullText(RssItem item) async {
    if (_fetchingFullText) return;
    setState(() {
      _fetchingFullText = true;
      _statusMessage = null;
    });
    try {
      final updated = await widget.service.fetchFullText(item.feedId, item.id);
      await _loadFromStore();
      if (!mounted) return;
      setState(() => _selectedItem = updated);
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = e.toString());
    } finally {
      if (mounted) setState(() => _fetchingFullText = false);
    }
  }

  Future<void> _saveToVault(RssItem item) async {
    if (_savingNote) return;
    setState(() {
      _savingNote = true;
      _statusMessage = null;
    });
    try {
      final feed = _feedFor(item.feedId);
      final relPath = await widget.service.saveItemToVault(item, feed: feed);
      final updatedStates = Map<String, RssItemState>.from(_states);
      updatedStates[item.id] = (_states[item.id] ?? const RssItemState())
          .copyWith(savedNotePath: relPath);
      if (!mounted) return;
      setState(() {
        _states = updatedStates;
        _statusMessage = relPath;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = e.toString());
    } finally {
      if (mounted) setState(() => _savingNote = false);
    }
  }

  Future<void> _quoteToNote(RssItem item) async {
    final seed = item.contentMarkdown.isNotEmpty
        ? item.contentMarkdown
        : RssReadability.htmlToMarkdown(
            item.contentHtml.isNotEmpty ? item.contentHtml : item.summary,
            baseUrl: item.url,
          );
    final excerpt = seed.length > 360 ? '${seed.substring(0, 357)}...' : seed;
    final edited = await showRssQuoteDialog(context, initialExcerpt: excerpt);
    if (edited == null || edited.trim().isEmpty) return;

    final feedTitle = _feedFor(item.feedId)?.title ?? item.feedId;
    final quotedLines = edited
        .trim()
        .split('\n')
        .map((line) => '> $line')
        .join('\n');
    final sourceLink = item.url != null && item.url!.isNotEmpty
        ? '[${item.title}](${item.url})'
        : item.title;
    final snippet = '\n$quotedLines\n> — $sourceLink ($feedTitle)\n';
    await widget.onQuoteToNote?.call(snippet);
  }

  Future<void> _openExternal(String url) async {
    if (widget.onOpenExternalUrl != null) {
      await widget.onOpenExternalUrl!(url);
      return;
    }
    try {
      if (Platform.isLinux) {
        await Process.start('xdg-open', <String>[url]);
      } else if (Platform.isMacOS) {
        await Process.start('open', <String>[url]);
      } else if (Platform.isWindows) {
        await Process.start('cmd', <String>['/c', 'start', '', url]);
      }
    } catch (_) {
      // Non-fatal if OS launcher unavailable.
    }
  }

  Future<void> _playPodcast(RssItem item, RssEnclosure enclosure) async {
    if (widget.onPlayAudio != null) {
      await widget.onPlayAudio!(item, enclosure);
      return;
    }
    await MediaService.instance.playFile(enclosure.url);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Container(
      color: AppTokens.canvas,
      child: Column(
        children: [
          _buildTopToolbar(context, l10n),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >= 960) {
                        return _buildDesktopThreeColumn(l10n);
                      }
                      if (constraints.maxWidth >= 640) {
                        return _buildTabletTwoColumn(l10n);
                      }
                      return _buildMobileTwoLevel(l10n);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopToolbar(BuildContext context, AppLocalizations l10n) {
    final touch = isTouchLayout(context);
    return Container(
      height: touch ? AppTokens.mobileTopBarHeight : AppTokens.topBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(
          bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
        ),
      ),
      child: Row(
        children: [
          Icon(
            LucideIcons.rss,
            size: AppTokens.iconSm,
            color: AppTokens.accentPrimary,
          ),
          const SizedBox(width: AppTokens.space2),
          Text(
            l10n.rssTitle,
            style: AppTheme.heading(
              size: AppTokens.textBody,
              color: AppTokens.inkPrimary,
              weight: FontWeight.w600,
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(width: AppTokens.space3),
            Flexible(
              child: Text(
                _statusMessage!,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                  tabular: true,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ] else
            const Spacer(),
          if (_statusMessage != null) const Spacer(),
          LocusIconButton(
            tooltip: l10n.rssAddFeed,
            icon: LucideIcons.plus,
            onPressed: _handleAddFeed,
          ),
          if (_refreshing)
            Tooltip(
              message: l10n.rssRefreshAll,
              child: SizedBox(
                width: touch ? kMinTouchTarget : 32,
                height: touch ? kMinTouchTarget : 32,
                child: const Center(
                  child: SizedBox(
                    width: AppTokens.iconXs,
                    height: AppTokens.iconXs,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            )
          else
            LocusIconButton(
              tooltip: l10n.rssRefreshAll,
              icon: LucideIcons.refreshCw,
              onPressed: _refreshAll,
            ),
          LocusIconButton(
            tooltip: l10n.rssRules,
            icon: LucideIcons.slidersHorizontal,
            onPressed: _handleManageRules,
          ),
          LocusIconButton(
            tooltip: l10n.rssOpml,
            icon: LucideIcons.fileCode2,
            onPressed: _handleOpml,
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopThreeColumn(AppLocalizations l10n) {
    return Row(
      children: [
        SizedBox(width: 224, child: _buildFeedSidebar(l10n)),
        VerticalDivider(width: 1, color: AppTokens.borderSubtle),
        SizedBox(width: 310, child: _buildArticleListPane(l10n)),
        VerticalDivider(width: 1, color: AppTokens.borderSubtle),
        Expanded(child: _buildReaderPane(l10n, showMobileBack: false)),
      ],
    );
  }

  Widget _buildTabletTwoColumn(AppLocalizations l10n) {
    return Row(
      children: [
        SizedBox(
          width: 290,
          child: Column(
            children: [
              _buildCompactFilterBar(l10n),
              Divider(height: 1, color: AppTokens.borderSubtle),
              Expanded(child: _buildArticleListPane(l10n)),
            ],
          ),
        ),
        VerticalDivider(width: 1, color: AppTokens.borderSubtle),
        Expanded(child: _buildReaderPane(l10n, showMobileBack: false)),
      ],
    );
  }

  Widget _buildMobileTwoLevel(AppLocalizations l10n) {
    if (_selectedItem != null) {
      return _buildReaderPane(l10n, showMobileBack: true);
    }
    return Column(
      children: [
        _buildCompactFilterBar(l10n),
        Divider(height: 1, color: AppTokens.borderSubtle),
        Expanded(child: _buildArticleListPane(l10n)),
      ],
    );
  }

  Widget _buildCompactFilterBar(AppLocalizations l10n) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space3,
        vertical: AppTokens.space2,
      ),
      child: Row(
        children: [
          _filterChip(l10n.rssAllItems, _filter == RssListFilter.all, () {
            setState(() {
              _filter = RssListFilter.all;
              _selectedFeedId = null;
              _selectedFolder = null;
            });
          }),
          const SizedBox(width: AppTokens.space2),
          _filterChip(
            l10n.rssUnread,
            _filter == RssListFilter.unread,
            () => setState(() => _filter = RssListFilter.unread),
          ),
          const SizedBox(width: AppTokens.space2),
          _filterChip(
            l10n.rssStarred,
            _filter == RssListFilter.starred,
            () => setState(() => _filter = RssListFilter.starred),
          ),
          for (final feed in _feeds) ...[
            const SizedBox(width: AppTokens.space2),
            _filterChip(
              feed.title,
              _selectedFeedId == feed.id,
              () => setState(() {
                _selectedFeedId = _selectedFeedId == feed.id ? null : feed.id;
                _selectedFolder = null;
              }),
            ),
          ],
        ],
      ),
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onTap) {
    return Material(
      color: selected
          ? AppTokens.activeBg
          : AppTokens.elevated.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: AppTokens.space1 + 2,
          ),
          child: Text(
            label,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: selected
                  ? AppTokens.accentPrimary
                  : AppTokens.inkSecondary,
              weight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeedSidebar(AppLocalizations l10n) {
    final folders =
        _feeds.map((f) => f.folder).where((f) => f.isNotEmpty).toSet().toList()
          ..sort();

    return ListView(
      padding: const EdgeInsets.symmetric(
        vertical: AppTokens.space2,
        horizontal: AppTokens.space2,
      ),
      children: [
        _sidebarItem(
          icon: LucideIcons.inbox,
          label: l10n.rssAllItems,
          selected:
              _filter == RssListFilter.all &&
              _selectedFeedId == null &&
              _selectedFolder == null,
          count: _allItems.length,
          onTap: () => setState(() {
            _filter = RssListFilter.all;
            _selectedFeedId = null;
            _selectedFolder = null;
          }),
        ),
        _sidebarItem(
          icon: LucideIcons.circleDot,
          label: l10n.rssUnread,
          selected: _filter == RssListFilter.unread && _selectedFeedId == null,
          count: _allItems.where((i) {
            final st = _states[i.id];
            return st == null || (!st.isRead && !st.isHidden);
          }).length,
          onTap: () => setState(() {
            _filter = RssListFilter.unread;
            _selectedFeedId = null;
            _selectedFolder = null;
          }),
        ),
        _sidebarItem(
          icon: LucideIcons.star,
          label: l10n.rssStarred,
          selected: _filter == RssListFilter.starred && _selectedFeedId == null,
          count: _allItems.where((i) {
            final st = _states[i.id];
            return st != null && st.isStarred && !st.isHidden;
          }).length,
          onTap: () => setState(() {
            _filter = RssListFilter.starred;
            _selectedFeedId = null;
            _selectedFolder = null;
          }),
        ),
        if (folders.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 4),
            child: Text(
              l10n.rssFeeds,
              style: AppTheme.ui(
                color: AppTokens.inkMuted,
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
              ),
            ),
          ),
          for (final folder in folders)
            _sidebarItem(
              icon: LucideIcons.folder,
              label: folder,
              selected: _selectedFolder == folder && _selectedFeedId == null,
              onTap: () => setState(() {
                _selectedFolder = folder;
                _selectedFeedId = null;
                _filter = RssListFilter.all;
              }),
            ),
        ],
        if (_feeds.isNotEmpty) ...[
          const SizedBox(height: AppTokens.space2),
          for (final feed in _feeds)
            Row(
              children: [
                Expanded(
                  child: _sidebarItem(
                    icon: LucideIcons.rss,
                    label: feed.title,
                    selected: _selectedFeedId == feed.id,
                    count: _unreadCountForFeed(feed.id),
                    onTap: () => setState(() {
                      _selectedFeedId = feed.id;
                      _selectedFolder = null;
                    }),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: l10n.actionsLabel,
                  iconSize: AppTokens.iconXs,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 26,
                    minHeight: 26,
                  ),
                  icon: Icon(
                    LucideIcons.moreVertical,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                  onSelected: (action) {
                    if (action == 'refresh') {
                      unawaited(_refreshSingleFeed(feed));
                    } else if (action == 'delete') {
                      unawaited(_deleteFeed(feed));
                    }
                  },
                  itemBuilder: (_) => <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(
                      value: 'refresh',
                      height: 32,
                      child: Text(l10n.rssRefreshFeed),
                    ),
                    PopupMenuItem<String>(
                      value: 'delete',
                      height: 32,
                      child: Text(l10n.rssDeleteFeed),
                    ),
                  ],
                ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _sidebarItem({
    required IconData icon,
    required String label,
    required bool selected,
    int? count,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? AppTokens.activeBg : Colors.transparent,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: AppTokens.iconSm,
                  color: selected
                      ? AppTokens.accentPrimary
                      : AppTokens.inkMuted,
                ),
                const SizedBox(width: AppTokens.space2),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: selected
                          ? AppTokens.inkPrimary
                          : AppTokens.inkSecondary,
                      weight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                if (count != null && count > 0)
                  Text(
                    '$count',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: selected
                          ? AppTokens.accentPrimary
                          : AppTokens.inkMuted,
                      tabular: true,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildArticleListPane(AppLocalizations l10n) {
    final items = _filteredItems;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: AppTokens.space2,
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkPrimary,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l10n.rssSearchHint,
                    prefixIcon: const Icon(
                      LucideIcons.search,
                      size: AppTokens.iconSm,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              if (items.isNotEmpty) ...[
                const SizedBox(width: AppTokens.space1),
                LocusIconButton(
                  tooltip: l10n.rssMarkAllRead,
                  icon: LucideIcons.checkCheck,
                  onPressed: () => unawaited(_markAllVisibleRead()),
                ),
              ],
            ],
          ),
        ),
        Divider(height: 1, color: AppTokens.borderSubtle),
        Expanded(
          child: _feeds.isEmpty
              ? LocusEmptyState(
                  icon: LucideIcons.rss,
                  title: l10n.rssNoFeeds,
                  action: FilledButton.icon(
                    onPressed: _handleAddFeed,
                    icon: const Icon(LucideIcons.plus, size: AppTokens.iconXs),
                    label: Text(l10n.rssAddFeed),
                  ),
                )
              : items.isEmpty
              ? LocusEmptyState(icon: LucideIcons.inbox, title: l10n.rssNoItems)
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppTokens.space2,
                  ),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    color: AppTokens.borderSubtle,
                    indent: AppTokens.space3,
                    endIndent: AppTokens.space3,
                  ),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final st = _states[item.id] ?? const RssItemState();
                    final feed = _feedFor(item.feedId);
                    final isSelected = _selectedItem?.id == item.id;
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space2,
                        vertical: 2,
                      ),
                      child: Material(
                        color: isSelected
                            ? AppTokens.activeBg
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                        child: InkWell(
                          onTap: () => _selectItem(item),
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusSm,
                          ),
                          hoverColor: AppTokens.hoverBg,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.space3,
                              vertical: AppTokens.space3,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    if (!st.isRead)
                                      Container(
                                        width: 6,
                                        height: 6,
                                        margin: const EdgeInsets.only(right: 6),
                                        decoration: BoxDecoration(
                                          color: AppTokens.accentPrimary,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    Expanded(
                                      child: Text(
                                        feed?.title ?? item.feedId,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTheme.ui(
                                          size: AppTokens.textKicker,
                                          weight: FontWeight.w500,
                                          color: AppTokens.inkMuted,
                                        ),
                                      ),
                                    ),
                                    if (item.enclosure?.isAudio == true)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 4),
                                        child: Icon(
                                          LucideIcons.headphones,
                                          size: AppTokens.iconXs,
                                          color: AppTokens.accentPrimary,
                                        ),
                                      ),
                                    if (st.isStarred)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 4),
                                        child: Icon(
                                          LucideIcons.star,
                                          size: AppTokens.iconXs,
                                          color: AppTokens.accentPrimary,
                                        ),
                                      ),
                                    if (st.savedNotePath != null)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 4),
                                        child: Icon(
                                          LucideIcons.bookmarkCheck,
                                          size: AppTokens.iconXs,
                                          color: AppTokens.accentPrimary,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: AppTokens.space1),
                                Text(
                                  item.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.ui(
                                    size: AppTokens.textMeta,
                                    color: st.isRead
                                        ? AppTokens.inkSecondary
                                        : AppTokens.inkPrimary,
                                    weight: st.isRead
                                        ? FontWeight.w400
                                        : FontWeight.w600,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildReaderPane(
    AppLocalizations l10n, {
    required bool showMobileBack,
  }) {
    final item = _selectedItem;
    if (item == null) {
      return LocusEmptyState(
        icon: LucideIcons.bookOpen,
        title: l10n.rssSelectItem,
      );
    }

    final st = _states[item.id] ?? const RssItemState();
    final feed = _feedFor(item.feedId);
    final hasHtml = item.contentHtml.trim().isNotEmpty;
    final effectiveMarkdown = item.contentMarkdown.isNotEmpty
        ? item.contentMarkdown
        : _markdownCache.putIfAbsent(
            item.id,
            () => RssReadability.htmlToMarkdown(
              hasHtml ? item.contentHtml : item.summary,
              baseUrl: item.url,
            ),
          );

    final readerColumn = Column(
      children: [
        _buildReaderActionBar(
          l10n: l10n,
          item: item,
          state: st,
          showMobileBack: showMobileBack,
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _readerScrollCtrl,
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space6,
              vertical: AppTokens.space5,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 740),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: AppTheme.heading(
                        size: AppTokens.textPageTitle + 2,
                        color: AppTokens.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: AppTokens.space2),
                    Wrap(
                      spacing: AppTokens.space3,
                      runSpacing: AppTokens.space1,
                      children: [
                        Text(
                          feed?.title ?? item.feedId,
                          style: AppTheme.ui(
                            color: AppTokens.accentPrimary,
                            size: AppTokens.textMeta,
                            weight: FontWeight.w600,
                          ),
                        ),
                        if (item.author != null && item.author!.isNotEmpty)
                          Text(
                            item.author!,
                            style: AppTheme.ui(
                              color: AppTokens.inkMuted,
                              size: AppTokens.textMeta,
                            ),
                          ),
                        if (item.publishedAt != null)
                          Text(
                            item.publishedAt!
                                .toLocal()
                                .toIso8601String()
                                .substring(0, 10),
                            style: AppTheme.ui(
                              color: AppTokens.inkMuted,
                              size: AppTokens.textMeta,
                              tabular: true,
                            ),
                          ),
                      ],
                    ),
                    if (item.enclosure != null && item.enclosure!.isAudio) ...[
                      const SizedBox(height: AppTokens.space4),
                      _buildPodcastCard(l10n, item, item.enclosure!),
                    ],
                    const SizedBox(height: AppTokens.space5),
                    if (_renderMode == RssRenderMode.richHtml && hasHtml)
                      HtmlWidget(
                        item.contentHtml,
                        textStyle: AppTheme.ui(
                          color: AppTokens.inkPrimary,
                          size: 15,
                          height: AppTokens.editorLineHeight,
                        ),
                        onTapUrl: (url) {
                          unawaited(_openExternal(url));
                          return true;
                        },
                      )
                    else
                      MarkdownBody(
                        data: effectiveMarkdown.isNotEmpty
                            ? effectiveMarkdown
                            : item.summary,
                        selectable: true,
                        styleSheet: MarkdownStyleSheet(
                          p: AppTheme.ui(
                            size: 15,
                            color: AppTokens.inkPrimary,
                            height: AppTokens.editorLineHeight,
                          ),
                          h1: AppTheme.heading(size: AppTokens.textPageTitle),
                          h2: AppTheme.heading(size: AppTokens.textSection),
                          code: AppTheme.mono(size: AppTokens.textMeta),
                        ),
                        onTapLink: (_, href, _) {
                          if (href != null && href.isNotEmpty) {
                            unawaited(_openExternal(href));
                          }
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
    if (!showMobileBack) return readerColumn;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedItem != null) {
          setState(() => _selectedItem = null);
        }
      },
      child: readerColumn,
    );
  }

  Widget _buildReaderActionBar({
    required AppLocalizations l10n,
    required RssItem item,
    required RssItemState state,
    required bool showMobileBack,
  }) {
    final isSaved =
        state.savedNotePath != null && state.savedNotePath!.isNotEmpty;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space4,
        vertical: AppTokens.space2,
      ),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(
          bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
        ),
      ),
      child: Wrap(
        spacing: AppTokens.space2,
        runSpacing: AppTokens.space2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (showMobileBack)
            LocusIconButton(
              icon: LucideIcons.arrowLeft,
              tooltip: l10n.mobileBack,
              onPressed: () => setState(() => _selectedItem = null),
            ),
          _modePill(
            label: l10n.rssRichHtml,
            selected: _renderMode == RssRenderMode.richHtml,
            onTap: () => setState(() => _renderMode = RssRenderMode.richHtml),
          ),
          _modePill(
            label: l10n.rssMarkdownView,
            selected: _renderMode == RssRenderMode.markdown,
            onTap: () => setState(() => _renderMode = RssRenderMode.markdown),
          ),
          const SizedBox(width: AppTokens.space1),
          if (item.url != null && item.url!.isNotEmpty)
            OutlinedButton.icon(
              onPressed: _fetchingFullText ? null : () => _fetchFullText(item),
              icon: _fetchingFullText
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.fileText, size: AppTokens.iconXs),
              label: Text(l10n.rssFetchFullText),
            ),
          if (isSaved)
            FilledButton.icon(
              onPressed: () =>
                  widget.onOpenSavedNote?.call(state.savedNotePath!),
              icon: const Icon(
                LucideIcons.externalLink,
                size: AppTokens.iconXs,
              ),
              label: Text(l10n.rssOpenSavedNote),
            )
          else
            FilledButton.icon(
              onPressed: _savingNote ? null : () => _saveToVault(item),
              icon: _savingNote
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      LucideIcons.bookmarkPlus,
                      size: AppTokens.iconXs,
                    ),
              label: Text(l10n.rssSaveToVault),
            ),
          OutlinedButton.icon(
            onPressed: () => _quoteToNote(item),
            icon: const Icon(LucideIcons.quote, size: AppTokens.iconXs),
            label: Text(l10n.rssQuoteToNote),
          ),
          LocusIconButton(
            tooltip: state.isStarred ? l10n.rssUnstar : l10n.rssStar,
            icon: LucideIcons.star,
            active: state.isStarred,
            onPressed: () => _toggleStarred(item),
          ),
          LocusIconButton(
            tooltip: state.isRead ? l10n.rssMarkUnread : l10n.rssMarkRead,
            icon: state.isRead ? LucideIcons.mailOpen : LucideIcons.mail,
            onPressed: () => _toggleRead(item),
          ),
          if (item.url != null && item.url!.isNotEmpty)
            LocusIconButton(
              tooltip: l10n.rssOpenInBrowser,
              icon: LucideIcons.globe,
              onPressed: () => _openExternal(item.url!),
            ),
        ],
      ),
    );
  }

  Widget _modePill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected
          ? AppTokens.activeBg
          : AppTokens.elevated.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: AppTokens.space1 + 2,
          ),
          child: Text(
            label,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: selected
                  ? AppTokens.accentPrimary
                  : AppTokens.inkSecondary,
              weight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPodcastCard(
    AppLocalizations l10n,
    RssItem item,
    RssEnclosure enclosure,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space3,
        vertical: AppTokens.space3,
      ),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle),
      ),
      child: Row(
        children: [
          Icon(
            LucideIcons.headphones,
            size: AppTokens.iconMd,
            color: AppTokens.accentPrimary,
          ),
          const SizedBox(width: AppTokens.space3),
          Expanded(
            child: Text(
              enclosure.url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkSecondary,
              ),
            ),
          ),
          const SizedBox(width: AppTokens.space2),
          FilledButton.icon(
            onPressed: () => _playPodcast(item, enclosure),
            icon: const Icon(LucideIcons.play, size: AppTokens.iconXs),
            label: Text(l10n.rssPodcastPlay),
          ),
        ],
      ),
    );
  }
}
