import 'dart:convert';

import 'package:path/path.dart' as p;

import '../graph/graph_models.dart';
import 'markdown_parser.dart';

/// Obsidian-safe Markdown editing operations for typed and untyped relations.
///
/// Writes plain typed relations as top-level Obsidian Properties in YAML
/// frontmatter (e.g. `basis:\n  - "[[Constitution]]"`) so Obsidian's native
/// Properties UI and Graph View display them cleanly without cluttering prose.
/// Qualified relations carrying a condition note use Dataview-compatible inline
/// fields (`exception:: [[Target]] — condition`).
class NoteEditorOps {
  const NoteEditorOps._();

  /// Resolves the Obsidian-safe wikilink string for [targetNode], preferring
  /// the file stem over YAML `title:` so Obsidian never sees a broken link.
  static String formatTargetWikilink(GraphNode targetNode) {
    final note = targetNode.note;
    if (note == null) {
      return '[[${targetNode.label.trim()}]]';
    }
    final stem = p.basenameWithoutExtension(note.relativePath).trim();
    if (stem.isEmpty) {
      return '[[${targetNode.label.trim()}]]';
    }
    final label = targetNode.label.trim();
    if (label.isEmpty ||
        MarkdownNoteParser.normalizeKey(stem) ==
            MarkdownNoteParser.normalizeKey(label)) {
      return '[[$stem]]';
    }
    return '[[$stem|$label]]';
  }

  /// Resolves the Obsidian-safe wikilink string from a raw [targetTitle] and
  /// optional resolved [targetNode].
  static String formatWikilinkForTarget({
    required String targetTitle,
    GraphNode? targetNode,
  }) {
    if (targetNode != null) {
      return formatTargetWikilink(targetNode);
    }
    return '[[${targetTitle.trim()}]]';
  }

  /// Adds a typed relation to [rawContent].
  ///
  /// - Without [note]: inserts `"$wikilink"` into top-level YAML frontmatter
  ///   under [relationType] (Obsidian Properties compatible).
  /// - With [note]: appends a Dataview-compatible inline line
  ///   `relationType:: [[Target]] — note` to the body.
  static String addTypedRelation({
    required String rawContent,
    required String relationType,
    required String wikilink,
    String? note,
  }) {
    final cleanType = relationType.trim().replaceAll(RegExp(r'\s+'), '_');
    final cleanLink = wikilink.trim();
    final cleanNote = note?.trim();
    if (cleanType.isEmpty || cleanLink.isEmpty) return rawContent;

    if (cleanNote != null && cleanNote.isNotEmpty) {
      final separator = rawContent.isEmpty || rawContent.endsWith('\n')
          ? ''
          : '\n';
      return '$rawContent$separator$cleanType:: $cleanLink — $cleanNote\n';
    }

    return _upsertFrontmatterProperty(
      rawContent: rawContent,
      key: cleanType,
      quotedValue: '"${_escapeYamlDoubleQuoted(cleanLink)}"',
      rawValue: cleanLink,
    );
  }

  /// Removes a relation safely from [rawContent] without touching unrelated
  /// YAML keys or Markdown prose bullet items.
  static String removeRelation({
    required String rawContent,
    required String? relationType,
    required Set<String> targetNamesLower,
  }) {
    if (targetNamesLower.isEmpty) return rawContent;

    final (frontmatterBlock, body) = MarkdownNoteParser.splitFrontmatter(
      rawContent,
    );

    if (relationType != null && relationType.trim().isNotEmpty) {
      final typeLower = relationType.trim().toLowerCase();
      final updatedFm = frontmatterBlock.isEmpty
          ? ''
          : _removeTypedFromFrontmatter(
              frontmatterBlock: frontmatterBlock,
              typeLower: typeLower,
              targetNamesLower: targetNamesLower,
            );
      final updatedBody = _removeTypedFromBody(
        body: body,
        typeLower: typeLower,
        targetNamesLower: targetNamesLower,
      );
      return '$updatedFm$updatedBody';
    }

    // Untyped link: strip matching wikilinks or relative Markdown links in body.
    final updatedBody = _removeUntypedFromBody(
      body: body,
      targetNamesLower: targetNamesLower,
    );
    return '$frontmatterBlock$updatedBody';
  }

