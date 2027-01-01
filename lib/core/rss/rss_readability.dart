import '../bridge/generated/api/syndication_api.dart' as syndication_bridge;

/// Readability-style main article extractor and HTML-to-Markdown converter
/// for full-text RSS reading and clean vault archiving. Parsing and conversion
/// run in the Rust core.
class RssReadability {
  const RssReadability._();

  static String extractMainContentHtml(String fullPageHtml) {
    return syndication_bridge.rssExtractMainContentHtml(html: fullPageHtml);
  }

  static String htmlToMarkdown(String html, {String? baseUrl}) {
    return syndication_bridge.rssHtmlToMarkdown(html: html, baseUrl: baseUrl);
  }

  static String extractMarkdownFromPage(
    String fullPageHtml, {
    String? baseUrl,
  }) {
    return syndication_bridge.rssExtractMarkdownFromPage(
      html: fullPageHtml,
      baseUrl: baseUrl,
    );
  }
}
