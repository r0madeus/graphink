import 'rss_parser.dart';

/// Pure-Dart Readability-style main article extractor and HTML-to-Markdown
/// converter for full-text RSS reading and clean vault archiving.
class RssReadability {
  const RssReadability._();

  /// Extracts the primary readable HTML fragment from a full web page by
  /// stripping navigation, scripts, styles, footers, and sidebars, then
  /// preferring `<article>` / `<main>` or the highest-text-density block.
  static String extractMainContentHtml(String fullPageHtml) {
    if (fullPageHtml.trim().isEmpty) return '';

    var cleaned = _stripBoilerplate(fullPageHtml);

    // 1. Prefer <article> with highest readable text length.
    final bestArticle = _pickBestTagBlock(cleaned, 'article');
    if (bestArticle != null && _plainTextLength(bestArticle) >= 120) {
      return bestArticle.trim();
    }

    // 2. Fallback to <main>.
    final bestMain = _pickBestTagBlock(cleaned, 'main');
    if (bestMain != null && _plainTextLength(bestMain) >= 120) {
      return bestMain.trim();
    }

    // 3. Fallback to <body> if present.
    final bodyMatch = RegExp(
      r'<body\b[^>]*>([\s\S]*?)</body>',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (bodyMatch != null) {
      cleaned = bodyMatch.group(1) ?? cleaned;
    }

    // 4. Score top-level content containers (<section>, <div>) by paragraph text.
    final candidates = <String>[];
    for (final tag in const <String>['section', 'div']) {
      final regex = RegExp(
        '<$tag\\b([^>]*)>([\\s\\S]*?)</$tag>',
        caseSensitive: false,
      );
      for (final m in regex.allMatches(cleaned)) {
        final attrs = (m.group(1) ?? '').toLowerCase();
        if (_isNegativeClassOrId(attrs)) continue;
        final inner = m.group(2) ?? '';
        if (_plainTextLength(inner) >= 160 &&
            RegExp(r'<p\b', caseSensitive: false).hasMatch(inner)) {
          candidates.add(inner);
        }
      }
    }

    if (candidates.isNotEmpty) {
      candidates.sort((a, b) => _scoreCandidate(b).compareTo(_scoreCandidate(a)));
      return candidates.first.trim();
    }

    return cleaned.trim();
  }

  /// Converts an HTML fragment (from an RSS feed or [extractMainContentHtml])
  /// into clean, Obsidian/Graphink-compatible Markdown.
  static String htmlToMarkdown(String html, {String? baseUrl}) {
    if (html.trim().isEmpty) return '';
    final baseUri = baseUrl != null ? Uri.tryParse(baseUrl.trim()) : null;

    var text = _stripNonContentTags(html);

    // 1. Protect fenced code blocks (<pre><code>...</code></pre> or <pre>...</pre>).
    final codeBlocks = <String>[];
    text = text.replaceAllMapped(
      RegExp(
        r'<pre\b[^>]*>\s*(?:<code\b([^>]*)>)?([\s\S]*?)(?:</code>)?\s*</pre>',
        caseSensitive: false,
      ),
      (m) {
        final codeAttrs = RssParser.parseXmlAttributes(m.group(1) ?? '');
        final lang = _extractCodeLanguage(codeAttrs['class'] ?? '');
        final rawCode = RssParser.decodeHtmlEntities(
          _stripTags(m.group(2) ?? ''),
        ).trimRight();
        final idx = codeBlocks.length;
        codeBlocks.add('\n\n```$lang\n$rawCode\n```\n\n');
        return '\n\n@@GRAPHINK_CODE_BLOCK_$idx@@\n\n';
      },
    );

    // 2. Convert simple HTML tables to Markdown tables.
    text = text.replaceAllMapped(
      RegExp(r'<table\b[^>]*>([\s\S]*?)</table>', caseSensitive: false),
      (m) => '\n\n${_convertTable(m.group(1) ?? '', baseUri)}\n\n',
    );

    // 3. Blockquotes.
    text = text.replaceAllMapped(
      RegExp(
        r'<blockquote\b[^>]*>([\s\S]*?)</blockquote>',
        caseSensitive: false,
      ),
      (m) {
        final inner = htmlToMarkdown(m.group(1) ?? '', baseUrl: baseUrl).trim();
        if (inner.isEmpty) return '';
        final quoted = inner
            .split('\n')
            .map((line) => line.trim().isEmpty ? '>' : '> $line')
            .join('\n');
        return '\n\n$quoted\n\n';
      },
    );

    // 4. Headings h1..h6.
    for (var level = 1; level <= 6; level++) {
      text = text.replaceAllMapped(
        RegExp(
          '<h$level\\b[^>]*>([\\s\\S]*?)</h$level>',
          caseSensitive: false,
        ),
        (m) {
          final inner = _inlineToMarkdown(m.group(1) ?? '', baseUri).trim();
          if (inner.isEmpty) return '';
          return '\n\n${'#' * level} $inner\n\n';
        },
      );
    }

    // 5. Ordered and unordered lists.
    text = text.replaceAllMapped(
      RegExp(r'<ol\b[^>]*>([\s\S]*?)</ol>', caseSensitive: false),
      (m) => '\n\n${_convertList(m.group(1) ?? '', ordered: true, baseUri: baseUri)}\n\n',
    );
    text = text.replaceAllMapped(
      RegExp(r'<ul\b[^>]*>([\s\S]*?)</ul>', caseSensitive: false),
      (m) => '\n\n${_convertList(m.group(1) ?? '', ordered: false, baseUri: baseUri)}\n\n',
    );

    // 6. Horizontal rules & line breaks.
    text = text.replaceAll(
      RegExp(r'<hr\b[^>]*/?>', caseSensitive: false),
      '\n\n---\n\n',
    );
    text = text.replaceAll(
      RegExp(r'<br\b[^>]*/?>', caseSensitive: false),
      '\n',
    );

    // 7. Paragraphs & figures.
    text = text.replaceAllMapped(
      RegExp(r'<p\b[^>]*>([\s\S]*?)</p>', caseSensitive: false),
      (m) {
        final inner = _inlineToMarkdown(m.group(1) ?? '', baseUri).trim();
        return inner.isEmpty ? '' : '\n\n$inner\n\n';
      },
    );

    // 8. Remaining inline elements & block wrappers.
    text = _inlineToMarkdown(text, baseUri);
    text = text.replaceAll(
      RegExp(r'</?(?:div|section|article|main|figure|figcaption|span|header|footer)\b[^>]*>', caseSensitive: false),
      '\n',
    );
    text = _stripTags(text);
    text = RssParser.decodeHtmlEntities(text);

    // 9. Restore protected code blocks.
    for (var i = 0; i < codeBlocks.length; i++) {
      text = text.replaceAll('@@GRAPHINK_CODE_BLOCK_$i@@', codeBlocks[i]);
    }

    // 10. Clean whitespace.
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((line) => line.trimRight())
        .toList();
    var normalized = lines.join('\n');
    normalized = normalized.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    return normalized;
  }

  /// Convenience helper: extracts main content from a full HTML page and
  /// converts it directly to clean Markdown.
  static String extractMarkdownFromPage(String fullPageHtml, {String? baseUrl}) {
    final mainHtml = extractMainContentHtml(fullPageHtml);
    return htmlToMarkdown(mainHtml, baseUrl: baseUrl);
  }

  static String _inlineToMarkdown(String fragment, Uri? baseUri) {
    var s = fragment;

    // Images: <img src="..." alt="...">
    s = s.replaceAllMapped(
      RegExp(r'<img\b([^>]*)/?>', caseSensitive: false),
      (m) {
        final attrs = RssParser.parseXmlAttributes(m.group(1) ?? '');
        final src = (attrs['src'] ?? attrs['data-src'] ?? '').trim();
        if (src.isEmpty || src.startsWith('data:')) return '';
        final resolved = _resolveUrl(src, baseUri);
        final alt = (attrs['alt'] ?? '').replaceAll('\n', ' ').trim();
        return '![$alt]($resolved)';
      },
    );

    // Links: <a href="...">label</a>
    s = s.replaceAllMapped(
      RegExp(r'<a\b([^>]*)>([\s\S]*?)</a>', caseSensitive: false),
      (m) {
        final attrs = RssParser.parseXmlAttributes(m.group(1) ?? '');
        final href = (attrs['href'] ?? '').trim();
        final label = _inlineToMarkdown(m.group(2) ?? '', baseUri)
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        if (href.isEmpty || href.startsWith('javascript:')) return label;
        final resolved = _resolveUrl(href, baseUri);
        if (label.isEmpty) return resolved;
        return '[$label]($resolved)';
      },
    );

    // Inline code.
    s = s.replaceAllMapped(
      RegExp(r'<code\b[^>]*>([\s\S]*?)</code>', caseSensitive: false),
      (m) {
        final inner = RssParser.decodeHtmlEntities(_stripTags(m.group(1) ?? ''))
            .trim();
        return inner.isEmpty ? '' : '`$inner`';
      },
    );

    // Bold & Italic.
    s = s.replaceAllMapped(
      RegExp(r'<(?:strong|b)\b[^>]*>([\s\S]*?)</(?:strong|b)>', caseSensitive: false),
      (m) {
        final inner = _stripTags(m.group(1) ?? '').trim();
        return inner.isEmpty ? '' : '**$inner**';
      },
    );
    s = s.replaceAllMapped(
      RegExp(r'<(?:em|i)\b[^>]*>([\s\S]*?)</(?:em|i)>', caseSensitive: false),
      (m) {
        final inner = _stripTags(m.group(1) ?? '').trim();
        return inner.isEmpty ? '' : '*$inner*';
      },
    );
    s = s.replaceAllMapped(
      RegExp(r'<(?:del|s|strike)\b[^>]*>([\s\S]*?)</(?:del|s|strike)>', caseSensitive: false),
      (m) {
        final inner = _stripTags(m.group(1) ?? '').trim();
        return inner.isEmpty ? '' : '~~$inner~~';
      },
    );

    return s;
  }

  static String _convertList(
    String innerHtml, {
    required bool ordered,
    Uri? baseUri,
  }) {
    final items = RegExp(
      r'<li\b[^>]*>([\s\S]*?)</li>',
      caseSensitive: false,
    ).allMatches(innerHtml);
    final lines = <String>[];
    var idx = 1;
    for (final m in items) {
      final text = RssParser.decodeHtmlEntities(
        _stripTags(_inlineToMarkdown(m.group(1) ?? '', baseUri)),
      ).replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isEmpty) continue;
      lines.add(ordered ? '${idx++}. $text' : '- $text');
    }
    return lines.join('\n');
  }

