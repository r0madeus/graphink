import 'dart:math' as math;

import '../vault/markdown_parser.dart';
import '../vault/models.dart';
import 'note_lock_service.dart';

class ReplacePreviewNote {
  const ReplacePreviewNote({
    required this.noteId,
    required this.relativePath,
    required this.title,
    required this.oldContent,
    required this.newContent,
    required this.matchCount,
    required this.changedLineNumbers,
  });

  final String noteId;
  final String relativePath;
  final String title;
  final String oldContent;
  final String newContent;
  final int matchCount;
  final List<int> changedLineNumbers;
}

class ReplacePreview {
  const ReplacePreview({
    required this.notes,
    required this.totalMatches,
    required this.totalNotes,
    this.error,
  });

  final List<ReplacePreviewNote> notes;
  final int totalMatches;
  final int totalNotes;
  final String? error;

  bool get hasChanges => totalMatches > 0;
  Map<String, String> get contentUpdates => <String, String>{
    for (final note in notes) note.noteId: note.newContent,
  };
}

class VaultReplaceService {
  VaultReplaceService._();

  static ReplacePreview previewText({
    required List<NoteDocument> notes,
    required String query,
    required String replacement,
    bool caseSensitive = true,
    bool wholeWord = false,
    bool regex = false,
  }) {
    if (query.isEmpty) {
      return const ReplacePreview(notes: [], totalMatches: 0, totalNotes: 0);
    }
    RegExp pattern;
    try {
      final source = regex ? query : RegExp.escape(query);
      final wrapped = wholeWord
          ? '(?<![A-Za-z0-9_\\u00C0-\\u024F])$source(?![A-Za-z0-9_\\u00C0-\\u024F])'
          : source;
      pattern = RegExp(
        wrapped,
        caseSensitive: caseSensitive,
        unicode: true,
        multiLine: true,
      );
    } catch (err) {
      return ReplacePreview(
        notes: const [],
        totalMatches: 0,
        totalNotes: 0,
        error: '$err',
      );
    }
    final out = <ReplacePreviewNote>[];
    var totalMatches = 0;
    for (final note in notes) {
      final oldText = note.rawContent;
      if (NoteLockService.isLocked(oldText)) continue;
      final matches = pattern.allMatches(oldText).toList();
      if (matches.isEmpty) continue;
      final newText = oldText.replaceAllMapped(pattern, (match) {
        if (!regex) return replacement;
        return replacement.replaceAllMapped(RegExp(r'\$(\d+)'), (ref) {
          final index = int.tryParse(ref.group(1) ?? '');
          if (index == null || index > match.groupCount) {
            return ref.group(0) ?? '';
          }
          return match.group(index) ?? '';
        });
      });
      if (newText == oldText) continue;
      totalMatches += matches.length;
      final changed = _changedLineNumbers(oldText, newText);
      out.add(
        ReplacePreviewNote(
          noteId: note.id,
          relativePath: note.relativePath,
          title: note.title,
          oldContent: oldText,
          newContent: newText,
          matchCount: matches.length,
          changedLineNumbers: changed,
        ),
      );
    }
    return ReplacePreview(
      notes: out,
      totalMatches: totalMatches,
      totalNotes: out.length,
    );
  }

  static List<int> _changedLineNumbers(String oldText, String newText) {
    final oldLines = oldText.split('\n');
    final newLines = newText.split('\n');
    final changed = <int>[];
    final maxLen = math.max(oldLines.length, newLines.length);
    for (var i = 0; i < maxLen; i++) {
      final oldLine = i < oldLines.length ? oldLines[i] : null;
      final newLine = i < newLines.length ? newLines[i] : null;
      if (oldLine != newLine) changed.add(i + 1);
    }
    return changed;
  }

  static bool _isTagChar(String ch) {
    if (ch.isEmpty) return false;
    return RegExp(r'[A-Za-z0-9_\u00C0-\u024F/-]').hasMatch(ch);
  }

  static String _replaceTagTokensInValue(
    String value,
    String oldTag,
    String newTag,
  ) {
    final lowerOld = oldTag.toLowerCase();
    final buffer = StringBuffer();
    var i = 0;
    while (i < value.length) {
      final ch = value[i];
      final prev = i == 0 ? '' : value[i - 1];
      final isHashPrefixed = ch == '#';
      final start = isHashPrefixed ? i + 1 : i;
      if ((isHashPrefixed || !_isTagChar(prev)) && start < value.length) {
        var end = start;
        while (end < value.length && _isTagChar(value[end])) {
          end++;
        }
        final token = value.substring(start, end);
        if (token.toLowerCase() == lowerOld) {
          if (isHashPrefixed) buffer.write('#');
          buffer.write(newTag);
          i = end;
          continue;
        }
      }
      buffer.write(ch);
      i++;
    }
    return buffer.toString();
  }

