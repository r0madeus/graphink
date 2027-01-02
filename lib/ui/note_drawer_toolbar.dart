part of 'note_drawer.dart';

extension NoteDrawerToolbar on NoteDrawerState {
  void _onRelationTargetChanged() {
    if (_isAddingRelation && mounted) {
      _updateState(() {});
    }
  }

  List<GraphNode> _matchingConcepts(String query, {int limit = 6}) {
    final currentId = widget.controller.selectedNodeId;
    final q = query.trim().toLowerCase();
    final candidates = widget.controller.graph.nodes.values
        .where((n) => n.id != currentId)
        .toList(growable: false);

    if (q.isEmpty) {
      candidates.sort((a, b) => b.degree.compareTo(a.degree));
      return candidates.take(limit).toList(growable: false);
    }

    final prefix = <GraphNode>[];
    final contains = <GraphNode>[];
    for (final node in candidates) {
      final names = <String>[
        node.label.toLowerCase(),
        ...?node.note?.aliases.map((alias) => alias.toLowerCase()),
      ];
      if (names.any((name) => name.startsWith(q))) {
        prefix.add(node);
      } else if (names.any((name) => name.contains(q))) {
        contains.add(node);
      }
    }
    return <GraphNode>[
      ...prefix,
      ...contains,
    ].take(limit).toList(growable: false);
  }

  void _applyWikilinkSuggestion(({String label, String insert}) target) {
    final start = _wikilinkStartOffset;
    final sel = _activeSelection;
    if (start == null || !sel.isValid) return;

    final text = _activeText;
    final cursor = sel.baseOffset.clamp(start, text.length);
    final end =
        (cursor + 2 <= text.length &&
            text.substring(cursor, cursor + 2) == ']]')
        ? cursor + 2
        : cursor;
    final replacement = '[[${target.insert}]]';
    final updated = text.replaceRange(start, end, replacement);
    final nextCursor = start + replacement.length;
    _updateState(() {
      _wikilinkStartOffset = null;
      _wikilinkQuery = '';
      _activeSuggestionIndex = 0;
    });
    _setActiveValue(updated, TextSelection.collapsed(offset: nextCursor));
  }

  List<({String label, String insert})> _linkSuggestions(
    String query, {
    int limit = 6,
  }) {
    final trimmed = query.trim();
    if (!trimmed.contains('#')) {
      return _matchingConcepts(trimmed, limit: limit)
          .map((node) => (label: node.label, insert: node.label))
          .toList(growable: false);
    }
    final hashIndex = trimmed.indexOf('#');
    final noteQuery = trimmed.substring(0, hashIndex).trim();
    final afterHash = trimmed.substring(hashIndex + 1);
    final vaultWide = noteQuery.isEmpty && afterHash.startsWith('#');
    final sectionQuery = (vaultWide ? afterHash.substring(1) : afterHash)
        .trim();
    final isBlock = sectionQuery.startsWith('^');
    final needle = (isBlock ? sectionQuery.substring(1) : sectionQuery)
        .toLowerCase();
    final notes = <NoteDocument>[];
    if (noteQuery.isEmpty) {
      final current = widget.controller.selectedNode?.note;
      if (current != null) notes.add(current);
      if (vaultWide) {
        for (final note in widget.controller.snapshot.notes) {
          if (current == null || note.relativePath != current.relativePath) {
            notes.add(note);
          }
        }
      }
    } else {
      final nodeId = widget.controller.graph.findNodeByQuery(noteQuery);
      final note = nodeId == null
          ? null
          : widget.controller.graph.nodes[nodeId]?.note;
      if (note != null) notes.add(note);
    }
    final sameNoteOnly = noteQuery.isEmpty && !vaultWide;
    final results = <({String label, String insert})>[];
    for (final note in notes) {
      final rawLines = note.body.split('\n');
      var inCodeFence = false;
      for (final rawLine in rawLines) {
        final trimmedLine = rawLine.trim();
        if (trimmedLine.startsWith('```') || trimmedLine.startsWith('~~~')) {
          inCodeFence = !inCodeFence;
          continue;
        }
        if (inCodeFence) continue;
        if (isBlock) {
          final match = RegExp(r'\^([A-Za-z0-9-]+)\s*$').firstMatch(rawLine);
          if (match == null) continue;
          final id = match.group(1)!;
          if (needle.isEmpty || id.toLowerCase().contains(needle)) {
            final prefix = sameNoteOnly ? '#^' : '${note.title}#^';
            results.add((label: '^$id', insert: '$prefix$id'));
          }
        } else {
          final match = RegExp(r'^#{1,6}\s+(.+)$').firstMatch(trimmedLine);
          if (match == null) continue;
          final heading = match.group(1)!.trim();
          if (needle.isEmpty || heading.toLowerCase().contains(needle)) {
            results.add((
              label: sameNoteOnly ? heading : '${note.title} › $heading',
              insert: sameNoteOnly ? '#$heading' : '${note.title}#$heading',
            ));
          }
        }
        if (results.length >= limit) break;
      }
      if (results.length >= limit) break;
    }
    return results.take(limit).toList(growable: false);
  }

