import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/dictionary_service.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'responsive_utils.dart';

/// Non-modal popover that shows dictionary definitions for a looked-up word.
/// It never takes focus by itself; callers keep the editor selection intact.
class DictionaryLookupCard extends StatelessWidget {
  const DictionaryLookupCard({
    required this.result,
    required this.onClose,
    this.searchField,
    super.key,
  });

  static const double width = 340;

  final DictionaryLookupResult? result;
  final VoidCallback onClose;
  final Widget? searchField;

  String _posLabel(AppLocalizations l10n, String pos) {
    return switch (pos) {
      'n' => l10n.dictionaryPosNoun,
      'v' => l10n.dictionaryPosVerb,
      'a' => l10n.dictionaryPosAdjective,
      'r' => l10n.dictionaryPosAdverb,
      _ => pos,
    };
  }

  Widget _closeButton(BuildContext context, AppLocalizations l10n) {
    final size = isTouchLayout(context) ? kMinTouchTarget : 32.0;
    return Tooltip(
      message: l10n.close,
      child: Semantics(
        button: true,
        label: l10n.close,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          onTap: onClose,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              LucideIcons.x,
              size: AppTokens.iconSm,
              color: AppTokens.inkMuted,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final res = result;
    final entries = res?.entries ?? const <DictionaryEntry>[];
    final primary = entries.isEmpty ? null : entries.first;
    final showLanguageTags = entries.length > 1;

    return Material(
      color: AppTokens.overlay,
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: AppTokens.borderSubtle, width: 1),
          boxShadow: AppTheme.floatingShadow(),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space4,
                AppTokens.space3,
                AppTokens.space2,
                AppTokens.space2,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (searchField != null) ...[
                          searchField!,
                          const SizedBox(height: AppTokens.space2),
                        ],
                        if (res != null && primary != null) ...[
                          if (res.query.isNotEmpty &&
                              res.query != primary.word) ...[
                            Text(
                              res.query,
                              style: AppTheme.ui(
                                size: AppTokens.textKicker,
                                color: AppTokens.inkMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                          ],
                          Text(
                            primary.word,
                            style: AppTheme.heading(
                              size: AppTokens.textPageTitle,
                            ),
                          ),
                        ] else if (res != null && res.isFound) ...[
                          Text(
                            res.query,
                            style: AppTheme.heading(
                              size: AppTokens.textPageTitle,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: AppTokens.space1),
                  _closeButton(context, l10n),
                ],
              ),
            ),
            if (res != null && res.isFound)
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppTokens.space4,
                    0,
                    AppTokens.space4,
                    AppTokens.space4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < entries.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: AppTokens.space5,
                            color: AppTokens.borderSubtle,
                          ),
                        if (showLanguageTags) ...[
                          Text(
                            entries[i].language,
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              weight: FontWeight.w600,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                          const SizedBox(height: AppTokens.space1),
                        ],
                        _buildEntry(context, l10n, entries[i]),
                      ],
                    ],
                  ),
                ),
              )
            else if (res != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.space4,
                  0,
                  AppTokens.space4,
                  AppTokens.space4,
                ),
                child: Text(
                  l10n.dictionaryNotFoundFor(res.query),
                  style: AppTheme.ui(
                    size: AppTokens.textBody,
                    color: AppTokens.inkSecondary,
                    height: 1.45,
                  ),
                ),
              )
            else if (searchField == null)
              const Padding(
                padding: EdgeInsets.fromLTRB(
                  AppTokens.space4,
                  0,
                  AppTokens.space4,
                  AppTokens.space4,
                ),
                child: SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEntry(
    BuildContext context,
    AppLocalizations l10n,
    DictionaryEntry entry,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var g = 0; g < entry.groups.length; g++) ...[
          if (g > 0) const SizedBox(height: AppTokens.space3),
          Text(
            _posLabel(l10n, entry.groups[g].pos),
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              weight: FontWeight.w600,
              color: AppTokens.inkSecondary,
            ),
          ),
          const SizedBox(height: AppTokens.space1),
          for (var s = 0; s < entry.groups[g].senses.length; s++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTokens.space2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 18,
                    child: Text(
                      '${s + 1}',
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.inkMuted,
                        height: 1.45,
                        tabular: true,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.groups[g].senses[s].definition,
                          style: AppTheme.ui(
                            size: AppTokens.textBody,
                            color: AppTokens.inkPrimary,
                            height: 1.45,
                          ),
                        ),
                        for (final example
                            in entry.groups[g].senses[s].examples)
                          Padding(
                            padding: const EdgeInsets.only(
                              top: AppTokens.space1,
                            ),
                            child: Text(
                              '“$example”',
                              style: AppTheme.ui(
                                size: AppTokens.textMeta,
                                color: AppTokens.inkMuted,
                                height: 1.4,
                              ),
                            ),
                          ),
                        if (entry.groups[g].senses[s].synonyms.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(
                              top: AppTokens.space1,
                            ),
                            child: Text(
                              '${l10n.dictionarySynonyms}: '
                              '${entry.groups[g].senses[s].synonyms.join(', ')}',
                              style: AppTheme.ui(
                                size: AppTokens.textMeta,
                                color: AppTokens.inkSecondary,
                                height: 1.4,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
