import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'models.dart';

/// Obsidian-compatible Markdown parser for Graphink.
///
/// Supports:
/// - YAML frontmatter (`title`, `aliases`/`alias`, `tags`/`tag`, `relations`/`iliskiler`)
/// - Inline Dataview-compatible typed links: `exception:: [[Concept]]`
/// - Standard Obsidian wikilinks: `[[Target]]`, `[[Target|Alias]]`, `[[Target#Heading]]`
/// - Ignores fenced code blocks, inline code spans, and media embeds (`![[...]]`)
class MarkdownNoteParser {
  const MarkdownNoteParser();

  static final RegExp _frontmatterPattern = RegExp(
    r'^---\r?\n([\s\S]*?)\r?\n(?:---|\.\.\.)(?:\r?\n|$)',
  );

  static final RegExp _fencedCodePattern = RegExp(
    r'^(?:```|~~~).*?$(?:[\s\S]*?^(?:```|~~~)\s*$)?',
    multiLine: true,
  );

  static final RegExp _inlineCodePattern = RegExp(r'`[^`\r\n]+`');

  /// Matches a line-level Dataview-style field such as:
  /// `exception:: [[Statute of Limitations]]`
  /// `- istisna:: [[A]], [[B|Display]]`
  static final RegExp _lineTypedFieldPattern = RegExp(
    r'^[ \t]*(?:[-*+][ \t]+)?([\p{L}\p{N}_-]+)[ \t]*::[ \t]*(.+)$',
    multiLine: true,
    unicode: true,
  );

  /// Matches bracketed inline Dataview fields such as:
  /// `[basis:: [[Constitution]]]` or `(dayanak:: [[Anayasa]])`
  static final RegExp _bracketTypedFieldPattern = RegExp(
    r'[\[\(]([\p{L}\p{N}_-]+)[ \t]*::[ \t]*(\[\[[^\r\n\]]+\]\])[\]\)]',
    unicode: true,
  );

  /// Matches standard wikilinks while excluding embeds (`![[...]]`).
  static final RegExp _wikilinkPattern = RegExp(
    r'(?<!!)\[\[([^\r\n\]]+)\]\]',
  );

  /// Matches standard Markdown links (`[Label](path/to/Note.md)`) while
  /// excluding image embeds (`![alt](img.png)`).
  static final RegExp _markdownLinkPattern = RegExp(
    r'(?<!!)\[([^\]\r\n]+)\]\(([^)\r\n]+)\)',
  );

  /// Matches inline hashtags (excluding headings and numeric fragments).
  static final RegExp _inlineTagPattern = RegExp(
    r'(?:^|[\s(])#([\p{L}][\p{L}\p{N}_/-]*)',
    unicode: true,
  );

  static const Set<String> _reservedFrontmatterKeys = <String>{
    'title',
    'aliases',
    'alias',
    'tags',
    'tag',
    'relations',
    'iliskiler',
    'created',
    'updated',
    'date',
    'modified',
    'cssclasses',
    'cssclass',
    'publish',
    'draft',
    'visibility',
    'type',
    'status',
    'id',
    'description',
    'summary',
    'ozet',
    'özet',
    'author',
    'url',
  };

  /// Splits [rawContent] into its raw YAML frontmatter header (including
  /// delimiters and trailing newline, or empty string if absent) and the clean
  /// Markdown body.
  static (String frontmatterBlock, String body) splitFrontmatter(
    String rawContent,
  ) {
    final cleaned = _stripBom(rawContent);
    final match = _frontmatterPattern.firstMatch(cleaned);
    if (match == null) return ('', cleaned);
    return (cleaned.substring(0, match.end), cleaned.substring(match.end));
  }

