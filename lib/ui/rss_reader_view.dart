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
  });

  final RssService service;

  /// Called when the user clicks "Open note" for an archived article.
  final ValueChanged<String>? onOpenSavedNote;

  /// Called when the user sends a formatted quote snippet to the active note.
  final Future<void> Function(String markdownQuote)? onQuoteToNote;

  /// Optional handler to open an article URL in the system browser.
  final Future<void> Function(String url)? onOpenExternalUrl;

  /// Optional handler to play a podcast `<enclosure>` audio URL.
  final Future<void> Function(RssItem item, RssEnclosure enclosure)? onPlayAudio;

  /// Notifies host (e.g. status bar module) whenever unread count changes.
  final ValueChanged<int>? onUnreadCountChanged;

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
          a.publishedAt ?? a.fetchedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDate =
          b.publishedAt ?? b.fetchedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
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

    setState(() {
      _feeds = feeds;
      _allItems = combined;
      _states = states;
      _selectedItem = updatedSelection;
      _loading = false;
    });
    _notifyUnreadCount();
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
    return _allItems.where((item) {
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
        final hay =
            '${item.title}\n${item.summary}\n${item.author ?? ''}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList(growable: false);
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
    final xml = await showRssOpmlDialog(
      context,
      currentOpmlExport: exported,
    );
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
    updatedStates[item.id] =
        (_states[item.id] ?? const RssItemState()).copyWith(isRead: !current);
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
          _buildTopToolbar(l10n),
          Divider(height: 1, color: AppTokens.border),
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

  Widget _buildTopToolbar(AppLocalizations l10n) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
      color: AppTokens.surface,
      child: Row(
        children: [
          Icon(LucideIcons.rss, size: 16, color: AppTokens.accentPrimary),
          const SizedBox(width: 8),
          Text(
            l10n.rssTitle,
            style: AppTheme.heading(size: 14).copyWith(
              color: AppTokens.inkPrimary,
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                _statusMessage!,
                style: TextStyle(color: AppTokens.inkMuted, fontSize: 11),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ] else
            const Spacer(),
          if (_statusMessage != null) const Spacer(),
          IconButton(
            tooltip: l10n.rssAddFeed,
            icon: const Icon(LucideIcons.plus, size: 16),
            onPressed: _handleAddFeed,
          ),
          IconButton(
            tooltip: l10n.rssRefreshAll,
            icon: _refreshing
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.refreshCw, size: 15),
            onPressed: _refreshing ? null : _refreshAll,
          ),
          IconButton(
            tooltip: l10n.rssRules,
            icon: const Icon(LucideIcons.slidersHorizontal, size: 15),
            onPressed: _handleManageRules,
          ),
          IconButton(
            tooltip: l10n.rssOpml,
            icon: const Icon(LucideIcons.fileCode2, size: 15),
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
        VerticalDivider(width: 1, color: AppTokens.border),
        SizedBox(width: 310, child: _buildArticleListPane(l10n)),
        VerticalDivider(width: 1, color: AppTokens.border),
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
              Divider(height: 1, color: AppTokens.border),
              Expanded(child: _buildArticleListPane(l10n)),
            ],
          ),
        ),
        VerticalDivider(width: 1, color: AppTokens.border),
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
        Divider(height: 1, color: AppTokens.border),
        Expanded(child: _buildArticleListPane(l10n)),
      ],
    );
  }

  Widget _buildCompactFilterBar(AppLocalizations l10n) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        children: [
          _filterChip(l10n.rssAllItems, _filter == RssListFilter.all, () {
            setState(() {
              _filter = RssListFilter.all;
              _selectedFeedId = null;
              _selectedFolder = null;
            });
          }),
          const SizedBox(width: 6),
          _filterChip(
            l10n.rssUnread,
            _filter == RssListFilter.unread,
            () => setState(() => _filter = RssListFilter.unread),
          ),
          const SizedBox(width: 6),
          _filterChip(
            l10n.rssStarred,
            _filter == RssListFilter.starred,
            () => setState(() => _filter = RssListFilter.starred),
          ),
          for (final feed in _feeds) ...[
            const SizedBox(width: 6),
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

  Widget _filterChip(
    String label,
    bool selected,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? AppTokens.accentPrimary.withValues(alpha: 0.16)
              : AppTokens.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: Border.all(
            color: selected ? AppTokens.accentPrimary : AppTokens.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: selected ? AppTokens.accentPrimary : AppTokens.inkSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  Widget _buildFeedSidebar(AppLocalizations l10n) {
    final folders = _feeds
        .map((f) => f.folder)
        .where((f) => f.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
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
                size: 11,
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
          const SizedBox(height: 8),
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
                  iconSize: 13,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 26,
                    minHeight: 26,
                  ),
                  icon: Icon(
                    LucideIcons.moreVertical,
                    size: 13,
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        margin: const EdgeInsets.only(bottom: 2),
        decoration: BoxDecoration(
          color: selected
              ? AppTokens.accentPrimary.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? AppTokens.accentPrimary : AppTokens.inkMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: 13,
                  color: selected ? AppTokens.inkPrimary : AppTokens.inkSecondary,
                  weight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (count != null && count > 0)
              Text(
                '$count',
                style: AppTheme.mono(size: 11, color: AppTokens.inkMuted),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildArticleListPane(AppLocalizations l10n) {
    final items = _filteredItems;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: AppTheme.ui(size: 13, color: AppTokens.inkPrimary),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l10n.rssSearchHint,
                    prefixIcon: const Icon(LucideIcons.search, size: 15),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              if (items.isNotEmpty) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: l10n.rssMarkAllRead,
                  iconSize: 15,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: () => unawaited(_markAllVisibleRead()),
                  icon: Icon(
                    LucideIcons.checkCheck,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
        Divider(height: 1, color: AppTokens.border),
        Expanded(
          child: _feeds.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.rssNoFeeds,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppTokens.inkMuted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _handleAddFeed,
                          icon: const Icon(LucideIcons.plus, size: 15),
                          label: Text(l10n.rssAddFeed),
                        ),
                      ],
                    ),
                  ),
                )
              : items.isEmpty
              ? Center(
                  child: Text(
                    l10n.rssNoItems,
                    style: TextStyle(color: AppTokens.inkMuted, fontSize: 13),
                  ),
                )
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: AppTokens.border),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final st = _states[item.id] ?? const RssItemState();
                    final feed = _feedFor(item.feedId);
                    final isSelected = _selectedItem?.id == item.id;
                    return InkWell(
                      onTap: () => _selectItem(item),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        color: isSelected
                            ? AppTokens.accentPrimary.withValues(alpha: 0.12)
                            : Colors.transparent,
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
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppTokens.inkMuted,
                                    ),
                                  ),
                                ),
                                if (item.enclosure?.isAudio == true)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: Icon(
                                      LucideIcons.headphones,
                                      size: 12,
                                      color: AppTokens.accentPrimary,
                                    ),
                                  ),
                                if (st.isStarred)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: Icon(
                                      LucideIcons.star,
                                      size: 12,
                                      color: AppTokens.accentPrimary,
                                    ),
                                  ),
                                if (st.savedNotePath != null)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: Icon(
                                      LucideIcons.bookmarkCheck,
                                      size: 12,
                                      color: AppTokens.accentPrimary,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: st.isRead
                                    ? AppTokens.inkSecondary
                                    : AppTokens.inkPrimary,
                                fontWeight: st.isRead
                                    ? FontWeight.w400
                                    : FontWeight.w600,
                              ),
                            ),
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

  Widget _buildReaderPane(
    AppLocalizations l10n, {
    required bool showMobileBack,
  }) {
    final item = _selectedItem;
    if (item == null) {
      return Center(
        child: Text(
          l10n.rssSelectItem,
          style: TextStyle(color: AppTokens.inkMuted, fontSize: 13),
        ),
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
        Divider(height: 1, color: AppTokens.border),
        Expanded(
          child: SingleChildScrollView(
            controller: _readerScrollCtrl,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: AppTheme.heading(size: 22).copyWith(
                        color: AppTokens.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(
                          feed?.title ?? item.feedId,
                          style: TextStyle(
                            color: AppTokens.accentPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (item.author != null && item.author!.isNotEmpty)
                          Text(
                            item.author!,
                            style: TextStyle(
                              color: AppTokens.inkMuted,
                              fontSize: 12,
                            ),
                          ),
                        if (item.publishedAt != null)
                          Text(
                            item.publishedAt!
                                .toLocal()
                                .toIso8601String()
                                .substring(0, 10),
                            style: TextStyle(
                              color: AppTokens.inkMuted,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                    if (item.enclosure != null && item.enclosure!.isAudio) ...[
                      const SizedBox(height: 14),
                      _buildPodcastCard(l10n, item, item.enclosure!),
                    ],
                    const SizedBox(height: 18),
                    if (_renderMode == RssRenderMode.richHtml && hasHtml)
                      HtmlWidget(
                        item.contentHtml,
                        textStyle: TextStyle(
                          color: AppTokens.inkPrimary,
                          fontSize: 15,
                          height: 1.65,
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
    final isSaved = state.savedNotePath != null && state.savedNotePath!.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: AppTokens.surface,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (showMobileBack)
            IconButton(
              icon: const Icon(LucideIcons.arrowLeft, size: 16),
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
          const SizedBox(width: 4),
          if (item.url != null && item.url!.isNotEmpty)
            OutlinedButton.icon(
              onPressed: _fetchingFullText ? null : () => _fetchFullText(item),
              icon: _fetchingFullText
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.fileText, size: 14),
              label: Text(l10n.rssFetchFullText, style: const TextStyle(fontSize: 12)),
            ),
          if (isSaved)
            FilledButton.icon(
              onPressed: () => widget.onOpenSavedNote?.call(state.savedNotePath!),
              icon: const Icon(LucideIcons.externalLink, size: 14),
              label: Text(l10n.rssOpenSavedNote, style: const TextStyle(fontSize: 12)),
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
                  : const Icon(LucideIcons.bookmarkPlus, size: 14),
              label: Text(l10n.rssSaveToVault, style: const TextStyle(fontSize: 12)),
            ),
          OutlinedButton.icon(
            onPressed: () => _quoteToNote(item),
            icon: const Icon(LucideIcons.quote, size: 14),
            label: Text(l10n.rssQuoteToNote, style: const TextStyle(fontSize: 12)),
          ),
          IconButton(
            tooltip: state.isStarred ? l10n.rssUnstar : l10n.rssStar,
            icon: Icon(
              LucideIcons.star,
              size: 16,
              color: state.isStarred ? AppTokens.accentPrimary : AppTokens.inkMuted,
            ),
            onPressed: () => _toggleStarred(item),
          ),
          IconButton(
            tooltip: state.isRead ? l10n.rssMarkUnread : l10n.rssMarkRead,
            icon: Icon(
              state.isRead ? LucideIcons.mailOpen : LucideIcons.mail,
              size: 16,
              color: AppTokens.inkMuted,
            ),
            onPressed: () => _toggleRead(item),
          ),
          if (item.url != null && item.url!.isNotEmpty)
            IconButton(
              tooltip: l10n.rssOpenInBrowser,
              icon: Icon(LucideIcons.globe, size: 16, color: AppTokens.inkMuted),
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? AppTokens.accentPrimary.withValues(alpha: 0.16)
              : AppTokens.canvas,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: Border.all(
            color: selected ? AppTokens.accentPrimary : AppTokens.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: selected ? AppTokens.accentPrimary : AppTokens.inkSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.border),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.headphones, size: 18, color: AppTokens.accentPrimary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              enclosure.url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: AppTokens.inkSecondary),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: () => _playPodcast(item, enclosure),
            icon: const Icon(LucideIcons.play, size: 14),
            label: Text(l10n.rssPodcastPlay, style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
