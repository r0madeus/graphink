import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'rss_models.dart';
import 'rss_opml.dart';
import 'rss_parser.dart';
import 'rss_readability.dart';
import 'rss_store.dart';

/// Evaluates [RssRule] definitions against incoming [RssItem] entries.
class RssRuleEngine {
  const RssRuleEngine._();

  /// Returns all enabled rules that match [item] from [feed].
  static List<RssRule> matchingRules({
    required RssItem item,
    required RssFeed feed,
    required List<RssRule> rules,
  }) {
    final matched = <RssRule>[];
    for (final rule in rules) {
      if (!rule.enabled) continue;
      if (rule.pattern.trim().isEmpty) continue;
      if (rule.feedId != null &&
          rule.feedId!.isNotEmpty &&
          rule.feedId != feed.id) {
        continue;
      }
      if (rule.folderFilter != null &&
          rule.folderFilter!.isNotEmpty &&
          rule.folderFilter!.toLowerCase() != feed.folder.toLowerCase()) {
        continue;
      }
      if (_matchesRule(item, rule)) {
        matched.add(rule);
      }
    }
    return matched;
  }

  static bool _matchesRule(RssItem item, RssRule rule) {
    final haystackParts = <String>[];
    if (rule.matchTitle) haystackParts.add(item.title);
    if (rule.matchBody) {
      haystackParts.add(item.summary);
      if (item.contentMarkdown.isNotEmpty) {
        haystackParts.add(item.contentMarkdown);
      } else if (item.contentHtml.isNotEmpty) {
        haystackParts.add(
          RssParser.decodeHtmlEntities(
            item.contentHtml.replaceAll(RegExp(r'<[^>]+>'), ' '),
          ),
        );
      }
    }
    if (rule.matchAuthor && item.author != null) {
      haystackParts.add(item.author!);
    }
    final haystack = haystackParts.join('\n');
    if (haystack.trim().isEmpty) return false;

    if (rule.isRegex) {
      try {
        return RegExp(rule.pattern, caseSensitive: false).hasMatch(haystack);
      } catch (_) {
        // Invalid regex falls back safely to literal substring search.
      }
    }
    return haystack.toLowerCase().contains(rule.pattern.toLowerCase());
  }
}

/// High-level local-first RSS orchestrator:
/// - Conditional parallel fetching (`ETag` / `If-Modified-Since`, `304`)
/// - Feed discovery from plain website/YouTube URLs
/// - Readability full-text extraction & HTML-to-Markdown conversion
/// - Rule engine & 4-mode vault archiving (Manual, Star->Vault, Rules, Digest)
/// - Optional offline image archiving to `attachments/rss/`
/// - Syncthing/Git-friendly append-only state events via [RssStore]
class RssService {
  RssService({
    required this.store,
    this.config = const RssVaultConfig(),
    http.Client? httpClient,
    DateTime Function()? clock,
  }) : _http = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       _clock = clock ?? _defaultUtcNow;

  final RssStore store;
  final RssVaultConfig config;
  final http.Client _http;
  final bool _ownsClient;
  final DateTime Function() _clock;

  static const String _userAgent =
      'Locus-RSS/0.11 (+https://github.com/r0madeus/locus)';

  static DateTime _defaultUtcNow() => DateTime.now().toUtc();

  Future<void> _feedsWriteChain = Future<void>.value();