  static String _upsertFrontmatterProperty({
    required String rawContent,
    required String key,
    required String quotedValue,
    required String rawValue,
  }) {
    final (frontmatterBlock, body) = MarkdownNoteParser.splitFrontmatter(
      rawContent,
    );
    final eol = rawContent.contains('\r\n') ? '\r\n' : '\n';

    if (frontmatterBlock.isEmpty) {
      final prefix = '---$eol$key:$eol  - $quotedValue$eol---$eol';
      return '$prefix$body';
    }

    final lines = frontmatterBlock.split(RegExp(r'\r?\n'));
    // Strip trailing empty line caused by final newline after closing `---`.
    final hadTrailingNewline = lines.isNotEmpty && lines.last.isEmpty;
    if (hadTrailingNewline) {
      lines.removeLast();
    }

    final closingIndex = lines.lastIndexWhere(
      (line) => line.trim() == '---' || line.trim() == '...',
    );
    if (closingIndex <= 0) {
      return rawContent;
    }

    final keyLower = key.toLowerCase();
    final rawValueLower = rawValue.toLowerCase();
    final keyPattern = RegExp(r'^([^:\s][^:]*):(.*)$');

    // Look for an existing top-level key (zero indentation).
    int? keyLineIndex;
    for (var i = 1; i < closingIndex; i++) {
      final line = lines[i];
      if (line.startsWith(' ') || line.startsWith('\t')) continue;
      final match = keyPattern.firstMatch(line);
      if (match != null && match.group(1)!.trim().toLowerCase() == keyLower) {
        keyLineIndex = i;
        break;
      }
    }

    if (keyLineIndex == null) {
      lines.insertAll(closingIndex, <String>['$key:', '  - $quotedValue']);
    } else {
      final match = keyPattern.firstMatch(lines[keyLineIndex])!;
      final inlineRest = match.group(2)!.trim();

      if (inlineRest.isEmpty) {
        // Block list under `key:`. Find the end of its indented block.
        var blockEnd = keyLineIndex + 1;
        var alreadyPresent = false;
        while (blockEnd < closingIndex) {
          final l = lines[blockEnd];
          if (l.trim().isEmpty || l.startsWith(' ') || l.startsWith('\t')) {
            if (l.toLowerCase().contains(rawValueLower)) {
              alreadyPresent = true;
            }
            blockEnd++;
          } else {
            break;
          }
        }
        if (!alreadyPresent) {
          lines.insert(blockEnd, '  - $quotedValue');
        }
      } else if (inlineRest.startsWith('[') && inlineRest.endsWith(']')) {
        // Inline flow list: `basis: ["[[A]]", "[[B]]"]` -> convert to block list.
        final inner = inlineRest.substring(1, inlineRest.length - 1).trim();
        final existingItems = inner.isEmpty
            ? <String>[]
            : inner
                  .split(',')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList();
        final alreadyPresent = existingItems.any(
          (item) => item.toLowerCase().contains(rawValueLower),
        );
        if (!alreadyPresent) {
          final replacement = <String>[
            '$key:',
            for (final item in existingItems) '  - $item',
            '  - $quotedValue',
          ];
          lines.replaceRange(keyLineIndex, keyLineIndex + 1, replacement);
        }
      } else {
        // Single scalar value: `basis: "[[A]]"` -> convert to block list.
        if (!inlineRest.toLowerCase().contains(rawValueLower)) {
          lines.replaceRange(keyLineIndex, keyLineIndex + 1, <String>[
            '$key:',
            '  - $inlineRest',
            '  - $quotedValue',
          ]);
        }
      }
    }

    final rebuiltFm = '${lines.join(eol)}$eol';
    return '$rebuiltFm$body';
  }