  /// Normalizes a note title, alias, or link target for lookup.
  static String normalizeKey(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    // Normalize dotted Turkish capital I cleanly before lowercasing.
    final normalized = trimmed
        .replaceAll('İ', 'i')
        .replaceAll('\u0130', 'i')
        .toLowerCase();
    return normalized.replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Parses a single Markdown file into a [NoteDocument].
  NoteDocument parse({
    required String rawContent,
    required String relativePath,
    required String absolutePath,
    required DateTime modifiedAt,
  }) {
    final cleaned = _stripBom(rawContent);
    final posixRelative = relativePath.replaceAll('\\', '/');
    final fileStem = p.basenameWithoutExtension(posixRelative);

    var body = cleaned;
    var frontmatter = const <String, Object?>{};

    final fmMatch = _frontmatterPattern.firstMatch(cleaned);
    if (fmMatch != null) {
      body = cleaned.substring(fmMatch.end);
      frontmatter = _parseYamlMap(fmMatch.group(1) ?? '');
    }

    final title = _extractTitle(frontmatter) ?? fileStem;
    final aliases = _extractStringList(
      frontmatter['aliases'] ?? frontmatter['alias'],
    );
    final tagSet = <String>{
      ..._extractStringList(frontmatter['tags'] ?? frontmatter['tag'])
          .map(_normalizeTag)
          .where((t) => t.isNotEmpty),
    };

    final relations = <RawRelation>[];

    // 1a. Legacy/nested frontmatter typed relations (`relations:` or `iliskiler:`).
    _extractFrontmatterRelations(frontmatter['relations'], relations);
    _extractFrontmatterRelations(frontmatter['iliskiler'], relations);

    // 1b. Obsidian-native top-level Properties containing `[[wikilinks]]`,
    //     e.g. `basis: ["[[Constitution]]"]` or `exception: "[[Statute]]"`.
    _extractTopLevelPropertyRelations(frontmatter, relations);

    // 2. Mask code blocks and inline code so code samples never emit edges.
    final maskedBody = _maskCode(body);

    // Track character spans already consumed by inline typed fields.
    final consumedSpans = <(int, int)>[];

    // 3. Bracketed inline typed fields: `[type:: [[Target]]]`
    for (final match in _bracketTypedFieldPattern.allMatches(maskedBody)) {
      final type = match.group(1)?.trim();
      final linkChunk = match.group(2);
      if (type == null || type.isEmpty || linkChunk == null) continue;
      final parsed = _parseWikilinkInner(
        linkChunk.substring(2, linkChunk.length - 2),
        type: type,
        origin: RelationOrigin.inlineTyped,
      );
      if (parsed != null) {
        relations.add(parsed);
        consumedSpans.add((match.start, match.end));
      }
    }

    // 4. Line-level Dataview typed fields: `type:: [[A]], [[B]] — condition`
    for (final match in _lineTypedFieldPattern.allMatches(maskedBody)) {
      final type = match.group(1)?.trim();
      final valueSlice = match.group(2) ?? '';
      final valueStart = match.end - valueSlice.length;
      if (type == null || type.isEmpty || valueSlice.isEmpty) continue;

      final linkMatches = _wikilinkPattern.allMatches(valueSlice).toList();
      if (linkMatches.isEmpty) continue;

      final trailingNote = _extractTrailingNote(
        valueSlice.substring(linkMatches.last.end),
      );

      for (final linkMatch in linkMatches) {
        final absStart = valueStart + linkMatch.start;
        final absEnd = valueStart + linkMatch.end;
        if (_isWithinConsumed(absStart, absEnd, consumedSpans)) continue;

        final parsed = _parseWikilinkInner(
          linkMatch.group(1) ?? '',
          type: type,
          note: trailingNote,
          origin: RelationOrigin.inlineTyped,
        );
        if (parsed != null) {
          relations.add(parsed);
          consumedSpans.add((absStart, absEnd));
        }
      }
    }

    // 5a. Remaining plain Obsidian wikilinks: `[[Target]]`, `[[Target|Alias]]`, `[[Target#Heading]]`
    for (final linkMatch in _wikilinkPattern.allMatches(maskedBody)) {
      if (_isWithinConsumed(linkMatch.start, linkMatch.end, consumedSpans)) {
        continue;
      }
      final parsed = _parseWikilinkInner(
        linkMatch.group(1) ?? '',
        type: null,
        origin: RelationOrigin.wikilink,
      );
      if (parsed != null) {
        relations.add(parsed);
        consumedSpans.add((linkMatch.start, linkMatch.end));
      }
    }

    // 5b. Standard Markdown relative `.md` links: `[Label](path/to/Note.md#Heading)`
    final noteDir = p.posix.dirname(posixRelative);
    for (final mdMatch in _markdownLinkPattern.allMatches(maskedBody)) {
      if (_isWithinConsumed(mdMatch.start, mdMatch.end, consumedSpans)) {
        continue;
      }
      final parsed = _parseMarkdownLink(
        label: mdMatch.group(1) ?? '',
        rawHref: mdMatch.group(2) ?? '',
        noteDir: noteDir,
      );
      if (parsed != null) {
        relations.add(parsed);
      }
    }

    // 6. Inline tags from masked body.
    for (final tagMatch in _inlineTagPattern.allMatches(maskedBody)) {
      final tag = _normalizeTag(tagMatch.group(1) ?? '');
      if (tag.isNotEmpty) {
        tagSet.add(tag);
      }
    }

    final canonicalId = normalizeKey(posixRelative.endsWith('.md')
        ? posixRelative.substring(0, posixRelative.length - 3)
        : posixRelative);

    final summary = _extractSummary(frontmatter, body);

    return NoteDocument(
      id: canonicalId,
      title: title,
      relativePath: posixRelative,
      absolutePath: absolutePath,
      rawContent: cleaned,
      body: body,
      modifiedAt: modifiedAt,
      aliases: aliases,
      tags: tagSet.toList(growable: false)..sort(),
      relations: relations,
      frontmatter: frontmatter,
      summary: summary,
    );
  }

  /// Extracts a concise 1–2 line summary for Semantic Zoom concept cards:
  /// prefers frontmatter `summary`/`ozet`/`özet`, otherwise takes the first
  /// non-heading prose paragraph stripped of Markdown formatting.
  static String _extractSummary(
    Map<String, Object?> frontmatter,
    String body,
  ) {
    for (final key in const <String>['summary', 'ozet', 'özet']) {
      final raw = frontmatter[key];
      if (raw is String && raw.trim().isNotEmpty) {
        return _cleanSummaryLine(raw);
      }
    }

    var inFence = false;
    final paragraphLines = <String>[];
    for (final rawLine in body.split(RegExp(r'\r?\n'))) {
      final trimmed = rawLine.trim();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inFence = !inFence;
        continue;
      }
      if (inFence) continue;
      if (trimmed.isEmpty) {
        if (paragraphLines.isNotEmpty) break;
        continue;
      }
      // Skip headings, horizontal rules, embeds, and Dataview typed lines.
      if (trimmed.startsWith('#') ||
          trimmed == '---' ||
          trimmed == '***' ||
          trimmed.startsWith('![[') ||
          trimmed.startsWith('![')) {
        if (paragraphLines.isNotEmpty) break;
        continue;
      }
      if (_lineTypedFieldPattern.hasMatch(trimmed)) {
        if (paragraphLines.isNotEmpty) break;
        continue;
      }
      paragraphLines.add(trimmed);
      if (paragraphLines.length >= 2) break;
    }

    if (paragraphLines.isEmpty) return '';
    return _cleanSummaryLine(paragraphLines.join(' '));
  }

