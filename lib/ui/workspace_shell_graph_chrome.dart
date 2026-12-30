part of 'workspace_shell.dart';

extension _WorkspaceShellGraphChrome on _WorkspaceShellState {
  Widget _buildCanvasStage(
    WorkspaceController controller, {
    required AppLocalizations l10n,
    required _LayoutTier tier,
  }) {
    final isPhone = tier == _LayoutTier.phone;
    final hasActiveModes =
        (controller.viewMode == GraphViewMode.lens &&
            controller.selectedNode != null) ||
        controller.isLinkMode ||
        controller.activeFolder != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          children: [
            Positioned.fill(child: _buildCanvasContent(controller, l10n: l10n)),

            if (_isFiltersOpen)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => _updateState(() => _isFiltersOpen = false),
                ),
              ),

            if (tier == _LayoutTier.desktop)
              Positioned(
                left: AppTokens.space3,
                right: AppTokens.space3,
                top: AppTokens.space2,
                child: AnimatedPopoverCard(
                  visible: hasActiveModes,
                  reducedMotion: controller.reducedMotion,
                  child: _buildActiveModeBadges(controller, l10n: l10n),
                ),
              )
            else ...[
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
                      maxHeight: (constraints.maxHeight - 104).clamp(
                        160.0,
                        520.0,
                      ),
                    ),
                    child: _buildFiltersPopover(controller, l10n: l10n),
                  ),
                ),
              ),
            ],

            if (!isPhone && controller.graph.nodeCount > 0)
              Positioned(
                right: AppTokens.space4,
                bottom: AppTokens.space4,
                child: _buildBottomRightPill(controller, l10n: l10n),
              ),
          ],
        );
      },
    );
  }

  Widget _buildCanvasContent(
    WorkspaceController controller, {
    required AppLocalizations l10n,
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
      enableAmbientMotion:
          widget.enableAmbientMotion && !controller.reducedMotion,
    );
  }

  Widget _buildTopLeftPill(
    WorkspaceController controller, {
    required AppLocalizations l10n,
    required _LayoutTier tier,
  }) {
    final isPhone = tier == _LayoutTier.phone;
    final touch = tier != _LayoutTier.desktop;
    final hasUpdate = _availableUpdate?.hasUpdate == true;
    final currentLocaleCode = controller.locale?.languageCode;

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
          PopupMenuButton<Object>(
            tooltip: l10n.menuTooltip,
            offset: const Offset(0, 44),
            color: AppTokens.overlay,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              side: BorderSide(color: AppTokens.borderSubtle, width: 1),
            ),
            onSelected: (action) {
              if (action is _OpenRecentVault) {
                controller.openVaultDirectory(action.path);
                return;
              }
              switch (action) {
                case _VaultMenuAction.openVault:
                  _pickVaultFolder();
                case _VaultMenuAction.reloadVault:
                  controller.reloadCurrentVault();
                case _VaultMenuAction.loadDemo:
                  controller.loadSampleVault();
                case _VaultMenuAction.languageSystem:
                  controller.setLocale(null);
                case _VaultMenuAction.languageTurkish:
                  controller.setLocale(const Locale('tr'));
                case _VaultMenuAction.languageEnglish:
                  controller.setLocale(const Locale('en'));
                case _VaultMenuAction.checkUpdates:
                  _openUpdateDialog();
                case _VaultMenuAction.toggleFiles:
                  controller.toggleSidebar();
                case _VaultMenuAction.quickSwitcher:
                  controller.openOverlay(WorkspaceOverlay.quickSwitcher);
                case _VaultMenuAction.globalSearch:
                  controller.openOverlay(WorkspaceOverlay.globalSearch);
                case _VaultMenuAction.commandPalette:
                  controller.openOverlay(WorkspaceOverlay.commandPalette);
                case _VaultMenuAction.contextPanel:
                  controller.openOverlay(WorkspaceOverlay.contextPanel);
                case _VaultMenuAction.workspace:
                  controller.openOverlay(WorkspaceOverlay.workspace);
                case _VaultMenuAction.settings:
                  controller.openOverlay(WorkspaceOverlay.settings);
                case _VaultMenuAction.plugins:
                  controller.openOverlay(WorkspaceOverlay.plugins);
                case _VaultMenuAction.relationQuery:
                  controller.openOverlay(WorkspaceOverlay.relationQuery);
                case _VaultMenuAction.vaultManager:
                  controller.openOverlay(WorkspaceOverlay.vaultManager);
              }
            },
            itemBuilder: (context) {
              final recentPaths = controller.recentVaultPaths
                  .where((rp) => rp != controller.snapshot.rootPath)
                  .toList(growable: false);
              return <PopupMenuEntry<Object>>[
                PopupMenuItem<Object>(
                  enabled: false,
                  height: 36,
                  child: Text(
                    controller.snapshot.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w500,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
                const PopupMenuDivider(height: 1),
                PopupMenuItem<Object>(
                  value: _VaultMenuAction.openVault,
                  height: 36,
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.folderOpen,
                        size: AppTokens.iconSm,
                        color: AppTokens.inkPrimary,
                      ),
                      const SizedBox(width: AppTokens.space2 + 2),
                      Text(
                        l10n.openFolder,
                        style: AppTheme.ui(size: AppTokens.textMeta),
                      ),
                    ],
                  ),
                ),
                if (recentPaths.isNotEmpty) ...[
                  const PopupMenuDivider(height: 1),
                  PopupMenuItem<Object>(
                    enabled: false,
                    height: 36,
                    child: Text(
                      l10n.recentFolders,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                  for (final recent in recentPaths)
                    PopupMenuItem<Object>(
                      value: _OpenRecentVault(recent),
                      height: 36,
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.history,
                            size: AppTokens.iconSm,
                            color: AppTokens.inkMuted,
                          ),
                          const SizedBox(width: AppTokens.space2 + 2),
                          Expanded(
                            child: Text(
                              p.basename(recent).isEmpty
                                  ? recent
                                  : p.basename(recent),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.ui(
                                size: AppTokens.textMeta,
                                color: AppTokens.inkSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                if (!controller.snapshot.isSample) ...[
                  PopupMenuItem<Object>(
                    value: _VaultMenuAction.reloadVault,
                    height: 36,
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.refreshCw,
                          size: AppTokens.iconSm,
                          color: AppTokens.inkSecondary,
                        ),
                        const SizedBox(width: AppTokens.space2 + 2),
                        Text(
                          l10n.reloadFolder,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem<Object>(
                    value: _VaultMenuAction.loadDemo,
                    height: 36,
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.bookOpen,
                          size: AppTokens.iconSm,
                          color: AppTokens.inkSecondary,
                        ),
                        const SizedBox(width: AppTokens.space2 + 2),
                        Text(
                          l10n.loadDemoNotes,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                        ),
                      ],
                    ),
                  ),
                ],
                const PopupMenuDivider(height: 1),
                _buildActionMenuItem(
                  value: _VaultMenuAction.toggleFiles,
                  icon: LucideIcons.folderClosed,
                  label: l10n.filesTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.quickSwitcher,
                  icon: LucideIcons.zap,
                  label: l10n.quickSwitcherTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.globalSearch,
                  icon: LucideIcons.search,
                  label: l10n.globalSearchTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.commandPalette,
                  icon: LucideIcons.terminal,
                  label: l10n.commandPaletteTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.contextPanel,
                  icon: LucideIcons.panelRight,
                  label: l10n.contextPanelTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.workspace,
                  icon: LucideIcons.layoutPanelLeft,
                  label: l10n.workspaceTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.relationQuery,
                  icon: LucideIcons.table2,
                  label: l10n.relationQueryTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.vaultManager,
                  icon: LucideIcons.bookOpen,
                  label: l10n.vaultManagerTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.plugins,
                  icon: LucideIcons.puzzle,
                  label: l10n.pluginsTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.settings,
                  icon: LucideIcons.settings,
                  label: l10n.settingsTitle,
                ),
                const PopupMenuDivider(height: 1),
                PopupMenuItem<Object>(
                  enabled: false,
                  height: 36,
                  child: Text(
                    l10n.language,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
                _buildLanguageMenuItem(
                  value: _VaultMenuAction.languageSystem,
                  label: l10n.languageSystem,
                  selected: currentLocaleCode == null,
                ),
                _buildLanguageMenuItem(
                  value: _VaultMenuAction.languageTurkish,
                  label: l10n.languageTurkish,
                  selected: currentLocaleCode == 'tr',
                ),
                _buildLanguageMenuItem(
                  value: _VaultMenuAction.languageEnglish,
                  label: l10n.languageEnglish,
                  selected: currentLocaleCode == 'en',
                ),
                const PopupMenuDivider(height: 1),
                PopupMenuItem<Object>(
                  value: _VaultMenuAction.checkUpdates,
                  height: 36,
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.download,
                        size: AppTokens.iconSm,
                        color: hasUpdate
                            ? AppTokens.signalRec
                            : AppTokens.inkSecondary,
                      ),
                      const SizedBox(width: AppTokens.space2 + 2),
                      Text(
                        hasUpdate
                            ? l10n.updateAvailableTag(
                                _availableUpdate!.release!.tagName,
                              )
                            : l10n.checkForUpdates,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: hasUpdate
                              ? AppTokens.signalRec
                              : AppTokens.inkPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ];
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: AppTokens.signalRec,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Text(
                    l10n.appTitle,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w600,
                      color: AppTokens.inkPrimary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    LucideIcons.chevronDown,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                ],
              ),
            ),
          ),
          Container(
            width: 0.75,
            height: touch ? 26 : 22,
            color: AppTokens.borderSubtle,
          ),
          if (isPhone)
            _FloatingIconAction(
              icon: LucideIcons.search,
              tooltip: l10n.searchTooltip,
              isHighlighted: controller.searchQuery.isNotEmpty,
              onPressed: () {
                _updateState(() => _mobileSearchOpen = true);
                _searchFocusNode.requestFocus();
              },
            )
          else
            SizedBox(
              width: tier == _LayoutTier.tablet ? 170 : 220,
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
        ],
      ),
    );
  }

  PopupMenuItem<Object> _buildActionMenuItem({
    required _VaultMenuAction value,
    required IconData icon,
    required String label,
  }) {
    return PopupMenuItem<Object>(
      value: value,
      height: 36,
      child: Row(
        children: [
          Icon(icon, size: AppTokens.iconSm, color: AppTokens.inkSecondary),
          const SizedBox(width: AppTokens.space2 + 2),
          Text(label, style: AppTheme.ui(size: AppTokens.textMeta)),
        ],
      ),
    );
  }

  PopupMenuItem<Object> _buildLanguageMenuItem({
    required _VaultMenuAction value,
    required String label,
    required bool selected,
  }) {
    return PopupMenuItem<Object>(
      value: value,
      height: 36,
      child: Row(
        children: [
          SizedBox(
            width: AppTokens.iconSm,
            child: selected
                ? Icon(
                    LucideIcons.check,
                    size: AppTokens.iconSm,
                    color: AppTokens.inkPrimary,
                  )
                : null,
          ),
          const SizedBox(width: AppTokens.space2 + 2),
          Text(
            label,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              weight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? AppTokens.inkPrimary : AppTokens.inkSecondary,
            ),
          ),
        ],
      ),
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
            icon: LucideIcons.filePlus,
            tooltip: l10n.newNoteTooltip,
            onPressed: controller.isLoading ? null : _showNewNoteDialog,
          ),
          Container(
            width: 0.75,
            height: touch ? 26 : 22,
            color: AppTokens.borderSubtle,
          ),
          _FloatingIconAction(
            icon: LucideIcons.slidersHorizontal,
            tooltip: l10n.viewAndFiltersTooltip,
            isActive: _isFiltersOpen,
            showSignalDot: hasActiveFilters,
            onPressed: () => _updateState(() => _isFiltersOpen = !_isFiltersOpen),
          ),
          Container(
            width: 0.75,
            height: touch ? 26 : 22,
            color: AppTokens.borderSubtle,
          ),
          _FloatingIconAction(
            icon: LucideIcons.panelRight,
            tooltip: controller.isDrawerOpen
                ? l10n.hideNotePanelTooltip
                : l10n.showNotePanelTooltip,
            isActive: controller.isDrawerOpen,
            onPressed: controller.toggleDrawer,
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