  static String _replaceTagsInFrontmatter(
    String frontmatter,
    String oldTag,
    String newTag,
  ) {
    final lines = frontmatter.split('\n');
    var inTagsBlock = false;
    final out = <String>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed == '---' || trimmed == '...') {
        inTagsBlock = false;
        out.add(line);
        continue;
      }
      final keyMatch = RegExp(r'^([A-Za-z0-9_-]+)\s*:(.*)$').firstMatch(line);
      if (keyMatch != null) {
        final key = keyMatch.group(1)!.toLowerCase();
        final rest = keyMatch.group(2)!;
        inTagsBlock = const {
          'tags',
          'tag',
          'etiket',
          'etiketler',
        }.contains(key);
        if (inTagsBlock && rest.trim().isNotEmpty) {
          out.add(
            '${keyMatch.group(1)}:${_replaceTagTokensInValue(rest, oldTag, newTag)}',
          );
        } else {
          out.add(line);
        }
        continue;
      }
      if (trimmed.startsWith('-') && inTagsBlock) {
        out.add(_replaceTagTokensInValue(line, oldTag, newTag));
      } else if (trimmed.isEmpty) {
        out.add(line);
      } else if (!line.startsWith(' ') && !line.startsWith('\t')) {
        inTagsBlock = false;
        out.add(line);
      } else {
        out.add(
          inTagsBlock ? _replaceTagTokensInValue(line, oldTag, newTag) : line,
        );
      }
    }
    return out.join('\n');
  }

  static String _replaceTagsInBody(String body, String oldTag, String newTag) {
    final lines = body.split('\n');
    var inFence = false;
    final out = <String>[];
    for (final line in lines) {
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inFence = !inFence;
        out.add(line);
        continue;
      }
      if (inFence) {
        out.add(line);
        continue;
      }
      // Preserve inline code spans untouched.
      final parts = line.split('`');
      final rebuilt = <String>[];
      for (var i = 0; i < parts.length; i++) {
        if (i.isOdd) {
          rebuilt.add(parts[i]);
        } else {
          rebuilt.add(_replaceTagsInSegment(parts[i], oldTag, newTag));
        }
      }
      out.add(rebuilt.join('`'));
    }
    return out.join('\n');
  }

  static String _replaceTagsInSegment(
    String segment,
    String oldTag,
    String newTag,
  ) {
    final lowerOld = oldTag.toLowerCase();
    final buffer = StringBuffer();
    var i = 0;
    while (i < segment.length) {
      if (segment[i] == '#') {
        final prev = i == 0 ? '' : segment[i - 1];
        if (!_isTagChar(prev)) {
          var end = i + 1;
          while (end < segment.length && _isTagChar(segment[end])) {
            end++;
          }
          final token = segment.substring(i + 1, end);
          if (token.isNotEmpty && token.toLowerCase() == lowerOld) {
            buffer.write('#$newTag');
            i = end;
            continue;
          }
        }
      }
      buffer.write(segment[i]);
      i++;
    }
    return buffer.toString();
  }

  static String renameTagInMarkdown(
    String raw,
    String oldTagInput,
    String newTagInput,
  ) {
    final oldTag = oldTagInput.trim().replaceAll(RegExp(r'^#+'), '');
    final newTag = newTagInput.trim().replaceAll(RegExp(r'^#+'), '');
    if (oldTag.isEmpty || newTag.isEmpty || oldTag == newTag) return raw;
    final (frontmatter, body) = MarkdownNoteParser.splitFrontmatter(raw);
    final nextFrontmatter = frontmatter.isEmpty
        ? ''
        : _replaceTagsInFrontmatter(frontmatter, oldTag, newTag);
    final nextBody = _replaceTagsInBody(body, oldTag, newTag);
    return '$nextFrontmatter$nextBody';
  }

  static ReplacePreview previewTagRename({
    required List<NoteDocument> notes,
    required String oldTag,
    required String newTag,
  }) {
    final cleanOld = oldTag.trim().replaceAll(RegExp(r'^#+'), '');
    final cleanNew = newTag.trim().replaceAll(RegExp(r'^#+'), '');
    if (cleanOld.isEmpty || cleanNew.isEmpty) {
      return const ReplacePreview(notes: [], totalMatches: 0, totalNotes: 0);
    }
    if (cleanOld == cleanNew) {
      return const ReplacePreview(notes: [], totalMatches: 0, totalNotes: 0);
    }
    final out = <ReplacePreviewNote>[];
    var totalMatches = 0;
    for (final note in notes) {
      final oldText = note.rawContent;
      if (NoteLockService.isLocked(oldText)) continue;
      final newText = renameTagInMarkdown(oldText, cleanOld, cleanNew);
      if (newText == oldText) continue;
      final changed = _changedLineNumbers(oldText, newText);
      totalMatches += changed.length;
      out.add(
        ReplacePreviewNote(
          noteId: note.id,
          relativePath: note.relativePath,
          title: note.title,
          oldContent: oldText,
          newContent: newText,
          matchCount: changed.length,
          changedLineNumbers: changed,
        ),
      );
    }
    return ReplacePreview(
      notes: out,
      totalMatches: totalMatches,
      totalNotes: out.length,
    );
  }
}