  static String _cleanSummaryLine(String raw) {
    var s = raw
        // Strip blockquote/bullet prefixes
        .replaceAll(RegExp(r'^(?:>+\s*|[-*+]\s+)'), '')
        // Replace `[[Target|Alias]]` -> `Alias`, `[[Target]]` -> `Target`
        .replaceAllMapped(
          RegExp(r'\[\[([^|\]]+)\|([^\]]+)\]\]'),
          (m) => m.group(2) ?? '',
        )
        .replaceAllMapped(
          RegExp(r'\[\[([^#\]]+)(?:#[^\]]+)?\]\]'),
          (m) => m.group(1) ?? '',
        )
        // Replace `[Label](url)` -> `Label`
        .replaceAllMapped(
          RegExp(r'\[([^\]]+)\]\([^)]+\)'),
          (m) => m.group(1) ?? '',
        )
        // Strip emphasis/code markers
        .replaceAll(RegExp(r'[*_`~]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (s.length > 160) {
      s = '${s.substring(0, 157).trimRight()}…';
    }
    return s;
  }

  static String _stripBom(String input) {
    if (input.isNotEmpty && input.codeUnitAt(0) == 0xFEFF) {
      return input.substring(1);
    }
    return input;
  }

  static Map<String, Object?> _parseYamlMap(String yamlSource) {
    try {
      final loaded = loadYaml(yamlSource);
      if (loaded is YamlMap) {
        return _convertYamlMap(loaded);
      }
    } catch (_) {
      // Malformed frontmatter should never prevent opening a user's vault.
    }
    return const <String, Object?>{};
  }

  static Map<String, Object?> _convertYamlMap(YamlMap map) {
    final result = <String, Object?>{};
    for (final entry in map.entries) {
      final key = entry.key?.toString();
      if (key == null) continue;
      result[key] = _convertYamlValue(entry.value);
    }
    return result;
  }

  static Object? _convertYamlValue(Object? value) {
    if (value is YamlMap) return _convertYamlMap(value);
    if (value is YamlList) {
      return value.map(_convertYamlValue).toList(growable: false);
    }
    return value;
  }

  static String? _extractTitle(Map<String, Object?> frontmatter) {
    final raw = frontmatter['title'];
    if (raw is String && raw.trim().isNotEmpty) {
      return raw.trim();
    }
    return null;
  }

  static List<String> _extractStringList(Object? raw) {
    if (raw == null) return const <String>[];
    if (raw is String) {
      final trimmed = raw.trim();
      return trimmed.isEmpty ? const <String>[] : <String>[trimmed];
    }
    if (raw is List) {
      return raw
          .map((item) => item?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList(growable: false);
    }
    return const <String>[];
  }

  static void _extractFrontmatterRelations(
    Object? rawRelations,
    List<RawRelation> output,
  ) {
    if (rawRelations is! Map) return;
    for (final entry in rawRelations.entries) {
      final type = entry.key?.toString().trim();
      if (type == null || type.isEmpty) continue;
      final targets = _extractStringList(entry.value);
      for (final rawTarget in targets) {
        final cleanedTarget = _unwrapWikilink(rawTarget);
        final parsed = _parseWikilinkInner(
          cleanedTarget,
          type: type,
          origin: RelationOrigin.frontmatter,
        );
        if (parsed != null) {
          output.add(parsed);
        }
      }
    }
  }

  /// Extracts typed relations declared as Obsidian-native top-level YAML
  /// Properties whose values contain `[[wikilinks]]`, e.g.:
  /// ```yaml
  /// basis:
  ///   - "[[Constitution]]"
  /// exception: "[[Emergency Decree]]"
  /// ```
  static void _extractTopLevelPropertyRelations(
    Map<String, Object?> frontmatter,
    List<RawRelation> output,
  ) {
    for (final entry in frontmatter.entries) {
      final type = entry.key.trim();
      if (type.isEmpty) continue;
      if (_reservedFrontmatterKeys.contains(type.toLowerCase())) continue;

      final values = _extractStringList(entry.value);
      for (final raw in values) {
        final linkMatches = _wikilinkPattern.allMatches(raw).toList();
        if (linkMatches.isEmpty) continue;

        final trailingNote = _extractTrailingNote(
          raw.substring(linkMatches.last.end),
        );
        for (final linkMatch in linkMatches) {
          final parsed = _parseWikilinkInner(
            linkMatch.group(1) ?? '',
            type: type,
            note: trailingNote,
            origin: RelationOrigin.frontmatter,
          );
          if (parsed != null) {
            output.add(parsed);
          }
        }
      }
    }
  }

  /// Parses a standard relative Markdown link `[Label](path/to/Note.md#Heading)`
  /// into an untyped [RawRelation], ignoring external URLs and non-Markdown assets.
  static RawRelation? _parseMarkdownLink({
    required String label,
    required String rawHref,
    required String noteDir,
  }) {
    var href = rawHref.trim();
    if (href.isEmpty) return null;

    // Unwrap `<path with spaces.md>` syntax.
    if (href.startsWith('<')) {
      final close = href.indexOf('>');
      if (close > 1) {
        href = href.substring(1, close).trim();
      }
    } else {
      // Strip optional Markdown link title: `Note.md "Tooltip"`
      final titleMatch = RegExp(r'''^(\S+)\s+["']''').firstMatch(href);
      if (titleMatch != null) {
        href = titleMatch.group(1)!;
      }
    }

    // Ignore external schemes and pure intra-note anchors.
    final lowerHref = href.toLowerCase();
    if (lowerHref.startsWith('#') ||
        lowerHref.startsWith('http://') ||
        lowerHref.startsWith('https://') ||
        lowerHref.startsWith('mailto:') ||
        lowerHref.startsWith('file://') ||
        lowerHref.startsWith('obsidian://') ||
        lowerHref.startsWith('tel:')) {
      return null;
    }

    String? heading;
    final hashIndex = href.indexOf('#');
    if (hashIndex != -1) {
      final rawHeading = href.substring(hashIndex + 1).trim();
      href = href.substring(0, hashIndex).trim();
      if (rawHeading.isNotEmpty) {
        heading = _safeDecodeUriComponent(rawHeading);
      }
    }

    if (!href.toLowerCase().endsWith('.md')) return null;

    final decodedPath = _safeDecodeUriComponent(href).replaceAll('\\', '/');
    var resolved = decodedPath;
    if (resolved.startsWith('./') || resolved.startsWith('../')) {
      final base = (noteDir.isEmpty || noteDir == '.') ? '' : noteDir;
      resolved = base.isEmpty
          ? p.posix.normalize(resolved)
          : p.posix.normalize(p.posix.join(base, resolved));
    }
    while (resolved.startsWith('/')) {
      resolved = resolved.substring(1);
    }
    if (resolved.toLowerCase().endsWith('.md')) {
      resolved = resolved.substring(0, resolved.length - 3);
    }
    if (resolved.isEmpty || resolved.startsWith('..')) return null;

    final cleanLabel = label.trim();
    return RawRelation(
      target: resolved,
      type: null,
      alias: cleanLabel.isEmpty ? null : cleanLabel,
      heading: heading,
      origin: RelationOrigin.wikilink,
    );
  }

  static String _safeDecodeUriComponent(String value) {
    try {
      return Uri.decodeComponent(value);
    } catch (_) {
      return value;
    }
  }

  static String _unwrapWikilink(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('[[') && trimmed.endsWith(']]')) {
      return trimmed.substring(2, trimmed.length - 2).trim();
    }
    return trimmed;
  }

  static String? _extractTrailingNote(String trailing) {
    final trimmed = trailing.trim();
    if (trimmed.isEmpty) return null;
    final match = RegExp(r'^(?:—|--|;|\|)\s*(.+)$').firstMatch(trimmed);
    if (match == null) return null;
    final note = match.group(1)?.trim();
    return (note == null || note.isEmpty) ? null : note;
  }

  static RawRelation? _parseWikilinkInner(
    String inner, {
    required String? type,
    required RelationOrigin origin,
    String? note,
  }) {
    final trimmed = inner.trim();
    if (trimmed.isEmpty) return null;

    String targetPart = trimmed;
    String? alias;

    final pipeIndex = trimmed.indexOf('|');
    if (pipeIndex != -1) {
      targetPart = trimmed.substring(0, pipeIndex).trim();
      final rawAlias = trimmed.substring(pipeIndex + 1).trim();
      if (rawAlias.isNotEmpty) {
        alias = rawAlias;
      }
    }

    String? heading;
    final hashIndex = targetPart.indexOf('#');
    if (hashIndex != -1) {
      final rawHeading = targetPart.substring(hashIndex + 1).trim();
      targetPart = targetPart.substring(0, hashIndex).trim();
      if (rawHeading.isNotEmpty) {
        heading = rawHeading;
      }
    }

    // Pure intra-note heading links (`[[#Section]]`) do not create graph edges.
    if (targetPart.isEmpty) return null;

    // Strip optional `.md` suffix in explicit paths like `[[folder/Note.md]]`.
    if (targetPart.toLowerCase().endsWith('.md')) {
      targetPart = targetPart.substring(0, targetPart.length - 3);
    }

    return RawRelation(
      target: targetPart,
      type: type,
      alias: alias,
      heading: heading,
      note: note,
      origin: origin,
    );
  }

  static String _maskCode(String source) {
    String maskMatches(String input, RegExp pattern) {
      return input.replaceAllMapped(pattern, (match) {
        final text = match.group(0)!;
        final buffer = StringBuffer();
        for (var i = 0; i < text.length; i++) {
          final code = text.codeUnitAt(i);
          buffer.write(code == 0x0A || code == 0x0D ? text[i] : ' ');
        }
        return buffer.toString();
      });
    }

    final withoutFenced = maskMatches(source, _fencedCodePattern);
    return maskMatches(withoutFenced, _inlineCodePattern);
  }

  static bool _isWithinConsumed(int start, int end, List<(int, int)> spans) {
    for (final (s, e) in spans) {
      if (start >= s && end <= e) return true;
    }
    return false;
  }

  static String _normalizeTag(String raw) {
    var tag = raw.trim();
    while (tag.startsWith('#')) {
      tag = tag.substring(1);
    }
    return tag.trim();
  }
}
