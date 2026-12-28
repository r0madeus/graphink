import 'dart:convert';

import 'rss_models.dart';

/// Parsed feed payload containing channel metadata and normalized items.
class ParsedFeed {
  const ParsedFeed({
    required this.format,
    required this.title,
    this.siteUrl,
    this.description,
    required this.items,
  });

  /// One of `'rss2'`, `'rdf'`, `'atom'`, `'json'`.
  final String format;
  final String title;
  final String? siteUrl;
  final String? description;
  final List<RssItem> items;
}

/// Discovered feed link extracted from an HTML document's `<link>` tags.
class DiscoveredFeedLink {
  const DiscoveredFeedLink({
    required this.url,
    required this.mimeType,
    this.title,
  });

  final String url;
  final String mimeType;
  final String? title;
}

/// Pure-Dart multi-format parser for RSS 2.0, RSS 1.0 (RDF), Atom 1.0, and
/// JSON Feed 1.1, plus HTML `<link rel="alternate">` feed discovery.
class RssParser {
  const RssParser._();

  /// Parses raw feed text (XML or JSON) into a [ParsedFeed].
  static ParsedFeed parse({
    required String raw,
    required String feedId,
    String? feedUrl,
    DateTime? now,
  }) {
    final trimmed = _stripBom(raw).trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Empty feed payload');
    }

    if (trimmed.startsWith('{')) {
      return _parseJsonFeed(
        trimmed,
        feedId: feedId,
        feedUrl: feedUrl,
        now: now ?? DateTime.now().toUtc(),
      );
    }

    final lowerHead = trimmed
        .substring(0, trimmed.length > 600 ? 600 : trimmed.length)
        .toLowerCase();
    if (lowerHead.contains('<feed') &&
        (lowerHead.contains('http://www.w3.org/2005/atom') ||
            !lowerHead.contains('<rss'))) {
      return _parseAtom(
        trimmed,
        feedId: feedId,
        feedUrl: feedUrl,
        now: now ?? DateTime.now().toUtc(),
      );
    }
    if (lowerHead.contains('<rdf:rdf') ||
        (!lowerHead.contains('<rss') &&
            lowerHead.contains('purl.org/rss/1.0/'))) {
      return _parseRdf(
        trimmed,
        feedId: feedId,
        feedUrl: feedUrl,
        now: now ?? DateTime.now().toUtc(),
      );
    }
    if (lowerHead.contains('<rss') || lowerHead.contains('<channel')) {
      return _parseRss2(
        trimmed,
        feedId: feedId,
        feedUrl: feedUrl,
        now: now ?? DateTime.now().toUtc(),
      );
    }

