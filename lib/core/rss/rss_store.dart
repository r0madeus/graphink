import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'rss_models.dart';

/// Local, Syncthing/Git-friendly persistence layer under `<vault>/.graphink/rss/`.
///
/// Layout:
/// - `feeds.json` — subscriptions, folders, ETag/Last-Modified metadata
/// - `rules.json` — auto-save / digest / star automation rules
/// - `items/<feedId>.json` — per-feed cached items (minimizes sync conflicts)
/// - `state/<deviceId>.jsonl` — append-only read/star/hidden/saved logs merged
///   via last-write-wins timestamp across devices without conflict
class RssStore {
  RssStore({
    required this.vaultPath,
    String? deviceId,
  }) : deviceId = _sanitizeDeviceId(
          deviceId ?? Platform.localHostname,
        );

  final String vaultPath;
  final String deviceId;

  String get rootDir => p.join(vaultPath, '.graphink', 'rss');
  String get feedsFilePath => p.join(rootDir, 'feeds.json');
  String get rulesFilePath => p.join(rootDir, 'rules.json');
  String get itemsDirPath => p.join(rootDir, 'items');
  String get stateDirPath => p.join(rootDir, 'state');

  String itemFilePath(String feedId) =>
      p.join(itemsDirPath, '${_sanitizeFileSegment(feedId)}.json');

  String deviceStateFilePath([String? overrideDeviceId]) => p.join(
    stateDirPath,
    '${_sanitizeDeviceId(overrideDeviceId ?? deviceId)}.jsonl',
  );

  /// Loads all subscriptions from `feeds.json`.
  Future<List<RssFeed>> loadFeeds() async {
    final file = File(feedsFilePath);
    if (!await file.exists()) return const <RssFeed>[];
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return const <RssFeed>[];
      final rawFeeds = decoded['feeds'];
      if (rawFeeds is! List<dynamic>) return const <RssFeed>[];
      return rawFeeds
          .whereType<Map<String, dynamic>>()
          .map(RssFeed.fromJson)
          .where((feed) => feed.url.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const <RssFeed>[];
    }
  }

  /// Atomically writes `feeds.json`.
  Future<void> saveFeeds(List<RssFeed> feeds) async {
    final payload = <String, dynamic>{
      'version': 1,
      'feeds': feeds.map((f) => f.toJson()).toList(growable: false),
    };
    await _atomicWriteString(
      feedsFilePath,
      const JsonEncoder.withIndent('  ').convert(payload),
    );
  }

  /// Loads automation rules from `rules.json`.
  Future<List<RssRule>> loadRules() async {
    final file = File(rulesFilePath);
    if (!await file.exists()) return const <RssRule>[];
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return const <RssRule>[];
      final rawRules = decoded['rules'];
      if (rawRules is! List<dynamic>) return const <RssRule>[];
      return rawRules
          .whereType<Map<String, dynamic>>()
          .map(RssRule.fromJson)
          .where((rule) => rule.id.isNotEmpty && rule.pattern.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const <RssRule>[];
    }
  }

  /// Atomically writes `rules.json`.
  Future<void> saveRules(List<RssRule> rules) async {
    final payload = <String, dynamic>{
      'version': 1,
      'rules': rules.map((r) => r.toJson()).toList(growable: false),
    };
    await _atomicWriteString(
      rulesFilePath,
      const JsonEncoder.withIndent('  ').convert(payload),
    );
  }

  /// Loads cached items for a single feed.
  Future<List<RssItem>> loadFeedItems(String feedId) async {
    final file = File(itemFilePath(feedId));
    if (!await file.exists()) return const <RssItem>[];
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return const <RssItem>[];
      final rawItems = decoded['items'];
      if (rawItems is! List<dynamic>) return const <RssItem>[];
      return rawItems
          .whereType<Map<String, dynamic>>()
          .map(RssItem.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const <RssItem>[];
    }
  }

  /// Atomically writes cached items for a single feed, capped at [maxItems]
  /// newest entries (by `publishedAt` then `fetchedAt`).
  Future<void> saveFeedItems(
    String feedId,
    List<RssItem> items, {
    int maxItems = 200,
  }) async {
    final sorted = List<RssItem>.from(items)
      ..sort((a, b) {
        final aDate =
            a.publishedAt ?? a.fetchedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bDate =
            b.publishedAt ?? b.fetchedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bDate.compareTo(aDate);
      });
    final trimmed = sorted.length > maxItems
        ? sorted.sublist(0, maxItems)
        : sorted;
    final payload = <String, dynamic>{
      'version': 1,
      'feedId': feedId,
      'items': trimmed.map((i) => i.toJson()).toList(growable: false),
    };
    await _atomicWriteString(
      itemFilePath(feedId),
      const JsonEncoder.withIndent('  ').convert(payload),
    );
  }