  static String _removeTypedFromFrontmatter({
    required String frontmatterBlock,
    required String typeLower,
    required Set<String> targetNamesLower,
  }) {
    final eol = frontmatterBlock.contains('\r\n') ? '\r\n' : '\n';
    final lines = frontmatterBlock.split(RegExp(r'\r?\n'));
    final hadTrailingNewline = lines.isNotEmpty && lines.last.isEmpty;
    if (hadTrailingNewline) {
      lines.removeLast();
    }
    if (lines.length < 2) return frontmatterBlock;

    final closingIndex = lines.lastIndexWhere(
      (line) => line.trim() == '---' || line.trim() == '...',
    );
    if (closingIndex <= 0) return frontmatterBlock;

    final keyPattern = RegExp(r'^([ \t]*)([^:\s][^:]*):(.*)$');
    final kept = <String>[lines.first];

    String? currentTopKey;
    String? activeRelationKey;
    int activeKeyIndent = -1;
    final pendingHeaderIndices = <int>[];

    for (var i = 1; i < closingIndex; i++) {
      final line = lines[i];
      final trimmed = line.trim();
      final indent = line.length - line.trimLeft().length;

      if (trimmed.isEmpty || trimmed.startsWith('#')) {
        kept.add(line);
        continue;
      }

      if (indent == 0 && !trimmed.startsWith('-')) {
        final match = keyPattern.firstMatch(line);
        if (match != null) {
          final key = match.group(2)!.trim().toLowerCase();
          final rest = match.group(3)!.trim();
          currentTopKey = key;
          if (key == typeLower) {
            if (rest.isEmpty) {
              activeRelationKey = key;
              activeKeyIndent = 0;
              pendingHeaderIndices.add(kept.length);
              kept.add(line);
              continue;
            }
            if (rest.startsWith('[') && rest.endsWith(']')) {
              final inner = rest.substring(1, rest.length - 1).trim();
              final items = inner
                  .split(',')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList();
              final remaining = items
                  .where(
                    (item) => !_yamlScalarMatchesTarget(item, targetNamesLower),
                  )
                  .toList();
              if (remaining.length != items.length) {
                if (remaining.isNotEmpty) {
                  kept.add(
                    '${match.group(2)!.trim()}: [${remaining.join(', ')}]',
                  );
                }
                activeRelationKey = null;
                continue;
              }
            } else if (_yamlScalarMatchesTarget(rest, targetNamesLower)) {
              activeRelationKey = null;
              continue;
            }
          }
          activeRelationKey = null;
          activeKeyIndent = -1;
        }
        kept.add(line);
        continue;
      }

      // Nested relation key under `relations:` or `iliskiler:`.
      if ((currentTopKey == 'relations' || currentTopKey == 'iliskiler') &&
          indent > 0 &&
          !trimmed.startsWith('-')) {
        final match = keyPattern.firstMatch(line);
        if (match != null) {
          final nestedKey = match.group(2)!.trim().toLowerCase();
          final rest = match.group(3)!.trim();
          if (nestedKey == typeLower) {
            if (rest.isEmpty) {
              activeRelationKey = nestedKey;
              activeKeyIndent = indent;
              pendingHeaderIndices.add(kept.length);
              kept.add(line);
              continue;
            }
            if (_yamlScalarMatchesTarget(rest, targetNamesLower)) {
              activeRelationKey = null;
              continue;
            }
          } else {
            activeRelationKey = null;
            activeKeyIndent = -1;
          }
        }
      }

      // List item belonging to the active matching relation key.
      if (activeRelationKey == typeLower &&
          indent > activeKeyIndent &&
          trimmed.startsWith('- ')) {
        final itemVal = trimmed.substring(2).trim();
        if (_yamlScalarMatchesTarget(itemVal, targetNamesLower)) {
          continue;
        }
      }

      kept.add(line);
    }

    kept.add(lines[closingIndex]);

    // Prune any matching relation header that lost all of its list items.
    final pruned = <String>[];
    for (var i = 0; i < kept.length; i++) {
      if (pendingHeaderIndices.contains(i)) {
        final headerIndent = kept[i].length - kept[i].trimLeft().length;
        final next = (i + 1 < kept.length) ? kept[i + 1] : '';
        final nextIndent = next.length - next.trimLeft().length;
        final hasChild =
            next.trim().startsWith('- ') && nextIndent > headerIndent;
        if (!hasChild) {
          continue;
        }
      }
      pruned.add(kept[i]);
    }

    // If frontmatter became completely empty (`---` / `---`), drop it cleanly.
    final hasAnyContent =
        pruned.length > 2 &&
        pruned.sublist(1, pruned.length - 1).any((l) => l.trim().isNotEmpty);
    if (!hasAnyContent) {
      return '';
    }

    return '${pruned.join(eol)}$eol';
  }

