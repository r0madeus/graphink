import '../core/bridge/generated/api/note_api.dart' as rust;

import 'note_mapper.dart';
import 'models.dart';

/// Dart facade over the native Rust Markdown/Obsidian parser.
///
/// All Markdown parsing (YAML frontmatter, Obsidian Properties, Dataview
/// inline fields, wikilinks, relative `.md` links, tags, headings) lives in
/// `rust/src/doc/parser.rs`. This class keeps the small pure-string helpers
/// used across the UI (`normalizeKey`, `splitFrontmatter`) and converts the
/// Rust output to [NoteDocument].
class MarkdownNoteParser {
  const MarkdownNoteParser();

  static final RegExp _frontmatterPattern = RegExp(
    r'^---\r?\n([\s\S]*?)\r?\n(?:---|\.\.\.)(?:\r?\n|$)',
  );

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
    final normalized = trimmed.replaceAll('İ', 'i').replaceAll('\u0130', 'i');
    return normalized.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Parses a single Markdown file into a [NoteDocument] via the Rust parser.
  NoteDocument parse({
    required String rawContent,
    required String relativePath,
    required String absolutePath,
    required DateTime modifiedAt,
  }) {
    final parsed = rust.parseNoteText(
      path: relativePath.replaceAll('\\', '/'),
      content: rawContent,
      modifiedAtMs: modifiedAt.millisecondsSinceEpoch,
    );
    return noteFromParsed(parsed, absolutePath: absolutePath);
  }

  static String _stripBom(String input) {
    if (input.isNotEmpty && input.codeUnitAt(0) == 0xFEFF) {
      return input.substring(1);
    }
    return input;
  }
}
