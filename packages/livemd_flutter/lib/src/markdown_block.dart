/// The broad Markdown construct represented by a [MarkdownBlock].
enum MarkdownBlockType {
  blank,
  paragraph,
  heading,
  blockquote,
  callout,
  list,
  table,
  codeFence,
  thematicBreak,
}

/// A lossless slice of the source Markdown document.
class MarkdownBlock {
  /// Describes [source] at the half-open document range [sourceStart]–[sourceEnd].
  const MarkdownBlock({
    required this.type,
    required this.sourceStart,
    required this.sourceEnd,
    required this.source,
  });

  /// Broad construct used for block rendering.
  final MarkdownBlockType type;
  /// Inclusive document offset in UTF-16 code units.
  final int sourceStart;
  /// Exclusive document offset in UTF-16 code units.
  final int sourceEnd;
  /// Exact source slice, including any retained line endings and delimiters.
  final String source;

  /// Tests source containment; [isLast] admits an end-of-document caret.
  /// A zero-length block contains its single boundary offset.
  bool containsOffset(int offset, {required bool isLast}) {
    if (sourceStart == sourceEnd) return offset == sourceStart;
    return offset >= sourceStart &&
        (offset < sourceEnd || (isLast && offset == sourceEnd));
  }

  @override
  String toString() =>
      'MarkdownBlock($type, $sourceStart..$sourceEnd, ${source.length} chars)';
}


/// Parsed opening language and body of a fenced code block.
class CodeFenceSource {
  const CodeFenceSource({required this.language, required this.source});

  final String language;
  final String source;

  static final RegExp _opening = RegExp(r'^ {0,3}(`{3,}|~{3,})[ \t]*(.*)$');
  static final RegExp _closing = RegExp(r'^ {0,3}(`+|~+)[ \t]*$');

  /// Returns null when [blockSource] does not start with a code fence.
  static CodeFenceSource? parse(String blockSource) {
    final rawLines = blockSource.split('\n');
    if (rawLines.isEmpty) return null;
    final first = rawLines.first.replaceAll('\r', '');
    final opening = _opening.firstMatch(first);
    if (opening == null) return null;
    final marker = opening.group(1)!;
    final info = (opening.group(2) ?? '').trim();
    final language = info.isEmpty
        ? ''
        : info.split(RegExp(r'\s+')).first.toLowerCase();
    var end = rawLines.length;
    if (rawLines.length > 1) {
      final last = rawLines.last.replaceAll('\r', '');
      final closing = _closing.firstMatch(last);
      if (closing != null &&
          closing.group(1)![0] == marker[0] &&
          closing.group(1)!.length >= marker.length) {
        end = rawLines.length - 1;
      }
    }
    final content = rawLines.sublist(1, end).map((line) {
      return line.endsWith('\r') ? line.substring(0, line.length - 1) : line;
    }).join('\n');
    return CodeFenceSource(language: language, source: content);
  }
}
