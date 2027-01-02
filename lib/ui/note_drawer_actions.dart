part of 'note_drawer.dart';

extension NoteDrawerActions on NoteDrawerState {
  String _uniqueNoteTitle(String base) {
    final existing = widget.controller.snapshot.notes
        .map((note) => note.title.toLowerCase())
        .toSet();
    var candidate = base.trim();
    if (candidate.isEmpty) candidate = 'Yeni Not';
    if (!existing.contains(candidate.toLowerCase())) return candidate;
    var counter = 2;
    while (existing.contains('$candidate $counter'.toLowerCase())) {
      counter++;
    }
    return '$candidate $counter';
  }

  void _showComposerNotice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(message, style: AppTheme.ui(size: AppTokens.textMeta)),
      ),
    );
  }

  Future<void> _copyNoteText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _showComposerNotice(AppLocalizations.of(context)!.copyPathDone);
  }

  Future<void> _openNoteInDefaultApp(NoteDocument note) async {
    if (note.absolutePath.isEmpty) return;
    try {
      if (Platform.isLinux) {
        await Process.start('xdg-open', [note.absolutePath]);
      } else if (Platform.isMacOS) {
        await Process.start('open', [note.absolutePath]);
      } else if (Platform.isWindows) {
        await Process.start('cmd', ['/c', 'start', '', note.absolutePath]);
      }
    } catch (_) {
      // Headless/test environments may not have an opener available.
    }
  }

  Future<void> _revealNoteInFilesystem(NoteDocument note) async {
    if (note.absolutePath.isEmpty) return;
    final target = p.dirname(note.absolutePath);
    try {
      if (Platform.isLinux) {
        await Process.start('xdg-open', [target]);
      } else if (Platform.isMacOS) {
        await Process.start('open', [target]);
      } else if (Platform.isWindows) {
        await Process.start('explorer', [target]);
      }
    } catch (_) {
      // Ignore opener failures.
    }
  }

  Future<void> _showNoteIconPicker(GraphNode node) async {
    final note = node.note;
    if (note == null) return;
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(
      text: widget.controller.noteIconFor(note.relativePath) ?? '',
    );
    const presets = <String>[
      '📄',
      '📝',
      '📌',
      '⭐',
      '🔥',
      '💡',
      '✅',
      '⚠️',
      '📚',
      '🧠',
      '🔍',
      '🧩',
      '📅',
      '🚀',
      '❤️',
      '🎯',
      '📊',
      '🗂️',
      '📎',
      '🔒',
      '🌱',
      '⚖️',
      '🧭',
      '🏛️',
      '💬',
      '🧪',
      '🎨',
      '🎵',
      '🎬',
      '🛠️',
    ];
    final current = controller.text.trim();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          side: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
        ),
        title: Text(
          l10n.noteIconPickerTitle,
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: AppTokens.space1,
                runSpacing: AppTokens.space1,
                children: [
                  for (final emoji in presets)
                    InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: () => Navigator.of(dialogContext).pop(emoji),
                      child: Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: emoji == current
                              ? AppTokens.activeBg
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusSm,
                          ),
                        ),
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 20, height: 1.0),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppTokens.space4),
              TextField(
                controller: controller,
                autofocus: true,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  labelText: l10n.noteIconCustomHint,
                  isDense: true,
                ),
                onSubmitted: (value) =>
                    Navigator.of(dialogContext).pop(value.trim()),
              ),
            ],
          ),
        ),
        actions: [
          if (current.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(''),
              child: Text(l10n.noteIconClear),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(l10n.noteIconApply),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), controller.dispose);
    if (result == null || !mounted) return;
    await widget.controller.setNoteIcon(note.relativePath, result);
  }

  Future<void> _extractSelectionToNote() async {
    final l10n = AppLocalizations.of(context)!;
    final selection = _activeSelection;
    final text = _activeText;
    if (!widget.controller.isEditing ||
        !selection.isValid ||
        selection.isCollapsed ||
        selection.end <= selection.start ||
        selection.end > text.length) {
      _showComposerNotice(l10n.extractNoSelection);
      return;
    }
    final selected = text.substring(selection.start, selection.end);
    await _extractSelectionFlow(
      selected,
      editing: true,
      selectionStart: selection.start,
      selectionEnd: selection.end,
    );
  }

  Future<void> _extractSelectionFlow(
    String selected, {
    required bool editing,
    int? selectionStart,
    int? selectionEnd,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    if (selected.trim().isEmpty) {
      _showComposerNotice(l10n.extractNoSelection);
      return;
    }
    final titleController = TextEditingController(
      text: NoteComposer.suggestTitle(selected),
    );
    final title = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.extractSelectionToNote),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: titleController,
            autofocus: true,
            style: AppTheme.ui(size: AppTokens.textMeta),
            decoration: InputDecoration(labelText: l10n.extractTitle),
            onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(titleController.text),
            child: Text(l10n.extractCreate),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      titleController.dispose,
    );
    if (title == null || title.trim().isEmpty || !mounted) return;
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    final unique = _uniqueNoteTitle(title.trim());
    await _replaceSelection(
      selected: selected,
      replacement: '[[$unique]]',
      editing: editing,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
    await widget.controller.createNote(
      title: unique,
      folder: note.folder,
      initialBody: NoteComposer.extractedNoteBody(unique, selected),
      openDrawer: false,
      select: false,
    );
    if (mounted) _showComposerNotice(l10n.extractSuccess(unique));
  }

  Future<void> _mergeNoteIntoCurrent() async {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final current = controller.selectedNode?.note;
    if (current == null) return;
    final others = controller.snapshot.notes
        .where((note) => note.id != current.id)
        .toList(growable: false);
    if (others.isEmpty) {
      _showComposerNotice(l10n.mergeNoNotes);
      return;
    }
    var query = '';
    var selectedId = others.first.id;
    var deleteSource = false;
    final result = await showDialog<(String, bool)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final filtered = others
              .where((note) {
                final q = query.trim().toLowerCase();
                if (q.isEmpty) return true;
                return note.title.toLowerCase().contains(q) ||
                    note.relativePath.toLowerCase().contains(q);
              })
              .toList(growable: false);
          if (filtered.isNotEmpty &&
              !filtered.any((note) => note.id == selectedId)) {
            selectedId = filtered.first.id;
          }
          return AlertDialog(
            backgroundColor: AppTokens.overlay,
            title: Text(l10n.mergeDialogTitle),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    autofocus: true,
                    onChanged: (value) => setDialogState(() => query = value),
                    style: AppTheme.ui(size: AppTokens.textMeta),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l10n.mergeSelectNote,
                      prefixIcon: const Icon(
                        LucideIcons.search,
                        size: AppTokens.iconXs,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTokens.space2),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final note = filtered[index];
                        final selected = note.id == selectedId;
                        return Material(
                          color: selected
                              ? AppTokens.activeBg
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusSm,
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusSm,
                            ),
                            hoverColor: AppTokens.hoverBg,
                            onTap: () =>
                                setDialogState(() => selectedId = note.id),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppTokens.space2,
                                vertical: AppTokens.space2,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    selected
                                        ? LucideIcons.circleCheck
                                        : LucideIcons.circle,
                                    size: AppTokens.iconSm,
                                    color: selected
                                        ? AppTokens.accentPrimary
                                        : AppTokens.inkMuted,
                                  ),
                                  const SizedBox(width: AppTokens.space2),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          note.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTheme.ui(
                                            size: AppTokens.textMeta,
                                            weight: selected
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                        Text(
                                          note.relativePath,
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
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (!controller.snapshot.isSample)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: deleteSource,
                      onChanged: (value) =>
                          setDialogState(() => deleteSource = value ?? false),
                      title: Text(
                        l10n.mergeDeleteSource,
                        style: AppTheme.ui(size: AppTokens.textMeta),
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
                onPressed: () =>
                    Navigator.of(dialogContext).pop((selectedId, deleteSource)),
                child: Text(l10n.mergeAction),
              ),
            ],
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    final source = others.where((note) => note.id == result.$1).firstOrNull;
    if (source == null) return;
    if (_hasUnsavedChanges) {
      await _saveEdit(exitEditMode: false);
    }
    final latest =
        controller.snapshot.notes
            .where((note) => note.id == current.id)
            .firstOrNull ??
        current;
    final merged = NoteComposer.mergeContent(
      latest.rawContent,
      source.title,
      source.body,
    );
    await controller.saveNoteById(latest.id, merged, exitEditMode: false);
    if (result.$2 && !controller.snapshot.isSample) {
      await controller.trashEntry(source.relativePath);
    }
    if (controller.isEditing) controller.setEditing(false);
    _showComposerNotice(l10n.mergeSuccess(source.title));
  }

  Future<void> openSplitNoteDialog() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    if (controller.isEditing && _hasUnsavedChanges) {
      await _saveEdit(exitEditMode: false);
    }
    if (!mounted) return;
    final note = controller.selectedNode?.note;
    if (note == null) return;
    final (_, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
    final lines = body.split('\n');
    final targets = <({String label, int line})>[];
    if (controller.isEditing) {
      final text = _activeText;
      final selection = _activeSelection;
      final offset = selection.isValid
          ? selection.extentOffset.clamp(0, text.length)
          : text.length;
      final line = '\n'.allMatches(text.substring(0, offset)).length;
      if (line > 0 && line < lines.length) {
        targets.add((label: l10n.splitAtCursor, line: line));
      }
    }
    final headingRe = RegExp(r'^\s{0,3}#{1,6}\s+(.+?)\s*#*\s*$');
    var inFence = false;
    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trimLeft();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inFence = !inFence;
        continue;
      }
      if (inFence) continue;
      final match = headingRe.firstMatch(lines[i]);
      if (match != null && i > 0) {
        targets.add((label: match.group(1)!.trim(), line: i));
      }
    }
    if (targets.isEmpty) {
      _showComposerNotice(l10n.splitNoTargets);
      return;
    }
    final chosen = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.splitNoteTitle),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.splitAtHeadingHint,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final target in targets)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          target.label == l10n.splitAtCursor
                              ? LucideIcons.textCursorInput
                              : LucideIcons.heading,
                          size: AppTokens.iconSm,
                          color: AppTokens.inkSecondary,
                        ),
                        title: Text(
                          target.label,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                        ),
                        onTap: () =>
                            Navigator.of(dialogContext).pop(target.line),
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
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    final unique = await controller.splitNoteAtLine(note.id, chosen);
    if (!mounted) return;
    if (unique == null) {
      _showComposerNotice(l10n.splitEmptyAfter);
      return;
    }
    _showComposerNotice(l10n.splitSuccess(unique));
  }

  void openSlides() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final node = controller.selectedNode;
    final note = node?.note;
    if (node == null || note == null) return;
    final (_, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
    final slides = NoteComposer.slides(body);
    if (slides.isEmpty) {
      _showComposerNotice(l10n.slidesNoSlides);
      return;
    }
    var index = 0;
    showDialog<void>(
      context: context,
      barrierColor: AppTokens.scrimColor,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          void go(int next) {
            if (next < 0 || next >= slides.length) return;
            setDialogState(() => index = next);
          }

          final prepared = _prepareMarkdownForReading(
            slides[index],
            controller.snapshot.rootPath,
          );
          return Dialog.fullscreen(
            key: const ValueKey<String>('slides-dialog'),
            backgroundColor: AppTokens.canvas,
            child: Focus(
              autofocus: true,
              onKeyEvent: (focusNode, event) {
                if (event is! KeyDownEvent) return KeyEventResult.ignored;
                final key = event.logicalKey;
                if (key == LogicalKeyboardKey.arrowRight ||
                    key == LogicalKeyboardKey.arrowDown ||
                    key == LogicalKeyboardKey.space) {
                  go(index + 1);
                  return KeyEventResult.handled;
                }
                if (key == LogicalKeyboardKey.arrowLeft ||
                    key == LogicalKeyboardKey.arrowUp) {
                  go(index - 1);
                  return KeyEventResult.handled;
                }
                if (key == LogicalKeyboardKey.escape) {
                  Navigator.of(dialogContext).pop();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: SafeArea(
                child: Column(
                  children: [
                    Container(
                      height: AppTokens.modalHeaderHeight,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space4,
                      ),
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
                            LucideIcons.presentation,
                            size: AppTokens.iconSm,
                            color: AppTokens.inkSecondary,
                          ),
                          const SizedBox(width: AppTokens.space2),
                          Expanded(
                            child: Text(
                              '${note.title} · ${l10n.slidesTitle}',
                              style: AppTheme.ui(
                                size: AppTokens.textSection,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            l10n.slidesCounter(index + 1, slides.length),
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                              tabular: true,
                            ),
                          ),
                          const SizedBox(width: AppTokens.space2),
                          IconButton(
                            tooltip: l10n.close,
                            iconSize: AppTokens.iconSm,
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            icon: Icon(
                              LucideIcons.x,
                              color: AppTokens.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 900),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(AppTokens.space6),
                            child: SizedBox(
                              width: double.infinity,
                              child: _buildPreparedMarkdownBody(
                                node,
                                controller,
                                l10n,
                                prepared,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space4,
                        vertical: AppTokens.space2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTokens.surface,
                        border: Border(
                          top: BorderSide(
                            color: AppTokens.borderSubtle,
                            width: 0.75,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TextButton.icon(
                            key: const ValueKey<String>('slides-prev'),
                            onPressed: index > 0 ? () => go(index - 1) : null,
                            icon: const Icon(
                              LucideIcons.chevronLeft,
                              size: AppTokens.iconSm,
                            ),
                            label: Text(l10n.slidesPrev),
                          ),
                          const SizedBox(width: AppTokens.space4),
                          TextButton.icon(
                            key: const ValueKey<String>('slides-next'),
                            onPressed: index < slides.length - 1
                                ? () => go(index + 1)
                                : null,
                            icon: const Icon(
                              LucideIcons.chevronRight,
                              size: AppTokens.iconSm,
                            ),
                            label: Text(l10n.slidesNext),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _applySpellReplacement(
    String misspelled,
    String replacement,
  ) async {
    final service = LocalSpellCheckService.instance;
    final text = _activeText;
    final issues = await service.checkText(text);
    final issue = issues
        .where(
          (item) =>
              item.word.toLowerCase() == misspelled.toLowerCase() ||
              (item.end <= text.length &&
                  text.substring(item.start, item.end).toLowerCase() ==
                      misspelled.toLowerCase()),
        )
        .firstOrNull;
    if (issue == null || issue.end > text.length) return;
    final updated = text.replaceRange(issue.start, issue.end, replacement);
    _lastObservedText = updated;
    _setActiveValue(
      updated,
      TextSelection.collapsed(offset: issue.start + replacement.length),
    );
    _hasUnsavedChanges = true;
    if (mounted) _updateState(() {});
  }

  Future<void> _openSpellcheck() async {
    final l10n = AppLocalizations.of(context)!;
    final service = LocalSpellCheckService.instance;
    final text = widget.controller.isEditing
        ? _activeText
        : (widget.controller.selectedNode?.note?.body ?? _activeText);
    final issues = await service.checkText(text);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.spellcheckCommand),
        content: SizedBox(
          width: 440,
          height: 360,
          child: issues.isEmpty
              ? Center(
                  child: Text(
                    l10n.spellcheckEmpty,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                )
              : ListView.separated(
                  itemCount: issues.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: AppTokens.borderSubtle),
                  itemBuilder: (context, index) {
                    final issue = issues[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppTokens.space2,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            issue.word,
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: FontWeight.w600,
                              color: AppTokens.signalRec,
                            ),
                          ),
                          const SizedBox(height: AppTokens.space1),
                          if (issue.suggestions.isEmpty)
                            Text(
                              l10n.spellcheckNoSuggestions,
                              style: AppTheme.ui(
                                size: AppTokens.textKicker,
                                color: AppTokens.inkMuted,
                              ),
                            )
                          else
                            Wrap(
                              spacing: AppTokens.space1,
                              runSpacing: AppTokens.space1,
                              children: [
                                for (final suggestion in issue.suggestions)
                                  ActionChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      suggestion,
                                      style: AppTheme.ui(
                                        size: AppTokens.textKicker,
                                      ),
                                    ),
                                    onPressed: widget.controller.isEditing
                                        ? () async {
                                            await _applySpellReplacement(
                                              issue.word,
                                              suggestion,
                                            );
                                            if (dialogContext.mounted) {
                                              Navigator.of(dialogContext).pop();
                                            }
                                          }
                                        : null,
                                  ),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton(
                                    onPressed: () async {
                                      await widget.controller
                                          .addSpellcheckPersonalWord(
                                            issue.word,
                                          );
                                      if (dialogContext.mounted) {
                                        Navigator.of(dialogContext).pop();
                                      }
                                    },
                                    child: Text(l10n.spellcheckAddToDictionary),
                                  ),
                                ),
                              ],
                            ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () async {
                                await widget.controller
                                    .addSpellcheckPersonalWord(issue.word);
                                if (dialogContext.mounted) {
                                  Navigator.of(dialogContext).pop();
                                }
                              },
                              child: Text(l10n.spellcheckAddToDictionary),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
  }

  Future<String?> _chooseExportPath({
    required String suggestedName,
    required String extension,
    required String label,
  }) async {
    try {
      final location = await getSaveLocation(
        suggestedName: suggestedName,
        acceptedTypeGroups: [
          XTypeGroup(label: label, extensions: [extension]),
        ],
      );
      if (location == null) return null;
      final path = location.path;
      return path.toLowerCase().endsWith('.$extension')
          ? path
          : '$path.$extension';
    } catch (_) {
      final root = widget.controller.snapshot.rootPath;
      final base = root.trim().isEmpty ? Directory.systemTemp.path : root;
      final dir = Directory(p.join(base, 'Exports'));
      try {
        dir.createSync(recursive: true);
        return p.join(dir.path, '$suggestedName.$extension');
      } catch (_) {
        return null;
      }
    }
  }

  void _exportNotice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(message, style: AppTheme.ui(size: AppTokens.textMeta)),
      ),
    );
  }

  Future<void> _exportHtml() async {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    final safe = NoteExporter.sanitizeFileName(note.title);
    final path = await _chooseExportPath(
      suggestedName: safe,
      extension: 'html',
      label: 'HTML',
    );
    if (path == null) return;
    try {
      await NoteExporter.writeHtml(
        note,
        vaultRoot: widget.controller.snapshot.rootPath,
        destinationPath: path,
      );
      _exportNotice(l10n.exportSuccess(p.basename(path)));
    } catch (err) {
      _exportNotice('${l10n.errorTitle}: $err');
    }
  }

  Future<void> _exportPdf() async {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    final safe = NoteExporter.sanitizeFileName(note.title);
    final path = await _chooseExportPath(
      suggestedName: safe,
      extension: 'pdf',
      label: 'PDF',
    );
    if (path == null) return;
    try {
      await NoteExporter.writePdf(
        note,
        vaultRoot: widget.controller.snapshot.rootPath,
        destinationPath: path,
      );
      _exportNotice(l10n.exportSuccess(p.basename(path)));
    } catch (err) {
      _exportNotice('${l10n.errorTitle}: $err');
    }
  }

  Future<void> _printNote() async {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    try {
      final bytes = await NoteExporter.buildPdfBytes(
        note,
        vaultRoot: widget.controller.snapshot.rootPath,
      );
      await Printing.layoutPdf(
        name: NoteExporter.sanitizeFileName(note.title),
        onLayout: (_) async => bytes,
      );
    } catch (err) {
      _exportNotice('${l10n.errorTitle}: $err');
    }
  }

  Future<void> _exportMermaidBytes(
    String extension,
    String label,
    List<int> bytes,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.selectedNode?.note;
    final stem = NoteExporter.sanitizeFileName(note?.title ?? 'Diagram');
    final path = await _chooseExportPath(
      suggestedName: '$stem - Mermaid',
      extension: extension,
      label: label,
    );
    if (path == null) return;
    try {
      await File(path).writeAsBytes(bytes, flush: true);
      _exportNotice(l10n.mermaidExported(p.basename(path)));
    } catch (_) {
      _exportNotice(l10n.mermaidExportFailed);
    }
  }

  Future<void> _exportMermaidToSketch(String source) async {
    final l10n = AppLocalizations.of(context)!;
    final root = widget.controller.snapshot.rootPath;
    if (root.trim().isEmpty || widget.controller.snapshot.isSample) {
      _exportNotice(l10n.mermaidExportFailed);
      return;
    }
    try {
      final scene = mermaidToSketchScene(
        source,
        theme: mermaidThemeForPalette(AppTokens.palette),
      );
      if (scene == null) {
        _exportNotice(l10n.mermaidExportFailed);
        return;
      }
      final note = widget.controller.selectedNode?.note;
      final stem = NoteExporter.sanitizeFileName(note?.title ?? 'Diagram');
      var folder = root;
      final rel = note?.relativePath;
      if (rel != null && p.dirname(rel) != '.') {
        folder = p.join(root, p.dirname(rel));
      }
      var file = File(p.join(folder, '$stem - Mermaid.excalidraw'));
      var counter = 2;
      while (file.existsSync()) {
        file = File(p.join(folder, '$stem - Mermaid $counter.excalidraw'));
        counter++;
      }
      await scene.saveFile(file);
      _exportNotice(l10n.mermaidExported(p.basename(file.path)));
      await widget.controller.reloadCurrentVault();
    } catch (_) {
      _exportNotice(l10n.mermaidExportFailed);
    }
  }

  Future<void> _lockCurrentNote() async {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.selectedNode?.note;
    if (note == null || widget.controller.snapshot.isSample) return;
    if (NoteLockService.isLocked(note.rawContent)) return;
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? error;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: AppTokens.overlay,
          title: Text(l10n.lockNoteTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: passCtrl,
                autofocus: true,
                obscureText: true,
                decoration: InputDecoration(labelText: l10n.lockPassword),
              ),
              const SizedBox(height: AppTokens.space2),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: l10n.lockConfirmPassword,
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () {
                if (passCtrl.text.isEmpty ||
                    passCtrl.text != confirmCtrl.text) {
                  setDialogState(() => error = l10n.lockPasswordMismatch);
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
              child: Text(l10n.lockLockButton),
            ),
          ],
        ),
      ),
    );
    final password = passCtrl.text;
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      passCtrl.dispose();
      confirmCtrl.dispose();
    });
    if (confirmed != true || !mounted) return;
    final ok = await widget.controller.lockNote(note.id, password);
    if (!mounted) return;
    _showComposerNotice(ok ? l10n.lockLockedDone : l10n.lockFailed);
  }

  Future<void> _removeNoteLock() async {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    final ok = await widget.controller.removeNoteLock(note.id);
    if (!mounted) return;
    _showComposerNotice(ok ? l10n.lockRemoved : l10n.lockFailed);
  }

  Future<void> _openTableTools() async {
    final l10n = AppLocalizations.of(context)!;
    if (!widget.controller.isEditing || _tableAtSelection() == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            l10n.tableToolsNotInTable,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final text = _activeText;
          final selection = _activeSelection;
          final offset = selection.isValid
              ? selection.extentOffset.clamp(0, text.length)
              : text.length;
          final table =
              MarkdownTableEditor.parseAt(text, offset) ?? _tableAtSelection();
          if (table == null) {
            return AlertDialog(
              backgroundColor: AppTokens.overlay,
              content: Text(l10n.tableToolsNotInTable),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.close),
                ),
              ],
            );
          }
          final cell = _tableCellFor(text, table, offset);
          void apply(MarkdownTableEditor Function(MarkdownTableEditor) fn) {
            _applyTableTransform(fn);
            setDialogState(() {});
          }

          final alignment = table.alignments[cell.col];
          Widget alignButton(
            String label,
            MarkdownTableAlignment value,
            IconData icon,
          ) {
            final selected = alignment == value;
            return OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                backgroundColor: selected ? AppTokens.activeBg : null,
                foregroundColor: selected
                    ? AppTokens.accentPrimary
                    : AppTokens.inkSecondary,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: AppTokens.space2,
                ),
              ),
              onPressed: () => apply((t) => t.setAlignment(cell.col, value)),
              icon: Icon(icon, size: AppTokens.iconXs),
              label: Text(
                label,
                style: AppTheme.ui(size: AppTokens.textKicker),
              ),
            );
          }

          return AlertDialog(
            backgroundColor: AppTokens.overlay,
            title: Text(
              l10n.tableTools,
              style: AppTheme.heading(size: AppTokens.textSection),
            ),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.tableToolsSummary(
                        table.rows.length + 1,
                        table.columnCount,
                      ),
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                        tabular: true,
                      ),
                    ),
                    const SizedBox(height: AppTokens.space3),
                    Text(
                      l10n.tableColumnAlignment,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        weight: FontWeight.w600,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                    const SizedBox(height: AppTokens.space2),
                    Wrap(
                      spacing: AppTokens.space2,
                      runSpacing: AppTokens.space2,
                      children: [
                        alignButton(
                          l10n.tableAlignLeft,
                          MarkdownTableAlignment.left,
                          LucideIcons.alignLeft,
                        ),
                        alignButton(
                          l10n.tableAlignCenter,
                          MarkdownTableAlignment.center,
                          LucideIcons.alignCenter,
                        ),
                        alignButton(
                          l10n.tableAlignRight,
                          MarkdownTableAlignment.right,
                          LucideIcons.alignRight,
                        ),
                        alignButton(
                          l10n.tableAlignNone,
                          MarkdownTableAlignment.none,
                          LucideIcons.minus,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTokens.space4),
                    Wrap(
                      spacing: AppTokens.space2,
                      runSpacing: AppTokens.space2,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => apply(
                            (t) => t.insertRow(cell.row < 0 ? 0 : cell.row + 1),
                          ),
                          icon: const Icon(
                            LucideIcons.plus,
                            size: AppTokens.iconXs,
                          ),
                          label: Text(l10n.tableInsertRowBelow),
                        ),
                        OutlinedButton.icon(
                          onPressed: cell.row < 0
                              ? null
                              : () => apply((t) => t.deleteRow(cell.row)),
                          icon: const Icon(
                            LucideIcons.trash2,
                            size: AppTokens.iconXs,
                          ),
                          label: Text(l10n.tableDeleteRow),
                        ),
                        OutlinedButton.icon(
                          onPressed: () =>
                              apply((t) => t.insertColumn(cell.col + 1)),
                          icon: const Icon(
                            LucideIcons.plus,
                            size: AppTokens.iconXs,
                          ),
                          label: Text(l10n.tableInsertColumnRight),
                        ),
                        OutlinedButton.icon(
                          onPressed: table.columnCount <= 1
                              ? null
                              : () => apply((t) => t.deleteColumn(cell.col)),
                          icon: const Icon(
                            LucideIcons.trash2,
                            size: AppTokens.iconXs,
                          ),
                          label: Text(l10n.tableDeleteColumn),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.close),
              ),
            ],
          );
        },
      ),
    );
  }
}
