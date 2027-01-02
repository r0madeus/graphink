part of 'note_drawer.dart';

extension _NoteDrawerSelectionDictionary on NoteDrawerState {
  /// Transforms Obsidian wikilinks and image embeds into standard Markdown links
  /// so [MarkdownBody] renders clickable concept jumps and local images.
  String _prepareMarkdownForReading(String body, String vaultRoot) {
    var processed = body.replaceAllMapped(NoteDrawerState._imageEmbedPattern, (
      match,
    ) {
      final rawPath = match.group(1)?.trim() ?? '';
      return '![]($rawPath)';
    });

    processed = processed.replaceAllMapped(NoteDrawerState._wikilinkPattern, (
      match,
    ) {
      final inner = match.group(1)?.trim() ?? '';
      if (inner.isEmpty) return match.group(0)!;
      final parts = inner.split('|');
      final fullTarget = parts.first.trim();
      final baseTarget = fullTarget.split('#').first.trim();
      final display = parts.length > 1 ? parts[1].trim() : fullTarget;
      final encoded = Uri.encodeComponent(
        fullTarget.contains('#') ? fullTarget : baseTarget,
      );
      return '[$display](locus://note/$encoded)';
    });

    // Convert standalone [mm:ss] or [hh:mm:ss] tokens into clickable media
    // seek links (skipping markdown links `[text](url)` and footnotes `[^1]`).
    processed = processed.replaceAllMapped(
      RegExp(r'(?<!\!)\[(\d{1,2}:\d{2}(?::\d{2})?)\](?!\()'),
      (match) {
        final raw = match.group(1)!;
        final sec = MediaService.parseTimestampSeconds(raw);
        if (sec == null) return match.group(0)!;
        return '[$raw](locus://timestamp/$sec)';
      },
    );

    return processed;
  }

  File? _resolveLocalImage(String rawSrc, String vaultRoot, String notePath) {
    if (rawSrc.startsWith('http://') || rawSrc.startsWith('https://')) {
      return null;
    }
    final cleaned = Uri.decodeFull(rawSrc);
    if (p.isAbsolute(cleaned)) {
      final file = File(cleaned);
      if (file.existsSync()) return file;
    }

    if (notePath.isNotEmpty) {
      final sibling = File(p.join(p.dirname(notePath), cleaned));
      if (sibling.existsSync()) return sibling;
    }

    if (vaultRoot.isNotEmpty) {
      final fromRoot = File(p.join(vaultRoot, cleaned));
      if (fromRoot.existsSync()) return fromRoot;

      final fromAttachments = File(
        p.join(vaultRoot, 'attachments', p.basename(cleaned)),
      );
      if (fromAttachments.existsSync()) return fromAttachments;
    }
    return null;
  }

  String? _selectedTextForDictionary() {
    if (!widget.controller.isEditing) return null;
    final text = _activeText;
    final selection = _activeSelection;
    if (!selection.isValid || selection.isCollapsed) return null;
    final start = selection.start.clamp(0, text.length);
    final end = selection.end.clamp(0, text.length);
    if (end <= start) return null;
    final selected = text.substring(start, end).trim();
    return selected.isEmpty ? null : selected;
  }

  Future<void> _handleDictionaryCommand() async {
    final selected = _selectedTextForDictionary();
    if (selected != null) {
      await _lookupDictionary(selected);
      return;
    }
    _openDictionarySearch();
  }

