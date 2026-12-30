import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import '../core/latex_prettify.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Renders a LaTeX expression with the dependency-free Unicode math renderer.
class LatexMath extends StatelessWidget {
  const LatexMath({
    required this.expression,
    this.inline = true,
    this.style,
    super.key,
  });

  final String expression;
  final bool inline;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = prettifyLatex(expression);
    if (!inline) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: AppTokens.space3),
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space4,
          vertical: AppTokens.space4,
        ),
        decoration: BoxDecoration(
          color: AppTokens.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: AppTokens.borderSubtle),
        ),
        child: SelectableText(
          text,
          textAlign: TextAlign.center,
          style: AppTheme.mono(size: 14.5, color: AppTokens.inkPrimary),
        ),
      );
    }
    final base = (style ?? AppTheme.ui(size: AppTokens.textBody)).copyWith(
      fontFamily: AppTheme.monoFontFamily,
      fontFamilyFallback: AppTheme.monoFontFallback,
      color: AppTokens.inkPrimary,
      backgroundColor: AppTokens.codeBg.withValues(alpha: 0.55),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Text(
        text,
        style: base,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.visible,
      ),
    );
  }
}

/// Markdown inline syntax recognizing `$...$` LaTeX math.
class LatexInlineSyntax extends md.InlineSyntax {
  LatexInlineSyntax() : super(r'(?<!\$)\$(?!\$)(?!\s)([^$\n]*?[^\s$])\$(?!\$)');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final raw = match.group(1) ?? '';
    if (raw.isEmpty || raw.endsWith(r'\')) {
      parser.addNode(md.Text(match.group(0)!));
      return true;
    }
    parser.addNode(md.Element.text('locus-math', raw));
    return true;
  }
}

/// flutter_markdown_plus builder that renders `locus-math` nodes.
class LatexElementBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    return LatexMath(
      expression: element.textContent,
      inline: true,
      style: parentStyle ?? preferredStyle,
    );
  }
}