    throw const FormatException('Unrecognized feed format');
  }

  /// Extracts RSS/Atom/JSON Feed `<link rel="alternate">` candidates from an
  /// HTML page and resolves relative URLs against [pageUrl].
  /// Also handles YouTube `/channel/UC...` URLs directly.
  static List<DiscoveredFeedLink> discoverFeedsFromHtml({
    required String html,
    required String pageUrl,
  }) {
    final results = <DiscoveredFeedLink>[];
    final seen = <String>{};
    final baseUri = Uri.tryParse(pageUrl.trim());

    // Direct YouTube channel URL shortcut.
    if (baseUri != null &&
        (baseUri.host.endsWith('youtube.com') || baseUri.host == 'youtu.be')) {
      final segs = baseUri.pathSegments;
      if (segs.length >= 2 && segs[0] == 'channel' && segs[1].isNotEmpty) {
        final ytUrl =
            'https://www.youtube.com/feeds/videos.xml?channel_id=${segs[1]}';
        seen.add(ytUrl);
        results.add(
          DiscoveredFeedLink(
            url: ytUrl,
            mimeType: 'application/atom+xml',
            title: 'YouTube Channel Feed',
          ),
        );
      }
    }

    final linkRegex = RegExp(r'<link\b([^>]*)/?>', caseSensitive: false);
    for (final match in linkRegex.allMatches(html)) {
      final attrs = parseXmlAttributes(match.group(1) ?? '');
      final rel = (attrs['rel'] ?? '').toLowerCase();
      final type = (attrs['type'] ?? '').toLowerCase().trim();
      final href = (attrs['href'] ?? '').trim();
      if (href.isEmpty) continue;
      if (!rel.split(RegExp(r'\s+')).contains('alternate')) continue;

      final isFeedType = type == 'application/rss+xml' ||
          type == 'application/atom+xml' ||
          type == 'application/feed+json' ||
          type == 'application/json' ||
          type == 'text/xml' ||
          type == 'application/xml';
      if (!isFeedType) continue;

      final resolved = _resolveUrl(href, baseUri);
      if (resolved == null || !seen.add(resolved)) continue;

      results.add(
        DiscoveredFeedLink(
          url: resolved,
          mimeType: type,
          title: attrs['title']?.trim().isNotEmpty == true
              ? decodeHtmlEntities(attrs['title']!.trim())
              : null,
        ),
      );
    }

    return results;
  }

  /// Parses RFC 822 / RFC 2822 and ISO 8601 timestamps commonly found in feeds.
  static DateTime? parseFeedDate(String? raw) {
    if (raw == null) return null;
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return null;

    // 1. ISO 8601 (Atom, JSON Feed, RDF dc:date)
    final iso = DateTime.tryParse(cleaned);
    if (iso != null) return iso.toUtc();

    // 2. RFC 822 / RFC 2822 (RSS 2.0 pubDate), e.g. "Mon, 28 Dec 2026 08:15:00 +0300"
    final rfc = RegExp(
      r'^(?:[A-Za-z]{3,9},\s*)?(\d{1,2})\s+([A-Za-z]{3})\s+(\d{2,4})'
      r'(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?'
      r'(?:\s+([+-]\d{4}|[A-Za-z]{2,5}))?$',
    ).firstMatch(cleaned);
    if (rfc == null) return null;

    final day = int.tryParse(rfc.group(1)!);
    final month = _monthMap[rfc.group(2)!.toLowerCase()];
    var year = int.tryParse(rfc.group(3)!);
    if (day == null || month == null || year == null) return null;
    if (year < 100) year += year >= 70 ? 1900 : 2000;

    final hour = int.tryParse(rfc.group(4) ?? '0') ?? 0;
    final minute = int.tryParse(rfc.group(5) ?? '0') ?? 0;
    final second = int.tryParse(rfc.group(6) ?? '0') ?? 0;
    final tzRaw = (rfc.group(7) ?? 'UTC').toUpperCase();

    var offsetMinutes = 0;
    if (tzRaw.startsWith('+') || tzRaw.startsWith('-')) {
      final sign = tzRaw.startsWith('-') ? -1 : 1;
      final hh = int.tryParse(tzRaw.substring(1, 3)) ?? 0;
      final mm = int.tryParse(tzRaw.substring(3, 5)) ?? 0;
      offsetMinutes = sign * (hh * 60 + mm);
    } else {
      offsetMinutes = _tzOffsets[tzRaw] ?? 0;
    }

    final utcMillis =
        DateTime.utc(year, month, day, hour, minute, second)
            .millisecondsSinceEpoch -
        offsetMinutes * 60 * 1000;
    return DateTime.fromMillisecondsSinceEpoch(utcMillis, isUtc: true);
  }

  /// Parses XML/HTML attributes from an opening tag's attribute substring.
  static Map<String, String> parseXmlAttributes(String rawAttrs) {
    final result = <String, String>{};
    final attrRegex = RegExp(
      r'''([a-zA-Z0-9_:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+))''',
    );
    for (final m in attrRegex.allMatches(rawAttrs)) {
      final key = m.group(1)!.toLowerCase();
      final value = m.group(2) ?? m.group(3) ?? m.group(4) ?? '';
      result[key] = decodeHtmlEntities(value);
    }
    return result;
  }

  /// Decodes standard XML/HTML named and numeric character entities.
  static String decodeHtmlEntities(String input) {
    if (!input.contains('&')) return input;
    return input.replaceAllMapped(
      RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);'),
      (match) {
        final token = match.group(1)!;
        if (token.startsWith('#x') || token.startsWith('#X')) {
          final code = int.tryParse(token.substring(2), radix: 16);
          if (code != null && code > 0 && code <= 0x10FFFF) {
            return String.fromCharCode(code);
          }
          return match.group(0)!;
        }
        if (token.startsWith('#')) {
          final code = int.tryParse(token.substring(1));
          if (code != null && code > 0 && code <= 0x10FFFF) {
            return String.fromCharCode(code);
          }
          return match.group(0)!;
        }
        return _namedEntities[token] ?? match.group(0)!;
      },
    );
  }

  // --- RSS 2.0 ---

  static ParsedFeed _parseRss2(
    String xml, {
    required String feedId,
    String? feedUrl,
    required DateTime now,
  }) {
    final baseUri = feedUrl != null ? Uri.tryParse(feedUrl) : null;
    final channelBlock = _extractFirstTagContent(xml, 'channel') ?? xml;
    final itemMatches = _extractTagBlocks(channelBlock, 'item');

    // Strip items before reading channel-level title/link/description.
    final channelHeader = channelBlock.replaceAll(
      RegExp(r'<item\b[\s\S]*?</item>', caseSensitive: false),
      '',
    );
    final channelTitle = _cleanText(
      _extractFirstTagContent(channelHeader, 'title') ?? feedUrl ?? 'RSS Feed',
    );
    final channelLink = _resolveUrl(
      _cleanText(_extractFirstTagContent(channelHeader, 'link') ?? ''),
      baseUri,
    );
    final channelDesc = _cleanText(
      _extractFirstTagContent(channelHeader, 'description') ?? '',
    );

    final items = <RssItem>[];
    final seenIds = <String>{};
    for (final block in itemMatches) {
      final title = _cleanText(
        _extractFirstTagContent(block, 'title') ?? '(Untitled)',
      );
      final rawLink = _cleanText(_extractFirstTagContent(block, 'link') ?? '');
      final url = _resolveUrl(rawLink, baseUri);
      final guid = _cleanText(_extractFirstTagContent(block, 'guid') ?? '');
      final author = _cleanText(
        _extractFirstTagContent(block, 'dc:creator') ??
            _extractFirstTagContent(block, 'author') ??
            _extractFirstTagContent(block, 'itunes:author') ??
            '',
      );
      final publishedAt = parseFeedDate(
        _extractFirstTagContent(block, 'pubDate') ??
            _extractFirstTagContent(block, 'dc:date'),
      );
      final description = _unwrapCdata(
        _extractFirstTagContent(block, 'description') ?? '',
      );
      final contentEncoded = _unwrapCdata(
        _extractFirstTagContent(block, 'content:encoded') ?? '',
      );
      final categories = _extractAllTagContents(block, 'category')
          .map(_cleanText)
          .where((c) => c.isNotEmpty)
          .toList(growable: false);
      final enclosure = _extractXmlEnclosure(block, baseUri);

      final id = RssFingerprint.itemId(
        feedId: feedId,
        guid: guid.isEmpty ? null : guid,
        url: url,
        title: title,
        publishedAt: publishedAt,
      );
      if (!seenIds.add(id)) continue;

      final htmlBody = contentEncoded.isNotEmpty ? contentEncoded : description;
      items.add(
        RssItem(
          id: id,
          feedId: feedId,
          title: title,
          guid: guid.isEmpty ? null : guid,
          url: url,
          author: author.isEmpty ? null : author,
          publishedAt: publishedAt,
          fetchedAt: now,
          summary: description,
          contentHtml: htmlBody,
          enclosure: enclosure,
          categories: categories,
        ),
      );
    }

    return ParsedFeed(
      format: 'rss2',
      title: channelTitle,
      siteUrl: channelLink,
      description: channelDesc.isEmpty ? null : channelDesc,
      items: items,
    );
  }

  // --- RSS 1.0 (RDF) ---

  static ParsedFeed _parseRdf(
    String xml, {
    required String feedId,
    String? feedUrl,
    required DateTime now,
  }) {
    final baseUri = feedUrl != null ? Uri.tryParse(feedUrl) : null;
    final channelBlock = _extractFirstTagContent(xml, 'channel') ?? '';
    final channelTitle = _cleanText(
      _extractFirstTagContent(channelBlock, 'title') ?? feedUrl ?? 'RDF Feed',
    );
    final channelLink = _resolveUrl(
      _cleanText(_extractFirstTagContent(channelBlock, 'link') ?? ''),
      baseUri,
    );
    final channelDesc = _cleanText(
      _extractFirstTagContent(channelBlock, 'description') ?? '',
    );

    final items = <RssItem>[];
    final seenIds = <String>{};
    for (final block in _extractTagBlocks(xml, 'item')) {
      final title = _cleanText(
        _extractFirstTagContent(block, 'title') ?? '(Untitled)',
      );
      final rawLink = _cleanText(_extractFirstTagContent(block, 'link') ?? '');
      final url = _resolveUrl(rawLink, baseUri);
      final author = _cleanText(
        _extractFirstTagContent(block, 'dc:creator') ?? '',
      );
      final publishedAt = parseFeedDate(
        _extractFirstTagContent(block, 'dc:date') ??
            _extractFirstTagContent(block, 'pubDate'),
      );
      final description = _unwrapCdata(
        _extractFirstTagContent(block, 'description') ?? '',
      );
      final contentEncoded = _unwrapCdata(
        _extractFirstTagContent(block, 'content:encoded') ?? '',
      );

      final id = RssFingerprint.itemId(
        feedId: feedId,
        guid: url,
        url: url,
        title: title,
        publishedAt: publishedAt,
      );
      if (!seenIds.add(id)) continue;

      items.add(
        RssItem(
          id: id,
          feedId: feedId,
          title: title,
          guid: url,
          url: url,
          author: author.isEmpty ? null : author,
          publishedAt: publishedAt,
          fetchedAt: now,
          summary: description,
          contentHtml: contentEncoded.isNotEmpty ? contentEncoded : description,
        ),
      );
    }

    return ParsedFeed(
      format: 'rdf',
      title: channelTitle,
      siteUrl: channelLink,
      description: channelDesc.isEmpty ? null : channelDesc,
      items: items,
    );
  }

  // --- Atom 1.0 ---

  static ParsedFeed _parseAtom(
    String xml, {
    required String feedId,
    String? feedUrl,
    required DateTime now,
  }) {
    final baseUri = feedUrl != null ? Uri.tryParse(feedUrl) : null;
    final feedHeader = xml.replaceAll(
      RegExp(r'<entry\b[\s\S]*?</entry>', caseSensitive: false),
      '',
    );
    final feedTitle = _cleanText(
      _extractFirstTagContent(feedHeader, 'title') ?? feedUrl ?? 'Atom Feed',
    );
    final feedSiteUrl = _extractAtomLink(feedHeader, baseUri, rel: 'alternate');
    final feedSubtitle = _cleanText(
      _extractFirstTagContent(feedHeader, 'subtitle') ?? '',
    );

    final items = <RssItem>[];
    final seenIds = <String>{};
    for (final entry in _extractTagBlocks(xml, 'entry')) {
      final title = _cleanText(
        _extractFirstTagContent(entry, 'title') ?? '(Untitled)',
      );
      final guid = _cleanText(_extractFirstTagContent(entry, 'id') ?? '');
      final url = _extractAtomLink(entry, baseUri, rel: 'alternate');
      final authorBlock = _extractFirstTagContent(entry, 'author') ?? '';
      final author = _cleanText(
        _extractFirstTagContent(authorBlock, 'name') ?? authorBlock,
      );
      final publishedAt = parseFeedDate(
        _extractFirstTagContent(entry, 'published') ??
            _extractFirstTagContent(entry, 'updated'),
      );
      final summary = _unwrapCdata(
        _extractFirstTagContent(entry, 'summary') ??
            _extractFirstTagContent(entry, 'media:description') ??
            '',
      );
      final content = _unwrapCdata(
        _extractFirstTagContent(entry, 'content') ?? '',
      );
      final enclosure =
          _extractAtomEnclosure(entry, baseUri) ??
          _extractXmlEnclosure(entry, baseUri);
      final categories = _extractAtomCategories(entry);

      final id = RssFingerprint.itemId(
        feedId: feedId,
        guid: guid.isEmpty ? null : guid,
        url: url,
        title: title,
        publishedAt: publishedAt,
      );
      if (!seenIds.add(id)) continue;

      final bodyHtml = content.isNotEmpty ? content : summary;
      items.add(
        RssItem(
          id: id,
          feedId: feedId,
          title: title,
          guid: guid.isEmpty ? null : guid,
          url: url,
          author: author.isEmpty ? null : author,
          publishedAt: publishedAt,
          fetchedAt: now,
          summary: summary,
          contentHtml: bodyHtml,
          enclosure: enclosure,
          categories: categories,
        ),
      );
    }

    return ParsedFeed(
      format: 'atom',
      title: feedTitle,
      siteUrl: feedSiteUrl,
      description: feedSubtitle.isEmpty ? null : feedSubtitle,
      items: items,
    );
  }

  // --- JSON Feed 1.1 ---

  static ParsedFeed _parseJsonFeed(
    String raw, {
    required String feedId,
    String? feedUrl,
    required DateTime now,
  }) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid JSON Feed root');
    }
    final title = (decoded['title'] as String? ?? feedUrl ?? 'JSON Feed').trim();
    final siteUrl = (decoded['home_page_url'] as String?)?.trim();
    final description = (decoded['description'] as String?)?.trim();
    final rawItems = decoded['items'] as List<dynamic>? ?? const <dynamic>[];

    final items = <RssItem>[];
    final seenIds = <String>{};
    for (final rawItem in rawItems.whereType<Map<String, dynamic>>()) {
      final guid = (rawItem['id'] as String?)?.trim();
      final url =
          (rawItem['url'] as String? ?? rawItem['external_url'] as String?)
              ?.trim();
      final itemTitle =
          (rawItem['title'] as String?)?.trim().isNotEmpty == true
          ? (rawItem['title'] as String).trim()
          : '(Untitled)';
      final publishedAt = parseFeedDate(
        rawItem['date_published'] as String? ??
            rawItem['date_modified'] as String?,
      );

      String? author;
      final authors = rawItem['authors'];
      if (authors is List && authors.isNotEmpty && authors.first is Map) {
        author = ((authors.first as Map)['name'] as String?)?.trim();
      } else if (rawItem['author'] is Map) {
        author = ((rawItem['author'] as Map)['name'] as String?)?.trim();
      }

      final html = (rawItem['content_html'] as String? ?? '').trim();
      final text = (rawItem['content_text'] as String? ?? '').trim();
      final summary = (rawItem['summary'] as String? ?? '').trim();

      RssEnclosure? enclosure;
      final attachments = rawItem['attachments'];
      if (attachments is List) {
        for (final att in attachments.whereType<Map<String, dynamic>>()) {
          final attUrl = (att['url'] as String?)?.trim();
          if (attUrl != null && attUrl.isNotEmpty) {
            enclosure = RssEnclosure(
              url: attUrl,
              mimeType: (att['mime_type'] as String?)?.trim(),
              lengthBytes: (att['size_in_bytes'] as num?)?.toInt(),
            );
            break;
          }
        }
      }

      final categories = (rawItem['tags'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<String>()
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList(growable: false);

      final id = RssFingerprint.itemId(
        feedId: feedId,
        guid: guid,
        url: url,
        title: itemTitle,
        publishedAt: publishedAt,
      );
      if (!seenIds.add(id)) continue;

      items.add(
        RssItem(
          id: id,
          feedId: feedId,
          title: itemTitle,
          guid: guid,
          url: url,
          author: author,
          publishedAt: publishedAt,
          fetchedAt: now,
          summary: summary.isNotEmpty ? summary : text,
          contentHtml: html,
          contentMarkdown: html.isEmpty ? text : '',
          enclosure: enclosure,
          categories: categories,
        ),
      );
    }

    return ParsedFeed(
      format: 'json',
      title: title,
      siteUrl: siteUrl,
      description: description,
      items: items,
    );
  }

  // --- XML extraction helpers ---

  static List<String> _extractTagBlocks(String xml, String tagName) {
    final escaped = RegExp.escape(tagName);
    final regex = RegExp(
      '<$escaped(?:\\s[^>]*)?>([\\s\\S]*?)</$escaped>',
      caseSensitive: false,
    );
    return regex.allMatches(xml).map((m) => m.group(1) ?? '').toList();
  }

  static String? _extractFirstTagContent(String xml, String tagName) {
    final escaped = RegExp.escape(tagName);
    final regex = RegExp(
      '<$escaped(?:\\s[^>]*)?>([\\s\\S]*?)</$escaped>',
      caseSensitive: false,
    );
    final match = regex.firstMatch(xml);
    return match?.group(1);
  }

  static List<String> _extractAllTagContents(String xml, String tagName) {
    final escaped = RegExp.escape(tagName);
    final regex = RegExp(
      '<$escaped(?:\\s[^>]*)?>([\\s\\S]*?)</$escaped>',
      caseSensitive: false,
    );
    return regex.allMatches(xml).map((m) => m.group(1) ?? '').toList();
  }

  static String? _extractAtomLink(
    String block,
    Uri? baseUri, {
    required String rel,
  }) {
    String? fallback;
    final regex = RegExp(r'<link\b([^>]*)/?>', caseSensitive: false);
    for (final m in regex.allMatches(block)) {
      final attrs = parseXmlAttributes(m.group(1) ?? '');
      final href = (attrs['href'] ?? '').trim();
      if (href.isEmpty) continue;
      final linkRel = (attrs['rel'] ?? 'alternate').toLowerCase().trim();
      if (linkRel == rel) {
        return _resolveUrl(href, baseUri);
      }
      fallback ??= _resolveUrl(href, baseUri);
    }
    return fallback;
  }

  static RssEnclosure? _extractAtomEnclosure(String block, Uri? baseUri) {
    final regex = RegExp(r'<link\b([^>]*)/?>', caseSensitive: false);
    for (final m in regex.allMatches(block)) {
      final attrs = parseXmlAttributes(m.group(1) ?? '');
      if ((attrs['rel'] ?? '').toLowerCase().trim() != 'enclosure') continue;
      final href = _resolveUrl((attrs['href'] ?? '').trim(), baseUri);
      if (href == null) continue;
      return RssEnclosure(
        url: href,
        mimeType: attrs['type']?.trim(),
        lengthBytes: int.tryParse(attrs['length'] ?? ''),
      );
    }
    return null;
  }

  static RssEnclosure? _extractXmlEnclosure(String block, Uri? baseUri) {
    final encRegex = RegExp(
      r'<(?:enclosure|media:content)\b([^>]*)/?>',
      caseSensitive: false,
    );
    for (final m in encRegex.allMatches(block)) {
      final attrs = parseXmlAttributes(m.group(1) ?? '');
      final rawUrl = (attrs['url'] ?? '').trim();
      final resolved = _resolveUrl(rawUrl, baseUri);
      if (resolved == null) continue;
      final type = attrs['type']?.trim();
      final length =
          int.tryParse(attrs['length'] ?? attrs['filesize'] ?? '');
      return RssEnclosure(url: resolved, mimeType: type, lengthBytes: length);
    }
    return null;
  }

  static List<String> _extractAtomCategories(String block) {
    final categories = <String>[];
    final regex = RegExp(r'<category\b([^>]*)/?>', caseSensitive: false);
    for (final m in regex.allMatches(block)) {
      final attrs = parseXmlAttributes(m.group(1) ?? '');
      final label = (attrs['label'] ?? attrs['term'] ?? '').trim();
      if (label.isNotEmpty) categories.add(label);
    }
    return categories;
  }

  static String _unwrapCdata(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('<![CDATA[') && trimmed.endsWith(']]>')) {
      return trimmed.substring(9, trimmed.length - 3).trim();
    }
    return decodeHtmlEntities(trimmed);
  }

  static String _cleanText(String raw) {
    final unwrapped = _unwrapCdata(raw);
    return unwrapped.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _stripBom(String input) {
    if (input.isNotEmpty && input.codeUnitAt(0) == 0xFEFF) {
      return input.substring(1);
    }
    return input;
  }

  static String? _resolveUrl(String raw, Uri? baseUri) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null) return null;
    if (parsed.hasScheme) return parsed.toString();
    if (baseUri != null) {
      return baseUri.resolveUri(parsed).toString();
    }
    return trimmed;
  }

  static const Map<String, int> _monthMap = <String, int>{
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };

  static const Map<String, int> _tzOffsets = <String, int>{
    'UTC': 0,
    'GMT': 0,
    'Z': 0,
    'EST': -300,
    'EDT': -240,
    'CST': -360,
    'CDT': -300,
    'MST': -420,
    'MDT': -360,
    'PST': -480,
    'PDT': -420,
    'CET': 60,
    'CEST': 120,
    'TRT': 180,
  };

  static const Map<String, String> _namedEntities = <String, String>{
    'amp': '&',
    'lt': '<',
    'gt': '>',
    'quot': '"',
    'apos': "'",
    'nbsp': ' ',
    'mdash': '—',
    'ndash': '–',
    'hellip': '…',
    'lsquo': '‘',
    'rsquo': '’',
    'ldquo': '“',
    'rdquo': '”',
    'copy': '©',
    'reg': '®',
    'trade': '™',
    'bull': '•',
  };
}