  /// Applies a read-modify-write update to `feeds.json` strictly in order so
  /// parallel [refreshAll] workers cannot overwrite each other's ETag or error
  /// fields with stale snapshots.
  Future<void> _mutateFeeds(void Function(List<RssFeed> feeds) mutate) {
    final next = _feedsWriteChain.then((_) async {
      final feeds = List<RssFeed>.from(await store.loadFeeds());
      mutate(feeds);
      await store.saveFeeds(feeds);
    });
    _feedsWriteChain = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  void dispose() {
    if (_ownsClient) {
      _http.close();
    }
  }

  /// Subscribes to a feed URL or discovers a feed from a website/YouTube URL,
  /// saves it to `feeds.json`, and populates its initial item cache.
  Future<RssFeed> addFeed(
    String urlOrSiteUrl, {
    String folder = '',
    RssAutoSaveMode autoSaveMode = RssAutoSaveMode.manual,
    String? targetFolder,
    bool fetchFullText = false,
    bool downloadImages = false,
  }) async {
    final trimmedUrl = urlOrSiteUrl.trim();
    if (trimmedUrl.isEmpty) {
      throw ArgumentError('Feed URL cannot be empty');
    }

    var resolvedUrl = trimmedUrl;
    final initialResponse = await _httpGet(resolvedUrl);
    if (initialResponse.statusCode < 200 || initialResponse.statusCode >= 300) {
      throw HttpException(
        'HTTP ${initialResponse.statusCode} while fetching $resolvedUrl',
      );
    }

    final initialBody = _decodeUtf8Body(initialResponse);
    ParsedFeed parsed;
    http.Response finalResponse = initialResponse;

    try {
      parsed = RssParser.parse(
        raw: initialBody,
        feedId: RssFingerprint.feedId(resolvedUrl),
        feedUrl: resolvedUrl,
        now: _clock(),
      );
    } on FormatException {
      // Not a direct feed; attempt HTML <link rel="alternate"> discovery.
      final discovered = RssParser.discoverFeedsFromHtml(
        html: initialBody,
        pageUrl: resolvedUrl,
      );
      if (discovered.isEmpty) {
        throw FormatException('No RSS/Atom/JSON feed found at $resolvedUrl');
      }
      resolvedUrl = discovered.first.url;
      finalResponse = await _httpGet(resolvedUrl);
      if (finalResponse.statusCode < 200 || finalResponse.statusCode >= 300) {
        throw HttpException(
          'HTTP ${finalResponse.statusCode} while fetching discovered feed $resolvedUrl',
        );
      }
      parsed = RssParser.parse(
        raw: _decodeUtf8Body(finalResponse),
        feedId: RssFingerprint.feedId(resolvedUrl),
        feedUrl: resolvedUrl,
        now: _clock(),
      );
    }

    final feedId = RssFingerprint.feedId(resolvedUrl);
    final feed = RssFeed(
      id: feedId,
      title: parsed.title,
      url: resolvedUrl,
      siteUrl: parsed.siteUrl,
      folder: folder.trim(),
      autoSaveMode: autoSaveMode,
      targetFolder: (targetFolder ?? config.defaultTargetFolder).trim(),
      etag: _headerInsensitive(finalResponse.headers, 'etag'),
      lastModified: _headerInsensitive(finalResponse.headers, 'last-modified'),
      lastFetchedAt: _clock(),
      fetchFullText: fetchFullText,
      downloadImages: downloadImages,
    );

    await _mutateFeeds((existing) {
      final idx = existing.indexWhere((f) => f.id == feed.id);
      if (idx >= 0) {
        existing[idx] = feed;
      } else {
        existing.add(feed);
      }
    });

    final normalizedItems = parsed.items
        .map((item) => _ensureMarkdown(item))
        .toList(growable: false);
    await store.saveFeedItems(
      feed.id,
      normalizedItems,
      maxItems: config.maxItemsPerFeed,
    );

    return feed;
  }

  /// Removes a feed subscription and its local item cache (saved vault notes
  /// remain untouched).
  Future<void> removeFeed(String feedId) async {
    await _mutateFeeds((feeds) {
      feeds.removeWhere((f) => f.id == feedId);
    });
    await store.deleteFeedItems(feedId);
  }

  /// Refreshes a single feed with conditional `ETag` / `If-Modified-Since`
  /// headers, deduplicates against cached items, and executes automation rules
  /// on newly arrived entries.
  Future<RssRefreshResult> refreshFeed(String feedId) async {
    final feed = (await store.loadFeeds())
        .where((f) => f.id == feedId)
        .firstOrNull;
    if (feed == null) {
      return RssRefreshResult(feedId: feedId, error: 'Feed not found');
    }

    try {
      final headers = <String, String>{};
      if (feed.etag != null && feed.etag!.isNotEmpty) {
        headers['If-None-Match'] = feed.etag!;
      }
      if (feed.lastModified != null && feed.lastModified!.isNotEmpty) {
        headers['If-Modified-Since'] = feed.lastModified!;
      }

      final response = await _httpGet(feed.url, extraHeaders: headers);
      final now = _clock();

      if (response.statusCode == 304) {
        await _mutateFeeds((latest) {
          final i = latest.indexWhere((f) => f.id == feedId);
          if (i >= 0) {
            latest[i] = latest[i].copyWith(
              lastFetchedAt: now,
              clearLastError: true,
            );
          }
        });
        return RssRefreshResult(feedId: feedId, notModified: true);
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final msg = 'HTTP ${response.statusCode}';
        await _mutateFeeds((latest) {
          final i = latest.indexWhere((f) => f.id == feedId);
          if (i >= 0) {
            latest[i] = latest[i].copyWith(lastFetchedAt: now, lastError: msg);
          }
        });
        return RssRefreshResult(feedId: feedId, error: msg);
      }

      final parsed = RssParser.parse(
        raw: _decodeUtf8Body(response),
        feedId: feed.id,
        feedUrl: feed.url,
        now: now,
      );

      final existingItems = await store.loadFeedItems(feed.id);
      final existingById = <String, RssItem>{
        for (final item in existingItems) item.id: item,
      };

      final newlyArrived = <RssItem>[];
      for (final rawItem in parsed.items) {
        final normalized = _ensureMarkdown(rawItem);
        final prev = existingById[normalized.id];
        if (prev == null) {
          existingById[normalized.id] = normalized;
          newlyArrived.add(normalized);
        } else {
          // Preserve previously fetched full text (HTML + Markdown) when refreshing.
          existingById[normalized.id] = normalized.copyWith(
            contentHtml: prev.fullTextFetched
                ? prev.contentHtml
                : normalized.contentHtml,
            contentMarkdown: prev.fullTextFetched
                ? prev.contentMarkdown
                : normalized.contentMarkdown,
            fullTextFetched: prev.fullTextFetched,
            fetchedAt: prev.fetchedAt ?? normalized.fetchedAt,
          );
        }
      }

      await store.saveFeedItems(
        feed.id,
        existingById.values.toList(growable: false),
        maxItems: config.maxItemsPerFeed,
      );

      final updatedFeed = feed.copyWith(
        title: feed.title.isEmpty ? parsed.title : feed.title,
        siteUrl: feed.siteUrl ?? parsed.siteUrl,
        etag: _headerInsensitive(response.headers, 'etag') ?? feed.etag,
        lastModified:
            _headerInsensitive(response.headers, 'last-modified') ??
            feed.lastModified,
        lastFetchedAt: now,
        clearLastError: true,
      );
      await _mutateFeeds((latest) {
        final i = latest.indexWhere((f) => f.id == feedId);
        if (i >= 0) latest[i] = updatedFeed;
      });

      final autoSavedPaths = await _applyAutomation(
        feed: updatedFeed,
        newItems: newlyArrived,
      );

      return RssRefreshResult(
        feedId: feedId,
        newItemCount: newlyArrived.length,
        autoSavedPaths: autoSavedPaths,
      );
    } catch (e) {
      final msg = e.toString();
      await _mutateFeeds((latest) {
        final i = latest.indexWhere((f) => f.id == feedId);
        if (i >= 0) {
          latest[i] = latest[i].copyWith(
            lastFetchedAt: _clock(),
            lastError: msg,
          );
        }
      });
      return RssRefreshResult(feedId: feedId, error: msg);
    }
  }

  /// Refreshes all enabled feeds in parallel up to [RssVaultConfig.maxConcurrency].
  /// A failing feed is isolated and never aborts the batch.
  Future<List<RssRefreshResult>> refreshAll() async {
    final feeds = (await store.loadFeeds())
        .where((f) => f.enabled)
        .toList(growable: false);
    if (feeds.isEmpty) return const <RssRefreshResult>[];

    final results = List<RssRefreshResult?>.filled(feeds.length, null);
    var nextIndex = 0;
    final workerCount = config.maxConcurrency < 1
        ? 1
        : (config.maxConcurrency > feeds.length
            ? feeds.length
            : config.maxConcurrency);

    Future<void> worker() async {
      while (true) {
        final current = nextIndex++;
        if (current >= feeds.length) return;
        results[current] = await refreshFeed(feeds[current].id);
      }
    }

    await Future.wait(List<Future<void>>.generate(workerCount, (_) => worker()));
    return results.whereType<RssRefreshResult>().toList(growable: false);
  }

  /// Fetches the article's web page and runs [RssReadability] to populate
  /// both clean full-text HTML (for Rich HTML reading) and Markdown (for vault
  /// archiving), persisting them to `items/<feedId>.json`.
  Future<RssItem> fetchFullText(String feedId, String itemId) async {
    final items = List<RssItem>.from(await store.loadFeedItems(feedId));
    final idx = items.indexWhere((i) => i.id == itemId);
    if (idx < 0) {
      throw StateError('RSS item $itemId not found in feed $feedId');
    }
    final item = items[idx];
    final targetUrl = item.url;
    if (targetUrl == null || targetUrl.isEmpty) {
      return item;
    }

    final response = await _httpGet(targetUrl);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException(
        'HTTP ${response.statusCode} while fetching full text from $targetUrl',
      );
    }
    final pageHtml = _decodeUtf8Body(response);
    final extractedHtml = RssReadability.extractMainContentHtml(pageHtml);
    final extractedMd = RssReadability.htmlToMarkdown(
      extractedHtml,
      baseUrl: targetUrl,
    );
    if (extractedMd.isEmpty && extractedHtml.isEmpty) return item;

    final updated = item.copyWith(
      contentHtml: extractedHtml.isNotEmpty ? extractedHtml : item.contentHtml,
      contentMarkdown: extractedMd.isNotEmpty
          ? extractedMd
          : item.contentMarkdown,
      fullTextFetched: true,
    );
    items[idx] = updated;
    await store.saveFeedItems(feedId, items, maxItems: config.maxItemsPerFeed);
    return updated;
  }

