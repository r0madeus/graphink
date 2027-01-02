part of 'note_drawer.dart';

extension _NoteDrawerHeader on NoteDrawerState {
  /// Obsidian-style borderless inline H1 document title (editable to rename
  /// the note file on real vaults) with its tag strip underneath.
  Widget _buildDocumentTitleBlock(
    GraphNode node,
    WorkspaceController controller, {
    bool showTags = true,
  }) {
    final hidden = controller.isNodeLabelHidden(node.id);
    final canRename =
        !hidden &&
        node.note != null &&
        !node.isGhost &&
        !controller.snapshot.isSample;
    final isPhone = widget.hideChromeHeader;
    final titleStyle = AppTheme.heading(
      size: isPhone ? 28 : AppTokens.textDocumentTitle,
    ).copyWith(height: 1.24);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        canRename
            ? Focus(
                onFocusChange: (focused) {
                  if (!focused) {
                    unawaited(_commitInlineTitleRename(node));
                  }
                },
                child: TextField(
                  controller: _inlineTitleController,
                  focusNode: _inlineTitleFocusNode,
                  style: titleStyle,
                  maxLines: 2,
                  minLines: 1,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _commitInlineTitleRename(node),
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                  ),
                ),
              )
            : Text(
                hidden ? '••••••' : node.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: titleStyle,
              ),
        if (showTags && node.tags.isNotEmpty) ...[
          const SizedBox(height: AppTokens.space2),
          Wrap(
            spacing: AppTokens.space1,
            runSpacing: AppTokens.space1,
            children: [
              for (final tag in node.tags)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTokens.elevated.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                  ),
                  child: Text(
                    '#$tag',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  void _maybeScheduleTitleMeasure(BuildContext context, GraphNode node) {
    final width = MediaQuery.sizeOf(context).width.toStringAsFixed(1);
    final scale = MediaQuery.textScalerOf(context).scale(1).toStringAsFixed(2);
    final signature =
        '${node.id}|${node.label}|${node.tags.join(',')}|$width|$scale';
    if (_lastTitleMeasureSignature == signature) return;
    _lastTitleMeasureSignature = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final render = _titleBlockKey.currentContext?.findRenderObject();
      if (render is! RenderBox || !render.hasSize) return;
      final height = render.size.height;
      if (height <= 0 || (height - _titleBlockHeight).abs() <= 0.5) return;
      _updateState(() => _titleBlockHeight = height);
    });
  }

  /// Fixed 36px Obsidian-style View Header: back/forward + clickable breadcrumb
  /// + calm reading/edit toggle and overflow menu.
  Widget _buildViewHeader(GraphNode node, WorkspaceController controller) {
    final l10n = AppLocalizations.of(context)!;
    final hidden = controller.isNodeLabelHidden(node.id);
    final displayTitle = hidden ? '••••••' : node.label;
    final folder = node.note?.folder ?? '';
    final crumbs = <String>[
      if (folder.trim().isNotEmpty)
        ...folder.split('/').where((part) => part.isNotEmpty),
      displayTitle,
    ];

    Widget navButton({
      required IconData icon,
      required String tooltip,
      required VoidCallback? onTap,
    }) {
      return Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          child: SizedBox(
            width: 26,
            height: 26,
            child: Icon(
              icon,
              size: AppTokens.iconXs,
              color: onTap == null
                  ? AppTokens.inkMuted.withValues(alpha: 0.35)
                  : AppTokens.inkSecondary,
            ),
          ),
        ),
      );
    }