  void _insertSnippet(String snippet, {int cursorOffsetFromEnd = 0}) {
    final text = _activeText;
    final sel = _activeSelection;
    final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final end = sel.isValid ? sel.end.clamp(0, text.length) : text.length;

    final updated = text.replaceRange(start, end, snippet);
    final nextCursor = (start + snippet.length - cursorOffsetFromEnd).clamp(
      0,
      updated.length,
    );

    _setActiveValue(updated, TextSelection.collapsed(offset: nextCursor));
  }

  /// Public toolbar hooks used by the mobile shell's editor toolbar.
  void toolbarInsertLink() => _insertSnippet('[[');

  void toolbarInsertTask() => _insertSnippet('- [ ] ');

  void toolbarInsertCallout() => _insertSnippet('> [!note] ');

  void toolbarInsertBold() {
    final text = _activeText;
    final sel = _activeSelection;
    if (sel.isValid && !sel.isCollapsed) {
      final selected = text.substring(sel.start, sel.end);
      final updated = text.replaceRange(sel.start, sel.end, '**$selected**');
      _setActiveValue(
        updated,
        TextSelection.collapsed(offset: sel.start + selected.length + 4),
      );
    } else {
      _insertSnippet('****', cursorOffsetFromEnd: 2);
    }
  }

  bool get isLiveMode => _liveMode;
  bool get isRawFrontmatterShown => _showRawFrontmatter;
  bool get isFindOpen => _isFindOpen;

  void toolbarOpenFind() => _updateState(() => _isFindOpen = true);

  void toggleFind() => _updateState(() => _isFindOpen = !_isFindOpen);

  Future<void> openHistory() => _openHistory();

  void toggleRawFrontmatter() => _toggleRawFrontmatter();

  Future<void> pickAndInsertImage() => _pickAndInsertImage();

  void dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  bool get canUndo =>
      _liveMode ? _liveController.canUndo : _sourceUndoController.value.canUndo;

  bool get canRedo =>
      _liveMode ? _liveController.canRedo : _sourceUndoController.value.canRedo;

  void toolbarUndo() {
    if (_liveMode) {
      _liveController.undo();
    } else {
      _sourceUndoController.undo();
    }
  }

  void toolbarRedo() {
    if (_liveMode) {
      _liveController.redo();
    } else {
      _sourceUndoController.redo();
    }
  }

  void toolbarToggleMode() => _setLiveMode(!_liveMode);

  void toolbarInsertAtCursor(String snippet) => _insertSnippet(snippet);

  void toolbarInsertSnippet(String snippet, int cursorOffsetFromEnd) =>
      _insertSnippet(snippet, cursorOffsetFromEnd: cursorOffsetFromEnd);

  /// Toggles a line-start Markdown block prefix (e.g. `# `, `- [ ] `, `> `)
  /// at the start of the active line without losing cursor position.
  void toolbarToggleLinePrefix(String prefix) {
    final text = _activeText;
    final sel = _activeSelection;
    final offset = (sel.isValid ? sel.extentOffset : text.length).clamp(
      0,
      text.length,
    );
    final lineStart = offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;
    final rest = text.substring(lineStart);
    if (rest.startsWith(prefix)) {
      final next = text.replaceRange(lineStart, lineStart + prefix.length, '');
      final nextOffset = (offset - prefix.length).clamp(lineStart, next.length);
      _setActiveValue(next, TextSelection.collapsed(offset: nextOffset));
    } else {
      final next = text.replaceRange(lineStart, lineStart, prefix);
      final nextOffset = (offset + prefix.length).clamp(0, next.length);
      _setActiveValue(next, TextSelection.collapsed(offset: nextOffset));
    }
  }

