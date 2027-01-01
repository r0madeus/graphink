/// Pure helpers for Note Composer flows (extract selection, merge notes).
class NoteComposer {
  NoteComposer._();

  static String suggestTitle(String selection) {
    final firstLine = selection
        .split('\n')
        .map((line) => line.trim())
        .firstWhere((line) => line.isNotEmpty, orElse: () => '');
    final cleaned = firstLine
        .replaceAll(RegExp(r'^#{1,6}\s*'), '')
        .replaceAll(RegExp(r'^[-*+]\s+(\[[ xX]\]\s+)?'), '')
        .replaceAll(RegExp(r'[*_`~=\[\]#>]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return 'Yeni Not';
    final words = cleaned.split(' ').take(6).join(' ');
    return words.length <= 48 ? words : '${words.substring(0, 47).trim()}…';
  }

  static String extractedNoteBody(String title, String selection) {
    final trimmed = selection.trim();
    return trimmed.isEmpty ? '# $title\n' : '# $title\n\n$trimmed\n';
  }

  /// Replaces [selection] in [text] with an Obsidian wikilink to [title].
  static ({String text, int cursorOffset}) replaceSelectionWithLink(
    String text,
    int selectionStart,
    int selectionEnd,
    String title,
  ) {
    final start = selectionStart.clamp(0, text.length);
    final end = selectionEnd.clamp(start, text.length);
    final link = '[[$title]]';
    final updated = text.replaceRange(start, end, link);
    return (text: updated, cursorOffset: start + link.length);
  }


  static final RegExp _frontmatterPattern = RegExp(
    r'^---\r?\n([\s\S]*?)\r?\n(?:---|\.\.\.)(?:\r?\n|$)',
  );

  /// Splits [rawContent] at the zero-based [splitLine] of the body (after
  /// frontmatter). Returns null when the split would produce an empty side.
  static ({String before, String after, String suggestedTitle})? splitContent(
    String rawContent,
    int splitLine,
  ) {
    final match = _frontmatterPattern.firstMatch(rawContent);
    final frontmatter = match == null ? '' : rawContent.substring(0, match.end);
    final body = match == null ? rawContent : rawContent.substring(match.end);
    final lines = body.split('\n');
    if (splitLine <= 0 || splitLine >= lines.length) return null;
    final beforeBody = lines.sublist(0, splitLine).join('\n').trimRight();
    final afterBody = lines.sublist(splitLine).join('\n').trim();
    if (beforeBody.trim().isEmpty || afterBody.isEmpty) return null;
    final heading = RegExp(
      r'^\s{0,3}#{1,6}\s+(.+?)\s*#*\s*$',
      multiLine: true,
    ).firstMatch(afterBody);
    var title = heading?.group(1)?.trim() ?? '';
    if (title.isEmpty) {
      title = afterBody
          .split('\n')
          .map((line) => line.trim())
          .firstWhere((line) => line.isNotEmpty, orElse: () => '');
    }
    title = title
        .replaceAll(RegExp(r'^#{1,6}\s*'), '')
        .replaceAll(RegExp(r'^[-*+]\s+(\[[ xX]\]\s+)?'), '')
        .replaceAll(RegExp(r'[*_`~=\[\]#>]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (title.length > 48) title = '${title.substring(0, 47).trim()}…';
    if (title.isEmpty) title = 'Part 2';
    return (
      before: '$frontmatter$beforeBody\n',
      after: '$afterBody\n',
      suggestedTitle: title,
    );
  }

  /// Splits a note body into presentation slides separated by `---` rules
  /// outside fenced code blocks. Empty slides are ignored.
  static List<String> slides(String body) {
    final lines = body.split('\n');
    final slides = <String>[];
    final current = <String>[];
    var inFence = false;
    void flush() {
      final text = current.join('\n').trim();
      current.clear();
      if (text.isNotEmpty) slides.add(text);
    }

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inFence = !inFence;
        current.add(line);
        continue;
      }
      if (!inFence && RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(trimmed)) {
        flush();
        continue;
      }
      current.add(line);
    }
    flush();
    return slides;
  }

  /// Appends [sourceBody] to [targetRawContent] under a clear heading.
  static String mergeContent(
    String targetRawContent,
    String sourceTitle,
    String sourceBody,
  ) {
    final target = targetRawContent.trimRight();
    final body = sourceBody.trim();
    final addition = body.isEmpty
        ? '## $sourceTitle'
        : '## $sourceTitle\n\n$body';
    return target.isEmpty ? '$addition\n' : '$target\n\n---\n\n$addition\n';
  }
}