    final modeTooltip = controller.isEditing ? l10n.statusReading : l10n.edit;
    final modeIcon = controller.isEditing
        ? LucideIcons.bookOpen
        : LucideIcons.pencil;
    return Container(
      key: const ValueKey('note-view-header'),
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      decoration: BoxDecoration(
        color: AppTokens.canvas,
        border: Border(
          bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
        ),
      ),
      child: Row(
        children: [
          navButton(
            icon: LucideIcons.arrowLeft,
            tooltip: l10n.mobileBack,
            onTap: widget.onNavigateBack,
          ),
          const SizedBox(width: 2),
          navButton(
            icon: LucideIcons.arrowRight,
            tooltip: l10n.mobileForward,
            onTap: widget.onNavigateForward,
          ),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: Tooltip(
              message: displayTitle,
              child: InkWell(
                onTap: widget.onRevealInExplorer,
                borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                hoverColor: AppTokens.hoverBg,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Text(
                    crumbs.join(' / '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w500,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppTokens.space2),
          Stack(
            clipBehavior: Clip.none,
            children: [
              Tooltip(
                message: modeTooltip,
                child: InkWell(
                  onTap: _isSaving
                      ? null
                      : () {
                          if (controller.isEditing) {
                            unawaited(_saveEdit(exitEditMode: true));
                          } else {
                            _enterEditMode(node);
                          }
                        },
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  hoverColor: AppTokens.hoverBg,
                  child: SizedBox(
                    width: 30,
                    height: 30,
                    child: Icon(
                      modeIcon,
                      size: AppTokens.iconSm,
                      color: controller.isEditing
                          ? AppTokens.accentPrimary
                          : AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ),
              if (_hasUnsavedChanges)
                Positioned(
                  right: 5,
                  top: 5,
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppTokens.accentPrimary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 2),
          PopupMenuButton<String>(
            tooltip: l10n.mobileMore,
            padding: EdgeInsets.zero,
            iconSize: AppTokens.iconSm,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            style: IconButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              hoverColor: AppTokens.hoverBg,
            ),
            onSelected: (action) {
              switch (action) {
                case 'focus':
                  controller.focusNodeInLens(node.id);
                case 'bookmark':
                  controller.toggleBookmark();
                case 'stats':
                  unawaited(
                    showNoteStatsDialog(
                      context: context,
                      controller: controller,
                      node: node,
                      l10n: l10n,
                    ),
                  );
                case 'changeIcon':
                  unawaited(_showNoteIconPicker(node));
                case 'copyRelative':
                  if (node.note != null) {
                    unawaited(_copyNoteText(node.note!.relativePath));
                  }
                case 'copyAbsolute':
                  if (node.note != null) {
                    unawaited(_copyNoteText(node.note!.absolutePath));
                  }
                case 'copyUrl':
                  if (node.note != null) {
                    unawaited(
                      _copyNoteText(
                        'locus://open?vault=${Uri.encodeQueryComponent(controller.snapshot.rootPath)}&file=${Uri.encodeQueryComponent(node.note!.relativePath)}',
                      ),
                    );
                  }
                case 'openDefault':
                  if (node.note != null) {
                    unawaited(_openNoteInDefaultApp(node.note!));
                  }
                case 'revealFs':
                  if (node.note != null) {
                    unawaited(_revealNoteInFilesystem(node.note!));
                  }
                case 'showExplorer':
                  widget.onRevealInExplorer?.call();
                case 'localGraph':
                  controller.focusNodeInLens(node.id);
                case 'mode':
                  _setLiveMode(!_liveMode);
                case 'find':
                  _updateState(() => _isFindOpen = !_isFindOpen);
                case 'insert':
                  unawaited(showInsertSheet(context));
                case 'table':
                  unawaited(_openTableTools());
                case 'yaml':
                  _toggleRawFrontmatter();
                case 'history':
                  unawaited(_openHistory());
                case 'exportHtml':
                  unawaited(_exportHtml());
                case 'exportPdf':
                  unawaited(_exportPdf());
                case 'print':
                  unawaited(_printNote());
                case 'extractSelection':
                  unawaited(_extractSelectionToNote());
                case 'mergeNote':
                  unawaited(_mergeNoteIntoCurrent());
                case 'splitNote':
                  unawaited(openSplitNoteDialog());
                case 'slides':
                  openSlides();
                case 'spellcheck':
                  unawaited(_openSpellcheck());
                case 'focusMode':
                  _toggleFocusMode();
                case 'typewriterMode':
                  _toggleTypewriterMode();
                case 'autoPair':
                  _toggleAutoPair();
                case 'lockNote':
                  unawaited(_lockCurrentNote());
                case 'removeNoteLock':
                  unawaited(_removeNoteLock());
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'focus',
                height: 36,
                child: Text(l10n.focusNoteTooltip),
              ),
              if (node.note != null)
                PopupMenuItem<String>(
                  value: 'bookmark',
                  height: 36,
                  child: Text(l10n.toggleBookmarkCommand),
                ),
              if (node.note != null) ...[
                PopupMenuItem<String>(
                  value: 'stats',
                  height: 36,
                  child: Text(l10n.fileStatsTitle),
                ),
                PopupMenuItem<String>(
                  value: 'changeIcon',
                  height: 36,
                  child: Text(l10n.noteMenuChangeIcon),
                ),
                PopupMenuItem<String>(
                  value: 'copyRelative',
                  height: 36,
                  child: Text(l10n.copyRelativePath),
                ),
                PopupMenuItem<String>(
                  value: 'copyAbsolute',
                  height: 36,
                  child: Text(l10n.copyAbsolutePath),
                ),
                PopupMenuItem<String>(
                  value: 'copyUrl',
                  height: 36,
                  child: Text(l10n.copyLocusUrlCommand),
                ),
                PopupMenuItem<String>(
                  value: 'openDefault',
                  height: 36,
                  child: Text(l10n.openInDefaultApp),
                ),
                PopupMenuItem<String>(
                  value: 'revealFs',
                  height: 36,
                  child: Text(l10n.revealInFilesystem),
                ),
                PopupMenuItem<String>(
                  value: 'showExplorer',
                  height: 36,
                  child: Text(l10n.showInExplorer),
                ),
              ],
              PopupMenuItem<String>(
                value: 'localGraph',
                height: 36,
                child: Text(l10n.openInLocalGraph),
              ),
              if (controller.isEditing) ...[
                const PopupMenuDivider(height: 1),
                PopupMenuItem<String>(
                  value: 'mode',
                  height: 36,
                  child: Text(
                    _liveMode ? l10n.editorModeSource : l10n.editorModeLive,
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'focusMode',
                  height: 36,
                  child: Row(
                    children: [
                      if (_focusMode) ...[
                        const Icon(LucideIcons.check, size: AppTokens.iconXs),
                        const SizedBox(width: AppTokens.space2),
                      ],
                      Text(l10n.focusMode),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'typewriterMode',
                  height: 36,
                  child: Row(
                    children: [
                      if (_typewriterMode) ...[
                        const Icon(LucideIcons.check, size: AppTokens.iconXs),
                        const SizedBox(width: AppTokens.space2),
                      ],
                      Text(l10n.typewriterMode),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'autoPair',
                  height: 36,
                  child: Row(
                    children: [
                      if (_autoPairEnabled) ...[
                        const Icon(LucideIcons.check, size: AppTokens.iconXs),
                        const SizedBox(width: AppTokens.space2),
                      ],
                      Text(l10n.autoPair),
                    ],
                  ),
                ),

                PopupMenuItem<String>(
                  value: 'find',
                  height: 36,
                  child: Text(l10n.editorFindHint),
                ),
                PopupMenuItem<String>(
                  value: 'insert',
                  height: 36,
                  child: Text(l10n.mobileInsert),
                ),
                PopupMenuItem<String>(
                  value: 'table',
                  height: 36,
                  child: Text(l10n.tableTools),
                ),
                PopupMenuItem<String>(
                  value: 'extractSelection',
                  height: 36,
                  child: Text(l10n.extractSelectionToNote),
                ),
                PopupMenuItem<String>(
                  value: 'yaml',
                  height: 36,
                  child: Text(l10n.advancedFrontmatterTooltip),
                ),
              ],
              if (node.note != null &&
                  !NoteLockService.isLocked(node.note!.rawContent)) ...[
                const PopupMenuDivider(height: 1),
                PopupMenuItem<String>(
                  value: 'lockNote',
                  height: 36,
                  child: Text(l10n.lockNoteMenu),
                ),
                if (controller.isNoteUnlocked(node.note!.id))
                  PopupMenuItem<String>(
                    value: 'removeNoteLock',
                    height: 36,
                    child: Text(l10n.lockRemoveMenu),
                  ),
              ],
              const PopupMenuDivider(height: 1),
              PopupMenuItem<String>(
                value: 'history',
                height: 36,
                child: Text(l10n.editorHistoryTooltip),
              ),
              PopupMenuItem<String>(
                value: 'mergeNote',
                height: 36,
                child: Text(l10n.mergeNoteCommand),
              ),
              if (node.note != null) ...[
                PopupMenuItem<String>(
                  value: 'splitNote',
                  height: 36,
                  child: Text(l10n.splitNoteCommand),
                ),
                PopupMenuItem<String>(
                  value: 'slides',
                  height: 36,
                  child: Text(l10n.openSlidesCommand),
                ),
              ],
              PopupMenuItem<String>(
                value: 'spellcheck',
                height: 36,
                child: Text(l10n.spellcheckCommand),
              ),
              PopupMenuItem<String>(
                value: 'exportHtml',
                height: 36,
                child: Text(l10n.exportHtml),
              ),
              PopupMenuItem<String>(
                value: 'exportPdf',
                height: 36,
                child: Text(l10n.exportPdf),
              ),
              PopupMenuItem<String>(
                value: 'print',
                height: 36,
                child: Text(l10n.printNote),
              ),
            ],
            icon: Icon(
              LucideIcons.ellipsisVertical,
              size: AppTokens.iconSm,
              color: AppTokens.inkMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptySelection() {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.compass,
              size: AppTokens.iconLg,
              color: AppTokens.inkMuted,
            ),
            const SizedBox(height: AppTokens.space3),
            Text(
              l10n.noNoteSelected,
              textAlign: TextAlign.center,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkSecondary,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _headerIconButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onTap,
    required bool touch,
    Color? color,
    bool active = false,
  }) {
    final boxSize = touch ? kMinTouchTarget : 32.0;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? AppTokens.activeBg : Colors.transparent,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          onTap: onTap,
          child: SizedBox(
            width: boxSize,
            height: boxSize,
            child: Center(
              child: Icon(
                icon,
                size: AppTokens.iconSm,
                color:
                    color ??
                    (active ? AppTokens.accentPrimary : AppTokens.inkMuted),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    GraphNode node,
    WorkspaceController controller, {
    bool isFullTab = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final touch = isTouchLayout(context);
    final hidden = controller.isNodeLabelHidden(node.id);
    final displayTitle = hidden ? '••••••' : node.label;
    final canRename =
        isFullTab &&
        !hidden &&
        node.note != null &&
        !node.isGhost &&
        !controller.snapshot.isSample;

    final horizontalPad = _paperHorizontalPadding(context);
    final btnSize = touch ? kMinTouchTarget : 32.0;
    final bookmarked =
        node.note != null && controller.isBookmarked(node.note!.relativePath);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPad,
        isFullTab ? AppTokens.space4 : AppTokens.space3,
        isFullTab ? horizontalPad : AppTokens.space3,
        isFullTab ? AppTokens.space1 : AppTokens.space2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: canRename
                    ? Focus(
                        onFocusChange: (focused) {
                          if (!focused) {
                            unawaited(_commitInlineTitleRename(node));
                          }
                        },
                        child: TextField(
                          controller: _inlineTitleController,
                          focusNode: _inlineTitleFocusNode,
                          style: AppTheme.heading(
                            size: isFullTab
                                ? AppTokens.textDocumentTitle
                                : AppTokens.textPageTitle,
                          ),
                          maxLines: 2,
                          minLines: 1,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _commitInlineTitleRename(node),
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                          ),
                        ),
                      )
                    : Text(
                        displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.heading(
                          size: isFullTab
                              ? AppTokens.textDocumentTitle
                              : AppTokens.textPageTitle,
                        ),
                      ),
              ),
              const SizedBox(width: AppTokens.space2),
              _headerIconButton(
                tooltip: l10n.focusNoteTooltip,
                icon: LucideIcons.focus,
                touch: touch,
                onTap: () => controller.focusNodeInLens(node.id),
              ),
              if (widget.onToggleExpand != null)
                _headerIconButton(
                  tooltip: widget.isExpanded
                      ? l10n.restorePanelTooltip
                      : l10n.expandPanelTooltip,
                  icon: widget.isExpanded
                      ? LucideIcons.minimize2
                      : LucideIcons.maximize2,
                  touch: touch,
                  onTap: widget.onToggleExpand,
                ),
              if (node.note != null) ...[
                _headerIconButton(
                  tooltip: l10n.toggleBookmarkCommand,
                  icon: bookmarked
                      ? LucideIcons.bookmarkCheck
                      : LucideIcons.bookmark,
                  touch: touch,
                  active: bookmarked,
                  onTap: () => controller.toggleBookmark(),
                ),
                const SizedBox(width: AppTokens.space1),
                if (controller.isEditing)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      backgroundColor: AppTokens.accentPrimary,
                      foregroundColor: AppTokens.accentOnPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      minimumSize: Size(0, touch ? kMinTouchTarget : 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      ),
                    ),
                    onPressed: _isSaving ? null : () => _saveEdit(),
                    icon: const Icon(LucideIcons.check, size: AppTokens.iconXs),
                    label: Text(
                      _isSaving ? l10n.savingLabel : l10n.save,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: FontWeight.w600,
                        color: AppTokens.accentOnPrimary,
                      ),
                    ),
                  )
                else
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      backgroundColor: AppTokens.elevated.withValues(
                        alpha: 0.75,
                      ),
                      foregroundColor: AppTokens.inkPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      minimumSize: Size(0, touch ? kMinTouchTarget : 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      ),
                    ),
                    onPressed: () {
                      final (fm, body) = MarkdownNoteParser.splitFrontmatter(
                        node.note!.rawContent,
                      );
                      _preservedFrontmatter = fm;
                      _loadBothControllers(
                        _showRawFrontmatter ? node.note!.rawContent : body,
                      );
                      _hasUnsavedChanges = false;
                      controller.setEditing(true);
                    },
                    icon: const Icon(
                      LucideIcons.pencil,
                      size: AppTokens.iconXs,
                    ),
                    label: Text(
                      l10n.edit,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: FontWeight.w500,
                      ),
                    ),
                  ),
                const SizedBox(width: AppTokens.space1),
                PopupMenuButton<String>(
                  tooltip: l10n.mobileMore,
                  iconSize: AppTokens.iconSm,
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    tapTargetSize: touch
                        ? MaterialTapTargetSize.padded
                        : MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    ),
                    hoverColor: AppTokens.hoverBg,
                  ),
                  constraints: BoxConstraints(
                    minWidth: btnSize,
                    minHeight: btnSize,
                  ),
                  onSelected: (action) {
                    switch (action) {
                      case 'stats':
                        unawaited(
                          showNoteStatsDialog(
                            context: context,
                            controller: controller,
                            node: node,
                            l10n: l10n,
                          ),
                        );
                      case 'changeIcon':
                        unawaited(_showNoteIconPicker(node));
                      case 'copyRelative':
                        if (node.note != null) {
                          unawaited(_copyNoteText(node.note!.relativePath));
                        }
                      case 'copyAbsolute':
                        if (node.note != null) {
                          unawaited(_copyNoteText(node.note!.absolutePath));
                        }
                      case 'copyUrl':
                        if (node.note != null) {
                          unawaited(
                            _copyNoteText(
                              'locus://open?vault=${Uri.encodeQueryComponent(controller.snapshot.rootPath)}&file=${Uri.encodeQueryComponent(node.note!.relativePath)}',
                            ),
                          );
                        }
                      case 'openDefault':
                        if (node.note != null) {
                          unawaited(_openNoteInDefaultApp(node.note!));
                        }
                      case 'revealFs':
                        if (node.note != null) {
                          unawaited(_revealNoteInFilesystem(node.note!));
                        }
                      case 'showExplorer':
                        widget.onRevealInExplorer?.call();
                      case 'localGraph':
                        controller.focusNodeInLens(node.id);
                      case 'mode':
                        _setLiveMode(!_liveMode);
                      case 'find':
                        _updateState(() => _isFindOpen = !_isFindOpen);
                      case 'insert':
                        unawaited(showInsertSheet(context));
                      case 'table':
                        unawaited(_openTableTools());
                      case 'yaml':
                        _toggleRawFrontmatter();
                      case 'history':
                        unawaited(_openHistory());
                      case 'exportHtml':
                        unawaited(_exportHtml());
                      case 'exportPdf':
                        unawaited(_exportPdf());
                      case 'print':
                        unawaited(_printNote());
                      case 'extractSelection':
                        unawaited(_extractSelectionToNote());
                      case 'mergeNote':
                        unawaited(_mergeNoteIntoCurrent());
                      case 'splitNote':
                        unawaited(openSplitNoteDialog());
                      case 'slides':
                        openSlides();
                      case 'spellcheck':
                        unawaited(_openSpellcheck());
                      case 'focusMode':
                        _toggleFocusMode();
                      case 'typewriterMode':
                        _toggleTypewriterMode();
                      case 'autoPair':
                        _toggleAutoPair();
                      case 'lockNote':
                        unawaited(_lockCurrentNote());
                      case 'removeNoteLock':
                        unawaited(_removeNoteLock());
                    }
                  },
                  itemBuilder: (context) => [
                    if (node.note != null) ...[
                      PopupMenuItem<String>(
                        value: 'stats',
                        height: 36,
                        child: Text(l10n.fileStatsTitle),
                      ),
                      PopupMenuItem<String>(
                        value: 'changeIcon',
                        height: 36,
                        child: Text(l10n.noteMenuChangeIcon),
                      ),
                      PopupMenuItem<String>(
                        value: 'copyRelative',
                        height: 36,
                        child: Text(l10n.copyRelativePath),
                      ),
                      PopupMenuItem<String>(
                        value: 'copyAbsolute',
                        height: 36,
                        child: Text(l10n.copyAbsolutePath),
                      ),
                      PopupMenuItem<String>(
                        value: 'copyUrl',
                        height: 36,
                        child: Text(l10n.copyLocusUrlCommand),
                      ),
                      PopupMenuItem<String>(
                        value: 'openDefault',
                        height: 36,
                        child: Text(l10n.openInDefaultApp),
                      ),
                      PopupMenuItem<String>(
                        value: 'revealFs',
                        height: 36,
                        child: Text(l10n.revealInFilesystem),
                      ),
                      PopupMenuItem<String>(
                        value: 'showExplorer',
                        height: 36,
                        child: Text(l10n.showInExplorer),
                      ),
                      const PopupMenuDivider(height: 1),
                    ],
                    PopupMenuItem<String>(
                      value: 'localGraph',
                      height: 36,
                      child: Text(l10n.openInLocalGraph),
                    ),
                    if (controller.isEditing) ...[
                      PopupMenuItem<String>(
                        value: 'mode',
                        height: 36,
                        child: Text(
                          _liveMode
                              ? l10n.editorModeSource
                              : l10n.editorModeLive,
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'focusMode',
                        height: 36,
                        child: Row(
                          children: [
                            if (_focusMode) ...[
                              const Icon(
                                LucideIcons.check,
                                size: AppTokens.iconXs,
                              ),
                              const SizedBox(width: AppTokens.space2),
                            ],
                            Text(l10n.focusMode),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'typewriterMode',
                        height: 36,
                        child: Row(
                          children: [
                            if (_typewriterMode) ...[
                              const Icon(
                                LucideIcons.check,
                                size: AppTokens.iconXs,
                              ),
                              const SizedBox(width: AppTokens.space2),
                            ],
                            Text(l10n.typewriterMode),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'autoPair',
                        height: 36,
                        child: Row(
                          children: [
                            if (_autoPairEnabled) ...[
                              const Icon(
                                LucideIcons.check,
                                size: AppTokens.iconXs,
                              ),
                              const SizedBox(width: AppTokens.space2),
                            ],
                            Text(l10n.autoPair),
                          ],
                        ),
                      ),

                      PopupMenuItem<String>(
                        value: 'find',
                        height: 36,
                        child: Text(l10n.editorFindHint),
                      ),
                      PopupMenuItem<String>(
                        value: 'insert',
                        height: 36,
                        child: Text(l10n.mobileInsert),
                      ),
                      PopupMenuItem<String>(
                        value: 'table',
                        height: 36,
                        child: Text(l10n.tableTools),
                      ),
                      PopupMenuItem<String>(
                        value: 'extractSelection',
                        height: 36,
                        child: Text(l10n.extractSelectionToNote),
                      ),
                      PopupMenuItem<String>(
                        value: 'yaml',
                        height: 36,
                        child: Text(l10n.advancedFrontmatterTooltip),
                      ),
                      const PopupMenuDivider(height: 1),
                    ],
                    if (node.note != null &&
                        !NoteLockService.isLocked(node.note!.rawContent)) ...[
                      const PopupMenuDivider(height: 1),
                      PopupMenuItem<String>(
                        value: 'lockNote',
                        height: 36,
                        child: Text(l10n.lockNoteMenu),
                      ),
                      if (controller.isNoteUnlocked(node.note!.id))
                        PopupMenuItem<String>(
                          value: 'removeNoteLock',
                          height: 36,
                          child: Text(l10n.lockRemoveMenu),
                        ),
                    ],
                    PopupMenuItem<String>(
                      value: 'history',
                      height: 36,
                      child: Text(l10n.editorHistoryTooltip),
                    ),
                    PopupMenuItem<String>(
                      value: 'mergeNote',
                      height: 36,
                      child: Text(l10n.mergeNoteCommand),
                    ),
                    if (node.note != null) ...[
                      PopupMenuItem<String>(
                        value: 'splitNote',
                        height: 36,
                        child: Text(l10n.splitNoteCommand),
                      ),
                      PopupMenuItem<String>(
                        value: 'slides',
                        height: 36,
                        child: Text(l10n.openSlidesCommand),
                      ),
                    ],
                    PopupMenuItem<String>(
                      value: 'spellcheck',
                      height: 36,
                      child: Text(l10n.spellcheckCommand),
                    ),
                    PopupMenuItem<String>(
                      value: 'exportHtml',
                      height: 36,
                      child: Text(l10n.exportHtml),
                    ),
                    PopupMenuItem<String>(
                      value: 'exportPdf',
                      height: 36,
                      child: Text(l10n.exportPdf),
                    ),
                    PopupMenuItem<String>(
                      value: 'print',
                      height: 36,
                      child: Text(l10n.printNote),
                    ),
                  ],
                  icon: Icon(
                    LucideIcons.ellipsisVertical,
                    size: AppTokens.iconSm,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ],
              _headerIconButton(
                tooltip: l10n.close,
                icon: LucideIcons.x,
                touch: touch,
                onTap: controller.toggleDrawer,
              ),
            ],
          ),
          if (node.tags.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space2),
            Wrap(
              spacing: AppTokens.space1,
              runSpacing: AppTokens.space1,
              children: node.tags
                  .map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space2,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTokens.elevated.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusFull,
                        ),
                      ),
                      child: Text(
                        '#$tag',
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _submitQuickRelation(GraphNode node) async {
    final type = _relationTypeController.text.trim();
    final target = _relationTargetController.text.trim();
    final note = _relationNoteController.text.trim();
    if (type.isEmpty || target.isEmpty) return;

    await widget.controller.addTypedRelation(
      sourceId: node.id,
      relationType: type,
      targetTitle: target,
      note: note.isEmpty ? null : note,
    );
    _relationTargetController.clear();
    _relationNoteController.clear();
    if (mounted) {
      _updateState(() => _isAddingRelation = false);
    }
  }
}
