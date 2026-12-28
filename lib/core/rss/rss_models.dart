import 'dart:convert';

import 'package:crypto/crypto.dart';

/// How newly fetched or triaged items from a feed are persisted to the vault.
enum RssAutoSaveMode {
  /// Items stay in `.graphink/rss/` until manually saved to the vault.
  manual,

  /// Starring an item immediately exports it as a Markdown note in the vault.
  starToVault,

  /// Items matching any enabled [RssRule] are automatically saved to the vault.
  ruleBased,

  /// Items are aggregated into a daily digest note instead of individual files.
  dailyDigest;

  static RssAutoSaveMode fromName(String? raw) {
    for (final mode in values) {
      if (mode.name == raw) return mode;
    }
    return RssAutoSaveMode.manual;
  }
}

/// Action taken when an [RssRule] matches an [RssItem].
enum RssRuleAction {
  /// Export the matching item as an individual Markdown note.
  saveNote,

  /// Append the matching item to today's Daily Digest note.
  dailyDigest,

  /// Mark the item as starred (which may also trigger [RssAutoSaveMode.starToVault]).
  star;

  static RssRuleAction fromName(String? raw) {
    for (final action in values) {
      if (action.name == raw) return action;
    }
    return RssRuleAction.saveNote;
  }
}

/// Deterministic fingerprinting utilities for deduplicating RSS/Atom/JSON items
/// across refreshes and devices.
class RssFingerprint {
  const RssFingerprint._();

  /// Produces a stable 16-hex-character feed ID from a normalized feed URL.
  static String feedId(String feedUrl) {
    final normalized = canonicalizeUrl(feedUrl) ?? feedUrl.trim().toLowerCase();
    final digest = sha256.convert(utf8.encode('feed:$normalized')).toString();
    return digest.substring(0, 16);
  }

  /// Produces a stable 24-hex-character item ID using:
  /// `guid` -> canonical `url` -> `sha256(feedId|title|publishedAt)`.
  static String itemId({
    required String feedId,
    String? guid,
    String? url,
    required String title,
    DateTime? publishedAt,
  }) {
    final cleanGuid = guid?.trim();
    if (cleanGuid != null && cleanGuid.isNotEmpty) {
      return _hash24('guid:$feedId|$cleanGuid');
    }
    final cleanUrl = canonicalizeUrl(url);
    if (cleanUrl != null && cleanUrl.isNotEmpty) {
      return _hash24('url:$feedId|$cleanUrl');
    }
    final dateKey = publishedAt?.toUtc().toIso8601String() ?? '';
    final normalizedTitle = title.trim().toLowerCase();
    return _hash24('fallback:$feedId|$normalizedTitle|$dateKey');
  }

  /// Normalizes a URL by stripping common tracking query params (`utm_*`,
  /// `fbclid`, `gclid`, `ref`), fragments, and trailing slashes.
  static String? canonicalizeUrl(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return trimmed;

    final filteredQuery = <String, String>{};
    uri.queryParameters.forEach((key, value) {
      final lower = key.toLowerCase();
      if (lower.startsWith('utm_') ||
          lower == 'fbclid' ||
          lower == 'gclid' ||
          lower == 'mc_cid' ||
          lower == 'mc_eid') {
        return;
      }
      filteredQuery[key] = value;
    });

    var path = uri.path;
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }

    final rebuilt = Uri(
      scheme: uri.scheme.toLowerCase(),
      userInfo: uri.userInfo.isEmpty ? null : uri.userInfo,
      host: uri.host.toLowerCase(),
      port: uri.hasPort ? uri.port : null,
      path: path,
      queryParameters: filteredQuery.isEmpty ? null : filteredQuery,
    );
    return rebuilt.toString();
  }

  static String _hash24(String input) {
    return sha256.convert(utf8.encode(input)).toString().substring(0, 24);
  }
}

/// Subscription metadata stored in `.graphink/rss/feeds.json`.
class RssFeed {
  const RssFeed({
    required this.id,
    required this.title,
    required this.url,
    this.siteUrl,
    this.folder = '',
    this.autoSaveMode = RssAutoSaveMode.manual,
    this.targetFolder = 'Inbox/RSS',
    this.etag,
    this.lastModified,
    this.lastFetchedAt,
    this.lastError,
    this.enabled = true,
    this.fetchFullText = false,
    this.downloadImages = false,
  });

  final String id;
  final String title;
  final String url;
  final String? siteUrl;
  final String folder;
  final RssAutoSaveMode autoSaveMode;
  final String targetFolder;
  final String? etag;
  final String? lastModified;
  final DateTime? lastFetchedAt;
  final String? lastError;
  final bool enabled;
  final bool fetchFullText;
  final bool downloadImages;

