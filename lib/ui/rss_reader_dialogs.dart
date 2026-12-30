import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/rss/rss.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Input payload returned by [showRssAddFeedDialog].
class RssAddFeedInput {
  const RssAddFeedInput({
    required this.url,
    required this.folder,
    required this.targetFolder,
    required this.autoSaveMode,
    required this.fetchFullText,
    required this.downloadImages,
  });

  final String url;
  final String folder;
  final String targetFolder;
  final RssAutoSaveMode autoSaveMode;
  final bool fetchFullText;
  final bool downloadImages;
}

/// Shows a dialog to add a new RSS/Atom/JSON Feed or website URL.
Future<RssAddFeedInput?> showRssAddFeedDialog(
  BuildContext context, {
  String defaultTargetFolder = 'Inbox/RSS',
}) {
  return showDialog<RssAddFeedInput>(
    context: context,
    builder: (ctx) => _AddFeedDialog(defaultTargetFolder: defaultTargetFolder),
  );
}

class _AddFeedDialog extends StatefulWidget {
  const _AddFeedDialog({required this.defaultTargetFolder});

  final String defaultTargetFolder;

  @override
  State<_AddFeedDialog> createState() => _AddFeedDialogState();
}

class _AddFeedDialogState extends State<_AddFeedDialog> {
  final _urlCtrl = TextEditingController();
  final _folderCtrl = TextEditingController();
  late final TextEditingController _targetCtrl;
  RssAutoSaveMode _mode = RssAutoSaveMode.manual;
  bool _fetchFullText = false;
  bool _downloadImages = false;

  @override
  void initState() {
    super.initState();
    _targetCtrl = TextEditingController(text: widget.defaultTargetFolder);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _folderCtrl.dispose();
    _targetCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        side: BorderSide(color: AppTokens.borderSubtle),
      ),
      title: Text(
        l10n.rssAddFeed,
        style: AppTheme.heading(size: AppTokens.textSection),
      ),
      content: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 96).clamp(240.0, 440.0),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _urlCtrl,
                autofocus: true,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: InputDecoration(
                  hintText: l10n.rssFeedUrlHint,
                  prefixIcon: const Icon(LucideIcons.rss, size: AppTokens.iconSm),
                ),
              ),
              const SizedBox(height: AppTokens.space4),
              TextField(
                controller: _folderCtrl,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: InputDecoration(
                  hintText: l10n.rssFolderHint,
                  prefixIcon: const Icon(
                    LucideIcons.folder,
                    size: AppTokens.iconSm,
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.space4),
              DropdownButtonFormField<RssAutoSaveMode>(
                initialValue: _mode,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: InputDecoration(labelText: l10n.rssAutoSaveMode),
                items: [
                  DropdownMenuItem(
                    value: RssAutoSaveMode.manual,
                    child: Text(l10n.rssModeManual),
                  ),
                  DropdownMenuItem(
                    value: RssAutoSaveMode.starToVault,
                    child: Text(l10n.rssModeStar),
                  ),
                  DropdownMenuItem(
                    value: RssAutoSaveMode.ruleBased,
                    child: Text(l10n.rssModeRules),
                  ),
                  DropdownMenuItem(
                    value: RssAutoSaveMode.dailyDigest,
                    child: Text(l10n.rssModeDigest),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _mode = v);
                },
              ),
              const SizedBox(height: AppTokens.space4),
              TextField(
                controller: _targetCtrl,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: InputDecoration(
                  hintText: l10n.rssTargetFolderHint,
                  prefixIcon: const Icon(
                    LucideIcons.folderInput,
                    size: AppTokens.iconSm,
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              CheckboxListTile(
                value: _fetchFullText,
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  l10n.rssFetchFullTextOpt,
                  style: AppTheme.ui(size: AppTokens.textMeta),
                ),
                onChanged: (v) => setState(() => _fetchFullText = v == true),
              ),
              CheckboxListTile(
                value: _downloadImages,
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  l10n.rssDownloadImagesOpt,
                  style: AppTheme.ui(size: AppTokens.textMeta),
                ),
                onChanged: (v) => setState(() => _downloadImages = v == true),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            final url = _urlCtrl.text.trim();
            if (url.isEmpty) return;
            Navigator.of(context).pop(
              RssAddFeedInput(
                url: url,
                folder: _folderCtrl.text.trim(),
                targetFolder: _targetCtrl.text.trim().isEmpty
                    ? widget.defaultTargetFolder
                    : _targetCtrl.text.trim(),
                autoSaveMode: _mode,
                fetchFullText: _fetchFullText,
                downloadImages: _downloadImages,
              ),
            );
          },
          child: Text(l10n.rssAddFeed),
        ),
      ],
    );
  }
}