  static String _convertTable(String tableHtml, Uri? baseUri) {
    final rows = RegExp(
      r'<tr\b[^>]*>([\s\S]*?)</tr>',
      caseSensitive: false,
    ).allMatches(tableHtml).toList();
    if (rows.isEmpty) return '';

    final parsedRows = <List<String>>[];
    for (final row in rows) {
      final cells = RegExp(
        r'<t[hd]\b[^>]*>([\s\S]*?)</t[hd]>',
        caseSensitive: false,
      ).allMatches(row.group(1) ?? '').map((c) {
        return RssParser.decodeHtmlEntities(
          _stripTags(_inlineToMarkdown(c.group(1) ?? '', baseUri)),
        ).replaceAll(RegExp(r'\s+'), ' ').replaceAll('|', r'\|').trim();
      }).toList();
      if (cells.isNotEmpty) parsedRows.add(cells);
    }
    if (parsedRows.isEmpty) return '';

    final colCount = parsedRows
        .map((r) => r.length)
        .reduce((a, b) => a > b ? a : b);
    final buffer = StringBuffer();
    for (var i = 0; i < parsedRows.length; i++) {
      final padded = List<String>.generate(
        colCount,
        (c) => c < parsedRows[i].length ? parsedRows[i][c] : '',
      );
      buffer.writeln('| ${padded.join(' | ')} |');
      if (i == 0) {
        buffer.writeln('| ${List<String>.filled(colCount, '---').join(' | ')} |');
      }
    }
    return buffer.toString().trim();
  }

