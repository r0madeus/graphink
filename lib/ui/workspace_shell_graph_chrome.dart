part of 'workspace_shell.dart';

extension _WorkspaceShellGraphChrome on _WorkspaceShellState {
  Widget _buildCanvasStage(
    WorkspaceController controller, {
    required AppLocalizations l10n,
    required _LayoutTier tier,
  }) {
    final isPhone = tier == _LayoutTier.phone;
    final isDesktop = tier == _LayoutTier.desktop;
    // Non-desktop phone chrome overlays a 44px floating action pill (and FAB)
    // at the bottom; keep canvas controls and stats above it.
    final floatingBottomInset = isDesktop ? AppTokens.space4 : 88.0;
    final hasActiveModes =
        (controller.viewMode == GraphViewMode.lens &&
            controller.selectedNode != null) ||
        controller.isLinkMode ||
        controller.activeFolder != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final popoverMaxHeight = (constraints.maxHeight - 104).clamp(
          160.0,
          520.0,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: _buildCanvasContent(
                controller,
                l10n: l10n,
                bottomControlInset: floatingBottomInset,
              ),
            ),

            if (_isFiltersOpen)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => _updateState(() => _isFiltersOpen = false),
                ),
              ),

            if (isDesktop) ...[
              // Graph filters & search live only inside the graph canvas.
              Positioned(
                left: AppTokens.space3,
                right: 300,
                top: AppTokens.space2,
                child: AnimatedPopoverCard(
                  visible: hasActiveModes,
                  reducedMotion: controller.reducedMotion,
                  child: _buildActiveModeBadges(controller, l10n: l10n),
                ),
              ),
              Positioned(
                right: AppTokens.space3,
                top: AppTokens.space2,
                child: _buildDesktopGraphToolbar(controller, l10n: l10n),
              ),
              Positioned(
                right: AppTokens.space3,
                top: 50,
                child: AnimatedPopoverCard(
                  visible: _isFiltersOpen,
                  reducedMotion: controller.reducedMotion,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 292,
                      maxHeight: popoverMaxHeight,
                    ),
                    child: _buildFiltersPopover(controller, l10n: l10n),
                  ),
                ),
              ),
              if (controller.graph.nodeCount > 0)
                Positioned(
                  right: AppTokens.space4,
                  bottom: AppTokens.space4,
                  child: _buildBottomRightPill(controller, l10n: l10n),
                ),
            ] else ...[
              if (isPhone && _mobileSearchOpen)
                Positioned(
                  left: AppTokens.space3,
                  right: AppTokens.space3,
                  top: AppTokens.space3,
                  child: _buildPhoneSearchPill(controller, l10n: l10n),
                )
              else
                Positioned(
                  right: AppTokens.space3,
                  top: AppTokens.space3,
                  child: _buildTopRightPill(controller, l10n: l10n),
                ),

              Positioned(
                left: AppTokens.space3,
                right: AppTokens.space3,
                top: 56,
                child: AnimatedPopoverCard(
                  visible: hasActiveModes,
                  reducedMotion: controller.reducedMotion,
                  child: _buildActiveModeBadges(controller, l10n: l10n),
                ),
              ),

              Positioned(
                right: AppTokens.space3,
                top: 56,
                child: AnimatedPopoverCard(
                  visible: _isFiltersOpen,
                  reducedMotion: controller.reducedMotion,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isPhone
                          ? (constraints.maxWidth - AppTokens.space6).clamp(
                              220.0,
                              310.0,
                            )
                          : 292,
                      maxHeight: popoverMaxHeight,
                    ),
                    child: _buildFiltersPopover(controller, l10n: l10n),
                  ),
                ),
              ),

              if (!isPhone && controller.graph.nodeCount > 0)
                Positioned(
                  right: AppTokens.space4,
                  bottom: floatingBottomInset,
                  child: _buildBottomRightPill(controller, l10n: l10n),
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildDesktopGraphToolbar(
    WorkspaceController controller, {
    required AppLocalizations l10n,
  }) {
    final hasActiveFilters = _hasActiveFilterOrMode(controller);
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: AppTokens.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle, width: 1),
        boxShadow: AppTheme.floatingShadow(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 210,
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              onChanged: controller.setSearchQuery,
              style: AppTheme.ui(size: AppTokens.textMeta),
              decoration: InputDecoration(
                hintText: l10n.searchHintShortcut,
                hintStyle: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: AppTokens.inkMuted,
                ),
                filled: false,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: 9,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                prefixIcon: Icon(
                  LucideIcons.search,
                  size: AppTokens.iconXs,
                  color: AppTokens.inkMuted,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 30,
                  minHeight: 30,
                ),
                suffixIcon: controller.searchQuery.isEmpty
                    ? null
                    : InkWell(
                        onTap: () {
                          _searchController.clear();
                          controller.setSearchQuery('');
                        },
                        child: Icon(
                          LucideIcons.x,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 28,
                  minHeight: 28,
                ),
              ),
            ),
          ),
          Container(width: 0.75, height: 22, color: AppTokens.borderSubtle),
          _FloatingIconAction(
            icon: LucideIcons.slidersHorizontal,
            tooltip: l10n.viewAndFiltersTooltip,
            isActive: _isFiltersOpen,
            showSignalDot: hasActiveFilters,
            onPressed: () =>
                _updateState(() => _isFiltersOpen = !_isFiltersOpen),
          ),
        ],
      ),
    );
  }

  Widget _buildCanvasContent(
    WorkspaceController controller, {
    required AppLocalizations l10n,
    double bottomControlInset = AppTokens.space4,
  }) {
    if (controller.isLoading) {
      return _buildStateBox(
        icon: LucideIcons.loaderCircle,
        title: l10n.loadingTitle,
        detail: l10n.loadingDetail,
      );
    }

    if (controller.errorMessage != null) {
      return _buildStateBox(
        icon: LucideIcons.triangleAlert,
        title: l10n.errorTitle,
        detail: controller.errorMessage!,
        isError: true,
        actionLabel: l10n.loadDemoNotes,
        onAction: controller.loadSampleVault,
      );
    }

    if (controller.graph.nodeCount == 0) {
      return _buildStateBox(
        icon: LucideIcons.fileQuestion,
        title: l10n.emptyTitle,
        detail: l10n.emptyDetail,
        actionLabel: l10n.loadDemoNotes,
        onAction: controller.loadSampleVault,
      );
    }

    return GraphCanvas(
      controller: controller,
      bottomControlInset: bottomControlInset,
      enableAmbientMotion:
          (widget.enableAmbientMotion || controller.graphAmbientMotion) &&
          !controller.reducedMotion,
    );
  }

  Widget _buildPhoneSearchPill(
    WorkspaceController controller, {
    required AppLocalizations l10n,
  }) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: AppTokens.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle, width: 1),
        boxShadow: AppTheme.floatingShadow(),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      child: Row(
        children: [
          Icon(
            LucideIcons.search,
            size: AppTokens.iconSm,
            color: AppTokens.inkMuted,
          ),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              autofocus: true,
              onChanged: controller.setSearchQuery,
              style: AppTheme.ui(size: AppTokens.textMeta),
              decoration: InputDecoration(
                hintText: l10n.searchHint,
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          _FloatingIconAction(
            icon: LucideIcons.x,
            tooltip: l10n.closeSearchTooltip,
            onPressed: () {
              _searchController.clear();
              controller.setSearchQuery('');
              _updateState(() => _mobileSearchOpen = false);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTopRightPill(
    WorkspaceController controller, {
    required AppLocalizations l10n,
  }) {
    final hasActiveFilters = _hasActiveFilterOrMode(controller);
    final touch = isMobileShellLayout(context);

    return Container(
      height: touch ? 48 : 40,
      decoration: BoxDecoration(
        color: AppTokens.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle, width: 1),
        boxShadow: AppTheme.floatingShadow(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _FloatingIconAction(
            icon: LucideIcons.slidersHorizontal,
            tooltip: l10n.viewAndFiltersTooltip,
            isActive: _isFiltersOpen,
            showSignalDot: hasActiveFilters,
            onPressed: () =>
                _updateState(() => _isFiltersOpen = !_isFiltersOpen),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveModeBadges(
    WorkspaceController controller, {
    required AppLocalizations l10n,
  }) {
    return Wrap(
      spacing: AppTokens.space2,
      runSpacing: AppTokens.space2,
      children: [
        if (controller.viewMode == GraphViewMode.lens &&
            controller.selectedNode != null)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: AppTokens.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(AppTokens.radiusFull),
              border: Border.all(color: AppTokens.borderSubtle, width: 1),
              boxShadow: AppTheme.floatingShadow(),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: AppTokens.signalRec,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                Flexible(
                  child: Text(
                    l10n.focusBadge(controller.selectedNode!.label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w500,
                      color: AppTokens.inkPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                InkWell(
                  borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                  hoverColor: AppTokens.hoverBg,
                  onTap: controller.toggleLensDepth,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space2,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: controller.lensDepth == 2
                          ? AppTokens.activeBg
                          : AppTokens.elevated.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                      border: Border.all(
                        color: AppTokens.borderSubtle,
                        width: 0.75,
                      ),
                    ),
                    child: Text(
                      controller.lensDepth == 2
                          ? l10n.focusDepthWide
                          : l10n.focusDepthNear,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        weight: FontWeight.w500,
                        color: controller.lensDepth == 2
                            ? AppTokens.accentPrimary
                            : AppTokens.inkSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                InkWell(
                  borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                  hoverColor: AppTokens.hoverBg,
                  onTap: () => controller.setViewMode(GraphViewMode.network),
                  child: Icon(
                    LucideIcons.x,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        if (controller.activeFolder != null)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: AppTokens.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(AppTokens.radiusFull),
              border: Border.all(color: AppTokens.borderSubtle, width: 1),
              boxShadow: AppTheme.floatingShadow(),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.folder,
                  size: AppTokens.iconXs,
                  color: AppTokens.inkSecondary,
                ),
                const SizedBox(width: AppTokens.space2),
                Flexible(
                  child: Text(
                    l10n.folderScopeBadge(controller.activeFolder!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w500,
                      color: AppTokens.inkPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                InkWell(
                  borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                  hoverColor: AppTokens.hoverBg,
                  onTap: controller.clearFolderFilter,
                  child: Icon(
                    LucideIcons.x,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        if (controller.isLinkMode)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: AppTokens.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(AppTokens.radiusFull),
              border: Border.all(
                color: AppTokens.signalRec.withValues(alpha: 0.5),
                width: 1,
              ),
              boxShadow: AppTheme.floatingShadow(),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.connectModeBanner,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: FontWeight.w500,
                    color: AppTokens.signalRec,
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                InkWell(
                  borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                  hoverColor: AppTokens.hoverBg,
                  onTap: controller.toggleLinkMode,
                  child: Icon(
                    LucideIcons.x,
                    size: AppTokens.iconXs,
                    color: AppTokens.signalRec,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildFiltersPopover(
    WorkspaceController controller, {
    required AppLocalizations l10n,
  }) {
    final isRecallActive = controller.occlusionMode != OcclusionMode.off;
    final activeTypes = controller.activeRelationTypes;
    final allActive = activeTypes.isEmpty && controller.showUntypedLinks;

    return Container(
      decoration: BoxDecoration(
        color: AppTokens.overlay.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle, width: 1),
        boxShadow: AppTheme.elevatedShadow(),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.space4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  l10n.viewAndFiltersTitle,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    weight: FontWeight.w600,
                    color: AppTokens.inkPrimary,
                  ),
                ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                  hoverColor: AppTokens.hoverBg,
                  onTap: () => _updateState(() => _isFiltersOpen = false),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      LucideIcons.x,
                      size: AppTokens.iconXs,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.space4),

            // View mode segment: All vs Focus
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: AppTokens.elevated.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(AppTokens.radiusSm + 2),
                border: Border.all(color: AppTokens.borderSubtle, width: 0.75),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModeSegment(
                      label: l10n.viewAll,
                      icon: LucideIcons.network,
                      isActive: controller.viewMode == GraphViewMode.network,
                      onTap: () =>
                          controller.setViewMode(GraphViewMode.network),
                    ),
                  ),
                  Container(
                    width: 0.75,
                    height: 24,
                    color: AppTokens.borderSubtle,
                  ),
                  Expanded(
                    child: _ModeSegment(
                      label: l10n.viewFocus,
                      icon: LucideIcons.focus,
                      isActive: controller.viewMode == GraphViewMode.lens,
                      onTap: () => controller.setViewMode(GraphViewMode.lens),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppTokens.space4),

            // Study mode & Connect tools
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: controller.cycleOcclusionMode,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space3,
                        vertical: AppTokens.space2,
                      ),
                      side: BorderSide(
                        color: isRecallActive
                            ? AppTokens.signalRec.withValues(alpha: 0.6)
                            : AppTokens.borderSubtle,
                        width: 1,
                      ),
                      foregroundColor: isRecallActive
                          ? AppTokens.signalRec
                          : AppTokens.inkPrimary,
                    ),
                    icon: Icon(
                      isRecallActive ? LucideIcons.eyeOff : LucideIcons.eye,
                      size: AppTokens.iconXs,
                    ),
                    label: Text(
                      _studyModeLabel(l10n, controller.occlusionMode),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (isRecallActive) ...[
                  const SizedBox(width: AppTokens.space2),
                  Tooltip(
                    message: l10n.revealAllTooltip,
                    child: OutlinedButton(
                      onPressed: controller.revealAll,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space2,
                          vertical: AppTokens.space2,
                        ),
                        minimumSize: const Size(34, 34),
                      ),
                      child: const Icon(
                        LucideIcons.sparkles,
                        size: AppTokens.iconXs,
                      ),
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: AppTokens.space2),

            OutlinedButton.icon(
              onPressed: controller.toggleLinkMode,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space3,
                  vertical: AppTokens.space2,
                ),
                side: BorderSide(
                  color: controller.isLinkMode
                      ? AppTokens.signalRec.withValues(alpha: 0.6)
                      : AppTokens.borderSubtle,
                  width: 1,
                ),
                foregroundColor: controller.isLinkMode
                    ? AppTokens.signalRec
                    : AppTokens.inkPrimary,
              ),
              icon: const Icon(LucideIcons.link2, size: AppTokens.iconXs),
              label: Text(
                controller.isLinkMode
                    ? l10n.exitConnectNotesAction
                    : l10n.connectNotesAction,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),

            // Links filter chips
            if (controller.graph.relationTypes.isNotEmpty) ...[
              const SizedBox(height: AppTokens.space4),
              Text(
                l10n.linksSection,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w500,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                children: [
                  _FilterChip(
                    label: l10n.filterAll,
                    isSelected: allActive,
                    onTap: controller.clearRelationFilters,
                  ),
                  for (final type in controller.graph.relationTypes)
                    _FilterChip(
                      label: localizedRelationLabel(l10n, type),
                      isSelected: activeTypes.contains(type),
                      onTap: () => controller.toggleRelationType(type),
                    ),
                  _FilterChip(
                    label: l10n.filterPlainLinks,
                    isSelected:
                        controller.showUntypedLinks && activeTypes.isEmpty,
                    onTap: controller.toggleUntypedLinks,
                  ),
                ],
              ),
            ],

            // Tags slice chips
            if (controller.graph.tags.isNotEmpty) ...[
              const SizedBox(height: AppTokens.space4),
              Text(
                l10n.tagsSection,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w500,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                children: [
                  for (final tag in controller.graph.tags)
                    _FilterChip(
                      label: '#$tag',
                      isSelected: controller.activeTag == tag,
                      onTap: () => controller.toggleTagFilter(tag),
                    ),
                ],
              ),
            ],

            // Folder scope & exclusion chips
            if (controller.availableFolders.isNotEmpty) ...[
              const SizedBox(height: AppTokens.space4),
              Text(
                l10n.foldersSection,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w500,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                children: [
                  for (final folder in controller.availableFolders)
                    _FolderFilterChip(
                      folder: folder,
                      isScoped: controller.activeFolder == folder,
                      isExcluded: controller.excludedFolders.contains(folder),
                      hideTooltip: l10n.hideFolderTooltip,
                      showTooltip: l10n.showFolderTooltip,
                      onScopeTap: () => controller.toggleFolderFilter(folder),
                      onExcludeTap: () =>
                          controller.toggleExcludedFolder(folder),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBottomRightPill(
    WorkspaceController controller, {
    required AppLocalizations l10n,
  }) {
    final visibleEdgeCount = controller.visibleEdges.length;
    final hasUpdate = _availableUpdate?.hasUpdate == true;
    final touch = isMobileShellLayout(context);

    return InkWell(
      onTap: _openUpdateDialog,
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      hoverColor: AppTokens.hoverBg,
      child: Container(
        height: touch ? 48 : 40,
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
        decoration: BoxDecoration(
          color: AppTokens.surface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(
            color: hasUpdate
                ? AppTokens.signalRec.withValues(alpha: 0.5)
                : AppTokens.borderSubtle,
            width: 1,
          ),
          boxShadow: AppTheme.floatingShadow(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.statsSummary(controller.graph.nodeCount, visibleEdgeCount),
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
                tabular: true,
              ),
            ),
            if (hasUpdate) ...[
              const SizedBox(width: AppTokens.space2),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: AppTokens.signalRec,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                _availableUpdate!.release!.tagName,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w600,
                  color: AppTokens.signalRec,
                  tabular: true,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStateBox({
    required IconData icon,
    required String title,
    required String detail,
    bool isError = false,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final tint = isError ? AppTokens.signalRec : AppTokens.inkMuted;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.space8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: isError
                      ? AppTokens.signalRec.withValues(alpha: 0.12)
                      : AppTokens.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: AppTokens.iconLg, color: tint),
              ),
              const SizedBox(height: AppTokens.space4),
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTheme.ui(
                  size: AppTokens.textSection,
                  weight: FontWeight.w600,
                  color: AppTokens.inkPrimary,
                ),
              ),
              if (detail.isNotEmpty) ...[
                const SizedBox(height: AppTokens.space2),
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkSecondary,
                    height: 1.5,
                  ),
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppTokens.space5),
                OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
