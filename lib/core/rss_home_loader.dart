import 'rss/rss_store.dart';

/// Lightweight entry used by the Home "RSS highlights" widget.
class RssHomeHighlight {
  const RssHomeHighlight({
    required this.id,
    required this.title,
    required this.feed,
    required this.date,
    required this.starred,
  });

  final String id;
  final String title;
  final String feed;
  final DateTime? date;
  final bool starred;
}

/// Loads starred-first then newest unread items from the vault's local RSS
/// cache without touching the network. Hidden items and read non-starred items
/// are skipped.
Future<List<RssHomeHighlight>> loadRssHighlights({
  required String rootPath,
  int limit = 5,
}) async {
  if (rootPath.trim().isEmpty) return const <RssHomeHighlight>[];
  try {
    final store = RssStore(vaultPath: rootPath);
    final feeds = await store.loadFeeds();
    if (feeds.isEmpty) return const <RssHomeHighlight>[];
    final states = await store.loadMergedItemStates();
    final entries = <RssHomeHighlight>[];
    for (final feed in feeds) {
      final items = await store.loadFeedItems(feed.id);
      for (final item in items) {
        final state = states[item.id];
        if (state?.isHidden == true) continue;
        final starred = state?.isStarred == true;
        final unread = state == null || !state.isRead;
        if (!starred && !unread) continue;
        entries.add(
          RssHomeHighlight(
            id: item.id,
            title: item.title,
            feed: feed.title,
            date: item.publishedAt ?? item.fetchedAt,
            starred: starred,
          ),
        );
      }
    }
    entries.sort((a, b) {
      if (a.starred != b.starred) return a.starred ? -1 : 1;
      final ad = a.date ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bd = b.date ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bd.compareTo(ad);
    });
    return entries.take(limit.clamp(1, 20)).toList(growable: false);
  } catch (_) {
    return const <RssHomeHighlight>[];
  }
}