  /// Exports [item] into the vault as a clean Markdown note with YAML
  /// frontmatter. Idempotent: if already saved and the file still exists,
  /// returns the existing relative path without creating a duplicate.
  Future<String> saveItemToVault(
    RssItem item, {
    RssFeed? feed,
    String? targetFolder,
    List<String> extraTags = const <String>[],
    bool? downloadImages,
  }) async {
    final states = await store.loadMergedItemStates();
    final existingPath = states[item.id]?.savedNotePath;
    if (existingPath != null && existingPath.isNotEmpty) {
      final existingFile = File(p.join(store.vaultPath, existingPath));
      if (await existingFile.exists()) {
        return existingPath;
      }
    }

    var workingItem = _ensureMarkdown(item);
    final effectiveFeed =
        feed ??
        (await store.loadFeeds())
            .where((f) => f.id == item.feedId)
            .firstOrNull;
    if (effectiveFeed != null &&
        effectiveFeed.fetchFullText &&
        !workingItem.fullTextFetched &&
        workingItem.url != null) {
      try {
        workingItem = await fetchFullText(workingItem.feedId, workingItem.id);
      } catch (_) {
        // Fall back to RSS body if full-text fetch fails.
      }
    }

    var bodyMd = workingItem.contentMarkdown.isNotEmpty
        ? workingItem.contentMarkdown
        : workingItem.summary;

    final shouldDownloadImages =
        downloadImages ?? effectiveFeed?.downloadImages ?? false;
    if (shouldDownloadImages && bodyMd.isNotEmpty) {
      bodyMd = await _archiveMarkdownImages(bodyMd, baseUrl: workingItem.url);
    }

    final folder = (targetFolder ??
            effectiveFeed?.targetFolder ??
            config.defaultTargetFolder)
        .trim();
    final safeFolder = folder.isEmpty ? config.defaultTargetFolder : folder;
    final datePrefix = _formatDateYmd(workingItem.publishedAt ?? _clock());
    final slug = _sanitizeNoteFilename(workingItem.title);

    var fileName = '$datePrefix $slug.md';
    var absPath = p.join(store.vaultPath, safeFolder, fileName);
    if (await File(absPath).exists()) {
      final shortId = workingItem.id.substring(
        0,
        workingItem.id.length >= 6 ? 6 : workingItem.id.length,
      );
      fileName = '$datePrefix $slug-$shortId.md';
      absPath = p.join(store.vaultPath, safeFolder, fileName);
    }

    final tags = <String>{
      'rss',
      ...workingItem.categories.map(_sanitizeTag),
      ...extraTags.map(_sanitizeTag),
    }.where((t) => t.isNotEmpty).toList(growable: false);

    final markdown = _renderNoteMarkdown(
      item: workingItem,
      feedTitle: effectiveFeed?.title ?? workingItem.feedId,
      bodyMd: bodyMd,
      tags: tags,
    );

    final outFile = File(absPath);
    if (!await outFile.parent.exists()) {
      await outFile.parent.create(recursive: true);
    }
    await outFile.writeAsString(markdown, flush: true);

    final relPath = p.posix.joinAll(
      p.split(p.relative(absPath, from: store.vaultPath)),
    );
    await store.appendStateEvent(
      RssStateEvent(
        itemId: workingItem.id,
        field: 'savedNotePath',
        value: relPath,
        timestampMs: _clock().millisecondsSinceEpoch,
        deviceId: store.deviceId,
      ),
    );
    return relPath;
  }

