part of 'note_drawer.dart';

extension _NoteDrawerEditor on NoteDrawerState {
  Widget _buildEditor() {
    final l10n = AppLocalizations.of(context)!;
    final suggestions = _wikilinkStartOffset != null
        ? _linkSuggestions(_wikilinkQuery)
        : const <({String label, String insert})>[];
    final slashCommands = _slashStartOffset != null
        ? _slashCommands(l10n)
        : const <
            ({String label, String snippet, String keywords, int cursorBack})
          >[];
    final clampedSlash = slashCommands.isEmpty
        ? 0
        : _activeSlashIndex.clamp(0, slashCommands.length - 1);

    final clampedIndex = suggestions.isEmpty
        ? 0
        : _activeSuggestionIndex.clamp(0, suggestions.length - 1);

    final isMobilePaper = widget.hideChromeHeader;
    final editorFontSize = isMobilePaper
        ? AppTokens.textEditorMobile
        : AppTokens.textEditorDesktop;
    final horizontalPad = _paperHorizontalPadding(context);
    final isFullTab = !widget.isBottomSheet && widget.width == double.infinity;
    final node = widget.controller.selectedNode;
    final bodyHasH1 = _documentBodyStartsWithH1(node?.note);
    final showTitle =
        isFullTab && node != null && !(isMobilePaper && bodyHasH1);
    if (showTitle) _maybeScheduleTitleMeasure(context, node);
    final titleReserve = showTitle
        ? (_titleBlockHeight > 0 ? _titleBlockHeight : 80.0) + AppTokens.space3
        : AppTokens.space3;
    // LiveMarkdownEditor wraps `padding` OUTSIDE its scroll view, so keep the
    // outer padding horizontal-only and put vertical breathing room inside the
    // scrollable content padding (fixes the old 96px bottom clip).
    final editorPadding = EdgeInsets.symmetric(horizontal: horizontalPad);
    final bottomBreathing = isMobilePaper ? 48.0 : 120.0;
    final editorContentPadding = EdgeInsets.fromLTRB(
      0,
      AppTokens.space2 + titleReserve,
      0,
      bottomBreathing,
    );
    final sourceContentPadding = EdgeInsets.fromLTRB(
      horizontalPad,
      AppTokens.space2 + titleReserve,
      horizontalPad,
      bottomBreathing,
    );
    final touch = isTouchLayout(context);
    final findBtnSize = touch ? kMinTouchTarget : 32.0;
    final matchCount = _isFindOpen
        ? _countFindMatches(_findController.text)
        : 0;
    final tableAtCaret = widget.controller.isEditing
        ? MarkdownTableEditor.parseAt(
            _activeText,
            _activeSelection.isValid
                ? _activeSelection.extentOffset.clamp(0, _activeText.length)
                : _activeText.length,
          )
        : null;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            _saveEdit(exitEditMode: false),
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () =>
            _saveEdit(exitEditMode: false),
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
            toolbarWrapSelection('**'),
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () =>
            toolbarWrapSelection('**'),
        const SingleActivator(LogicalKeyboardKey.keyI, control: true): () =>
            toolbarWrapSelection('*'),
        const SingleActivator(LogicalKeyboardKey.keyI, meta: true): () =>
            toolbarWrapSelection('*'),
        const SingleActivator(
          LogicalKeyboardKey.keyH,
          control: true,
          shift: true,
        ): () =>
            toolbarWrapSelection('=='),
        const SingleActivator(
          LogicalKeyboardKey.keyX,
          control: true,
          shift: true,
        ): () =>
            toolbarWrapSelection('~~'),
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
            _updateState(() => _isFindOpen = !_isFindOpen),
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () =>
            _updateState(() => _isFindOpen = !_isFindOpen),
        const SingleActivator(
          LogicalKeyboardKey.keyV,
          control: true,
          shift: true,
        ): () =>
            unawaited(pasteImageFromClipboard()),
        const SingleActivator(
          LogicalKeyboardKey.keyV,
          meta: true,
          shift: true,
        ): () =>
            unawaited(pasteImageFromClipboard()),
        if (suggestions.isNotEmpty) ...{
          const SingleActivator(LogicalKeyboardKey.tab): () {
            _applyWikilinkSuggestion(suggestions[clampedIndex]);
          },
          const SingleActivator(LogicalKeyboardKey.enter): () {
            _applyWikilinkSuggestion(suggestions[clampedIndex]);
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            _updateState(() {
              _wikilinkStartOffset = null;
              _wikilinkQuery = '';
              _activeSuggestionIndex = 0;
            });
          },
          const SingleActivator(LogicalKeyboardKey.arrowDown): () {
            _updateState(() {
              _activeSuggestionIndex = (clampedIndex + 1) % suggestions.length;
            });
          },
          const SingleActivator(LogicalKeyboardKey.arrowUp): () {
            _updateState(() {
              _activeSuggestionIndex =
                  (clampedIndex - 1 + suggestions.length) % suggestions.length;
            });
          },
          const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true): () {
            _updateState(() {
              _activeSuggestionIndex = (clampedIndex + 1) % suggestions.length;
            });
          },
          const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () {
            _updateState(() {
              _activeSuggestionIndex =
                  (clampedIndex - 1 + suggestions.length) % suggestions.length;
            });
          },
        } else if (slashCommands.isNotEmpty) ...{
          const SingleActivator(LogicalKeyboardKey.tab): () {
            final cmd = slashCommands[clampedSlash];
            _applySlashCommand(cmd.snippet, cursorBack: cmd.cursorBack);
          },
          const SingleActivator(LogicalKeyboardKey.enter): () {
            final cmd = slashCommands[clampedSlash];
            _applySlashCommand(cmd.snippet, cursorBack: cmd.cursorBack);
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            _updateState(() {
              _slashStartOffset = null;
              _slashQuery = '';
              _activeSlashIndex = 0;
            });
          },
          const SingleActivator(LogicalKeyboardKey.arrowDown): () {
            _updateState(() {
              _activeSlashIndex = (clampedSlash + 1) % slashCommands.length;
            });
          },
          const SingleActivator(LogicalKeyboardKey.arrowUp): () {
            _updateState(() {
              _activeSlashIndex =
                  (clampedSlash - 1 + slashCommands.length) %
                  slashCommands.length;
            });
          },
        } else if (_isFindOpen) ...{
          const SingleActivator(LogicalKeyboardKey.escape): () {
            _updateState(() => _isFindOpen = false);
            _editorFocusNode.requestFocus();
          },
        } else if (tableAtCaret != null) ...{
          const SingleActivator(LogicalKeyboardKey.tab): () =>
              _handleTableTab(reverse: false),
          const SingleActivator(LogicalKeyboardKey.tab, shift: true): () =>
              _handleTableTab(reverse: true),
        },
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_largeNoteSourceFallback && !_largeNoteBannerDismissed)
            Container(
              key: const ValueKey('large-note-source-banner'),
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPad,
                vertical: AppTokens.space1 + 2,
              ),
              decoration: BoxDecoration(
                color: AppTokens.elevated.withValues(alpha: 0.72),
                border: Border(
                  bottom: BorderSide(color: AppTokens.borderSubtle),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.gauge,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkSecondary,
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Expanded(
                    child: Text(
                      l10n.largeNoteSourceBanner,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  CapsuleSurface(
                    key: const ValueKey('large-note-enable-live'),
                    label: l10n.largeNoteEnableLive,
                    density: CapsuleDensity.compact,
                    onTap: () => _setLiveMode(true),
                  ),
                  const SizedBox(width: AppTokens.space1),
                  Tooltip(
                    message: l10n.close,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: () =>
                          _updateState(() => _largeNoteBannerDismissed = true),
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
          if (_saveError != null)
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPad,
                vertical: AppTokens.space1 + 2,
              ),
              color: AppTokens.signalRec.withValues(alpha: 0.12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _saveError!,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.signalRec,
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    hoverColor: AppTokens.hoverBg,
                    onTap: () => _updateState(() => _saveError = null),
                    child: Padding(
                      padding: const EdgeInsets.all(AppTokens.space1),
                      child: Icon(
                        LucideIcons.x,
                        size: AppTokens.iconXs,
                        color: AppTokens.signalRec,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_isFindOpen)
            Container(
              margin: EdgeInsets.fromLTRB(
                horizontalPad,
                AppTokens.space2,
                horizontalPad,
                AppTokens.space1,
              ),
              padding: const EdgeInsets.all(AppTokens.space3),
              decoration: BoxDecoration(
                color: AppTokens.overlay,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                border: Border.all(color: AppTokens.borderSubtle, width: 1),
                boxShadow: AppTheme.floatingShadow(),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _findController,
                          autofocus: true,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                          decoration: InputDecoration(
                            hintText: l10n.editorFindHint,
                            isDense: true,
                            suffixText: _findController.text.isEmpty
                                ? null
                                : '$matchCount',
                            suffixStyle: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                              tabular: true,
                            ),
                          ),
                          onChanged: (_) => _updateState(() {}),
                          onSubmitted: (_) => _findNext(),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space1),
                      IconButton(
                        tooltip: l10n.mobileBack,
                        iconSize: AppTokens.iconSm,
                        padding: EdgeInsets.zero,
                        style: IconButton.styleFrom(
                          tapTargetSize: touch
                              ? MaterialTapTargetSize.padded
                              : MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusSm,
                            ),
                          ),
                          hoverColor: AppTokens.hoverBg,
                        ),
                        constraints: BoxConstraints(
                          minWidth: findBtnSize,
                          minHeight: findBtnSize,
                        ),
                        onPressed: _findPrev,
                        icon: const Icon(LucideIcons.chevronUp),
                      ),
                      IconButton(
                        tooltip: l10n.editorFindNext,
                        iconSize: AppTokens.iconSm,
                        padding: EdgeInsets.zero,
                        style: IconButton.styleFrom(
                          tapTargetSize: touch
                              ? MaterialTapTargetSize.padded
                              : MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusSm,
                            ),
                          ),
                          hoverColor: AppTokens.hoverBg,
                        ),
                        constraints: BoxConstraints(
                          minWidth: findBtnSize,
                          minHeight: findBtnSize,
                        ),
                        onPressed: _findNext,
                        icon: const Icon(LucideIcons.chevronDown),
                      ),
                      IconButton(
                        tooltip: l10n.close,
                        iconSize: AppTokens.iconSm,
                        padding: EdgeInsets.zero,
                        style: IconButton.styleFrom(
                          tapTargetSize: touch
                              ? MaterialTapTargetSize.padded
                              : MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusSm,
                            ),
                          ),
                          hoverColor: AppTokens.hoverBg,
                        ),
                        constraints: BoxConstraints(
                          minWidth: findBtnSize,
                          minHeight: findBtnSize,
                        ),
                        onPressed: () {
                          _updateState(() => _isFindOpen = false);
                          _editorFocusNode.requestFocus();
                        },
                        icon: const Icon(LucideIcons.x),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.space2),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _replaceController,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                          decoration: InputDecoration(
                            hintText: l10n.editorReplaceHint,
                            isDense: true,
                          ),
                          onSubmitted: (_) => _replaceOne(),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space1),
                      TextButton(
                        onPressed: _replaceOne,
                        child: Text(
                          l10n.editorReplace,
                          style: AppTheme.ui(size: AppTokens.textKicker),
                        ),
                      ),
                      TextButton(
                        onPressed: _replaceAll,
                        child: Text(
                          l10n.editorReplaceAll,
                          style: AppTheme.ui(size: AppTokens.textKicker),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: DragTarget<NoteDocument>(
                    onWillAcceptWithDetails: (_) => true,
                    onAcceptWithDetails: (details) => _onDropNote(details.data),
                    builder: (context, candidates, rejected) {
                      return Container(
                        color: candidates.isNotEmpty
                            ? AppTokens.activeBg
                            : Colors.transparent,
                        child: NotificationListener<ScrollNotification>(
                          onNotification: (notification) {
                            if (notification.metrics.axis == Axis.vertical) {
                              _editorScrollNotifier.value =
                                  notification.metrics.pixels;
                            }
                            return false;
                          },
                          child: Stack(
                            clipBehavior: Clip.hardEdge,
                            children: [
                              Positioned.fill(
                                child: _liveMode
                                    ? LiveMarkdownEditor(
                                        controller: _liveController,
                                        padding: editorPadding,
                                        autofocus: true,
                                        codeFencePreviewBuilder:
                                            _buildLiveMermaidPreview,
                                        codeFencePreviewLanguages:
                                            const <String>{'mermaid'},
                                        spellCheckConfiguration:
                                            widget.controller.spellcheckEnabled
                                            ? SpellCheckConfiguration(
                                                spellCheckService:
                                                    LocalSpellCheckService
                                                        .instance,
                                                misspelledTextStyle:
                                                    AppTheme.ui(
                                                      size: editorFontSize,
                                                      color:
                                                          AppTokens.inkPrimary,
                                                      height: AppTokens
                                                          .editorLineHeight,
                                                    ).copyWith(
                                                      decoration: TextDecoration
                                                          .underline,
                                                      decorationStyle:
                                                          TextDecorationStyle
                                                              .wavy,
                                                      decorationColor: AppTokens
                                                          .signalRec
                                                          .withValues(
                                                            alpha: 0.7,
                                                          ),
                                                    ),
                                              )
                                            : null,
                                        contextMenuItemsBuilder:
                                            _dictionaryContextMenuItems,
                                        contextMenuBuilder:
                                            (context, editable) =>
                                                _buildSelectionContextMenu(
                                                  context,
                                                  editable,
                                                  editing: true,
                                                ),
                                        videoBuilder:
                                            (context, destination, alt) {
                                              final notePath =
                                                  widget
                                                      .controller
                                                      .selectedNode
                                                      ?.note
                                                      ?.absolutePath ??
                                                  '';
                                              final file = _resolveLocalImage(
                                                destination,
                                                widget
                                                    .controller
                                                    .snapshot
                                                    .rootPath,
                                                notePath,
                                              );
                                              if (file == null) {
                                                return Text(
                                                  destination,
                                                  style: AppTheme.ui(
                                                    size: AppTokens.textKicker,
                                                    color: AppTokens.inkMuted,
                                                  ),
                                                );
                                              }
                                              return ExternalVideoCard(
                                                absolutePath: file.path,
                                              );
                                            },
                                        mathBuilder:
                                            (context, expression, style) =>
                                                LatexMath(
                                                  expression: expression,
                                                  inline: true,
                                                  style: style,
                                                ),
                                        editorDecoration: InputDecoration(
                                          hintText: l10n.editorEmptyHint,
                                          contentPadding: editorContentPadding,
                                          hintStyle: AppTheme.ui(
                                            size: editorFontSize,
                                            color: AppTokens.inkMuted,
                                            height: AppTokens.editorLineHeight,
                                          ),
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          filled: false,
                                        ),
                                        onLinkTap: (destination, label) {
                                          if (destination.startsWith(
                                                'http://',
                                              ) ||
                                              destination.startsWith(
                                                'https://',
                                              )) {
                                            unawaited(
                                              _openExternalUrl(destination),
                                            );
                                          } else if (destination.isNotEmpty) {
                                            widget.controller
                                                .navigateToWikilink(
                                                  destination,
                                                );
                                          }
                                        },
                                        onWikiLinkTap: (target, alias) {
                                          final baseTarget = target
                                              .split('#')
                                              .first
                                              .trim();
                                          if (FileViewerRegistry.instance
                                                  .canOpen(baseTarget) ||
                                              target.contains('#')) {
                                            unawaited(
                                              widget.controller.openNoteByPath(
                                                target,
                                              ),
                                            );
                                          } else {
                                            widget.controller
                                                .navigateToWikilink(baseTarget);
                                          }
                                        },
                                        imageResolver: (destination) {
                                          final notePath =
                                              widget
                                                  .controller
                                                  .selectedNode
                                                  ?.note
                                                  ?.absolutePath ??
                                              '';
                                          final file = _resolveLocalImage(
                                            destination,
                                            widget.controller.snapshot.rootPath,
                                            notePath,
                                          );
                                          if (file != null)
                                            return FileImage(file);
                                          return defaultLiveMarkdownImageResolver(
                                            destination,
                                          );
                                        },
                                        theme: LiveMarkdownThemeData(
                                          bodyStyle: AppTheme.ui(
                                            size: editorFontSize,
                                            color: AppTokens.inkPrimary,
                                            height: AppTokens.editorLineHeight,
                                          ),
                                          h1Style: AppTheme.heading(size: 26),
                                          h2Style: AppTheme.heading(size: 21),
                                          h3Style: AppTheme.heading(size: 17.5),
                                          h4Style: AppTheme.ui(
                                            size: 15.5,
                                            weight: FontWeight.w700,
                                            color: AppTokens.inkPrimary,
                                          ),
                                          h5Style: AppTheme.ui(
                                            size: 14.5,
                                            weight: FontWeight.w600,
                                            color: AppTokens.inkPrimary,
                                          ),
                                          h6Style: AppTheme.ui(
                                            size: 13.5,
                                            weight: FontWeight.w600,
                                            color: AppTokens.inkSecondary,
                                          ),
                                          linkStyle:
                                              AppTheme.ui(
                                                size: editorFontSize,
                                                color: AppTokens.accentPrimary,
                                                height:
                                                    AppTokens.editorLineHeight,
                                              ).copyWith(
                                                decoration:
                                                    TextDecoration.underline,
                                                decorationColor: AppTokens
                                                    .accentPrimary
                                                    .withValues(alpha: 0.45),
                                              ),
                                          codeStyle:
                                              AppTheme.mono(
                                                size: AppTokens.textMeta + 1,
                                                color: AppTokens.inkPrimary,
                                              ).copyWith(
                                                backgroundColor:
                                                    AppTokens.codeBg,
                                              ),
                                          codeBlockDecoration: BoxDecoration(
                                            color: AppTokens.codeBg,
                                            borderRadius: BorderRadius.circular(
                                              AppTokens.radiusMd,
                                            ),
                                            border: Border.all(
                                              color: AppTokens.borderSubtle,
                                              width: 1,
                                            ),
                                          ),
                                          appearance: LiveMarkdownAppearance(
                                            syntaxColor: AppTokens.inkMuted,
                                            highlightColor:
                                                AppTokens.highlightBg,
                                            quoteColor: AppTokens.borderStrong,
                                            taskColor: AppTokens.accentPrimary,
                                            calloutAccentColor:
                                                AppTokens.accentPrimary,
                                            calloutBackgroundColor:
                                                AppTokens.surface,
                                            calloutBorderRadius:
                                                const BorderRadius.all(
                                                  Radius.circular(
                                                    AppTokens.radiusMd,
                                                  ),
                                                ),
                                          ),
                                        ),
                                      )
                                    : TextField(
                                        controller: _editorController,
                                        contextMenuBuilder:
                                            _buildSourceContextMenu,
                                        scrollController:
                                            _editorScrollController,
                                        focusNode: _editorFocusNode,
                                        undoController: _sourceUndoController,
                                        inputFormatters: <TextInputFormatter>[
                                          AutoPairFormatter(
                                            enabled: _autoPairEnabled,
                                          ),
                                        ],
                                        maxLines: null,
                                        expands: true,
                                        textAlignVertical:
                                            TextAlignVertical.top,
                                        spellCheckConfiguration:
                                            widget.controller.spellcheckEnabled
                                            ? SpellCheckConfiguration(
                                                spellCheckService:
                                                    LocalSpellCheckService
                                                        .instance,
                                                misspelledTextStyle:
                                                    AppTheme.ui(
                                                      size: editorFontSize,
                                                      color:
                                                          AppTokens.inkPrimary,
                                                      height: AppTokens
                                                          .editorLineHeight,
                                                    ).copyWith(
                                                      decoration: TextDecoration
                                                          .underline,
                                                      decorationStyle:
                                                          TextDecorationStyle
                                                              .wavy,
                                                      decorationColor: AppTokens
                                                          .signalRec
                                                          .withValues(
                                                            alpha: 0.7,
                                                          ),
                                                    ),
                                              )
                                            : null,
                                        style: AppTheme.ui(
                                          size: editorFontSize,
                                          color: AppTokens.inkPrimary,
                                          height: AppTokens.editorLineHeight,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: l10n.editorEmptyHint,
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          fillColor: Colors.transparent,
                                          filled: false,
                                          contentPadding: sourceContentPadding,
                                        ),
                                      ),
                              ),
                              if (showTitle)
                                Positioned(
                                  key: const ValueKey('note-editor-title'),
                                  left: horizontalPad,
                                  right: horizontalPad,
                                  top: AppTokens.space2,
                                  child: AnimatedBuilder(
                                    animation: _editorScrollNotifier,
                                    builder: (context, child) {
                                      return Transform.translate(
                                        offset: Offset(
                                          0,
                                          -_editorScrollNotifier.value,
                                        ),
                                        child: child,
                                      );
                                    },
                                    child: KeyedSubtree(
                                      key: _titleBlockKey,
                                      child: _buildDocumentTitleBlock(
                                        node,
                                        widget.controller,
                                        showTags: !isMobilePaper,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Floating non-jumping `[[` wikilink autocomplete popover
                if (suggestions.isNotEmpty)
                  Positioned(
                    left: horizontalPad,
                    right: horizontalPad,
                    top: AppTokens.space1,
                    child: Material(
                      color: Colors.transparent,
                      child: Container(
                        constraints: const BoxConstraints(maxHeight: 220),
                        decoration: BoxDecoration(
                          color: AppTokens.overlay,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusMd,
                          ),
                          border: Border.all(
                            color: AppTokens.borderSubtle,
                            width: 1,
                          ),
                          boxShadow: AppTheme.floatingShadow(),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                              child: Text(
                                'Link →',
                                style: AppTheme.ui(
                                  size: AppTokens.textKicker,
                                  weight: FontWeight.w600,
                                  color: AppTokens.inkMuted,
                                ),
                              ),
                            ),
                            Divider(height: 1, color: AppTokens.borderSubtle),
                            Flexible(
                              child: ListView.builder(
                                shrinkWrap: true,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppTokens.space1,
                                  vertical: AppTokens.space1,
                                ),
                                itemCount: suggestions.length,
                                itemBuilder: (context, i) {
                                  final active = i == clampedIndex;
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(
                                      AppTokens.radiusSm,
                                    ),
                                    onTap: () => _applyWikilinkSuggestion(
                                      suggestions[i],
                                    ),
                                    hoverColor: AppTokens.hoverBg,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: active
                                            ? AppTokens.activeBg
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(
                                          AppTokens.radiusSm,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            LucideIcons.fileText,
                                            size: AppTokens.iconXs,
                                            color: active
                                                ? AppTokens.accentPrimary
                                                : AppTokens.inkMuted,
                                          ),
                                          const SizedBox(
                                            width: AppTokens.space2,
                                          ),
                                          Expanded(
                                            child: Text(
                                              suggestions[i].label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTheme.ui(
                                                size: AppTokens.textMeta,
                                                weight: active
                                                    ? FontWeight.w600
                                                    : FontWeight.w400,
                                                color: active
                                                    ? AppTokens.inkPrimary
                                                    : AppTokens.inkSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Floating non-jumping `/` slash command popover
                if (suggestions.isEmpty && slashCommands.isNotEmpty)
                  Positioned(
                    left: horizontalPad,
                    right: horizontalPad,
                    top: AppTokens.space1,
                    child: Material(
                      color: Colors.transparent,
                      child: Container(
                        constraints: const BoxConstraints(maxHeight: 240),
                        decoration: BoxDecoration(
                          color: AppTokens.overlay,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusMd,
                          ),
                          border: Border.all(
                            color: AppTokens.borderSubtle,
                            width: 1,
                          ),
                          boxShadow: AppTheme.floatingShadow(),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListView.builder(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppTokens.space1,
                            vertical: AppTokens.space1,
                          ),
                          itemCount: slashCommands.length,
                          itemBuilder: (context, i) {
                            final cmd = slashCommands[i];
                            final active = i == clampedSlash;
                            return InkWell(
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusSm,
                              ),
                              onTap: () => _applySlashCommand(
                                cmd.snippet,
                                cursorBack: cmd.cursorBack,
                              ),
                              hoverColor: AppTokens.hoverBg,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: active
                                      ? AppTokens.activeBg
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(
                                    AppTokens.radiusSm,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      '/',
                                      style: AppTheme.mono(
                                        size: AppTokens.textMeta,
                                        color: active
                                            ? AppTokens.accentPrimary
                                            : AppTokens.inkMuted,
                                      ),
                                    ),
                                    const SizedBox(width: AppTokens.space2),
                                    Expanded(
                                      child: Text(
                                        cmd.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTheme.ui(
                                          size: AppTokens.textMeta,
                                          weight: active
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                          color: active
                                              ? AppTokens.inkPrimary
                                              : AppTokens.inkSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LockedNoteGate extends StatefulWidget {
  const _LockedNoteGate({
    required this.controller,
    required this.noteId,
    required this.title,
  });

  final WorkspaceController controller;
  final String noteId;
  final String title;

  @override
  State<_LockedNoteGate> createState() => _LockedNoteGateState();
}

class _LockedNoteGateState extends State<_LockedNoteGate> {
  final TextEditingController _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final l10n = AppLocalizations.of(context)!;
    if (_password.text.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.unlockNote(widget.noteId, _password.text);
      if (!mounted) return;
      setState(() => _busy = false);
    } on NoteLockException catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.wrongPassword ? l10n.lockWrongPassword : l10n.lockFailed;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = l10n.lockFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.lock,
                size: AppTokens.iconLg,
                color: AppTokens.inkMuted,
              ),
              const SizedBox(height: AppTokens.space3),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: AppTheme.ui(
                  size: AppTokens.textSection,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppTokens.space1),
              Text(
                l10n.lockNoteLockedHint,
                textAlign: TextAlign.center,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space4),
              TextField(
                controller: _password,
                autofocus: true,
                obscureText: true,
                onSubmitted: (_) => unawaited(_unlock()),
                decoration: InputDecoration(
                  labelText: l10n.lockPassword,
                  errorText: _error,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => unawaited(_unlock()),
                  icon: const Icon(
                    LucideIcons.lockOpen,
                    size: AppTokens.iconSm,
                  ),
                  label: Text(l10n.lockUnlock),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
