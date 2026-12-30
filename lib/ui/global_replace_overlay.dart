import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/text_diff.dart';
import '../core/vault_replace.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'line_diff_view.dart';
import 'responsive_utils.dart';

/// Vault-wide find & replace and bulk tag rename with diff preview.
class GlobalReplaceOverlay extends StatefulWidget {
  const GlobalReplaceOverlay({
    required this.controller,
    required this.onClose,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;

  @override
  State<GlobalReplaceOverlay> createState() => _GlobalReplaceOverlayState();
}

class _GlobalReplaceOverlayState extends State<GlobalReplaceOverlay> {
  final TextEditingController _query = TextEditingController();
  final TextEditingController _replacement = TextEditingController();
  Timer? _debounce;
  ReplacePreview _preview = const ReplacePreview(
    notes: [],
    totalMatches: 0,
    totalNotes: 0,
  );
  bool _tagMode = false;
  bool _caseSensitive = true;
  bool _wholeWord = false;
  bool _applying = false;
  int? _lastAppliedNotes;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    _replacement.dispose();
    super.dispose();
  }

  void _schedulePreview() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), _runPreview);
    setState(() {});
  }

  void _runPreview() {
    final query = _query.text;
    final replacement = _replacement.text;
    if (query.isEmpty) {
      setState(() {
        _preview = const ReplacePreview(
          notes: [],
          totalMatches: 0,
          totalNotes: 0,
        );
      });
      return;
    }
    final preview = _tagMode
        ? VaultReplaceService.previewTagRename(
            notes: widget.controller.snapshot.notes,
            oldTag: query,
            newTag: replacement,
          )
        : VaultReplaceService.previewText(
            notes: widget.controller.snapshot.notes,
            query: query,
            replacement: replacement,
            caseSensitive: _caseSensitive,
            wholeWord: _wholeWord,
          );
    setState(() {
      _preview = preview;
      _lastAppliedNotes = null;
    });
  }

  Future<void> _apply() async {
    if (_applying || !_preview.hasChanges) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.replaceConfirmTitle),
        content: Text(
          l10n.replaceConfirmBody(_preview.totalNotes, _preview.totalMatches),
          style: AppTheme.ui(size: AppTokens.textMeta),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.replaceApply),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _applying = true);
    try {
      final updated = await widget.controller.applyVaultReplacements(
        _preview.contentUpdates,
      );
      if (!mounted) return;
      setState(() {
        _applying = false;
        _lastAppliedNotes = updated;
        _preview = const ReplacePreview(
          notes: [],
          totalMatches: 0,
          totalNotes: 0,
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            l10n.replaceApplied(updated),
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
      );
    } catch (err) {
      if (!mounted) return;
      setState(() => _applying = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            '${l10n.errorTitle}: $err',
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final touch = isTouchLayout(context);
    final query = _query.text.trim();
    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(320.0, 760.0),
        constraints: const BoxConstraints(maxHeight: 680),
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          border: Border.all(color: AppTokens.borderSubtle, width: 1),
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          boxShadow: AppTheme.elevatedShadow(),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: touch
                  ? AppTokens.mobileTopBarHeight
                  : AppTokens.modalHeaderHeight,
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space5),
              decoration: BoxDecoration(
                color: AppTokens.surface,
                border: Border(
                  bottom: BorderSide(
                    color: AppTokens.borderSubtle,
                    width: 0.75,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.replace,
                    size: AppTokens.iconSm,
                    color: AppTokens.inkSecondary,
                  ),
                  const SizedBox(width: AppTokens.space2 + 2),
                  Expanded(
                    child: Text(
                      l10n.replaceTitle,
                      style: AppTheme.ui(
                        size: AppTokens.textSection,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    iconSize: touch ? AppTokens.iconMd : AppTokens.iconSm,
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints(
                      minWidth: touch ? kMinTouchTarget : 32,
                      minHeight: touch ? kMinTouchTarget : 32,
                    ),
                    onPressed: widget.onClose,
                    icon: Icon(LucideIcons.x, color: AppTokens.inkSecondary),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space5,
                AppTokens.space3,
                AppTokens.space5,
                AppTokens.space2,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: AppTokens.space2,
                    runSpacing: AppTokens.space2,
                    children: [
                      _modeChip(l10n.replaceModeFind, !_tagMode, () {
                        setState(() => _tagMode = false);
                        _schedulePreview();
                      }),
                      _modeChip(l10n.replaceModeTag, _tagMode, () {
                        setState(() => _tagMode = true);
                        _schedulePreview();
                      }),
                    ],
                  ),
                  const SizedBox(height: AppTokens.space3),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _query,
                          autofocus: true,
                          onChanged: (_) => _schedulePreview(),
                          style: AppTheme.ui(size: AppTokens.textMeta),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: _tagMode
                                ? l10n.replaceOldTag
                                : l10n.replaceFindLabel,
                            hintText: _tagMode ? '#eski-etiket' : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Icon(
                        LucideIcons.arrowRight,
                        size: AppTokens.iconSm,
                        color: AppTokens.inkMuted,
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Expanded(
                        child: TextField(
                          controller: _replacement,
                          onChanged: (_) => _schedulePreview(),
                          style: AppTheme.ui(size: AppTokens.textMeta),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: _tagMode
                                ? l10n.replaceNewTag
                                : l10n.replaceWithLabel,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (!_tagMode) ...[
                    const SizedBox(height: AppTokens.space2),
                    Wrap(
                      spacing: AppTokens.space2,
                      runSpacing: AppTokens.space1,
                      children: [
                        _modeChip(
                          l10n.replaceCaseSensitive,
                          _caseSensitive,
                          () {
                            setState(() => _caseSensitive = !_caseSensitive);
                            _runPreview();
                          },
                        ),
                        _modeChip(l10n.replaceWholeWord, _wholeWord, () {
                          setState(() => _wholeWord = !_wholeWord);
                          _runPreview();
                        }),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppTokens.space3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _preview.error != null
                              ? _preview.error!
                              : _preview.hasChanges
                              ? l10n.replacePreviewSummary(
                                  _preview.totalNotes,
                                  _preview.totalMatches,
                                )
                              : query.isEmpty
                              ? l10n.replaceEmptyHint
                              : l10n.replaceNoMatches,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: _preview.error != null
                                ? AppTokens.signalRec
                                : AppTokens.inkMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space2),
                      FilledButton.icon(
                        onPressed: _applying || !_preview.hasChanges
                            ? null
                            : _apply,
                        icon: _applying
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                LucideIcons.check,
                                size: AppTokens.iconXs,
                              ),
                        label: Text(
                          _lastAppliedNotes != null
                              ? l10n.replaceApplied(_lastAppliedNotes!)
                              : l10n.replaceApply,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppTokens.borderSubtle),
            Expanded(
              child: _preview.notes.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppTokens.space6),
                        child: Text(
                          l10n.replacePreviewEmpty,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(AppTokens.space4),
                      itemCount: _preview.notes.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppTokens.space3),
                      itemBuilder: (context, index) {
                        final note = _preview.notes[index];
                        final diff = compactDiff(
                          diffTextLines(note.oldContent, note.newContent),
                          context: 1,
                          maxLines: 30,
                        );
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    note.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.ui(
                                      size: AppTokens.textMeta,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppTokens.space2),
                                Text(
                                  note.relativePath,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.ui(
                                    size: AppTokens.textKicker,
                                    color: AppTokens.inkMuted,
                                  ),
                                ),
                                const SizedBox(width: AppTokens.space2),
                                Text(
                                  l10n.replaceMatchesCount(note.matchCount),
                                  style: AppTheme.ui(
                                    size: AppTokens.textKicker,
                                    color: AppTokens.accentPrimary,
                                    tabular: true,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppTokens.space1),
                            LineDiffView(lines: diff, maxHeight: 150),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeChip(String label, bool selected, VoidCallback onTap) {
    return Material(
      color: selected
          ? AppTokens.activeBg
          : AppTokens.elevated.withValues(alpha: 0.65),
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: AppTokens.space1 + 2,
          ),
          child: Text(
            label,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              weight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected
                  ? AppTokens.accentPrimary
                  : AppTokens.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