  /// Appends [item] to today's Daily Digest note (`YYYY-MM-DD-RSS.md`).
  /// Idempotent: guarded by an invisible `<!-- rss:<itemId> -->` marker.
  Future<String> appendToDailyDigest(
    RssItem item, {
    RssFeed? feed,
    String? digestFolder,
  }) async {
    final folder = (digestFolder ?? config.digestFolder).trim();
    final safeFolder = folder.isEmpty ? config.digestFolder : folder;
    final today = _formatDateYmd(_clock());
    final fileName = '$today-RSS.md';
    final absPath = p.join(store.vaultPath, safeFolder, fileName);
    final file = File(absPath);

    final marker = '<!-- rss:${item.id} -->';
    String existing = '';
    if (await file.exists()) {
      existing = await file.readAsString();
      if (existing.contains(marker)) {
        return p.posix.joinAll(
          p.split(p.relative(absPath, from: store.vaultPath)),
        );
      }
    } else {
      if (!await file.parent.exists()) {
        await file.parent.create(recursive: true);
      }
      existing =
          '---\n'
          'title: "RSS Digest $today"\n'
          'source: rss-digest\n'
          'date: $today\n'
          'tags:\n'
          '  - rss\n'
          '  - digest\n'
          '---\n\n'
          '# RSS Digest — $today\n';
    }

    final feedName = feed?.title ?? item.feedId;
    final linkPart = item.url != null && item.url!.isNotEmpty
        ? '[${item.title}](${item.url})'
        : item.title;
    final rawSummary = RssReadability.htmlToMarkdown(
      item.summary.isNotEmpty ? item.summary : item.contentHtml,
      baseUrl: item.url,
    );
    final shortSummary = rawSummary.length > 280
        ? '${rawSummary.substring(0, 277).trimRight()}...'
        : rawSummary;

    final entry = StringBuffer()
      ..writeln()
      ..writeln('## $linkPart')
      ..writeln('$marker')
      ..writeln('- **Feed:** $feedName');
    if (item.author != null && item.author!.isNotEmpty) {
      entry.writeln('- **Author:** ${item.author}');
    }
    if (shortSummary.isNotEmpty) {
      entry
        ..writeln()
        ..writeln(shortSummary);
    }

    await file.writeAsString('$existing${entry.toString()}', flush: true);

    final relPath = p.posix.joinAll(
      p.split(p.relative(absPath, from: store.vaultPath)),
    );
    await store.appendStateEvent(
      RssStateEvent(
        itemId: item.id,
        field: 'savedNotePath',
        value: relPath,
        timestampMs: _clock().millisecondsSinceEpoch,
        deviceId: store.deviceId,
      ),
    );
    return relPath;
  }