  /// Removes cached items file when a feed is deleted.
  Future<void> deleteFeedItems(String feedId) async {
    final file = File(itemFilePath(feedId));
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Appends a single state mutation to this device's `.jsonl` log.
  Future<void> appendStateEvent(RssStateEvent event) async {
    final dir = Directory(stateDirPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File(deviceStateFilePath(event.deviceId));
    final line = '${jsonEncode(event.toJson())}\n';
    await file.writeAsString(line, mode: FileMode.append, flush: true);
  }

  /// Reads all `state/*.jsonl` logs (from every synced device) and reduces them
  /// into a last-write-wins map of `itemId -> RssItemState`.
  Future<Map<String, RssItemState>> loadMergedItemStates() async {
    final dir = Directory(stateDirPath);
    if (!await dir.exists()) return <String, RssItemState>{};

    final events = <RssStateEvent>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.jsonl')) continue;
      try {
        final lines = await entity.readAsLines();
        for (final rawLine in lines) {
          final line = rawLine.trim();
          if (line.isEmpty) continue;
          try {
            final decoded = jsonDecode(line);
            if (decoded is Map<String, dynamic>) {
              final event = RssStateEvent.fromJson(decoded);
              if (event.itemId.isNotEmpty && event.field.isNotEmpty) {
                events.add(event);
              }
            }
          } catch (_) {
            // Skip malformed trailing line gracefully.
          }
        }
      } catch (_) {
        // Ignore unreadable state file so other devices still merge.
      }
    }

    // Deterministic LWW ordering: timestamp ascending, tie-break by deviceId.
    events.sort((a, b) {
      final tsCmp = a.timestampMs.compareTo(b.timestampMs);
      if (tsCmp != 0) return tsCmp;
      return a.deviceId.compareTo(b.deviceId);
    });

    final result = <String, RssItemState>{};
    for (final event in events) {
      final current = result[event.itemId] ?? const RssItemState();
      switch (event.field) {
        case 'read':
          result[event.itemId] = current.copyWith(isRead: event.value == true);
        case 'starred':
          result[event.itemId] =
              current.copyWith(isStarred: event.value == true);
        case 'hidden':
          result[event.itemId] =
              current.copyWith(isHidden: event.value == true);
        case 'savedNotePath':
          final pathVal = event.value is String ? event.value as String : null;
          result[event.itemId] = current.copyWith(savedNotePath: pathVal);
      }
    }
    return result;
  }

  /// Compacts this device's own `.jsonl` log by retaining only the latest event
  /// per `(itemId, field)`. Other devices' logs are never mutated.
  Future<void> compactOwnStateLog() async {
    final file = File(deviceStateFilePath());
    if (!await file.exists()) return;

    final latest = <String, RssStateEvent>{};
    for (final rawLine in await file.readAsLines()) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      try {
        final decoded = jsonDecode(line);
        if (decoded is! Map<String, dynamic>) continue;
        final event = RssStateEvent.fromJson(decoded);
        if (event.itemId.isEmpty || event.field.isEmpty) continue;
        final key = '${event.itemId}|${event.field}';
        final prev = latest[key];
        if (prev == null || event.timestampMs >= prev.timestampMs) {
          latest[key] = event;
        }
      } catch (_) {
        continue;
      }
    }

    final sorted = latest.values.toList()
      ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
    final buffer = StringBuffer();
    for (final event in sorted) {
      buffer.writeln(jsonEncode(event.toJson()));
    }
    await _atomicWriteString(file.path, buffer.toString());
  }

  Future<void> _atomicWriteString(String targetPath, String content) async {
    final file = File(targetPath);
    final dir = file.parent;
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final tmpFile = File('$targetPath.tmp.${DateTime.now().microsecondsSinceEpoch}');
    await tmpFile.writeAsString(content, flush: true);
    await tmpFile.rename(targetPath);
  }

  static String _sanitizeDeviceId(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '-');
    return cleaned.isEmpty ? 'device' : cleaned;
  }

  static String _sanitizeFileSegment(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_');
    return cleaned.isEmpty ? 'feed' : cleaned;
  }
}
