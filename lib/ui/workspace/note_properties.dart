import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../graph/graph_models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/workspace_controller.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';

/// Obsidian-style inline properties panel shown at the top of a note.
class NotePropertiesPanel extends StatelessWidget {
  const NotePropertiesPanel({
    required this.controller,
    required this.node,
    super.key,
  });

  final WorkspaceController controller;
  final GraphNode node;

  String _format(Object? value) {
    if (value is List) return value.join(', ');
    if (value == null) return '';
    return '$value';
  }

  IconData _typeIcon(Object? value) {
    if (value is bool) return LucideIcons.check;
    if (value is num) return LucideIcons.table2;
    if (value is List) return LucideIcons.files;
    return LucideIcons.fileText;
  }

  Future<void> _edit(
    BuildContext context,
    String key,
    Object? currentValue,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final textController = TextEditingController(text: _format(currentValue));
    final isList = currentValue is List;
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(key),
        content: TextField(
          controller: textController,
          autofocus: true,
          maxLines: 2,
          decoration: InputDecoration(labelText: l10n.propertyValue),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(textController.text),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 500),
      textController.dispose,
    );
    if (saved == null) return;
    if (isList) {
      final items = saved
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList();
      await controller.setSelectedNoteProperty(key, items);
    } else if (currentValue is bool) {
      await controller.setSelectedNoteProperty(
        key,
        saved.trim().toLowerCase() == 'true',
      );
    } else if (currentValue is num) {
      await controller.setSelectedNoteProperty(
        key,
        num.tryParse(saved.trim()) ?? saved.trim(),
      );
    } else {
      await controller.setSelectedNoteProperty(key, saved.trim());
    }
  }

  Future<void> _add(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final keyController = TextEditingController();
    final valueController = TextEditingController();
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.newPropertyDialogTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: keyController,
              autofocus: true,
              decoration: InputDecoration(labelText: l10n.propertyKey),
            ),
            const SizedBox(height: AppTokens.space2),
            TextField(
              controller: valueController,
              decoration: InputDecoration(labelText: l10n.propertyValue),
              onSubmitted: (_) => Navigator.of(
                context,
              ).pop((keyController.text.trim(), valueController.text.trim())),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context)
                .pop((keyController.text.trim(), valueController.text.trim())),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 500),
      keyController.dispose,
    );
    Future<void>.delayed(
      const Duration(milliseconds: 500),
      valueController.dispose,
    );
    if (result == null || result.$1.isEmpty) return;
    final value = result.$2.contains(',')
        ? result.$2
              .split(',')
              .map((item) => item.trim())
              .where((item) => item.isNotEmpty)
              .toList()
        : result.$2;
    await controller.setSelectedNoteProperty(result.$1, value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final note = node.note;
    if (note == null) return const SizedBox.shrink();
    final entries = note.frontmatter.entries.toList(growable: false);
    return Container(
      margin: const EdgeInsets.only(bottom: AppTokens.space4),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in entries)
            InkWell(
              onTap: () => _edit(context, entry.key, entry.value),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: AppTokens.space2,
                ),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AppTokens.border, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _typeIcon(entry.value),
                      size: 13,
                      color: AppTokens.inkMuted,
                    ),
                    const SizedBox(width: AppTokens.space2),
                    SizedBox(
                      width: 112,
                      child: Text(
                        entry.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        _format(entry.value),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                    Tooltip(
                      message: l10n.removeProperty,
                      child: InkWell(
                        onTap: () =>
                            controller.removeSelectedNoteProperty(entry.key),
                        child: const Padding(
                          padding: EdgeInsets.all(2),
                          child: Icon(
                            LucideIcons.x,
                            size: 12,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          InkWell(
            onTap: () => _add(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space2,
                vertical: AppTokens.space2,
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.plus,
                    size: 12,
                    color: AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space1),
                  Text(
                    l10n.addProperty,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