  /// Opens a calm, unified Insert bottom sheet (module media contributions,
  /// image attach, wikilink, typed relations, table, math, callout).
  Future<void> showInsertSheet(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final isRealVault = !widget.controller.snapshot.isSample;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTokens.overlay,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTokens.radiusLg),
        ),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.space4,
              0,
              AppTokens.space4,
              AppTokens.space4,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isRealVault && widget.editorToolbarItems.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppTokens.space2),
                    child: Wrap(
                      spacing: AppTokens.space2,
                      runSpacing: AppTokens.space2,
                      children: [
                        for (final item in widget.editorToolbarItems)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.space2,
                              vertical: AppTokens.space1,
                            ),
                            decoration: BoxDecoration(
                              color: AppTokens.surface,
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusSm,
                              ),
                            ),
                            child: item.builder(
                              sheetCtx,
                              l10n,
                              (snippet) async {
                                Navigator.of(sheetCtx).pop();
                                _insertSnippetAndSave(snippet);
                              },
                              (path) async {
                                Navigator.of(sheetCtx).pop();
                                return insertImageFromPath(path);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (isRealVault)
                  _insertSheetTile(
                    icon: LucideIcons.imagePlus,
                    label: l10n.mobileAttachImage,
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      unawaited(_pickAndInsertImage());
                    },
                  ),
                _insertSheetTile(
                  icon: LucideIcons.link2,
                  label: l10n.quickLinkButton,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet('[[');
                  },
                ),
                _insertSheetTile(
                  icon: LucideIcons.gitBranch,
                  label: '${l10n.relBasis} (basis:: [[]])',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet('basis:: [[');
                  },
                ),
                _insertSheetTile(
                  icon: LucideIcons.alertTriangle,
                  label: '${l10n.relException} (exception:: [[]])',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet('exception:: [[');
                  },
                ),
                _insertSheetTile(
                  icon: LucideIcons.table,
                  label: l10n.slashTable,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet(
                      '| Col 1 | Col 2 |\n| --- | --- |\n|  |  |\n',
                    );
                  },
                ),
                _insertSheetTile(
                  icon: LucideIcons.sigma,
                  label: l10n.mobileMathBlock,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet('\$\$\n\n\$\$', cursorOffsetFromEnd: 3);
                  },
                ),
                _insertSheetTile(
                  icon: LucideIcons.messageSquareText,
                  label: l10n.slashCallout,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet('> [!note] ');
                  },
                ),
                _insertSheetTile(
                  icon: LucideIcons.waypoints,
                  label: l10n.slashMermaid,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet(
                      '```mermaid\nflowchart LR\n  A[Start] --> B[End]\n```',
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _insertSheetTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      ),
      leading: Icon(
        icon,
        size: AppTokens.iconSm,
        color: AppTokens.inkSecondary,
      ),
      title: Text(label, style: AppTheme.ui(size: AppTokens.textBody)),
      onTap: onTap,
    );
  }

  void toolbarWrapSelection(String prefix, [String? suffix]) {
    final endToken = suffix ?? prefix;
    final text = _activeText;
    final sel = _activeSelection;
    if (!sel.isValid) {
      final inserted = '$prefix$endToken';
      _setActiveValue(
        '$text$inserted',
        TextSelection.collapsed(offset: text.length + prefix.length),
      );
      return;
    }
    final start = sel.start.clamp(0, text.length);
    final end = sel.end.clamp(start, text.length);
    final selected = text.substring(start, end);
    if (selected.isEmpty) {
      final inserted = '$prefix$endToken';
      final next = text.replaceRange(start, end, inserted);
      _setActiveValue(
        next,
        TextSelection.collapsed(offset: start + prefix.length),
      );
      return;
    }
    if (selected.startsWith(prefix) &&
        selected.endsWith(endToken) &&
        selected.length >= prefix.length + endToken.length) {
      final unwrapped = selected.substring(
        prefix.length,
        selected.length - endToken.length,
      );
      final next = text.replaceRange(start, end, unwrapped);
      _setActiveValue(
        next,
        TextSelection(
          baseOffset: start,
          extentOffset: start + unwrapped.length,
        ),
      );
      return;
    }
    final wrapped = '$prefix$selected$endToken';
    final next = text.replaceRange(start, end, wrapped);
    _setActiveValue(
      next,
      TextSelection(
        baseOffset: start + prefix.length,
        extentOffset: start + prefix.length + selected.length,
      ),
    );
  }

  void toolbarMoveCursor({int charDelta = 0, int lineDelta = 0}) {
    final text = _activeText;
    final sel = _activeSelection;
    var offset = (sel.isValid ? sel.extentOffset : text.length).clamp(
      0,
      text.length,
    );
    if (charDelta != 0) {
      offset = (offset + charDelta).clamp(0, text.length);
    } else if (lineDelta != 0) {
      final before = text.substring(0, offset);
      final lineStart = before.lastIndexOf('\n') + 1;
      final col = offset - lineStart;
      if (lineDelta < 0) {
        if (lineStart > 0) {
          final prevEnd = lineStart - 1;
          final prevStart = prevEnd == 0
              ? 0
              : text.lastIndexOf('\n', prevEnd - 1) + 1;
          offset = (prevStart + col).clamp(prevStart, prevEnd);
        }
      } else {
        final nextNewline = text.indexOf('\n', offset);
        if (nextNewline != -1) {
          final nextStart = nextNewline + 1;
          final nextEndRaw = text.indexOf('\n', nextStart);
          final nextEnd = nextEndRaw == -1 ? text.length : nextEndRaw;
          offset = (nextStart + col).clamp(nextStart, nextEnd);
        }
      }
    }
    _setActiveValue(text, TextSelection.collapsed(offset: offset));
  }

  void toolbarIndentLine(int delta) {
    final text = _activeText;
    final sel = _activeSelection;
    final offset = (sel.isValid ? sel.extentOffset : text.length).clamp(
      0,
      text.length,
    );
    final lineStart = offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;
    if (delta > 0) {
      final next =
          '${text.substring(0, lineStart)}  ${text.substring(lineStart)}';
      _setActiveValue(next, TextSelection.collapsed(offset: offset + 2));
    } else {
      final rest = text.substring(lineStart);
      final removeLen = rest.startsWith('  ')
          ? 2
          : (rest.startsWith('\t') || rest.startsWith(' '))
          ? 1
          : 0;
      if (removeLen > 0) {
        final next =
            '${text.substring(0, lineStart)}${text.substring(lineStart + removeLen)}';
        _setActiveValue(
          next,
          TextSelection.collapsed(
            offset: (offset - removeLen).clamp(lineStart, next.length),
          ),
        );
      }
    }
  }

  void _applySlashCommand(String snippet, {int cursorBack = 0}) {
    final start = _slashStartOffset;
    final sel = _activeSelection;
    if (start == null || !sel.isValid) return;
    final text = _activeText;
    final cursor = sel.baseOffset.clamp(start, text.length);
    final updated = text.replaceRange(start, cursor, snippet);
    final nextCursor = (start + snippet.length - cursorBack).clamp(
      start,
      updated.length,
    );
    _updateState(() {
      _slashStartOffset = null;
      _slashQuery = '';
      _activeSlashIndex = 0;
    });
    _setActiveValue(updated, TextSelection.collapsed(offset: nextCursor));
  }

  Widget _buildLiveMermaidPreview(
    BuildContext context,
    String language,
    String source,
    VoidCallback revealSource,
  ) {
    return MermaidDiagramCard(
      key: ValueKey<String>('live-mermaid-${source.hashCode}'),
      source: source,
      l10n: AppLocalizations.of(context)!,
      onEditSource: revealSource,
    );
  }

  List<({String label, String snippet, String keywords, int cursorBack})>
  _slashCommands(AppLocalizations l10n) {
    final all =
        <({String label, String snippet, String keywords, int cursorBack})>[
          (
            label: l10n.slashHeading1,
            snippet: '# ',
            keywords: 'h1 heading1 title',
            cursorBack: 0,
          ),
          (
            label: l10n.slashHeading2,
            snippet: '## ',
            keywords: 'h2 heading2',
            cursorBack: 0,
          ),
          (
            label: l10n.slashBulletList,
            snippet: '- ',
            keywords: 'bullet list ul',
            cursorBack: 0,
          ),
          (
            label: l10n.slashNumberedList,
            snippet: '1. ',
            keywords: 'number ordered ol',
            cursorBack: 0,
          ),
          (
            label: l10n.slashTaskList,
            snippet: '- [ ] ',
            keywords: 'todo task checkbox check',
            cursorBack: 0,
          ),
          (
            label: l10n.slashQuote,
            snippet: '> ',
            keywords: 'quote blockquote',
            cursorBack: 0,
          ),
          (
            label: l10n.slashCallout,
            snippet: '> [!note] ',
            keywords: 'callout note info tip',
            cursorBack: 0,
          ),
          (
            label: l10n.slashCodeBlock,
            snippet: '```\n\n```',
            keywords: 'code fence snippet',
            cursorBack: 4,
          ),
          (
            label: l10n.slashMermaid,
            snippet: '```mermaid\nflowchart LR\n  A[Start] --> B[End]\n```',
            keywords: 'mermaid diagram flowchart akış diyagramı',
            cursorBack: 0,
          ),
          (
            label: l10n.slashTable,
            snippet: '| A | B |\n| --- | --- |\n|  |  |',
            keywords: 'table grid',
            cursorBack: 0,
          ),
          (
            label: l10n.slashDivider,
            snippet: '---\n',
            keywords: 'divider hr line rule',
            cursorBack: 0,
          ),
          (
            label: l10n.slashInternalLink,
            snippet: '[[',
            keywords: 'link wikilink note',
            cursorBack: 0,
          ),
        ];
    final q = _slashQuery.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all
        .where(
          (item) =>
              item.label.toLowerCase().contains(q) || item.keywords.contains(q),
        )
        .toList(growable: false);
  }

  void _onDropNote(NoteDocument note) {
    _insertSnippet('[[${note.title}]]');
  }

  void _toggleRawFrontmatter() {
    final fullDoc = _composeFullDocument();
    final (fm, body) = MarkdownNoteParser.splitFrontmatter(fullDoc);
    _updateState(() {
      _preservedFrontmatter = fm;
      _showRawFrontmatter = !_showRawFrontmatter;
      final nextText = _showRawFrontmatter ? fullDoc : body;
      _loadBothControllers(
        nextText,
        selection: const TextSelection.collapsed(offset: 0),
      );
    });
  }

  Future<void> _saveEdit({bool exitEditMode = true}) async {
    if (_isSaving) return;
    _autoSaveTimer?.cancel();
    final savedRevision = _editRevision;
    _updateState(() {
      _isSaving = true;
      _saveError = null;
    });
    try {
      await widget.controller.saveSelectedNote(
        _composeFullDocument(),
        exitEditMode: exitEditMode,
      );
      if (mounted && _editRevision == savedRevision) {
        _updateState(() => _hasUnsavedChanges = false);
      }
    } on NoteSaveConflictException catch (conflict) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _updateState(() => _saveError = l10n.saveConflict);
        await _handleSaveConflict(conflict, exitEditMode: exitEditMode);
      }
    } catch (err) {
      if (mounted) {
        _updateState(() => _saveError = '$err');
      }
    } finally {
      if (mounted) {
        _updateState(() => _isSaving = false);
        if (_editRevision != savedRevision &&
            _hasUnsavedChanges &&
            !exitEditMode) {
          unawaited(_saveEdit(exitEditMode: false));
        }
      }
    }
  }

  Future<void> _handleSaveConflict(
    NoteSaveConflictException conflict, {
    required bool exitEditMode,
  }) async {
    if (!mounted || _isConflictDialogOpen) return;
    final note = widget.controller.selectedNode?.note;
    final base = conflict.baseContent;
    final local = conflict.localContent ?? _composeFullDocument();
    final external = conflict.externalContent;
    if (note == null || base == null || external == null) {
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            l10n.saveConflict,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
      );
      return;
    }

    _isConflictDialogOpen = true;
    try {
      final resolution = await NoteConflictDialog.show(
        context,
        noteTitle: note.title,
        baseContent: base,
        localContent: local,
        externalContent: external,
      );
      if (!mounted || resolution == null) return;

      switch (resolution.choice) {
        case NoteConflictChoice.autoMerge:
          final merged = resolution.mergedContent ?? local;
          _applyResolvedDocument(merged);
          await widget.controller.saveSelectedNote(
            merged,
            exitEditMode: exitEditMode,
            overrideExpectedRawContent: external,
          );
          if (mounted) {
            _updateState(() {
              _hasUnsavedChanges = false;
              _saveError = null;
            });
          }
        case NoteConflictChoice.mergeWithMarkers:
          final merged = resolution.mergedContent ?? local;
          _applyResolvedDocument(merged);
          _updateState(() {
            _hasUnsavedChanges = true;
            _saveError = null;
          });
        case NoteConflictChoice.keepLocal:
          await widget.controller.saveSelectedNote(
            local,
            exitEditMode: exitEditMode,
            overrideExpectedRawContent: external,
          );
          if (mounted) {
            _updateState(() {
              _hasUnsavedChanges = false;
              _saveError = null;
            });
          }
        case NoteConflictChoice.reloadExternal:
          _applyResolvedDocument(external);
          await widget.controller.reloadCurrentVault();
          if (mounted) {
            _updateState(() {
              _hasUnsavedChanges = false;
              _saveError = null;
            });
          }
      }
    } finally {
      _isConflictDialogOpen = false;
    }
  }

  void _applyResolvedDocument(String fullDoc) {
    final (fm, body) = MarkdownNoteParser.splitFrontmatter(fullDoc);
    _preservedFrontmatter = fm;
    final nextText = _showRawFrontmatter ? fullDoc : body;
    _loadBothControllers(
      nextText,
      selection: const TextSelection.collapsed(offset: 0),
    );
  }

  int _countFindMatches(String query) {
    if (query.isEmpty) return 0;
    final lowerText = _activeText.toLowerCase();
    final lowerQuery = query.toLowerCase();
    var count = 0;
    var index = 0;
    while (true) {
      final hit = lowerText.indexOf(lowerQuery, index);
      if (hit == -1) break;
      count++;
      index = hit + lowerQuery.length;
    }
    return count;
  }

  void _findNext() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final text = _activeText;
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final selection = _activeSelection;
    final start = selection.isValid ? selection.end.clamp(0, text.length) : 0;
    var index = lowerText.indexOf(lowerQuery, start);
    if (index == -1 && start > 0) {
      index = lowerText.indexOf(lowerQuery);
    }
    if (index == -1) return;
    _setActiveValue(
      text,
      TextSelection(baseOffset: index, extentOffset: index + query.length),
    );
    _editorFocusNode.requestFocus();
  }

  void _findPrev() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final text = _activeText;
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final selection = _activeSelection;
    final searchBefore = selection.isValid
        ? (selection.start - 1).clamp(0, text.length)
        : text.length;
    var index = searchBefore > 0
        ? lowerText.lastIndexOf(lowerQuery, searchBefore)
        : -1;
    if (index == -1) {
      index = lowerText.lastIndexOf(lowerQuery);
    }
    if (index == -1) return;
    _setActiveValue(
      text,
      TextSelection(baseOffset: index, extentOffset: index + query.length),
    );
    _editorFocusNode.requestFocus();
  }

  void _replaceOne() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final selection = _activeSelection;
    final text = _activeText;
    if (selection.isValid &&
        !selection.isCollapsed &&
        selection.end <= text.length &&
        text.substring(selection.start, selection.end).toLowerCase() ==
            query.toLowerCase()) {
      _setActiveValue(
        text.replaceRange(
          selection.start,
          selection.end,
          _replaceController.text,
        ),
        TextSelection.collapsed(
          offset: selection.start + _replaceController.text.length,
        ),
      );
    }
    _findNext();
  }

  void _replaceAll() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final pattern = RegExp(RegExp.escape(query), caseSensitive: false);
    final updated = _activeText.replaceAll(pattern, _replaceController.text);
    _setActiveValue(updated, TextSelection.collapsed(offset: updated.length));
  }

  Future<void> _openHistory() async {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final entries = await controller.versionHistoryForSelected();
    if (!mounted) return;
    final restored = await showDialog<bool>(
      context: context,
      builder: (context) =>
          VersionHistoryDialog(controller: controller, entries: entries),
    );
    if (restored == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            l10n.historyRestored,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
      );
    }
  }
}