  RssFeed copyWith({
    String? id,
    String? title,
    String? url,
    String? siteUrl,
    String? folder,
    RssAutoSaveMode? autoSaveMode,
    String? targetFolder,
    String? etag,
    bool clearEtag = false,
    String? lastModified,
    bool clearLastModified = false,
    DateTime? lastFetchedAt,
    String? lastError,
    bool clearLastError = false,
    bool? enabled,
    bool? fetchFullText,
    bool? downloadImages,
  }) {
    return RssFeed(
      id: id ?? this.id,
      title: title ?? this.title,
      url: url ?? this.url,
      siteUrl: siteUrl ?? this.siteUrl,
      folder: folder ?? this.folder,
      autoSaveMode: autoSaveMode ?? this.autoSaveMode,
      targetFolder: targetFolder ?? this.targetFolder,
      etag: clearEtag ? null : (etag ?? this.etag),
      lastModified: clearLastModified
          ? null
          : (lastModified ?? this.lastModified),
      lastFetchedAt: lastFetchedAt ?? this.lastFetchedAt,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      enabled: enabled ?? this.enabled,
      fetchFullText: fetchFullText ?? this.fetchFullText,
      downloadImages: downloadImages ?? this.downloadImages,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'url': url,
    if (siteUrl != null && siteUrl!.isNotEmpty) 'siteUrl': siteUrl,
    if (folder.isNotEmpty) 'folder': folder,
    'autoSaveMode': autoSaveMode.name,
    'targetFolder': targetFolder,
    if (etag != null && etag!.isNotEmpty) 'etag': etag,
    if (lastModified != null && lastModified!.isNotEmpty)
      'lastModified': lastModified,
    if (lastFetchedAt != null)
      'lastFetchedAt': lastFetchedAt!.toUtc().toIso8601String(),
    if (lastError != null && lastError!.isNotEmpty) 'lastError': lastError,
    'enabled': enabled,
    'fetchFullText': fetchFullText,
    'downloadImages': downloadImages,
  };

  factory RssFeed.fromJson(Map<String, dynamic> json) {
    final url = (json['url'] as String? ?? '').trim();
    return RssFeed(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : RssFingerprint.feedId(url),
      title: (json['title'] as String? ?? url).trim(),
      url: url,
      siteUrl: (json['siteUrl'] as String?)?.trim(),
      folder: (json['folder'] as String? ?? '').trim(),
      autoSaveMode: RssAutoSaveMode.fromName(json['autoSaveMode'] as String?),
      targetFolder: (json['targetFolder'] as String? ?? 'Inbox/RSS').trim(),
      etag: (json['etag'] as String?)?.trim(),
      lastModified: (json['lastModified'] as String?)?.trim(),
      lastFetchedAt: _parseIsoDate(json['lastFetchedAt']),
      lastError: (json['lastError'] as String?)?.trim(),
      enabled: json['enabled'] != false,
      fetchFullText: json['fetchFullText'] == true,
      downloadImages: json['downloadImages'] == true,
    );
  }
}

/// Optional media attachment on an RSS item (e.g. podcast MP3/M4A enclosure).
class RssEnclosure {
  const RssEnclosure({
    required this.url,
    this.mimeType,
    this.lengthBytes,
  });

  final String url;
  final String? mimeType;
  final int? lengthBytes;

  bool get isAudio {
    final mime = (mimeType ?? '').toLowerCase();
    if (mime.startsWith('audio/')) return true;
    final lower = url.toLowerCase();
    return lower.endsWith('.mp3') ||
        lower.endsWith('.m4a') ||
        lower.endsWith('.ogg') ||
        lower.endsWith('.opus') ||
        lower.endsWith('.wav') ||
        lower.endsWith('.aac') ||
        lower.endsWith('.flac');
  }

  bool get isVideo {
    final mime = (mimeType ?? '').toLowerCase();
    if (mime.startsWith('video/')) return true;
    final lower = url.toLowerCase();
    return lower.endsWith('.mp4') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.mov');
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'url': url,
    if (mimeType != null && mimeType!.isNotEmpty) 'mimeType': mimeType,
    if (lengthBytes != null) 'lengthBytes': lengthBytes,
  };

  factory RssEnclosure.fromJson(Map<String, dynamic> json) {
    return RssEnclosure(
      url: (json['url'] as String? ?? '').trim(),
      mimeType: (json['mimeType'] as String?)?.trim(),
      lengthBytes: (json['lengthBytes'] as num?)?.toInt(),
    );
  }
}

/// A single entry fetched from an RSS, RDF, Atom, or JSON Feed.
/// Stored inside `.graphink/rss/items/<feedId>.json`.
class RssItem {
  const RssItem({
    required this.id,
    required this.feedId,
    required this.title,
    this.guid,
    this.url,
    this.author,
    this.publishedAt,
    this.fetchedAt,
    this.summary = '',
    this.contentHtml = '',
    this.contentMarkdown = '',
    this.fullTextFetched = false,
    this.enclosure,
    this.categories = const <String>[],
  });

