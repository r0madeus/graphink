import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../graph/graph_models.dart';
import '../../core/supertags.dart';
import '../../l10n/app_localizations.dart';
import '../../state/workspace_controller.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';
import '../supertag_dialog.dart';

/// Obsidian-style inline properties panel shown at the top of a note or in the
/// right sidebar. Renders a minimal borderless `+ Add property` trigger when
/// frontmatter is empty, inline boolean switches, flexible columns for narrow
/// sidebars, and safe value editing without comma-to-list corruption.
class NotePropertiesPanel extends StatefulWidget {
  const NotePropertiesPanel({
    required this.controller,
    required this.node,
    super.key,
  });

  final WorkspaceController controller;
  final GraphNode node;

  @override
  State<NotePropertiesPanel> createState() => _NotePropertiesPanelState();
}

class _NotePropertiesPanelState extends State<NotePropertiesPanel> {
  bool _collapsed = false;
  Map<String, List<String>> _schemas = SupertagService.defaultSchemas;

  @override
  void initState() {
    super.initState();
    _schemas = SupertagService.load(widget.controller.snapshot.rootPath);
  }

  @override
  void didUpdateWidget(covariant NotePropertiesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller.snapshot.rootPath !=
        widget.controller.snapshot.rootPath) {
      _schemas = SupertagService.load(widget.controller.snapshot.rootPath);
    }
  }

  Future<void> _manageSupertags(BuildContext context) async {
    final updated = await showDialog<Map<String, List<String>>>(
      context: context,
      builder: (_) =>
          SupertagManagerDialog(vaultRoot: widget.controller.snapshot.rootPath),
    );
    if (updated != null && mounted) {
      setState(() => _schemas = updated);
    }
  }

  Widget _buildMissingFields(
    BuildContext context,
    AppLocalizations l10n,
    List<String> missing,
  ) {
    if (missing.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final field in missing)
          InkWell(
            onTap: () => widget.controller.setSelectedNoteProperty(field, ''),
            hoverColor: AppTokens.hoverBg,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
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
                    LucideIcons.plus,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Expanded(
                    child: Text(
                      field,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.inkSecondary,
                      ),
                    ),
                  ),
                  Text(
                    l10n.supertagAddField,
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
    );
  }

  String _format(Object? value) {
    if (value is List) return value.join(', ');
    if (value == null) return '';
    return '$value';
  }

  IconData _typeIcon(Object? value) {
    if (value is bool) return LucideIcons.squareCheck;
    if (value is num) return LucideIcons.hash;
    if (value is List) return LucideIcons.list;
    return LucideIcons.alignLeft;
  }

  Future<void> _edit(
    BuildContext context,
    String key,
    Object? currentValue,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => _SingleFieldDialog(
        title: key,
        label: l10n.propertyValue,
        initialValue: _format(currentValue),
        cancelLabel: l10n.cancel,
        saveLabel: l10n.save,
      ),
    );
    if (saved == null) return;
    if (currentValue is List) {
      final items = saved
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList();
      await widget.controller.setSelectedNoteProperty(key, items);
    } else if (currentValue is bool) {
      await widget.controller.setSelectedNoteProperty(
        key,
        saved.trim().toLowerCase() == 'true',
      );
    } else if (currentValue is num) {
      await widget.controller.setSelectedNoteProperty(
        key,
        num.tryParse(saved.trim()) ?? saved.trim(),
      );
    } else {
      await widget.controller.setSelectedNoteProperty(key, saved.trim());
    }
  }

  Future<void> _add(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (context) => _AddPropertyDialog(
        title: l10n.newPropertyDialogTitle,
        keyLabel: l10n.propertyKey,
        valueLabel: l10n.propertyValue,
        cancelLabel: l10n.cancel,
        saveLabel: l10n.save,
      ),
    );
    if (result == null) return;
    final cleanKey = result.$1.trim().replaceAll(RegExp(r'[:#\r\n]'), '');
    if (cleanKey.isEmpty) return;
    final rawVal = result.$2.trim();
    final isListKey = cleanKey == 'tags' || cleanKey == 'aliases';
    final Object value = isListKey
        ? rawVal
              .split(',')
              .map((item) => item.trim())
              .where((item) => item.isNotEmpty)
              .toList()
        : rawVal;
    await widget.controller.setSelectedNoteProperty(cleanKey, value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.node.note;
    if (note == null) return const SizedBox.shrink();
    final entries = note.frontmatter.entries.toList(growable: false);
    final missing = SupertagService.missingFieldsForNote(note, _schemas);

    if (entries.isEmpty && missing.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppTokens.space3),
        child: Row(
          children: [
            InkWell(
              onTap: () => _add(context),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: AppTokens.space1 + 2,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.plus,
                      size: AppTokens.iconXs,
                      color: AppTokens.inkMuted,
                    ),
                    const SizedBox(width: AppTokens.space1 + 2),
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
            const Spacer(),
            Tooltip(
              message: l10n.supertagsTitle,
              child: InkWell(
                onTap: () => _manageSupertags(context),
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                hoverColor: AppTokens.hoverBg,
                child: Padding(
                  padding: const EdgeInsets.all(AppTokens.space1 + 2),
                  child: Icon(
                    LucideIcons.tags,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: AppTokens.space3),
      decoration: BoxDecoration(
        color: AppTokens.surface.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _collapsed = !_collapsed),
            hoverColor: AppTokens.hoverBg,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                border: _collapsed
                    ? null
                    : Border(
                        bottom: BorderSide(
                          color: AppTokens.borderSubtle,
                          width: 1,
                        ),
                      ),
              ),
              child: Row(
                children: [
                  Icon(
                    _collapsed
                        ? LucideIcons.chevronRight
                        : LucideIcons.chevronDown,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space1 + 2),
                  Text(
                    l10n.panelProperties,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                  const SizedBox(width: AppTokens.space1 + 2),
                  Text(
                    '(${entries.length})',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w500,
                      color: AppTokens.inkMuted,
                      tabular: true,
                    ),
                  ),
                  const Spacer(),
                  Tooltip(
                    message: l10n.supertagsTitle,
                    child: InkWell(
                      onTap: () => _manageSupertags(context),
                      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                      hoverColor: AppTokens.hoverBg,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          LucideIcons.tags,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!_collapsed) ...[
            for (final entry in entries)
              InkWell(
                onTap: entry.value is bool
                    ? () => widget.controller.setSelectedNoteProperty(
                        entry.key,
                        !(entry.value as bool),
                      )
                    : () => _edit(context, entry.key, entry.value),
                hoverColor: AppTokens.hoverBg,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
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
                        _typeIcon(entry.value),
                        size: AppTokens.iconXs,
                        color: AppTokens.inkMuted,
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Expanded(
                        flex: 4,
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
                      const SizedBox(width: AppTokens.space2),
                      Expanded(
                        flex: 6,
                        child: entry.value is bool
                            ? Align(
                                alignment: Alignment.centerLeft,
                                child: SizedBox(
                                  height: 22,
                                  child: Switch(
                                    value: entry.value as bool,
                                    onChanged: (next) => widget.controller
                                        .setSelectedNoteProperty(
                                          entry.key,
                                          next,
                                        ),
                                  ),
                                ),
                              )
                            : entry.value is List
                            ? Wrap(
                                spacing: AppTokens.space1,
                                runSpacing: AppTokens.space1,
                                children: [
                                  for (final item in entry.value as List)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppTokens.space2,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTokens.elevated.withValues(
                                          alpha: 0.85,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          AppTokens.radiusXs,
                                        ),
                                      ),
                                      child: Text(
                                        '$item',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTheme.ui(
                                          size: AppTokens.textKicker,
                                          color: AppTokens.inkPrimary,
                                        ),
                                      ),
                                    ),
                                ],
                              )
                            : Text(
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
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusXs,
                          ),
                          hoverColor: AppTokens.hoverBg,
                          onTap: () => widget.controller
                              .removeSelectedNoteProperty(entry.key),
                          child: Padding(
                            padding: const EdgeInsets.all(AppTokens.space1),
                            child: Icon(
                              LucideIcons.x,
                              size: AppTokens.iconXs,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            _buildMissingFields(context, l10n, missing),
            InkWell(
              onTap: () => _add(context),
              hoverColor: AppTokens.hoverBg,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.plus,
                      size: AppTokens.iconXs,
                      color: AppTokens.inkMuted,
                    ),
                    const SizedBox(width: AppTokens.space1 + 2),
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
        ],
      ),
    );
  }
}

class _SingleFieldDialog extends StatefulWidget {
  const _SingleFieldDialog({
    required this.title,
    required this.label,
    required this.initialValue,
    required this.cancelLabel,
    required this.saveLabel,
  });

  final String title;
  final String label;
  final String initialValue;
  final String cancelLabel;
  final String saveLabel;

  @override
  State<_SingleFieldDialog> createState() => _SingleFieldDialogState();
}

class _SingleFieldDialogState extends State<_SingleFieldDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          child: Text(widget.saveLabel),
        ),
      ],
    );
  }
}

class _AddPropertyDialog extends StatefulWidget {
  const _AddPropertyDialog({
    required this.title,
    required this.keyLabel,
    required this.valueLabel,
    required this.cancelLabel,
    required this.saveLabel,
  });

  final String title;
  final String keyLabel;
  final String valueLabel;
  final String cancelLabel;
  final String saveLabel;

  @override
  State<_AddPropertyDialog> createState() => _AddPropertyDialogState();
}

class _AddPropertyDialogState extends State<_AddPropertyDialog> {
  final TextEditingController _keyCtrl = TextEditingController();
  final TextEditingController _valCtrl = TextEditingController();

  @override
  void dispose() {
    _keyCtrl.dispose();
    _valCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop((_keyCtrl.text.trim(), _valCtrl.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _keyCtrl,
            autofocus: true,
            decoration: InputDecoration(labelText: widget.keyLabel),
          ),
          const SizedBox(height: AppTokens.space2),
          TextField(
            controller: _valCtrl,
            decoration: InputDecoration(labelText: widget.valueLabel),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.saveLabel)),
      ],
    );
  }
}
