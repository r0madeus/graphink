part of 'workspace_shell.dart';

class _FloatingIconAction extends StatelessWidget {
  const _FloatingIconAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.isActive = false,
    this.showSignalDot = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool isActive;
  final bool showSignalDot;

  @override
  Widget build(BuildContext context) {
    final iconColor = isActive
        ? AppTokens.accentPrimary
        : AppTokens.inkSecondary;
    final touch = isMobileShellLayout(context);

    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        onTap: onPressed,
        child: AnimatedContainer(
          duration: AppTokens.duration(
            AppTokens.motionMicro,
            reducedMotion: MediaQuery.disableAnimationsOf(context),
          ),
          curve: AppTokens.curveStandard,
          width: touch ? 44 : 36,
          height: touch ? 44 : 36,
          decoration: BoxDecoration(
            color: isActive ? AppTokens.activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                icon,
                size: touch ? AppTokens.iconMd : AppTokens.iconSm,
                color: iconColor,
              ),
              if (showSignalDot)
                Positioned(
                  right: 7,
                  top: 7,
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppTokens.signalRec,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeSegment extends StatelessWidget {
  const _ModeSegment({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      hoverColor: AppTokens.hoverBg,
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppTokens.duration(
          AppTokens.motionMicro,
          reducedMotion: MediaQuery.disableAnimationsOf(context),
        ),
        curve: AppTokens.curveStandard,
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: isActive ? AppTokens.activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: AppTokens.iconXs,
              color: isActive ? AppTokens.accentPrimary : AppTokens.inkMuted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  weight: isActive ? FontWeight.w600 : FontWeight.w500,
                  color: isActive
                      ? AppTokens.accentPrimary
                      : AppTokens.inkSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CapsuleSurface(
      label: label,
      selected: isSelected,
      onTap: onTap,
      density: CapsuleDensity.compact,
    );
  }
}

class _FolderFilterChip extends StatelessWidget {
  const _FolderFilterChip({
    required this.folder,
    required this.isScoped,
    required this.isExcluded,
    required this.hideTooltip,
    required this.showTooltip,
    required this.onScopeTap,
    required this.onExcludeTap,
  });

  final String folder;
  final bool isScoped;
  final bool isExcluded;
  final String hideTooltip;
  final String showTooltip;
  final VoidCallback onScopeTap;
  final VoidCallback onExcludeTap;

  @override
  Widget build(BuildContext context) {
    final bgColor = isScoped
        ? AppTokens.activeBg
        : AppTokens.elevated.withValues(alpha: 0.7);
    final textColor = isScoped
        ? AppTokens.accentPrimary
        : (isExcluded ? AppTokens.inkMuted : AppTokens.inkSecondary);

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onScopeTap,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            hoverColor: AppTokens.hoverBg,
            child: Padding(
              padding: const EdgeInsets.only(
                left: 10,
                right: 6,
                top: 6,
                bottom: 6,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.folder,
                    size: AppTokens.iconXs,
                    color: textColor,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    folder,
                    style:
                        AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight: isScoped ? FontWeight.w600 : FontWeight.w500,
                          color: textColor,
                        ).copyWith(
                          decoration: isExcluded
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                        ),
                  ),
                ],
              ),
            ),
          ),
          Tooltip(
            message: isExcluded ? showTooltip : hideTooltip,
            child: InkWell(
              onTap: onExcludeTap,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: 2,
                  right: 10,
                  top: 6,
                  bottom: 6,
                ),
                child: Icon(
                  isExcluded ? LucideIcons.eye : LucideIcons.eyeOff,
                  size: AppTokens.iconXs,
                  color: isScoped
                      ? AppTokens.accentPrimary
                      : (isExcluded ? AppTokens.signalRec : AppTokens.inkMuted),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NewNoteDialog extends StatefulWidget {
  const _NewNoteDialog({
    this.availableFolders = const <String>[],
    this.initialFolder = '',
  });

  final List<String> availableFolders;
  final String initialFolder;

  @override
  State<_NewNoteDialog> createState() => _NewNoteDialogState();
}

class _NewNoteDialogState extends State<_NewNoteDialog> {
  final TextEditingController _titleController = TextEditingController();
  late String _selectedFolder;

  @override
  void initState() {
    super.initState();
    _selectedFolder = widget.availableFolders.contains(widget.initialFolder)
        ? widget.initialFolder
        : '';
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop((_titleController.text, _selectedFolder));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasFolders = widget.availableFolders.isNotEmpty;

    return Dialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        side: BorderSide(color: AppTokens.borderSubtle, width: 1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.newNoteDialogTitle,
                style: AppTheme.ui(
                  size: AppTokens.textBody,
                  weight: FontWeight.w600,
                  color: AppTokens.inkPrimary,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              TextField(
                controller: _titleController,
                autofocus: true,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: InputDecoration(hintText: l10n.newNoteHint),
                onSubmitted: (_) => _submit(),
              ),
              if (hasFolders) ...[
                const SizedBox(height: AppTokens.space3),
                Text(
                  l10n.folderFieldLabel,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTokens.canvas,
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    border: Border.all(color: AppTokens.borderSubtle, width: 1),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedFolder,
                      isExpanded: true,
                      isDense: true,
                      dropdownColor: AppTokens.overlay,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.inkPrimary,
                      ),
                      items: <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(
                          value: '',
                          child: Text(l10n.vaultRootFolder),
                        ),
                        for (final folder in widget.availableFolders)
                          DropdownMenuItem<String>(
                            value: folder,
                            child: Text(
                              folder,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _selectedFolder = value);
                        }
                      },
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppTokens.space4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  FilledButton(onPressed: _submit, child: Text(l10n.create)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Read-only preview used by non-focused note panes in split layouts.
///
/// Subscribes selectively to [WorkspaceController.liveNoteDraftListenable] and
/// [WorkspaceController.splitScrollPositionListenable] so opening the same
/// note side-by-side (Edit + Preview) updates live as you type and optionally
/// synchronizes scroll position.
class _InactiveNotePreview extends StatefulWidget {
  const _InactiveNotePreview({
    required this.controller,
    required this.relativePath,
  });

  final WorkspaceController controller;
  final String relativePath;

  @override
  State<_InactiveNotePreview> createState() => _InactiveNotePreviewState();
}

class _InactiveNotePreviewState extends State<_InactiveNotePreview> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    widget.controller.splitScrollPositionListenable.addListener(
      _onSplitScrollPositionChanged,
    );
  }

  @override
  void didUpdateWidget(covariant _InactiveNotePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.splitScrollPositionListenable.removeListener(
        _onSplitScrollPositionChanged,
      );
      widget.controller.splitScrollPositionListenable.addListener(
        _onSplitScrollPositionChanged,
      );
    }
  }

  @override
  void dispose() {
    widget.controller.splitScrollPositionListenable.removeListener(
      _onSplitScrollPositionChanged,
    );
    _scrollController.dispose();
    super.dispose();
  }

  void _onSplitScrollPositionChanged() {
    if (!widget.controller.splitScrollSyncEnabled) return;
    final pos = widget.controller.splitScrollPositionListenable.value;
    if (pos == null || pos.relativePath != widget.relativePath) return;
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    if (max <= 0) return;
    final target = (max * pos.fraction).clamp(0.0, max);
    if ((_scrollController.offset - target).abs() > 1.5) {
      _scrollController.jumpTo(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.snapshot.notes
        .where((n) => n.relativePath == widget.relativePath)
        .firstOrNull;
    if (note == null) {
      return Center(
        child: Text(
          l10n.paneEmpty,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkMuted,
          ),
        ),
      );
    }

    final isMirroredActiveNote =
        widget.controller.selectedNode?.note?.relativePath ==
        widget.relativePath;

    return ValueListenableBuilder<LiveNoteDraft?>(
      valueListenable: widget.controller.liveNoteDraftListenable,
      builder: (context, draft, _) {
        final hasLiveDraft =
            draft != null && draft.relativePath == widget.relativePath;
        final bodyText = hasLiveDraft
            ? MarkdownNoteParser.splitFrontmatter(draft.rawContent).$2
            : note.body;

        return Container(
          color: AppTokens.canvas,
          child: Column(
            children: [
              if (isMirroredActiveNote || hasLiveDraft)
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTokens.surface,
                    border: Border(
                      bottom: BorderSide(color: AppTokens.borderSubtle),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: hasLiveDraft
                              ? AppTokens.accentPrimary
                              : AppTokens.inkMuted,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Text(
                        l10n.splitLivePreviewBadge,
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight: FontWeight.w600,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                      const Spacer(),
                      ValueListenableBuilder<bool>(
                        valueListenable:
                            widget.controller.splitScrollSyncListenable,
                        builder: (context, syncOn, _) {
                          return Tooltip(
                            message: syncOn
                                ? l10n.splitScrollSyncOn
                                : l10n.splitScrollSyncOff,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusXs,
                              ),
                              onTap: widget.controller.toggleSplitScrollSync,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppTokens.space2,
                                  vertical: 3,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      syncOn
                                          ? LucideIcons.link2
                                          : LucideIcons.unlink2,
                                      size: AppTokens.iconXs,
                                      color: syncOn
                                          ? AppTokens.accentPrimary
                                          : AppTokens.inkMuted,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      syncOn
                                          ? l10n.splitScrollSyncOn
                                          : l10n.splitScrollSyncOff,
                                      style: AppTheme.ui(
                                        size: AppTokens.textKicker,
                                        color: syncOn
                                            ? AppTokens.accentPrimary
                                            : AppTokens.inkMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final horizontalPad = constraints.maxWidth > 820
                        ? (constraints.maxWidth - 740) / 2
                        : AppTokens.space6;
                    return SingleChildScrollView(
                      controller: _scrollController,
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPad,
                        vertical: AppTokens.space6,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            note.title,
                            style: AppTheme.heading(
                              size: AppTokens.textDocumentTitle,
                            ),
                          ),
                          const SizedBox(height: AppTokens.space4),
                          MarkdownBody(
                            data: bodyText,
                            styleSheet: MarkdownStyleSheet(
                              p: AppTheme.ui(
                                size: AppTokens.textEditorDesktop,
                                color: AppTokens.inkPrimary,
                                height: AppTokens.editorLineHeight,
                              ),
                              h1: AppTheme.heading(size: 26),
                              h2: AppTheme.heading(size: 21),
                              h3: AppTheme.heading(size: 17.5),
                              a: AppTheme.ui(
                                size: AppTokens.textEditorDesktop,
                                color: AppTokens.accentPrimary,
                              ),
                              code: AppTheme.mono(
                                size: 13.5,
                                color: AppTokens.inkPrimary,
                              ).copyWith(backgroundColor: AppTokens.codeBg),
                              codeblockDecoration: BoxDecoration(
                                color: AppTokens.codeBg,
                                borderRadius: BorderRadius.circular(
                                  AppTokens.radiusSm,
                                ),
                                border: Border.all(
                                  color: AppTokens.borderSubtle,
                                ),
                              ),
                              blockquoteDecoration: BoxDecoration(
                                border: Border(
                                  left: BorderSide(
                                    color: AppTokens.borderStrong,
                                    width: 3,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Obsidian-style horizontal stacked tabs: each non-active tab collapses to a
/// clickable 36px vertical rotated title spine while the active tab expands
/// cleanly without intercepting vertical note scrolling.
class _StackedTabsPageView extends StatelessWidget {
  const _StackedTabsPageView({
    required this.activeIndex,
    required this.onPageChanged,
    required this.children,
    this.titles = const <String>[],
    this.icons = const <IconData?>[],
    super.key,
  });

  final int activeIndex;
  final ValueChanged<int> onPageChanged;
  final List<Widget> children;
  final List<String> titles;
  final List<IconData?> icons;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final safeActive = activeIndex.clamp(0, children.length - 1);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++)
          if (i == safeActive)
            Expanded(
              child: AnimatedSwitcher(
                duration: AppTokens.duration(
                  AppTokens.motionMicro,
                  reducedMotion: reduced,
                ),
                child: KeyedSubtree(key: ValueKey<int>(i), child: children[i]),
              ),
            )
          else
            _StackedTabSpine(
              title: i < titles.length && titles[i].isNotEmpty
                  ? titles[i]
                  : '#${i + 1}',
              icon: i < icons.length ? icons[i] : null,
              onTap: () => onPageChanged(i),
            ),
      ],
    );
  }
}

class _StackedTabSpine extends StatefulWidget {
  const _StackedTabSpine({required this.title, required this.onTap, this.icon});

  final String title;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  State<_StackedTabSpine> createState() => _StackedTabSpineState();
}

class _StackedTabSpineState extends State<_StackedTabSpine> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          width: 36,
          decoration: BoxDecoration(
            color: _hovered ? AppTokens.hoverBg : AppTokens.surface,
            border: Border(
              left: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
              right: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: AppTokens.space4),
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: AppTokens.iconXs,
                  color: _hovered ? AppTokens.inkPrimary : AppTokens.inkMuted,
                ),
                const SizedBox(height: AppTokens.space2),
              ],
              Flexible(
                child: RotatedBox(
                  quarterTurns: 1,
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w500,
                      color: _hovered
                          ? AppTokens.inkPrimary
                          : AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
