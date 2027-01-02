import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/bridge/generated/api/vault_api.dart' as rust;
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

enum NoteConflictChoice { autoMerge, mergeWithMarkers, keepLocal, reloadExternal }

class NoteConflictResolution {
  const NoteConflictResolution({required this.choice, this.mergedContent});

  final NoteConflictChoice choice;
  final String? mergedContent;
}

/// Calm 3-way conflict resolution dialog backed by the Rust `vault_merge_three_way`
/// engine. Lets the user inspect line-level hunks and either auto-merge,
/// insert conflict markers into the editor, keep their local version, or
/// reload the external version from disk.
class NoteConflictDialog extends StatefulWidget {
  const NoteConflictDialog({
    required this.noteTitle,
    required this.baseContent,
    required this.localContent,
    required this.externalContent,
    super.key,
  });

  final String noteTitle;
  final String baseContent;
  final String localContent;
  final String externalContent;

  static Future<NoteConflictResolution?> show(
    BuildContext context, {
    required String noteTitle,
    required String baseContent,
    required String localContent,
    required String externalContent,
  }) {
    return showDialog<NoteConflictResolution>(
      context: context,
      barrierDismissible: false,
      builder: (_) => NoteConflictDialog(
        noteTitle: noteTitle,
        baseContent: baseContent,
        localContent: localContent,
        externalContent: externalContent,
      ),
    );
  }

  @override
  State<NoteConflictDialog> createState() => _NoteConflictDialogState();
}

class _NoteConflictDialogState extends State<NoteConflictDialog> {
  late final rust.ThreeWayMergeResult _merge;
  bool _showDiff = false;

  @override
  void initState() {
    super.initState();
    _merge = rust.vaultMergeThreeWay(
      base: widget.baseContent,
      local: widget.localContent,
      external_: widget.externalContent,
    );
    _showDiff = _merge.hasConflicts;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasConflicts = _merge.hasConflicts;
    final statusColor = hasConflicts
        ? AppTokens.signalRec
        : AppTokens.accentPrimary;

    return Dialog(
      backgroundColor: AppTokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        side: BorderSide(color: AppTokens.borderStrong),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    hasConflicts
                        ? LucideIcons.gitMerge
                        : LucideIcons.gitCompareArrows,
                    size: AppTokens.iconMd,
                    color: statusColor,
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.noteConflictTitle,
                          style: AppTheme.heading(size: 16),
                        ),
                        Text(
                          widget.noteTitle,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      LucideIcons.x,
                      size: AppTokens.iconSm,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.space3),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space3,
                  vertical: AppTokens.space2,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        hasConflicts
                            ? l10n.noteConflictCount(_merge.conflictCount)
                            : l10n.noteConflictAutoMergeReady,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkPrimary,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => setState(() => _showDiff = !_showDiff),
                      icon: Icon(
                        _showDiff ? LucideIcons.chevronUp : LucideIcons.diff,
                        size: AppTokens.iconXs,
                      ),
                      label: Text(
                        _showDiff
                            ? l10n.noteConflictHideDiff
                            : l10n.noteConflictViewDiff,
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight: FontWeight.w600,
                          color: AppTokens.accentPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_showDiff) ...[
                const SizedBox(height: AppTokens.space3),
                Flexible(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppTokens.canvas,
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      border: Border.all(color: AppTokens.borderSubtle),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(AppTokens.space3),
                      itemCount: _merge.hunks.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppTokens.space2),
                      itemBuilder: (context, index) =>
                          _buildHunkCard(_merge.hunks[index], l10n),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppTokens.space4),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                alignment: WrapAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(
                      const NoteConflictResolution(
                        choice: NoteConflictChoice.reloadExternal,
                      ),
                    ),
                    child: Text(l10n.noteConflictReload),
                  ),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(
                      const NoteConflictResolution(
                        choice: NoteConflictChoice.keepLocal,
                      ),
                    ),
                    child: Text(l10n.noteConflictKeep),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(
                      NoteConflictResolution(
                        choice: hasConflicts
                            ? NoteConflictChoice.mergeWithMarkers
                            : NoteConflictChoice.autoMerge,
                        mergedContent: _merge.merged,
                      ),
                    ),
                    child: Text(
                      hasConflicts
                          ? l10n.noteConflictMergeWithMarkers
                          : l10n.noteConflictAutoMerge,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHunkCard(rust.MergeHunk hunk, AppLocalizations l10n) {
    switch (hunk.kind) {
      case rust.MergeHunkKind.equal:
        final lines = hunk.localText.split('\n');
        final preview = lines.length > 3
            ? '${lines.first}\n… (${lines.length - 2} lines)\n${lines.last}'
            : hunk.localText;
        return Text(
          preview,
          style: AppTheme.mono(size: 12, color: AppTokens.inkMuted),
        );
      case rust.MergeHunkKind.localOnly:
        return _diffBlock(
          label: l10n.noteConflictLocalLabel,
          text: hunk.localText,
          accent: AppTokens.accentPrimary,
        );
      case rust.MergeHunkKind.externalOnly:
        return _diffBlock(
          label: l10n.noteConflictExternalLabel,
          text: hunk.externalText,
          accent: AppTokens.inkSecondary,
        );
      case rust.MergeHunkKind.conflict:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _diffBlock(
              label: l10n.noteConflictLocalLabel,
              text: hunk.localText,
              accent: AppTokens.signalRec,
            ),
            const SizedBox(height: AppTokens.space1),
            _diffBlock(
              label: l10n.noteConflictExternalLabel,
              text: hunk.externalText,
              accent: AppTokens.inkSecondary,
            ),
          ],
        );
    }
  }

  Widget _diffBlock({
    required String label,
    required String text,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.all(AppTokens.space2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppTokens.radiusXs),
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              weight: FontWeight.w600,
              color: accent,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(
            text.isEmpty ? '(empty)' : text,
            style: AppTheme.mono(size: 12, color: AppTokens.inkPrimary),
          ),
        ],
      ),
    );
  }
}