  /// Marks an item as read or unread in the append-only device state log.
  Future<void> setRead(String itemId, {required bool isRead}) async {
    await store.appendStateEvent(
      RssStateEvent(
        itemId: itemId,
        field: 'read',
        value: isRead,
        timestampMs: _clock().millisecondsSinceEpoch,
        deviceId: store.deviceId,
      ),
    );
  }

  /// Marks an item as starred or unstarred. If starring an item whose feed is
  /// configured with [RssAutoSaveMode.starToVault], automatically exports it
  /// to the vault and returns the saved note's relative path.
  Future<String?> setStarred(
    RssItem item, {
    required bool isStarred,
    RssFeed? feed,
  }) async {
    await store.appendStateEvent(
      RssStateEvent(
        itemId: item.id,
        field: 'starred',
        value: isStarred,
        timestampMs: _clock().millisecondsSinceEpoch,
        deviceId: store.deviceId,
      ),
    );
    if (!isStarred) return null;

    final effectiveFeed =
        feed ??
        (await store.loadFeeds())
            .where((f) => f.id == item.feedId)
            .firstOrNull;
    if (effectiveFeed?.autoSaveMode == RssAutoSaveMode.starToVault) {
      return saveItemToVault(item, feed: effectiveFeed);
    }
    return null;
  }