  final String id;
  final String feedId;
  final String title;
  final String? guid;
  final String? url;
  final String? author;
  final DateTime? publishedAt;
  final DateTime? fetchedAt;
  final String summary;
  final String contentHtml;
  final String contentMarkdown;
  final bool fullTextFetched;
  final RssEnclosure? enclosure;
  final List<String> categories;

  RssItem copyWith({
    String? id,
    String? feedId,
    String? title,
    String? guid,
    String? url,
    String? author,
    DateTime? publishedAt,
    DateTime? fetchedAt,
    String? summary,
    String? contentHtml,
    String? contentMarkdown,
    bool? fullTextFetched,
    RssEnclosure? enclosure,
    List<String>? categories,
  }) {
    return RssItem(
      id: id ?? this.id,
      feedId: feedId ?? this.feedId,
      title: title ?? this.title,
      guid: guid ?? this.guid,
      url: url ?? this.url,
      author: author ?? this.author,
      publishedAt: publishedAt ?? this.publishedAt,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      summary: summary ?? this.summary,
      contentHtml: contentHtml ?? this.contentHtml,
      contentMarkdown: contentMarkdown ?? this.contentMarkdown,
      fullTextFetched: fullTextFetched ?? this.fullTextFetched,
      enclosure: enclosure ?? this.enclosure,
      categories: categories ?? this.categories,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'feedId': feedId,
    'title': title,
    if (guid != null && guid!.isNotEmpty) 'guid': guid,
    if (url != null && url!.isNotEmpty) 'url': url,
    if (author != null && author!.isNotEmpty) 'author': author,
    if (publishedAt != null)
      'publishedAt': publishedAt!.toUtc().toIso8601String(),
    if (fetchedAt != null) 'fetchedAt': fetchedAt!.toUtc().toIso8601String(),
    if (summary.isNotEmpty) 'summary': summary,
    if (contentHtml.isNotEmpty) 'contentHtml': contentHtml,
    if (contentMarkdown.isNotEmpty) 'contentMarkdown': contentMarkdown,
    if (fullTextFetched) 'fullTextFetched': true,
    if (enclosure != null) 'enclosure': enclosure!.toJson(),
    if (categories.isNotEmpty) 'categories': categories,
  };

  factory RssItem.fromJson(Map<String, dynamic> json) {
    final feedId = (json['feedId'] as String? ?? '').trim();
    final title = (json['title'] as String? ?? '').trim();
    final guid = (json['guid'] as String?)?.trim();
    final url = (json['url'] as String?)?.trim();
    final publishedAt = _parseIsoDate(json['publishedAt']);
    final rawEnc = json['enclosure'];
    return RssItem(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : RssFingerprint.itemId(
              feedId: feedId,
              guid: guid,
              url: url,
              title: title,
              publishedAt: publishedAt,
            ),
      feedId: feedId,
      title: title,
      guid: guid,
      url: url,
      author: (json['author'] as String?)?.trim(),
      publishedAt: publishedAt,
      fetchedAt: _parseIsoDate(json['fetchedAt']),
      summary: (json['summary'] as String? ?? ''),
      contentHtml: (json['contentHtml'] as String? ?? ''),
      contentMarkdown: (json['contentMarkdown'] as String? ?? ''),
      fullTextFetched: json['fullTextFetched'] == true,
      enclosure: rawEnc is Map<String, dynamic>
          ? RssEnclosure.fromJson(rawEnc)
          : null,
      categories: (json['categories'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<String>()
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false),
    );
  }
}

/// Automation rule stored in `.graphink/rss/rules.json`.
class RssRule {
  const RssRule({
    required this.id,
    required this.name,
    required this.pattern,
    this.enabled = true,
    this.isRegex = false,
    this.feedId,
    this.folderFilter,
    this.matchTitle = true,
    this.matchBody = true,
    this.matchAuthor = false,
    this.targetFolder = 'Inbox/RSS',
    this.tags = const <String>['rss'],
    this.action = RssRuleAction.saveNote,
  });

  final String id;
  final String name;
  final String pattern;
  final bool enabled;
  final bool isRegex;
  final String? feedId;
  final String? folderFilter;
  final bool matchTitle;
  final bool matchBody;
  final bool matchAuthor;
  final String targetFolder;
  final List<String> tags;
  final RssRuleAction action;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'pattern': pattern,
    'enabled': enabled,
    'isRegex': isRegex,
    if (feedId != null && feedId!.isNotEmpty) 'feedId': feedId,
    if (folderFilter != null && folderFilter!.isNotEmpty)
      'folderFilter': folderFilter,
    'matchTitle': matchTitle,
    'matchBody': matchBody,
    'matchAuthor': matchAuthor,
    'targetFolder': targetFolder,
    'tags': tags,
    'action': action.name,
  };

  factory RssRule.fromJson(Map<String, dynamic> json) {
    return RssRule(
      id: (json['id'] as String? ?? '').trim(),
      name: (json['name'] as String? ?? '').trim(),
      pattern: (json['pattern'] as String? ?? ''),
      enabled: json['enabled'] != false,
      isRegex: json['isRegex'] == true,
      feedId: (json['feedId'] as String?)?.trim(),
      folderFilter: (json['folderFilter'] as String?)?.trim(),
      matchTitle: json['matchTitle'] != false,
      matchBody: json['matchBody'] != false,
      matchAuthor: json['matchAuthor'] == true,
      targetFolder: (json['targetFolder'] as String? ?? 'Inbox/RSS').trim(),
      tags: (json['tags'] as List<dynamic>? ?? const <dynamic>['rss'])
          .whereType<String>()
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false),
      action: RssRuleAction.fromName(json['action'] as String?),
    );
  }
}

/// Append-only state event written to `.graphink/rss/state/<deviceId>.jsonl`.
/// Merging all device logs by last-write-wins timestamp avoids Syncthing/Git
/// merge conflicts when reading on both desktop and Android.
class RssStateEvent {
  const RssStateEvent({
    required this.itemId,
    required this.field,
    required this.value,
    required this.timestampMs,
    required this.deviceId,
  });