/// Shows the automation rules manager dialog; returns the updated rule list
/// when saved, or `null` if cancelled.
Future<List<RssRule>?> showRssRulesDialog(
  BuildContext context, {
  required List<RssRule> initialRules,
}) {
  return showDialog<List<RssRule>>(
    context: context,
    builder: (ctx) => _RulesManagerDialog(initialRules: initialRules),
  );
}

class _RulesManagerDialog extends StatefulWidget {
  const _RulesManagerDialog({required this.initialRules});

  final List<RssRule> initialRules;

  @override
  State<_RulesManagerDialog> createState() => _RulesManagerDialogState();
}

class _RulesManagerDialogState extends State<_RulesManagerDialog> {
  late List<RssRule> _rules;
  final _nameCtrl = TextEditingController();
  final _patternCtrl = TextEditingController();
  final _folderCtrl = TextEditingController(text: 'Inbox/RSS');
  final _tagsCtrl = TextEditingController(text: 'rss');
  bool _isRegex = false;
  RssRuleAction _action = RssRuleAction.saveNote;

  @override
  void initState() {
    super.initState();
    _rules = List<RssRule>.from(widget.initialRules);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _patternCtrl.dispose();
    _folderCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  void _addRule() {
    final pattern = _patternCtrl.text.trim();
    if (pattern.isEmpty) return;
    final name = _nameCtrl.text.trim().isEmpty ? pattern : _nameCtrl.text.trim();
    final tags = _tagsCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    setState(() {
      _rules.add(
        RssRule(
          id: 'rule-${DateTime.now().microsecondsSinceEpoch}',
          name: name,
          pattern: pattern,
          isRegex: _isRegex,
          targetFolder: _folderCtrl.text.trim().isEmpty
              ? 'Inbox/RSS'
              : _folderCtrl.text.trim(),
          tags: tags.isEmpty ? const <String>['rss'] : tags,
          action: _action,
        ),
      );
      _nameCtrl.clear();
      _patternCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        side: BorderSide(color: AppTokens.borderSubtle),
      ),
      title: Text(
        l10n.rssRules,
        style: AppTheme.heading(size: AppTokens.textSection),
      ),
      content: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 96).clamp(240.0, 500.0),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_rules.isNotEmpty) ...[
                for (var i = 0; i < _rules.length; i++)
                  Container(
                    margin: const EdgeInsets.only(bottom: AppTokens.space2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space3,
                      vertical: AppTokens.space2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTokens.surface,
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      border: Border.all(color: AppTokens.borderSubtle),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _rules[i].name,
                                style: AppTheme.ui(
                                  size: AppTokens.textMeta,
                                  weight: FontWeight.w600,
                                  color: AppTokens.inkPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_rules[i].isRegex ? 'regex: ' : ''}${_rules[i].pattern} → ${_rules[i].targetFolder}',
                                style: AppTheme.ui(
                                  size: AppTokens.textKicker,
                                  color: AppTokens.inkMuted,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            LucideIcons.trash2,
                            size: AppTokens.iconSm,
                          ),
                          onPressed: () => setState(() => _rules.removeAt(i)),
                        ),
                      ],
                    ),
                  ),
                Divider(height: AppTokens.space4, color: AppTokens.borderSubtle),
              ],
              TextField(
                controller: _nameCtrl,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: InputDecoration(hintText: l10n.rssRuleNameHint),
              ),
              const SizedBox(height: AppTokens.space3),
              TextField(
                controller: _patternCtrl,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: InputDecoration(hintText: l10n.rssRulePatternHint),
              ),
              const SizedBox(height: AppTokens.space3),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _folderCtrl,
                      style: AppTheme.ui(size: AppTokens.textBody),
                      decoration: InputDecoration(
                        hintText: l10n.rssTargetFolderHint,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Expanded(
                    child: TextField(
                      controller: _tagsCtrl,
                      style: AppTheme.ui(size: AppTokens.textBody),
                      decoration: InputDecoration(hintText: l10n.rssRuleTagsHint),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.space3),
              Row(
                children: [
                  Checkbox(
                    value: _isRegex,
                    onChanged: (v) => setState(() => _isRegex = v == true),
                  ),
                  Text(
                    l10n.rssRuleRegex,
                    style: AppTheme.ui(size: AppTokens.textMeta),
                  ),
                  const Spacer(),
                  DropdownButton<RssRuleAction>(
                    value: _action,
                    style: AppTheme.ui(size: AppTokens.textMeta),
                    items: [
                      DropdownMenuItem(
                        value: RssRuleAction.saveNote,
                        child: Text(l10n.rssSaveToVault),
                      ),
                      DropdownMenuItem(
                        value: RssRuleAction.dailyDigest,
                        child: Text(l10n.rssModeDigest),
                      ),
                      DropdownMenuItem(
                        value: RssRuleAction.star,
                        child: Text(l10n.rssStar),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _action = v);
                    },
                  ),
                  const SizedBox(width: AppTokens.space2),
                  OutlinedButton.icon(
                    onPressed: _addRule,
                    icon: const Icon(LucideIcons.plus, size: AppTokens.iconXs),
                    label: Text(l10n.rssAddRule),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_rules),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// Shows an OPML 2.0 Import / Export dialog (supports both file picker and
/// raw OPML XML paste/copy).
Future<String?> showRssOpmlDialog(
  BuildContext context, {
  required String currentOpmlExport,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _OpmlDialog(currentOpmlExport: currentOpmlExport),
  );
}

class _OpmlDialog extends StatefulWidget {
  const _OpmlDialog({required this.currentOpmlExport});

  final String currentOpmlExport;

  @override
  State<_OpmlDialog> createState() => _OpmlDialogState();
}

class _OpmlDialogState extends State<_OpmlDialog> {
  final _xmlCtrl = TextEditingController();

  @override
  void dispose() {
    _xmlCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickOpmlFile() async {
    try {
      const group = XTypeGroup(
        label: 'OPML',
        extensions: <String>['opml', 'xml'],
      );
      final file = await openFile(acceptedTypeGroups: const [group]);
      if (file == null) return;
      final content = await File(file.path).readAsString();
      if (!mounted) return;
      setState(() => _xmlCtrl.text = content);
    } catch (_) {
      // Ignore file picker cancellation/unsupported platform errors.
    }
  }

  Future<void> _copyExport() async {
    await Clipboard.setData(ClipboardData(text: widget.currentOpmlExport));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.rssOpmlExport)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        side: BorderSide(color: AppTokens.borderSubtle),
      ),
      title: Text(
        l10n.rssOpml,
        style: AppTheme.heading(size: AppTokens.textSection),
      ),
      content: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 96).clamp(240.0, 480.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _pickOpmlFile,
                  icon: const Icon(LucideIcons.upload, size: AppTokens.iconXs),
                  label: Text(l10n.rssOpmlImport),
                ),
                const SizedBox(width: AppTokens.space2),
                OutlinedButton.icon(
                  onPressed: _copyExport,
                  icon: const Icon(
                    LucideIcons.download,
                    size: AppTokens.iconXs,
                  ),
                  label: Text(l10n.rssOpmlExport),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.space4),
            TextField(
              controller: _xmlCtrl,
              maxLines: 8,
              style: AppTheme.mono(size: AppTokens.textMeta),
              decoration: const InputDecoration(
                hintText: '<opml version="2.0">...</opml>',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            final xml = _xmlCtrl.text.trim();
            if (xml.isEmpty) return;
            Navigator.of(context).pop(xml);
          },
          child: Text(l10n.rssOpmlImport),
        ),
      ],
    );
  }
}

