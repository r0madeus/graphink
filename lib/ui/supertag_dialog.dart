import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/supertags.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Compact editor for `.locus/supertags.json` tag-to-field definitions.
class SupertagManagerDialog extends StatefulWidget {
  const SupertagManagerDialog({required this.vaultRoot, super.key});

  final String vaultRoot;

  @override
  State<SupertagManagerDialog> createState() => _SupertagManagerDialogState();
}

class _SupertagManagerDialogState extends State<SupertagManagerDialog> {
  late Map<String, List<String>> _schemas;
  final TextEditingController _tag = TextEditingController();
  final TextEditingController _fields = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _schemas = SupertagService.load(widget.vaultRoot);
  }

  @override
  void dispose() {
    _tag.dispose();
    _fields.dispose();
    super.dispose();
  }

  void _addOrUpdate() {
    final tag = _tag.text.trim().replaceFirst(RegExp(r'^#+'), '').toLowerCase();
    if (tag.isEmpty) return;
    final fields = _fields.text
        .split(',')
        .map((f) => f.trim())
        .where((f) => f.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (fields.isEmpty) return;
    setState(() {
      _schemas[tag] = fields;
      _tag.clear();
      _fields.clear();
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    await SupertagService.save(widget.vaultRoot, _schemas);
    if (!mounted) return;
    Navigator.of(context).pop(_schemas);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final entries = _schemas.entries.toList(growable: false)
      ..sort((a, b) => a.key.compareTo(b.key));
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      title: Text(
        l10n.supertagsTitle,
        style: AppTheme.heading(size: AppTokens.textSection),
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.supertagsHint,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
            const SizedBox(height: AppTokens.space3),
            SizedBox(
              height: 220,
              child: entries.isEmpty
                  ? Center(
                      child: Text(
                        l10n.supertagsEmpty,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    )
                  : ListView(
                      children: [
                        for (final entry in entries)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.space2,
                              vertical: AppTokens.space1 + 2,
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
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '#${entry.key}',
                                        style: AppTheme.ui(
                                          size: AppTokens.textMeta,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        entry.value.join(', '),
                                        style: AppTheme.ui(
                                          size: AppTokens.textKicker,
                                          color: AppTokens.inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: l10n.edit,
                                  iconSize: AppTokens.iconXs,
                                  onPressed: () => setState(() {
                                    _tag.text = entry.key;
                                    _fields.text = entry.value.join(', ');
                                  }),
                                  icon: const Icon(LucideIcons.pencil),
                                ),
                                IconButton(
                                  tooltip: l10n.removeProperty,
                                  iconSize: AppTokens.iconXs,
                                  onPressed: () => setState(
                                    () => _schemas.remove(entry.key),
                                  ),
                                  icon: const Icon(LucideIcons.trash2),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: AppTokens.space3),
            TextField(
              controller: _tag,
              style: AppTheme.ui(size: AppTokens.textMeta),
              decoration: InputDecoration(
                labelText: l10n.supertagTagLabel,
                hintText: l10n.supertagTagHint,
                isDense: true,
              ),
            ),
            const SizedBox(height: AppTokens.space2),
            TextField(
              controller: _fields,
              style: AppTheme.ui(size: AppTokens.textMeta),
              decoration: InputDecoration(
                labelText: l10n.supertagFieldsLabel,
                hintText: l10n.supertagFieldsHint,
                isDense: true,
              ),
              onSubmitted: (_) => _addOrUpdate(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() => _schemas = <String, List<String>>{}),
          child: Text(l10n.supertagsClear),
        ),
        TextButton(onPressed: _addOrUpdate, child: Text(l10n.supertagsAdd)),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _saving ? null : () => unawaited(_save()),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
