import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../graph/graph_models.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

String _formatStatsDate(DateTime dt) {
  String two(int n) => n.toString().padLeft(2, '0');
  final local = dt.toLocal();
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

String _formatStatsBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(2)} MB';
}

int noteWordCount(String body) =>
    RegExp(r'\S+').allMatches(body.trim()).length;

int noteCharCount(String body) => body.runes.length;

/// Obsidian-style file statistics dialog shared by the status bar and the
/// note overflow menu.
Future<void> showNoteStatsDialog({
  required BuildContext context,
  required WorkspaceController controller,
  required GraphNode node,
  required AppLocalizations l10n,
}) {
  final note = node.note;
  if (note == null) return Future<void>.value();
  final body = note.body;
  final words = noteWordCount(body);
  final chars = noteCharCount(body);
  final minutes = (words / 200).ceil().clamp(1, 999);
  FileStat? stat;
  if (note.absolutePath.isNotEmpty) {
    try {
      final file = File(note.absolutePath);
      if (file.existsSync()) stat = file.statSync();
    } catch (_) {
      stat = null;
    }
  }
  final backlinks = controller.graph.incoming[node.id]?.length ?? 0;
  final outgoing = controller.graph.outgoing[node.id]?.length ?? 0;
  final rows = <({String label, String value})>[
    (label: l10n.fileStatsWords, value: '$words'),
    (label: l10n.fileStatsCharacters, value: '$chars'),
    (
      label: l10n.fileStatsReadingTime,
      value: l10n.fileStatsReadingMinutes(minutes),
    ),
    (
      label: l10n.fileStatsSize,
      value: stat == null ? '—' : _formatStatsBytes(stat.size),
    ),
    (
      label: l10n.fileStatsCreated,
      value: stat == null ? '—' : _formatStatsDate(stat.changed),
    ),
    (
      label: l10n.fileStatsModified,
      value: _formatStatsDate(stat?.modified ?? note.modifiedAt),
    ),
    (label: l10n.fileStatsBacklinks, value: '$backlinks'),
    (label: l10n.fileStatsOutgoing, value: '$outgoing'),
    (label: l10n.fileStatsPath, value: note.relativePath),
  ];
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        side: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
      ),
      titlePadding: const EdgeInsets.fromLTRB(
        AppTokens.space5,
        AppTokens.space4,
        AppTokens.space5,
        AppTokens.space2,
      ),
      contentPadding: const EdgeInsets.fromLTRB(
        AppTokens.space5,
        AppTokens.space1,
        AppTokens.space5,
        AppTokens.space2,
      ),
      title: Row(
        children: [
          Icon(
            LucideIcons.barChart3,
            size: AppTokens.iconSm,
            color: AppTokens.inkSecondary,
          ),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: Text(
              l10n.fileStatsTitle,
              style: AppTheme.ui(
                size: AppTokens.textSection,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              note.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                weight: FontWeight.w600,
                color: AppTokens.inkSecondary,
              ),
            ),
            const SizedBox(height: AppTokens.space3),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 132,
                      child: Text(
                        row.label,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SelectableText(
                        row.value,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkPrimary,
                          tabular: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l10n.close),
        ),
      ],
    ),
  );
}
