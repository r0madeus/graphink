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
