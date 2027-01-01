import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';

import '../bridge/generated/api/syndication_api.dart' as syndication_bridge;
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

/// Multi-format parser facade for RSS 2.0, RSS 1.0 (RDF), Atom 1.0, and
/// JSON Feed 1.1, plus HTML `<link rel="alternate">` feed discovery.
/// XML/JSON/date parsing runs in the Rust core.
class RssParser {
  const RssParser._();

  static ParsedFeed parse({
    required String raw,
    required String feedId,
    String? feedUrl,
    DateTime? now,
  }) {
    try {
      final data = syndication_bridge.rssParse(
        raw: raw,
        feedId: feedId,
        feedUrl: feedUrl,
        nowMs: (now ?? DateTime.now().toUtc()).millisecondsSinceEpoch,
      );
      return ParsedFeed(
        format: data.format,
        title: data.title,
        siteUrl: data.siteUrl,
        description: data.description,
        items: data.items.map(_mapItem).toList(growable: false),
      );
    } on AnyhowException catch (error) {
      throw FormatException(error.message);
    }
  }

  static RssItem _mapItem(syndication_bridge.RssItemData data) {
    final enclosure = data.enclosure;
    return RssItem(
      id: data.id,
      feedId: data.feedId,
      title: data.title,
      guid: data.guid,
      url: data.url,
      author: data.author,
      publishedAt: data.publishedAtMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              data.publishedAtMs!.toInt(),
              isUtc: true,
            ),
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(
        data.fetchedAtMs.toInt(),
        isUtc: true,
      ),
      summary: data.summary,
      contentHtml: data.contentHtml,
      contentMarkdown: data.contentMarkdown,
      enclosure: enclosure == null
          ? null
          : RssEnclosure(
              url: enclosure.url,
              mimeType: enclosure.mimeType,
              lengthBytes: enclosure.lengthBytes?.toInt(),
            ),
      categories: List<String>.unmodifiable(data.categories),
    );
  }

  static List<DiscoveredFeedLink> discoverFeedsFromHtml({
    required String html,
    required String pageUrl,
  }) {
    final links = syndication_bridge.rssDiscoverFeedsFromHtml(
      html: html,
      pageUrl: pageUrl,
    );
    return links
        .map(
          (link) => DiscoveredFeedLink(
            url: link.url,
            mimeType: link.mimeType,
            title: link.title,
          ),
        )
        .toList(growable: false);
  }

  static DateTime? parseFeedDate(String? raw) {
    if (raw == null) return null;
    final ms = syndication_bridge.rssParseFeedDate(raw: raw);
    return ms == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(ms.toInt(), isUtc: true);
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