  static String _removeTypedFromBody({
    required String body,
    required String typeLower,
    required Set<String> targetNamesLower,
  }) {
    final eol = body.contains('\r\n') ? '\r\n' : '\n';
    final lines = body.split(RegExp(r'\r?\n'));
    final kept = <String>[];

    final escapedType = RegExp.escape(typeLower);
    final lineFieldPattern = RegExp(
      r'^[ \t]*(?:[-*+][ \t]+)?' + escapedType + r'[ \t]*::[ \t]*(.+)$',
      caseSensitive: false,
    );
    final bracketFieldPattern = RegExp(
      r'[\[\(]' + escapedType + r'[ \t]*::[ \t]*(\[\[[^\r\n\]]+\]\])[\]\)]',
      caseSensitive: false,
    );

    for (final line in lines) {
      final lineMatch = lineFieldPattern.firstMatch(line);
      if (lineMatch != null) {
        final valuePart = lineMatch.group(1)!;
        if (_containsMatchingWikilink(valuePart, targetNamesLower)) {
          // If the line has only matching links, remove the entire line.
          final allLinks = RegExp(r'\[\[([^\r\n\]]+)\]\]')
              .allMatches(valuePart)
              .toList();
          final remainingLinks = allLinks.where((m) {
            final target = _extractWikilinkTargetLower(m.group(1) ?? '');
            return !targetNamesLower.contains(target);
          }).toList();
          if (remainingLinks.isEmpty) {
            continue;
          }
          // Otherwise strip only the matching wikilink(s) from the line.
          var updated = line;
          for (final m in allLinks) {
            final target = _extractWikilinkTargetLower(m.group(1) ?? '');
            if (targetNamesLower.contains(target)) {
              updated = updated.replaceFirst(m.group(0)!, '');
            }
          }
          updated = updated
              .replaceAll(RegExp(r',\s*,'), ',')
              .replaceAll(RegExp(r'::\s*,\s*'), ':: ')
              .replaceAll(RegExp(r',\s*$'), '')
              .trimRight();
          kept.add(updated);
          continue;
        }
      }

      // Check inline bracketed Dataview fields `[type:: [[Target]]]`.
      if (bracketFieldPattern.hasMatch(line)) {
        final updated = line.replaceAllMapped(bracketFieldPattern, (m) {
          final linkChunk = m.group(1)!;
          final inner = linkChunk.substring(2, linkChunk.length - 2);
          final target = _extractWikilinkTargetLower(inner);
          return targetNamesLower.contains(target) ? '' : m.group(0)!;
        });
        if (updated != line) {
          if (updated.trim().isNotEmpty) {
            kept.add(updated.replaceAll(RegExp(r'  +'), ' ').trimRight());
          }
          continue;
        }
      }

      kept.add(line);
    }

    return kept.join(eol);
  }

