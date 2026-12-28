part of 'workspace_shell.dart';

class _FloatingIconAction extends StatelessWidget {
  const _FloatingIconAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.isActive = false,
    this.isHighlighted = false,
    this.showSignalDot = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool isActive;
  final bool isHighlighted;
  final bool showSignalDot;

  @override
  Widget build(BuildContext context) {
    final iconColor = isHighlighted
        ? AppTokens.signalRec
        : (isActive ? AppTokens.inkPrimary : AppTokens.inkSecondary);
    final touch = isMobileShellLayout(context);

    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        onTap: onPressed,
        child: AnimatedContainer(
          duration: AppTokens.duration(
            AppTokens.motionMicro,
            reducedMotion: MediaQuery.disableAnimationsOf(context),
          ),
          curve: AppTokens.curveStandard,
          width: touch ? 44 : 34,
          height: touch ? 44 : 34,
          decoration: BoxDecoration(
            color: isActive ? AppTokens.elevated : Colors.transparent,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: touch ? 17 : 15, color: iconColor),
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
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppTokens.duration(
          AppTokens.motionMicro,
          reducedMotion: MediaQuery.disableAnimationsOf(context),
        ),
        curve: AppTokens.curveStandard,
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space2 + 2,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: isActive ? AppTokens.elevated : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: isActive ? AppTokens.inkPrimary : AppTokens.inkMuted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  weight: isActive ? FontWeight.w600 : FontWeight.w400,
                  color: isActive
                      ? AppTokens.inkPrimary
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: AnimatedContainer(
        duration: AppTokens.duration(
              AppTokens.motionMicro,
              reducedMotion: MediaQuery.disableAnimationsOf(context),
            ),
        curve: AppTokens.curveStandard,
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space2,
          vertical: 4,
        ),
        decoration: BoxDecoration(
          color: isSelected ? AppTokens.accentPrimary : AppTokens.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: Border.all(
            color: isSelected ? AppTokens.accentPrimary : AppTokens.border,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: AppTheme.ui(
            size: AppTokens.textKicker,
            weight: isSelected ? FontWeight.w500 : FontWeight.w400,
            color: isSelected
                ? AppTokens.accentOnPrimary
                : AppTokens.inkSecondary,
          ),
        ),
      ),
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
    final bgColor = isScoped ? AppTokens.accentPrimary : AppTokens.surface;
    final borderColor = isScoped
        ? AppTokens.accentPrimary
        : (isExcluded ? AppTokens.border : AppTokens.border);
    final textColor = isScoped
        ? AppTokens.accentOnPrimary
        : (isExcluded ? AppTokens.inkMuted : AppTokens.inkSecondary);

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppTokens.radiusXs),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onScopeTap,
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
            child: Padding(
              padding: const EdgeInsets.only(
                left: AppTokens.space2,
                right: 6,
                top: 4,
                bottom: 4,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.folder, size: 11, color: textColor),
                  const SizedBox(width: 5),
                  Text(
                    folder,
                    style:
                        AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight: isScoped ? FontWeight.w500 : FontWeight.w400,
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
              borderRadius: BorderRadius.circular(AppTokens.radiusXs),
              child: Padding(
                padding: const EdgeInsets.only(
                  left: 2,
                  right: 6,
                  top: 4,
                  bottom: 4,
                ),
                child: Icon(
                  isExcluded ? LucideIcons.eye : LucideIcons.eyeOff,
                  size: 11,
                  color: isScoped
                      ? AppTokens.accentOnPrimary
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
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        side: BorderSide(color: AppTokens.borderStrong, width: 1),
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
                    borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                    border: Border.all(color: AppTokens.border, width: 1),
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
class _InactiveNotePreview extends StatelessWidget {
  const _InactiveNotePreview({
    required this.controller,
    required this.relativePath,
  });

  final WorkspaceController controller;
  final String relativePath;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final notes = controller.snapshot.notes
        .where((note) => note.relativePath == relativePath)
        .toList();
    if (notes.isEmpty) {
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
    final note = notes.first;
    return Container(
      color: AppTokens.canvas,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.space6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(note.title, style: AppTheme.heading(size: AppTokens.textHero)),
            const SizedBox(height: AppTokens.space4),
            MarkdownBody(
              data: note.body,
              styleSheet: MarkdownStyleSheet(
                p: AppTheme.ui(
                  size: 15,
                  color: AppTokens.inkSecondary,
                  height: 1.6,
                ),
                h1: AppTheme.heading(size: 22),
                h2: AppTheme.heading(size: 18),
                h3: AppTheme.heading(size: 16),
                code: AppTheme.mono(size: 13, color: AppTokens.inkPrimary),
                codeblockDecoration: BoxDecoration(
                  color: AppTokens.surface,
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  border: Border.all(color: AppTokens.border),
                ),
                blockquoteDecoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: AppTokens.borderStrong, width: 3),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StackedTabsPageView extends StatefulWidget {
  const _StackedTabsPageView({
    required this.activeIndex,
    required this.onPageChanged,
    required this.children,
    super.key,
  });

  final int activeIndex;
  final ValueChanged<int> onPageChanged;
  final List<Widget> children;

  @override
  State<_StackedTabsPageView> createState() => _StackedTabsPageViewState();
}

class _StackedTabsPageViewState extends State<_StackedTabsPageView> {
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: widget.activeIndex);
  }

  @override
  void didUpdateWidget(covariant _StackedTabsPageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeIndex != widget.activeIndex &&
        _pageController.hasClients) {
      final currentPage = _pageController.page?.round();
      if (currentPage != widget.activeIndex) {
        _pageController.jumpToPage(widget.activeIndex);
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView(
      scrollDirection: Axis.vertical,
      controller: _pageController,
      onPageChanged: widget.onPageChanged,
      children: widget.children,
    );
  }
}