  /// Imports OPML 2.0 subscriptions without overwriting existing feeds.
  /// Returns the number of newly added feeds.
  Future<int> importOpml(String opmlXml) async {
    final imported = RssOpml.parse(opmlXml);
    if (imported.isEmpty) return 0;

    final existing = List<RssFeed>.from(await store.loadFeeds());
    final existingIds = existing.map((f) => f.id).toSet();
    var added = 0;
    for (final feed in imported) {
      if (existingIds.add(feed.id)) {
        existing.add(feed);
        added++;
      }
    }
    if (added > 0) {
      await store.saveFeeds(existing);
    }
    return added;
  }

  /// Exports all current subscriptions as an OPML 2.0 XML string.
  Future<String> exportOpml() async {
    final feeds = await store.loadFeeds();
    return RssOpml.export(feeds);
  }

  // --- Internal helpers ---

  Future<List<String>> _applyAutomation({
    required RssFeed feed,
    required List<RssItem> newItems,
  }) async {
    if (newItems.isEmpty) return const <String>[];
    final rules = await store.loadRules();
    final savedPaths = <String>[];

    for (final item in newItems) {
      if (feed.autoSaveMode == RssAutoSaveMode.dailyDigest) {
        final path = await appendToDailyDigest(item, feed: feed);
        savedPaths.add(path);
        continue;
      }

      final matched = RssRuleEngine.matchingRules(
        item: item,
        feed: feed,
        rules: rules,
      );
      if (matched.isEmpty) continue;

      for (final rule in matched) {
        switch (rule.action) {
          case RssRuleAction.saveNote:
            final path = await saveItemToVault(
              item,
              feed: feed,
              targetFolder: rule.targetFolder,
              extraTags: rule.tags,
            );
            savedPaths.add(path);
          case RssRuleAction.dailyDigest:
            final path = await appendToDailyDigest(
              item,
              feed: feed,
              digestFolder: rule.targetFolder,
            );
            savedPaths.add(path);
          case RssRuleAction.star:
            final path = await setStarred(item, isStarred: true, feed: feed);
            if (path != null) savedPaths.add(path);
        }
      }
    }

    return savedPaths;
  }

  Future<String> _archiveMarkdownImages(
    String markdown, {
    String? baseUrl,
  }) async {
    final imgRegex = RegExp(r'!\[([^\]]*)\]\((https?://[^)\s]+)\)');
    final matches = imgRegex.allMatches(markdown).toList();
    if (matches.isEmpty) return markdown;

    final replacements = <String, String>{};
    for (final m in matches) {
      final fullMatch = m.group(0)!;
      final url = m.group(2)!;
      if (replacements.containsKey(fullMatch)) continue;

      try {
        final resp = await _httpGet(url);
        if (resp.statusCode < 200 || resp.statusCode >= 300) continue;
        if (resp.bodyBytes.isEmpty) continue;

        final ext = _inferImageExtension(
          url,
          _headerInsensitive(resp.headers, 'content-type'),
        );
        final hash = sha256.convert(utf8.encode(url)).toString().substring(0, 16);
        final fileName = '$hash.$ext';
        final absPath = p.join(
          store.vaultPath,
          config.attachmentsSubdir,
          fileName,
        );
        final file = File(absPath);
        if (!await file.parent.exists()) {
          await file.parent.create(recursive: true);
        }
        await file.writeAsBytes(resp.bodyBytes, flush: true);

        final relPath = p.posix.join(config.attachmentsSubdir, fileName);
        replacements[fullMatch] = '![[$relPath]]';
      } catch (_) {
        // Keep remote image URL if offline download fails.
      }
    }

    var result = markdown;
    replacements.forEach((from, to) {
      result = result.replaceAll(from, to);
    });
    return result;
  }