  static String _removeUntypedFromBody({
    required String body,
    required Set<String> targetNamesLower,
  }) {
    final eol = body.contains('\r\n') ? '\r\n' : '\n';
    final lines = body.split(RegExp(r'\r?\n'));
    final kept = <String>[];

    final wikilinkPattern = RegExp(r'(?<!!)\[\[([^\r\n\]]+)\]\]');
    final mdLinkPattern = RegExp(r'(?<!!)\[([^\]\r\n]+)\]\(([^)\r\n]+)\)');

    for (final line in lines) {
      var updated = line;
      updated = updated.replaceAllMapped(wikilinkPattern, (m) {
        final target = _extractWikilinkTargetLower(m.group(1) ?? '');
        return targetNamesLower.contains(target) ? '' : m.group(0)!;
      });
      updated = updated.replaceAllMapped(mdLinkPattern, (m) {
        final rawHref = (m.group(2) ?? '').trim();
        var clean = rawHref.split('#').first.trim();
        if (clean.startsWith('<') && clean.endsWith('>')) {
          clean = clean.substring(1, clean.length - 1).trim();
        }
        try {
          clean = Uri.decodeComponent(clean);
        } catch (_) {}
        if (!clean.toLowerCase().endsWith('.md')) return m.group(0)!;
        final stem = p.posix.basenameWithoutExtension(
          clean.replaceAll('\\', '/'),
        );
        final normStem = MarkdownNoteParser.normalizeKey(stem);
        return targetNamesLower.contains(normStem) ? '' : m.group(0)!;
      });

      if (updated != line) {
        if (updated.trim().isNotEmpty) {
          kept.add(updated);
        }
        continue;
      }
      kept.add(line);
    }

    return kept.join(eol);
  }

  static bool _yamlScalarMatchesTarget(
    String rawScalar,
    Set<String> targetNamesLower,
  ) {
    var s = rawScalar.trim();
    if ((s.startsWith('"') && s.endsWith('"')) ||
        (s.startsWith("'") && s.endsWith("'"))) {
      s = s.substring(1, s.length - 1).trim();
    }
    if (s.startsWith('[[') && s.endsWith(']]')) {
      final inner = s.substring(2, s.length - 2);
      return targetNamesLower.contains(_extractWikilinkTargetLower(inner));
    }
    return targetNamesLower.contains(MarkdownNoteParser.normalizeKey(s));
  }

  static bool _containsMatchingWikilink(
    String text,
    Set<String> targetNamesLower,
  ) {
    for (final match in RegExp(r'\[\[([^\r\n\]]+)\]\]').allMatches(text)) {
      final target = _extractWikilinkTargetLower(match.group(1) ?? '');
      if (targetNamesLower.contains(target)) return true;
    }
    return false;
  }

  static String _extractWikilinkTargetLower(String inner) {
    var target = inner.trim();
    final pipe = target.indexOf('|');
    if (pipe != -1) target = target.substring(0, pipe).trim();
    final hash = target.indexOf('#');
    if (hash != -1) target = target.substring(0, hash).trim();
    if (target.toLowerCase().endsWith('.md')) {
      target = target.substring(0, target.length - 3);
    }
    return MarkdownNoteParser.normalizeKey(target);
  }