  void _openDictionarySearch() {
    _updateState(() {
      _dictionaryOpen = true;
      _dictionarySearchMode = true;
      _dictionaryResult = null;
      _dictionaryAnchor = null;
      _dictionarySearchController.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _dictionaryOpen && _dictionarySearchMode) {
        _dictionarySearchFocus.requestFocus();
      }
    });
  }

  Offset? _toDictionaryLocal(Offset? global) {
    if (global == null) return null;
    final render = _dictionaryStackKey.currentContext?.findRenderObject();
    if (render is! RenderBox || !render.hasSize) return null;
    return render.globalToLocal(global);
  }

  Future<void> _lookupDictionary(
    String rawText, {
    Offset? globalAnchor,
    bool keepSearchField = false,
  }) async {
    final query = rawText.trim();
    if (query.isEmpty) {
      if (keepSearchField) {
        _updateState(() {
          _dictionaryOpen = true;
          _dictionarySearchMode = true;
          _dictionaryResult = null;
        });
      }
      return;
    }
    final requestId = ++_dictionaryRequestId;
    _updateState(() {
      _dictionaryOpen = true;
      _dictionarySearchMode = keepSearchField;
      _dictionaryResult = null;
      if (globalAnchor != null) {
        _dictionaryAnchor = _toDictionaryLocal(globalAnchor);
      } else if (!keepSearchField) {
        _dictionaryAnchor = null;
      }
    });
    final result = await DictionaryService.instance.lookup(query);
    if (!mounted || requestId != _dictionaryRequestId) return;
    _updateState(() {
      _dictionaryResult = result;
    });
  }

  void _closeDictionaryLookup() {
    if (!_dictionaryOpen) return;
    _dictionaryRequestId++;
    _updateState(() {
      _dictionaryOpen = false;
      _dictionarySearchMode = false;
      _dictionaryResult = null;
      _dictionaryAnchor = null;
    });
  }

  Offset? _selectionAnchor(
    EditableTextState editable,
    TextSelection selection,
  ) {
    try {
      final boxes = editable.renderEditable.getBoxesForSelection(selection);
      if (boxes.isNotEmpty) {
        final box = boxes.first;
        return editable.renderEditable.localToGlobal(
          Offset(box.left, box.bottom),
        );
      }
    } catch (_) {
      // Fall through to a coarse caret anchor below.
    }
    try {
      final caret = editable.renderEditable.getLocalRectForCaret(
        selection.extent,
      );
      return editable.renderEditable.localToGlobal(caret.bottomLeft);
    } catch (_) {
      return null;
    }
  }

  List<ContextMenuButtonItem> _dictionaryContextMenuItems(
    BuildContext context,
    EditableTextState editable,
  ) {
    final selection = editable.textEditingValue.selection;
    if (!selection.isValid || selection.isCollapsed) {
      return const <ContextMenuButtonItem>[];
    }
    final text = selection.textInside(editable.textEditingValue.text).trim();
    if (text.isEmpty) return const <ContextMenuButtonItem>[];
    final l10n = AppLocalizations.of(context)!;
    final anchor = _selectionAnchor(editable, selection);
    return <ContextMenuButtonItem>[
      ContextMenuButtonItem(
        label: l10n.dictionaryLookupAction,
        onPressed: () {
          editable.hideToolbar();
          unawaited(_lookupDictionary(text, globalAnchor: anchor));
        },
      ),
    ];
  }

  Widget _buildSourceContextMenu(
    BuildContext context,
    EditableTextState editable,
  ) => _buildSelectionContextMenu(context, editable, editing: true);

  Widget _buildSelectionContextMenu(
    BuildContext context,
    EditableTextState editable, {
    required bool editing,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final value = editable.textEditingValue;
    final selection = value.selection;
    final selected =
        selection.isValid &&
            !selection.isCollapsed &&
            selection.end <= value.text.length
        ? value.text.substring(selection.start, selection.end)
        : '';
    final clean = selected.trim();
    final entries = <_SelectionMenuItem>[];
    for (final item in editable.contextMenuButtonItems) {
      final label = item.label;
      final action = item.onPressed;
      if (label == null || label.trim().isEmpty || action == null) continue;
      entries.add(_SelectionMenuItem(label: label, onSelected: action));
    }
    final int? start = editing && selection.isValid ? selection.start : null;
    final int? end = editing && selection.isValid ? selection.end : null;
    if (editing) {
      entries.add(
        _SelectionMenuItem(
          label: l10n.selectionPastePlain,
          icon: LucideIcons.clipboardPaste,
          onSelected: () => unawaited(
            _pastePlainFromClipboard(
              selected,
              selectionStart: start,
              selectionEnd: end,
            ),
          ),
        ),
      );
    }
    if (clean.isNotEmpty) {
      final dictionaryAnchor = _selectionAnchor(editable, selection);
      final suggestions = _suggestLinkedNotes(clean);
      entries.addAll(<_SelectionMenuItem>[
        _SelectionMenuItem(
          label: l10n.dictionaryLookupAction,
          icon: LucideIcons.bookOpen,
          onSelected: () => unawaited(
            _lookupDictionary(clean, globalAnchor: dictionaryAnchor),
          ),
        ),
        _SelectionMenuItem(
          label: l10n.selectionAddLink,
          icon: LucideIcons.link,
          onSelected: () => unawaited(
            _addWikilinkFromSelection(
              selected,
              editing: editing,
              selectionStart: start,
              selectionEnd: end,
            ),
          ),
        ),
        if (suggestions.isNotEmpty)
          _SelectionMenuItem(
            label: l10n.selectionSuggestLinked,
            icon: LucideIcons.sparkles,
            onSelected: () => unawaited(
              _suggestLinkedNoteForSelection(
                selected,
                editing: editing,
                selectionStart: start,
                selectionEnd: end,
              ),
            ),
          ),
        _SelectionMenuItem(
          label: l10n.selectionAddExternalLink,
          icon: LucideIcons.externalLink,
          onSelected: () => unawaited(
            _addExternalLinkFromSelection(
              selected,
              editing: editing,
              selectionStart: start,
              selectionEnd: end,
            ),
          ),
        ),
        _SelectionMenuItem(
          label: l10n.selectionSearchVault,
          icon: LucideIcons.search,
          onSelected: () => widget.controller.openSearchOverlay(query: clean),
        ),
        _SelectionMenuItem(
          label: l10n.extractSelectionToNote,
          icon: LucideIcons.filePlus,
          onSelected: () => unawaited(
            _extractSelectionFlow(
              selected,
              editing: editing,
              selectionStart: start,
              selectionEnd: end,
            ),
          ),
        ),
        _SelectionMenuItem(
          label: l10n.selectionHeadingMenu,
          icon: LucideIcons.heading,
          children: [
            _SelectionMenuItem(
              label: l10n.selectionHeadingNormal,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _transformSelectionLines(
                    s,
                    (line, _) => line.replaceFirst(RegExp(r'^#{1,6}\s+'), ''),
                  ),
                ),
              ),
            ),
            for (final (label, prefix) in <(String, String)>[
              (l10n.mobileH1, '# '),
              (l10n.mobileH2, '## '),
              (l10n.mobileH3, '### '),
            ])
              _SelectionMenuItem(
                label: label,
                onSelected: () => unawaited(
                  _applySelectionTextTransform(
                    selected,
                    editing: editing,
                    selectionStart: start,
                    selectionEnd: end,
                    transform: (s) => _transformSelectionLines(
                      s,
                      (line, _) =>
                          '$prefix${line.replaceFirst(RegExp(r'^#{1,6}\s+'), '')}',
                    ),
                  ),
                ),
              ),
          ],
        ),
        _SelectionMenuItem(
          label: l10n.selectionFormatMenu,
          icon: LucideIcons.bold,
          children: [
            _SelectionMenuItem(
              label: l10n.selectionFormatBold,
              icon: LucideIcons.bold,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _wrapSelectionText(s, '**'),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatItalic,
              icon: LucideIcons.italic,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _wrapSelectionText(s, '*'),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatStrike,
              icon: LucideIcons.strikethrough,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _wrapSelectionText(s, '~~'),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatCode,
              icon: LucideIcons.code,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _wrapSelectionText(s, '`'),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatQuote,
              icon: LucideIcons.textQuote,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _transformSelectionLines(
                    s,
                    (line, _) =>
                        line.startsWith('> ') ? line.substring(2) : '> $line',
                  ),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatBulletList,
              icon: LucideIcons.list,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _prefixSelectionLines(s, '- '),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatNumberedList,
              icon: LucideIcons.listOrdered,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _transformSelectionLines(
                    s,
                    (line, i) =>
                        '${i + 1}. '
                        '${line.replaceFirst(RegExp(r'^(\d+\.\s+|[-*+]\s+\[[ xX]\]\s+|[-*+]\s+)'), '')}',
                  ),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatTaskList,
              icon: LucideIcons.listChecks,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _prefixSelectionLines(s, '- [ ] '),
                ),
              ),
            ),
          ],
        ),
        _SelectionMenuItem(
          label: l10n.selectionInsertMenu,
          icon: LucideIcons.plus,
          children: [
            _SelectionMenuItem(
              label: l10n.selectionInsertCallout,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) =>
                      '> [!note]\n${_transformSelectionLines(s, (line, _) => '> $line')}',
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionInsertMath,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => '\$\$\n$s\n\$\$',
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionInsertTable,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => '| ${s.replaceAll('\n', ' ')} |\n| --- |',
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionInsertCodeBlock,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => '```\n$s\n```',
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionInsertDivider,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => '$s\n\n---',
                ),
              ),
            ),
          ],
        ),
      ]);
    }
    return _SelectionMenuOverlay(
      anchor: editable.contextMenuAnchors.primaryAnchor,
      entries: entries,
      onDismiss: editable.hideToolbar,
    );
  }

  String _transformSelectionLines(
    String source,
    String Function(String line, int index) transform,
  ) {
    final lines = source.split('\n');
    return [for (var i = 0; i < lines.length; i++) transform(lines[i], i)]
        .join('\n');
  }

  String _prefixSelectionLines(String source, String prefix) {
    return _transformSelectionLines(
      source,
      (line, _) => line.trim().isEmpty ? line : '$prefix$line',
    );
  }

  String _wrapSelectionText(String source, String token) {
    if (source.startsWith(token) &&
        source.endsWith(token) &&
        source.length >= token.length * 2) {
      return source.substring(token.length, source.length - token.length);
    }
    return '$token$source$token';
  }

  List<NoteDocument> _suggestLinkedNotes(String selected) {
    final q = selected.toLowerCase();
    final words = q
        .split(RegExp(r'\s+'))
        .where((word) => word.length >= 3)
        .toList(growable: false);
    final currentPath = widget.controller.selectedNode?.note?.relativePath;
    final scored = <({NoteDocument note, int score})>[];
    for (final note in widget.controller.snapshot.notes) {
      if (note.relativePath == currentPath) continue;
      final title = note.title.toLowerCase();
      var score = 0;
      if (title == q) score += 100;
      if (title.contains(q) || q.contains(title)) score += 40;
      for (final alias in note.aliases) {
        final a = alias.toLowerCase();
        if (a == q) score += 80;
        if (a.contains(q) || q.contains(a)) score += 25;
      }
      for (final word in words) {
        if (title.contains(word)) score += 10;
        if (note.tags.any((tag) => tag.toLowerCase() == word)) score += 6;
        if (note.body.toLowerCase().contains(word)) score += 2;
      }
      if (score > 0) scored.add((note: note, score: score));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(5).map((entry) => entry.note).toList(growable: false);
  }

  Future<void> _applySelectionTextTransform(
    String selected, {
    required bool editing,
    required int? selectionStart,
    required int? selectionEnd,
    required String Function(String selected) transform,
  }) {
    final replacement = transform(selected);
    return _replaceSelection(
      selected: selected,
      replacement: replacement,
      editing: editing,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
  }

  Future<void> _replaceSelection({
    required String selected,
    required String replacement,
    required bool editing,
    required int? selectionStart,
    required int? selectionEnd,
  }) async {
    if (editing && widget.controller.isEditing) {
      final text = _activeText;
      var start = selectionStart;
      var end = selectionEnd;
      if (start == null ||
          end == null ||
          start < 0 ||
          end > text.length ||
          start > end ||
          text.substring(start, end) != selected) {
        final found = selected.isEmpty ? -1 : text.indexOf(selected);
        if (found == -1) {
          if (mounted) {
            _showComposerNotice(
              AppLocalizations.of(context)!.selectionSourceNotFound,
            );
          }
          return;
        }
        start = found;
        end = found + selected.length;
      }
      final updated = text.replaceRange(start, end, replacement);
      _lastObservedText = updated;
      _setActiveValue(
        updated,
        TextSelection.collapsed(offset: start + replacement.length),
      );
      if (mounted) _updateState(() {});
      await _saveEdit(exitEditMode: false);
      return;
    }
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    final raw = note.rawContent;
    var needle = selected;
    var index = needle.isEmpty ? -1 : raw.indexOf(needle);
    if (index == -1) {
      needle = selected.trim();
      index = needle.isEmpty ? -1 : raw.indexOf(needle);
    }
    if (index == -1) {
      if (mounted) {
        _showComposerNotice(
          AppLocalizations.of(context)!.selectionSourceNotFound,
        );
      }
      return;
    }
    final updated = raw.replaceRange(index, index + needle.length, replacement);
    await widget.controller.saveSelectedNote(updated, exitEditMode: false);
  }

  Future<void> _pastePlainFromClipboard(
    String selected, {
    int? selectionStart,
    int? selectionEnd,
  }) async {
    if (!widget.controller.isEditing) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;
    await _replaceSelection(
      selected: selected,
      replacement: text,
      editing: true,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
  }

  Future<String?> _promptSelectionText({
    required String title,
    required String label,
    required String initial,
  }) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          title,
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: controller,
            autofocus: true,
            style: AppTheme.ui(size: AppTokens.textMeta),
            decoration: InputDecoration(labelText: label),
            onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(AppLocalizations.of(context)!.confirmLabel),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), controller.dispose);
    if (result == null || result.trim().isEmpty) return null;
    return result.trim();
  }

  Future<void> _addWikilinkFromSelection(
    String selected, {
    required bool editing,
    required int? selectionStart,
    required int? selectionEnd,
  }) async {
    final clean = selected.trim();
    if (clean.isEmpty) return;
    final name = await _promptSelectionText(
      title: AppLocalizations.of(context)!.linkNoteDialogTitle,
      label: AppLocalizations.of(context)!.linkNoteDialogLabel,
      initial: clean.replaceAll(RegExp(r'\s+'), ' '),
    );
    if (name == null || !mounted) return;
    final controller = widget.controller;
    final existing = controller.snapshot.notes
        .where(
          (note) =>
              note.title.toLowerCase() == name.toLowerCase() ||
              note.relativePath.toLowerCase() == name.toLowerCase() ||
              note.relativePath.toLowerCase() == '${name.toLowerCase()}.md' ||
              note.aliases.any(
                (alias) => alias.toLowerCase() == name.toLowerCase(),
              ),
        )
        .firstOrNull;
    final linkTitle = existing?.title ?? name;
    final replacement = linkTitle.toLowerCase() == clean.toLowerCase()
        ? '[[$linkTitle]]'
        : '[[$linkTitle|$clean]]';
    await _replaceSelection(
      selected: selected,
      replacement: replacement,
      editing: editing,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
    if (existing == null) {
      try {
        await controller.createNote(
          title: name,
          initialBody: '# $name\n\n',
          openDrawer: false,
          select: false,
        );
      } catch (_) {
        // The link remains valid even if the note file could not be created.
      }
    }
  }

  Future<void> _addExternalLinkFromSelection(
    String selected, {
    required bool editing,
    required int? selectionStart,
    required int? selectionEnd,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final clean = selected.trim();
    if (clean.isEmpty) return;
    final urlController = TextEditingController();
    final labelController = TextEditingController(text: clean);
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          l10n.externalLinkDialogTitle,
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: urlController,
                autofocus: true,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  labelText: l10n.externalLinkUrlLabel,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              TextField(
                controller: labelController,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  labelText: l10n.externalLinkTextLabel,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () {
              final url = urlController.text.trim();
              if (url.isEmpty) return;
              Navigator.of(dialogContext)
                  .pop((url, labelController.text.trim()));
            },
            child: Text(l10n.confirmLabel),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      urlController.dispose,
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      labelController.dispose,
    );
    if (result == null || !mounted) return;
    final url = result.$1;
    final label = result.$2.isEmpty ? clean : result.$2;
    final destination = url.contains('://') ? url : 'https://$url';
    await _replaceSelection(
      selected: selected,
      replacement: '[$label]($destination)',
      editing: editing,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
  }

  Future<void> _suggestLinkedNoteForSelection(
    String selected, {
    required bool editing,
    required int? selectionStart,
    required int? selectionEnd,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final suggestions = _suggestLinkedNotes(selected.trim());
    if (suggestions.isEmpty) {
      _showComposerNotice(l10n.linkedNoteNoSuggestions);
      return;
    }
    final choice = await showDialog<NoteDocument>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          l10n.linkedNoteSuggestionsTitle,
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        children: [
          for (final note in suggestions)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(note),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.fileText,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Expanded(
                    child: Text(
                      note.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(size: AppTokens.textMeta),
                    ),
                  ),
                  if (note.folder.isNotEmpty)
                    Text(
                      note.folder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final clean = selected.trim();
    final replacement = choice.title.toLowerCase() == clean.toLowerCase()
        ? '[[${choice.title}]]'
        : '[[${choice.title}|$clean]]';
    await _replaceSelection(
      selected: selected,
      replacement: replacement,
      editing: editing,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
  }

  Widget _buildDictionarySearchField(AppLocalizations l10n) {
    return TextField(
      controller: _dictionarySearchController,
      focusNode: _dictionarySearchFocus,
      autofocus: true,
      textInputAction: TextInputAction.search,
      style: AppTheme.ui(size: AppTokens.textBody, color: AppTokens.inkPrimary),
      decoration: InputDecoration(
        hintText: l10n.dictionarySearchHint,
        hintStyle: AppTheme.ui(
          size: AppTokens.textBody,
          color: AppTokens.inkMuted,
        ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: AppTokens.space2,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide(color: AppTokens.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide(color: AppTokens.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide(color: AppTokens.accentPrimary, width: 1.5),
        ),
      ),
      onSubmitted: (value) =>
          unawaited(_lookupDictionary(value, keepSearchField: true)),
    );
  }

  Widget _buildDictionaryLayer(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final reducedMotion =
        widget.controller.reducedMotion ||
        MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final double cardWidth = math.min<double>(
          DictionaryLookupCard.width,
          math.max(240.0, maxWidth - AppTokens.space6),
        );
        final anchor =
            _dictionaryAnchor ??
            Offset(maxWidth - AppTokens.space6, AppTokens.topBarHeight + 32);
        final double maxCardHeight = math.min(
          420.0,
          math.max(160.0, constraints.maxHeight - AppTokens.space6),
        );
        final double left = (anchor.dx - 24)
            .clamp(
              AppTokens.space3,
              math
                  .max(
                    AppTokens.space3,
                    maxWidth - cardWidth - AppTokens.space3,
                  )
                  .toDouble(),
            )
            .toDouble();
        final belowTop = anchor.dy + AppTokens.space2;
        final belowSpace = constraints.maxHeight - belowTop - AppTokens.space3;
        final aboveSpace = anchor.dy - AppTokens.space3 - AppTokens.space2;
        final placeBelow = belowSpace >= 180 || belowSpace >= aboveSpace;
        final double? top = placeBelow ? belowTop : null;
        final double? bottom = placeBelow
            ? null
            : constraints.maxHeight - anchor.dy + AppTokens.space2;
        final double available = math.max(
          120.0,
          placeBelow ? belowSpace : aboveSpace,
        );
        final card = DictionaryLookupCard(
          key: ValueKey<String>('dictionary-card-$_dictionaryRequestId'),
          result: _dictionaryResult,
          searchField: _dictionarySearchMode
              ? _buildDictionarySearchField(l10n)
              : null,
          onClose: _closeDictionaryLookup,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _closeDictionaryLookup,
                child: const SizedBox.expand(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              bottom: bottom,
              width: cardWidth,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: math.min<double>(maxCardHeight, available),
                ),
                child: TweenAnimationBuilder<double>(
                  key: ValueKey<String>(
                    'dictionary-anim-$_dictionaryRequestId',
                  ),
                  tween: Tween<double>(begin: 0, end: 1),
                  duration: reducedMotion
                      ? Duration.zero
                      : AppTokens.motionMicro,
                  curve: AppTokens.curveStandard,
                  builder: (context, t, child) => Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0, (1 - t) * 4),
                      child: child,
                    ),
                  ),
                  child: card,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