  /// Supported fields: `'read'`, `'starred'`, `'hidden'`, `'savedNotePath'`.
  final String itemId;
  final String field;
  final Object? value;
  final int timestampMs;
  final String deviceId;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'itemId': itemId,
    'field': field,
    'value': value,
    'ts': timestampMs,
    'device': deviceId,
  };

  factory RssStateEvent.fromJson(Map<String, dynamic> json) {
    return RssStateEvent(
      itemId: (json['itemId'] as String? ?? '').trim(),
      field: (json['field'] as String? ?? '').trim(),
      value: json['value'],
      timestampMs: (json['ts'] as num?)?.toInt() ?? 0,
      deviceId: (json['device'] as String? ?? 'default').trim(),
    );
  }
}

/// Materialized per-item triage state derived from all device `.jsonl` logs.
class RssItemState {
  const RssItemState({
    this.isRead = false,
    this.isStarred = false,
    this.isHidden = false,
    this.savedNotePath,
  });

  final bool isRead;
  final bool isStarred;
  final bool isHidden;
  final String? savedNotePath;

  RssItemState copyWith({
    bool? isRead,
    bool? isStarred,
    bool? isHidden,
    String? savedNotePath,
  }) {
    return RssItemState(
      isRead: isRead ?? this.isRead,
      isStarred: isStarred ?? this.isStarred,
      isHidden: isHidden ?? this.isHidden,
      savedNotePath: savedNotePath ?? this.savedNotePath,
    );
  }
}

/// Summary of a single feed refresh operation.
class RssRefreshResult {
  const RssRefreshResult({
    required this.feedId,
    this.notModified = false,
    this.newItemCount = 0,
    this.autoSavedPaths = const <String>[],
    this.error,
  });

  final String feedId;
  final bool notModified;
  final int newItemCount;
  final List<String> autoSavedPaths;
  final String? error;

  bool get isOk => error == null;
}

/// Global RSS vault export configuration.
class RssVaultConfig {
  const RssVaultConfig({
    this.defaultTargetFolder = 'Inbox/RSS',
    this.digestFolder = 'Inbox/RSS/Digest',
    this.attachmentsSubdir = 'attachments/rss',
    this.maxItemsPerFeed = 200,
    this.maxConcurrency = 4,
    this.requestTimeout = const Duration(seconds: 15),
    this.noteTemplate,
  });

  final String defaultTargetFolder;
  final String digestFolder;
  final String attachmentsSubdir;
  final int maxItemsPerFeed;
  final int maxConcurrency;
  final Duration requestTimeout;

  /// Optional custom Markdown template supporting `{{title}}`, `{{feed}}`,
  /// `{{author}}`, `{{url}}`, `{{published}}`, `{{summary}}`, `{{body}}`,
  /// `{{enclosure}}`.
  final String? noteTemplate;
}

DateTime? _parseIsoDate(Object? raw) {
  if (raw is! String || raw.trim().isEmpty) return null;
  return DateTime.tryParse(raw.trim());
}