  String _renderNoteMarkdown({
    required RssItem item,
    required String feedTitle,
    required String bodyMd,
    required List<String> tags,
  }) {
    final publishedStr = item.publishedAt != null
        ? _formatDateYmd(item.publishedAt!)
        : '';
    final savedStr = _clock().toUtc().toIso8601String();

    final frontmatter = StringBuffer()
      ..writeln('---')
      ..writeln('title: ${_yamlQuote(item.title)}')
      ..writeln('source: rss')
      ..writeln('feed: ${_yamlQuote(feedTitle)}');
    if (item.author != null && item.author!.isNotEmpty) {
      frontmatter.writeln('author: ${_yamlQuote(item.author!)}');
    }
    if (publishedStr.isNotEmpty) {
      frontmatter.writeln('published: $publishedStr');
    }
    if (item.url != null && item.url!.isNotEmpty) {
      frontmatter.writeln('url: ${_yamlQuote(item.url!)}');
    }
    frontmatter
      ..writeln('rss_guid: ${_yamlQuote(item.guid ?? item.id)}')
      ..writeln('saved_at: $savedStr');
    if (item.enclosure != null && item.enclosure!.url.isNotEmpty) {
      frontmatter.writeln('enclosure: ${_yamlQuote(item.enclosure!.url)}');
    }
    if (tags.isNotEmpty) {
      frontmatter.writeln('tags:');
      for (final tag in tags) {
        frontmatter.writeln('  - $tag');
      }
    }
    frontmatter.writeln('---');

    if (config.noteTemplate != null && config.noteTemplate!.trim().isNotEmpty) {
      final renderedBody = config.noteTemplate!
          .replaceAll('{{title}}', item.title)
          .replaceAll('{{feed}}', feedTitle)
          .replaceAll('{{author}}', item.author ?? '')
          .replaceAll('{{url}}', item.url ?? '')
          .replaceAll('{{published}}', publishedStr)
          .replaceAll('{{summary}}', item.summary)
          .replaceAll('{{body}}', bodyMd)
          .replaceAll('{{enclosure}}', item.enclosure?.url ?? '');
      return '${frontmatter.toString()}\n$renderedBody\n';
    }

    final body = StringBuffer()
      ..writeln('# ${item.title}')
      ..writeln();
    if (item.url != null && item.url!.isNotEmpty) {
      body
        ..writeln('> Source: [$feedTitle](${item.url})')
        ..writeln();
    }
    if (item.enclosure != null && item.enclosure!.isAudio) {
      body
        ..writeln('> Audio: [${item.title}](${item.enclosure!.url})')
        ..writeln();
    }
    body.writeln(bodyMd);

    return '${frontmatter.toString()}\n${body.toString().trimRight()}\n';
  }

  RssItem _ensureMarkdown(RssItem item) {
    if (item.contentMarkdown.isNotEmpty) return item;
    final sourceHtml = item.contentHtml.isNotEmpty
        ? item.contentHtml
        : item.summary;
    if (sourceHtml.isEmpty) return item;
    final md = RssReadability.htmlToMarkdown(sourceHtml, baseUrl: item.url);
    return item.copyWith(contentMarkdown: md);
  }

  Future<http.Response> _httpGet(
    String url, {
    Map<String, String>? extraHeaders,
  }) {
    final headers = <String, String>{
      'User-Agent': _userAgent,
      'Accept':
          'application/rss+xml, application/atom+xml, application/feed+json, '
          'application/xml, text/xml, text/html;q=0.9, */*;q=0.8',
      ...?extraHeaders,
    };
    return _http
        .get(Uri.parse(url), headers: headers)
        .timeout(config.requestTimeout);
  }

  static String _decodeUtf8Body(http.Response response) {
    try {
      return utf8.decode(response.bodyBytes, allowMalformed: true);
    } catch (_) {
      return response.body;
    }
  }

  static String? _headerInsensitive(Map<String, String> headers, String key) {
    final lower = key.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == lower) return entry.value;
    }
    return null;
  }

  static String _formatDateYmd(DateTime dt) {
    final utc = dt.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _sanitizeNoteFilename(String raw) {
    var cleaned = raw
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.length > 80) {
      cleaned = cleaned.substring(0, 80).trim();
    }
    return cleaned.isEmpty ? 'rss-note' : cleaned;
  }

  static String _sanitizeTag(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'^#+'), '')
        .replaceAll(RegExp(r'\s+'), '-')
        .replaceAll(RegExp(r'[^\p{L}\p{N}_/-]', unicode: true), '');
  }

  static String _yamlQuote(String value) {
    final escaped = value
        .replaceAll(r'\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll('\n', ' ');
    return '"$escaped"';
  }

  static String _inferImageExtension(String url, String? contentType) {
    final ct = (contentType ?? '').toLowerCase();
    if (ct.contains('png')) return 'png';
    if (ct.contains('webp')) return 'webp';
    if (ct.contains('gif')) return 'gif';
    if (ct.contains('svg')) return 'svg';
    if (ct.contains('jpeg') || ct.contains('jpg')) return 'jpg';

    final pathExt = p.extension(Uri.tryParse(url)?.path ?? '').toLowerCase();
    if (pathExt.length > 1 && pathExt.length <= 5) {
      return pathExt.substring(1);
    }
    return 'jpg';
  }
}
