import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// [TextEditingController] that renders Obsidian-style Markdown source
/// highlighting (headings with muted `#` markers, wikilinks, tags, bold,
/// italic, highlight, strikethrough, inline code, and fenced code blocks)
/// while preserving IME composing underlines without flashing the document.
class MarkdownEditingController extends TextEditingController {
  MarkdownEditingController({super.text});

  /// When true, only the paragraph containing the caret keeps full contrast;
  /// surrounding paragraphs fade (iA Writer-style focus mode).
  bool focusMode = false;

  static final RegExp _headingPattern = RegExp(r'^(#{1,6})(\s+)(.*)$');
  static final RegExp _fencePattern = RegExp(r'^\s*```');
  static final RegExp _blockquotePattern = RegExp(r'^\s*>');
  static final RegExp _inlinePattern = RegExp(
    r'!?\[\[[^\]\r\n]+\]\]'
    r'|`[^`\r\n]+`'
    r'|\*\*[^*\r\n]+\*\*'
    r'|==[^=\r\n]+=='
    r'|~~[^~\r\n]+~~'
    r'|(?<![\w/])#[a-zA-Z0-9_\u00C0-\u024F/-]+',
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = (style ?? const TextStyle()).copyWith(
      fontFamily: AppTheme.uiFontFamily,
      fontFamilyFallback: AppTheme.uiFontFallback,
    );
    final text = value.text;
    if (text.isEmpty) return TextSpan(style: base, text: '');

    final composing =
        withComposing && value.composing.isValid && !value.composing.isCollapsed
        ? value.composing
        : null;

    final baseSize = base.fontSize ?? AppTokens.textEditorDesktop;
    final mutedSyntax = base.copyWith(color: AppTokens.inkMuted);
    final linkStyle = base.copyWith(
      color: AppTokens.accentPrimary,
      fontWeight: FontWeight.w500,
      decoration: TextDecoration.underline,
      decorationColor: AppTokens.accentPrimary.withValues(alpha: 0.45),
    );
    final tagStyle = base.copyWith(
      color: AppTokens.accentPrimary,
      fontWeight: FontWeight.w500,
    );
    final boldStyle = base.copyWith(fontWeight: FontWeight.w700);
    final strikeStyle = base.copyWith(
      decoration: TextDecoration.lineThrough,
      color: AppTokens.inkSecondary,
    );
    final highlightStyle = base.copyWith(
      backgroundColor: AppTokens.highlightBg,
    );
    final codeStyle = base.copyWith(
      fontFamily: AppTheme.monoFontFamily,
      fontFamilyFallback: AppTheme.monoFontFallback,
      fontSize: baseSize - 1.5,
      color: AppTokens.inkPrimary,
      backgroundColor: AppTokens.codeBg,
    );
    final fenceLineStyle = base.copyWith(
      fontFamily: AppTheme.monoFontFamily,
      fontFamilyFallback: AppTheme.monoFontFallback,
      fontSize: baseSize - 1.5,
      color: AppTokens.inkSecondary,
      backgroundColor: AppTokens.codeBg,
    );
    final quoteStyle = base.copyWith(
      color: AppTokens.inkSecondary,
      fontStyle: FontStyle.italic,
    );

    final spans = <InlineSpan>[];
    final lines = text.split('\n');
    var inFence = false;
    var offset = 0;

    // Active paragraph bounds for focus mode (blank-line separated blocks).
    var focusStart = 0;
    var focusEnd = text.length;
    if (focusMode && selection.isValid) {
      final caret = selection.extentOffset.clamp(0, text.length);
      final before = text.substring(0, caret);
      final lastBreak = before.lastIndexOf('\n\n');
      focusStart = lastBreak == -1 ? 0 : lastBreak + 2;
      final afterIdx = text.indexOf('\n\n', caret);
      focusEnd = afterIdx == -1 ? text.length : afterIdx;
    }

    void addWithComposing(String segment, TextStyle segStyle, int segStart) {
      if (segment.isEmpty) return;
      if (focusMode) {
        final segEnd = segStart + segment.length;
        final active = segEnd > focusStart && segStart < focusEnd;
        if (!active) {
          final faded = (segStyle.color ?? AppTokens.inkPrimary).withValues(
            alpha: 0.25,
          );
          segStyle = segStyle.copyWith(color: faded);
        }
      }
      if (composing == null ||
          segStart + segment.length <= composing.start ||
          segStart >= composing.end) {
        spans.add(TextSpan(text: segment, style: segStyle));
        return;
      }
      final relStart = (composing.start - segStart).clamp(0, segment.length);
      final relEnd = (composing.end - segStart).clamp(0, segment.length);
      if (relStart > 0) {
        spans.add(
          TextSpan(text: segment.substring(0, relStart), style: segStyle),
        );
      }
      if (relEnd > relStart) {
        spans.add(
          TextSpan(
            text: segment.substring(relStart, relEnd),
            style: segStyle.copyWith(decoration: TextDecoration.underline),
          ),
        );
      }
      if (relEnd < segment.length) {
        spans.add(TextSpan(text: segment.substring(relEnd), style: segStyle));
      }
    }

    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      if (index > 0) {
        spans.add(TextSpan(text: '\n', style: base));
        offset += 1;
      }
      final lineStart = offset;
      offset += line.length;
      if (line.isEmpty) continue;

      if (_fencePattern.hasMatch(line)) {
        inFence = !inFence;
        addWithComposing(line, mutedSyntax, lineStart);
        continue;
      }
      if (inFence) {
        addWithComposing(line, fenceLineStyle, lineStart);
        continue;
      }

      final headingMatch = _headingPattern.firstMatch(line);
      if (headingMatch != null) {
        final hashes = headingMatch.group(1)!;
        final space = headingMatch.group(2)!;
        final title = headingMatch.group(3)!;
        final level = hashes.length;
        final hSize = switch (level) {
          1 => 24.0,
          2 => 20.0,
          3 => 17.5,
          _ => baseSize + 0.5,
        };
        final hStyle = base.copyWith(
          fontSize: hSize,
          fontWeight: FontWeight.w700,
          color: AppTokens.inkPrimary,
          letterSpacing: -0.02 * hSize,
        );
        addWithComposing(
          '$hashes$space',
          hStyle.copyWith(color: AppTokens.inkMuted),
          lineStart,
        );
        addWithComposing(
          title,
          hStyle,
          lineStart + hashes.length + space.length,
        );
        continue;
      }

      final lineBase = _blockquotePattern.hasMatch(line) ? quoteStyle : base;
      var cursor = 0;
      for (final match in _inlinePattern.allMatches(line)) {
        if (match.start > cursor) {
          addWithComposing(
            line.substring(cursor, match.start),
            lineBase,
            lineStart + cursor,
          );
        }
        final token = match.group(0)!;
        final tokenStyle = token.startsWith('`')
            ? codeStyle
            : token.startsWith('#')
            ? tagStyle
            : token.startsWith('**')
            ? boldStyle
            : token.startsWith('==')
            ? highlightStyle
            : token.startsWith('~~')
            ? strikeStyle
            : linkStyle;
        addWithComposing(token, tokenStyle, lineStart + match.start);
        cursor = match.end;
      }
      if (cursor < line.length) {
        addWithComposing(line.substring(cursor), lineBase, lineStart + cursor);
      }
    }
    return TextSpan(style: base, children: spans);
  }
}