/// Shows a dialog letting the user trim/edit a quote excerpt from an article
/// before inserting it into the active note or `Inbox/`.
Future<String?> showRssQuoteDialog(
  BuildContext context, {
  required String initialExcerpt,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _QuoteDialog(initialExcerpt: initialExcerpt),
  );
}

class _QuoteDialog extends StatefulWidget {
  const _QuoteDialog({required this.initialExcerpt});

  final String initialExcerpt;

  @override
  State<_QuoteDialog> createState() => _QuoteDialogState();
}

class _QuoteDialogState extends State<_QuoteDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialExcerpt);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        side: BorderSide(color: AppTokens.borderSubtle),
      ),
      title: Text(
        l10n.rssQuoteDialogTitle,
        style: AppTheme.heading(size: AppTokens.textSection),
      ),
      content: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 96).clamp(240.0, 460.0),
        child: TextField(
          controller: _ctrl,
          maxLines: 6,
          autofocus: true,
          style: AppTheme.ui(size: AppTokens.textBody, height: 1.5),
          decoration: InputDecoration(
            hintText: l10n.rssQuoteHint,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            final text = _ctrl.text.trim();
            if (text.isEmpty) return;
            Navigator.of(context).pop(text);
          },
          child: Text(l10n.rssSendQuote),
        ),
      ],
    );
  }
}