  static String _stripBoilerplate(String html) {
    var s = _stripNonContentTags(html);
    for (final tag in const <String>['nav', 'header', 'footer', 'aside', 'form']) {
      s = s.replaceAll(
        RegExp('<$tag\\b[\\s\\S]*?</$tag>', caseSensitive: false),
        '',
      );
    }
    return s;
  }

  static String _stripNonContentTags(String html) {
    var s = html.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
    for (final tag in const <String>[
      'script',
      'style',
      'noscript',
      'svg',
      'iframe',
      'head',
    ]) {
      s = s.replaceAll(
        RegExp('<$tag\\b[\\s\\S]*?</$tag>', caseSensitive: false),
        '',
      );
    }
    return s;
  }

  static String? _pickBestTagBlock(String html, String tag) {
    final matches = RegExp(
      '<$tag\\b[^>]*>([\\s\\S]*?)</$tag>',
      caseSensitive: false,
    ).allMatches(html);
    String? best;
    var bestLen = 0;
    for (final m in matches) {
      final inner = m.group(1) ?? '';
      final len = _plainTextLength(inner);
      if (len > bestLen) {
        bestLen = len;
        best = inner;
      }
    }
    return best;
  }

  static int _scoreCandidate(String html) {
    final textLen = _plainTextLength(html);
    final pCount = RegExp(r'<p\b', caseSensitive: false).allMatches(html).length;
    final linkLen = RegExp(
      r'<a\b[^>]*>([\s\S]*?)</a>',
      caseSensitive: false,
    ).allMatches(html).fold<int>(0, (acc, m) => acc + _plainTextLength(m.group(1) ?? ''));
    final linkDensityPenalty = textLen > 0 && linkLen > textLen * 0.5 ? 500 : 0;
    return textLen + pCount * 40 - linkDensityPenalty;
  }

  static bool _isNegativeClassOrId(String attrs) {
    return RegExp(
      r'\b(sidebar|comment|footer|header|nav|menu|breadcrumb|related|share|social|cookie|banner|advert|promo)\b',
      caseSensitive: false,
    ).hasMatch(attrs);
  }

  static int _plainTextLength(String html) {
    return _stripTags(html).replaceAll(RegExp(r'\s+'), ' ').trim().length;
  }

  static String _stripTags(String input) {
    return input.replaceAll(RegExp(r'<[^>]+>'), '');
  }

  static String _extractCodeLanguage(String classAttr) {
    final match = RegExp(r'(?:language-|lang-)([a-zA-Z0-9_+-]+)')
        .firstMatch(classAttr);
    return match?.group(1) ?? '';
  }

  static String _resolveUrl(String raw, Uri? baseUri) {
    final parsed = Uri.tryParse(raw);
    if (parsed == null) return raw;
    if (parsed.hasScheme) return parsed.toString();
    if (baseUri != null) return baseUri.resolveUri(parsed).toString();
    return raw;
  }
}
