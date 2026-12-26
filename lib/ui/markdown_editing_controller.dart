import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// [TextEditingController] that renders lightweight Markdown source
/// highlighting (headings, wikilinks, inline code) as text spans while
/// preserving IME composing underlines.
class MarkdownEditingController extends TextEditingController {
  MarkdownEditingController({super.text});

  static final RegExp _headingPattern = RegExp(r'^#{1,6}\s.*$');
  static final RegExp _inlinePattern = RegExp(
    r'!?\[\[[^\]\r\n]+\]\]|`[^`\r\n]+`',
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (withComposing &&
        value.composing.isValid &&
        !value.composing.isCollapsed) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final base = (style ?? const TextStyle()).copyWith(
      fontFamily: AppTheme.uiFontFamily,
      fontFamilyFallback: AppTheme.uiFontFallback,
    );
    final text = value.text;
    if (text.isEmpty) return TextSpan(style: base, text: '');

    final headingStyle = base.copyWith(
      fontWeight: FontWeight.w700,
      color: AppTokens.inkPrimary,
    );
    final linkStyle = base.copyWith(
      color: AppTokens.inkPrimary,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
      decorationColor: AppTokens.inkMuted,
    );
    final codeStyle = base.copyWith(
      fontFamily: AppTheme.monoFontFamily,
      fontFamilyFallback: AppTheme.monoFontFallback,
      fontSize: (base.fontSize ?? AppTokens.textBody) - 1,
      color: AppTokens.inkSecondary,
      backgroundColor: AppTokens.elevated,
    );

    final spans = <InlineSpan>[];
    final lines = text.split('\n');
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      if (index > 0) spans.add(TextSpan(text: '\n', style: base));
      if (line.isEmpty) continue;
      if (_headingPattern.hasMatch(line)) {
        spans.add(TextSpan(text: line, style: headingStyle));
        continue;
      }
      var cursor = 0;
      for (final match in _inlinePattern.allMatches(line)) {
        if (match.start > cursor) {
          spans.add(
            TextSpan(text: line.substring(cursor, match.start), style: base),
          );
        }
        final token = match.group(0)!;
        spans.add(
          TextSpan(
            text: token,
            style: token.startsWith('`') ? codeStyle : linkStyle,
          ),
        );
        cursor = match.end;
      }
      if (cursor < line.length) {
        spans.add(TextSpan(text: line.substring(cursor), style: base));
      }
    }
    return TextSpan(style: base, children: spans);
  }
}