  /// Sets a top-level YAML frontmatter property (Obsidian Properties UI
  /// compatible), replacing existing scalar or block-list values for [key].
  /// Passing a null [value] removes the property.
  static String setFrontmatterProperty({
    required String rawContent,
    required String key,
    required Object? value,
  }) {
    final cleanKey = key.trim();
    if (cleanKey.isEmpty) return rawContent;
    if (value == null) {
      return removeFrontmatterProperty(rawContent: rawContent, key: cleanKey);
    }
    final (fm, body) = MarkdownNoteParser.splitFrontmatter(rawContent);
    final eol = rawContent.contains('\r\n') ? '\r\n' : '\n';
    final entry = '$cleanKey: ${_formatYamlValue(value)}';
    if (fm.isEmpty) {
      return '---$eol$entry$eol---$eol$body';
    }
    final lines = fm.split(RegExp(r'\r?\n'));
    if (lines.isNotEmpty && lines.last.isEmpty) lines.removeLast();
    final closing = lines.lastIndexWhere(
      (line) => line.trim() == '---' || line.trim() == '...',
    );
    if (closing <= 0) return rawContent;

    int? keyIndex;
    final keyPattern = RegExp(r'^([^:\s][^:]*):(.*)$');
    for (var i = 1; i < closing; i++) {
      final line = lines[i];
      if (line.startsWith(' ') || line.startsWith('\t')) continue;
      final match = keyPattern.firstMatch(line);
      if (match != null &&
          match.group(1)!.trim().toLowerCase() == cleanKey.toLowerCase()) {
        keyIndex = i;
        break;
      }
    }
    if (keyIndex == null) {
      lines.insert(closing, entry);
    } else {
      var end = keyIndex + 1;
      while (end < closing) {
        final line = lines[end];
        if (line.trim().isEmpty ||
            line.startsWith(' ') ||
            line.startsWith('\t')) {
          end++;
        } else {
          break;
        }
      }
      lines.replaceRange(keyIndex, end, <String>[entry]);
    }
    final rebuilt = '${lines.join(eol)}$eol';
    return '$rebuilt$body';
  }

  /// Removes a top-level YAML frontmatter property and its continuation lines.
  static String removeFrontmatterProperty({
    required String rawContent,
    required String key,
  }) {
    final cleanKey = key.trim();
    if (cleanKey.isEmpty) return rawContent;
    final (fm, body) = MarkdownNoteParser.splitFrontmatter(rawContent);
    if (fm.isEmpty) return rawContent;
    final eol = rawContent.contains('\r\n') ? '\r\n' : '\n';
    final lines = fm.split(RegExp(r'\r?\n'));
    if (lines.isNotEmpty && lines.last.isEmpty) lines.removeLast();
    final closing = lines.lastIndexWhere(
      (line) => line.trim() == '---' || line.trim() == '...',
    );
    if (closing <= 0) return rawContent;
    final keyPattern = RegExp(r'^([^:\s][^:]*):(.*)$');
    int? keyIndex;
    for (var i = 1; i < closing; i++) {
      final line = lines[i];
      if (line.startsWith(' ') || line.startsWith('\t')) continue;
      final match = keyPattern.firstMatch(line);
      if (match != null &&
          match.group(1)!.trim().toLowerCase() == cleanKey.toLowerCase()) {
        keyIndex = i;
        break;
      }
    }
    if (keyIndex == null) return rawContent;
    var end = keyIndex + 1;
    while (end < closing) {
      final line = lines[end];
      if (line.trim().isEmpty ||
          line.startsWith(' ') ||
          line.startsWith('\t')) {
        end++;
      } else {
        break;
      }
    }
    lines.removeRange(keyIndex, end);
    final hasContent = lines
        .sublist(1, lines.length - 1)
        .any((line) => line.trim().isNotEmpty);
    if (!hasContent) return body;
    final rebuilt = '${lines.join(eol)}$eol';
    return '$rebuilt$body';
  }

  static String _formatYamlValue(Object? value) {
    if (value is List) {
      return '[${value.map(_formatYamlScalar).join(', ')}]';
    }
    return _formatYamlScalar(value);
  }

  static String _formatYamlScalar(Object? value) {
    if (value == null) return 'null';
    if (value is bool || value is num) return value.toString();
    return jsonEncode(value.toString());
  }

  static String _escapeYamlDoubleQuoted(String value) {
    return value.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
  }
}
