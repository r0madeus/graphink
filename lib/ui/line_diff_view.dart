import 'package:flutter/material.dart';

import '../core/text_diff.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Compact green/red line diff used by vault replacement previews and version
/// history comparison.
class LineDiffView extends StatelessWidget {
  const LineDiffView({
    required this.lines,
    this.showLineNumbers = true,
    this.maxHeight,
    super.key,
  });

  final List<DiffLine> lines;
  final bool showLineNumbers;
  final double? maxHeight;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.borderSubtle, width: 0.75),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final line in lines)
            Container(
              color: switch (line.type) {
                DiffLineType.delete => AppTokens.signalRec.withValues(
                  alpha: 0.11,
                ),
                DiffLineType.insert => AppTokens.statusOk.withValues(
                  alpha: 0.13,
                ),
                DiffLineType.equal => Colors.transparent,
              },
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space2,
                vertical: 2,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showLineNumbers) ...[
                    SizedBox(
                      width: 34,
                      child: Text(
                        line.oldLine?.toString() ?? '',
                        textAlign: TextAlign.right,
                        style: AppTheme.mono(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppTokens.space1),
                    SizedBox(
                      width: 34,
                      child: Text(
                        line.newLine?.toString() ?? '',
                        textAlign: TextAlign.right,
                        style: AppTheme.mono(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppTokens.space2),
                  ],
                  SizedBox(
                    width: 14,
                    child: Text(
                      switch (line.type) {
                        DiffLineType.delete => '−',
                        DiffLineType.insert => '+',
                        DiffLineType.equal => ' ',
                      },
                      style: AppTheme.mono(
                        size: AppTokens.textKicker,
                        weight: FontWeight.w700,
                        color: switch (line.type) {
                          DiffLineType.delete => AppTokens.signalRec,
                          DiffLineType.insert => AppTokens.statusOk,
                          DiffLineType.equal => AppTokens.inkMuted,
                        },
                      ),
                    ),
                  ),
                  Expanded(
                    child: SelectableText(
                      line.text.isEmpty ? ' ' : line.text,
                      style: AppTheme.mono(
                        size: AppTokens.textKicker + 0.5,
                        color: line.type == DiffLineType.equal
                            ? AppTokens.inkSecondary
                            : AppTokens.inkPrimary,
                      ).copyWith(height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    if (maxHeight == null) return content;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight!),
      child: SingleChildScrollView(child: content),
    );
  }
}
