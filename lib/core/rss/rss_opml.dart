import 'rss_models.dart';
import 'rss_parser.dart';

/// OPML 2.0 import and export for vendor-lock-in-free RSS subscription
/// portability across Graphink and external readers.
class RssOpml {
  const RssOpml._();

  /// Parses an OPML 2.0 document into a list of [RssFeed] subscriptions,
  /// preserving folder hierarchy from nested `<outline>` containers.
  static List<RssFeed> parse(String opmlXml) {
    final feeds = <RssFeed>[];
    final seenUrls = <String>{};
    final folderStack = <String>[];

    final tokenRegex = RegExp(
      r'<(/)?outline\b([^>]*?)(/)?>',
      caseSensitive: false,
    );

    for (final match in tokenRegex.allMatches(opmlXml)) {
      final isClosing = match.group(1) == '/';
      final rawAttrs = match.group(2) ?? '';
      final isSelfClosing = match.group(3) == '/';

      if (isClosing) {
        if (folderStack.isNotEmpty) {
          folderStack.removeLast();
        }
        continue;
      }

      final attrs = RssParser.parseXmlAttributes(rawAttrs);
      final xmlUrl = (attrs['xmlurl'] ?? '').trim();
      final title = (attrs['title'] ?? attrs['text'] ?? '').trim();
      final htmlUrl = (attrs['htmlurl'] ?? '').trim();

      if (xmlUrl.isNotEmpty) {
        final canonical = RssFingerprint.canonicalizeUrl(xmlUrl) ?? xmlUrl;
        if (seenUrls.add(canonical)) {
          feeds.add(
            RssFeed(
              id: RssFingerprint.feedId(xmlUrl),
              title: title.isNotEmpty ? title : xmlUrl,
              url: xmlUrl,
              siteUrl: htmlUrl.isEmpty ? null : htmlUrl,
              folder: folderStack.join('/'),
            ),
          );
        }
        if (!isSelfClosing) {
          // Non-self-closing feed outline; push empty marker so its closing tag
          // doesn't pop the enclosing folder.
          folderStack.add('');
        }
      } else if (!isSelfClosing) {
        folderStack.add(title);
      }
    }

    return feeds;
  }

  /// Exports [feeds] as a valid OPML 2.0 XML document grouped by folder.
  static String export(
    List<RssFeed> feeds, {
    String title = 'Graphink RSS Subscriptions',
  }) {
    final rootFeeds = <RssFeed>[];
    final byFolder = <String, List<RssFeed>>{};

    for (final feed in feeds) {
      final folder = feed.folder.trim();
      if (folder.isEmpty) {
        rootFeeds.add(feed);
      } else {
        byFolder.putIfAbsent(folder, () => <RssFeed>[]).add(feed);
      }
    }

    final buffer = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<opml version="2.0">')
      ..writeln('  <head>')
      ..writeln('    <title>${_escapeXml(title)}</title>')
      ..writeln('  </head>')
      ..writeln('  <body>');

    for (final feed in rootFeeds) {
      buffer.writeln('    ${_feedOutline(feed)}');
    }

    final sortedFolders = byFolder.keys.toList()..sort();
    for (final folder in sortedFolders) {
      final escapedFolder = _escapeXml(folder);
      buffer.writeln(
        '    <outline text="$escapedFolder" title="$escapedFolder">',
      );
      for (final feed in byFolder[folder]!) {
        buffer.writeln('      ${_feedOutline(feed)}');
      }
      buffer.writeln('    </outline>');
    }

    buffer
      ..writeln('  </body>')
      ..writeln('</opml>');
    return buffer.toString();
  }

  static String _feedOutline(RssFeed feed) {
    final title = _escapeXml(feed.title);
    final xmlUrl = _escapeXml(feed.url);
    final htmlAttr = feed.siteUrl != null && feed.siteUrl!.isNotEmpty
        ? ' htmlUrl="${_escapeXml(feed.siteUrl!)}"'
        : '';
    return '<outline type="rss" text="$title" title="$title" '
        'xmlUrl="$xmlUrl"$htmlAttr/>';
  }

  static String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}
