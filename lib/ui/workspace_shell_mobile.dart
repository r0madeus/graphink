part of 'workspace_shell.dart';

extension _WorkspaceShellMobile on _WorkspaceShellState {
  Future<void> _openTabSwitcherSheet(AppLocalizations l10n) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTokens.overlay,
      isScrollControlled: true,
      builder: (context) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.72,
            ),
            child: ListenableBuilder(
              listenable: Listenable.merge([widget.controller, _session]),
              builder: (context, _) {
                final leaves = _session.state.leaves.toList();
                final tabs = <({WorkspacePaneLeafV2 leaf, WorkspaceTabV2 tab})>[
                  for (final leaf in leaves)
                    for (final tab in leaf.tabs) (leaf: leaf, tab: tab),
                ];
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppTokens.space4,
                        AppTokens.space3,
                        AppTokens.space2,
                        AppTokens.space2,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.tabsTitle,
                              style: AppTheme.ui(
                                size: AppTokens.textSection,
                                weight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: l10n.newTab,
                            iconSize: 16,
                            onPressed: () {
                              Navigator.of(context).pop();
                              _openNoteTab();
                            },
                            icon: const Icon(LucideIcons.plus),
                          ),
                          IconButton(
                            tooltip: l10n.close,
                            iconSize: 16,
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(LucideIcons.x),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final item in tabs)
                            ListTile(
                              dense: true,
                              leading: Icon(
                                workspaceViewIcon(item.tab),
                                size: 16,
                                color: AppTokens.inkSecondary,
                              ),
                              title: Text(
                                workspaceViewTitle(l10n, item.tab),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.ui(size: AppTokens.textMeta),
                              ),
                              selected: item.tab.id == item.leaf.activeTabId,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: item.tab.pinned
                                        ? l10n.tabMenuUnpin
                                        : l10n.tabMenuPin,
                                    iconSize: 14,
                                    onPressed: () {
                                      _session.togglePin(
                                        item.leaf.id,
                                        item.tab.id,
                                      );
                                    },
                                    icon: Icon(
                                      item.tab.pinned
                                          ? LucideIcons.bookmarkCheck
                                          : LucideIcons.bookmark,
                                      size: 14,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: l10n.closeTab,
                                    iconSize: 14,
                                    onPressed: () {
                                      unawaited(
                                        _closeWorkspaceTab(item.leaf, item.tab),
                                      );
                                    },
                                    icon: const Icon(LucideIcons.x, size: 14),
                                  ),
                                ],
                              ),
                              onTap: () async {
                                Navigator.of(context).pop();
                                await _activateWorkspaceTab(
                                  item.leaf,
                                  item.tab,
                                );
                                if (item.tab.kind == WorkspaceViewKind.note) {
                                  widget.controller.setDrawerOpen(true);
                                } else if (item.tab.kind ==
                                    WorkspaceViewKind.graph) {
                                  widget.controller.setDrawerOpen(false);
                                }
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildMobileEditorToolbar(
    WorkspaceController controller,
    AppLocalizations l10n,
  ) {
    // Single compact 44px bar above the mobile keyboard (no 88px double-stack).
    return MobileMarkdownGamepad(
      onInsertSnippet: (snippet, offset) =>
          _noteDrawerKey.currentState?.toolbarInsertSnippet(snippet, offset),
      onMoveCursor: ({int charDelta = 0, int lineDelta = 0}) =>
          _noteDrawerKey.currentState?.toolbarMoveCursor(
            charDelta: charDelta,
            lineDelta: lineDelta,
          ),
      onIndent: (delta) =>
          _noteDrawerKey.currentState?.toolbarIndentLine(delta),
    );
  }

  Widget _buildPhoneChrome(
    WorkspaceController controller,
    AppLocalizations l10n,
    Widget content,
  ) {
    final state = _session.state;
    final canBack = _historyIndex > 0;
    final canForward =
        _historyIndex >= 0 && _historyIndex < _historyPaths.length - 1;
    final activeNote = controller.isDrawerOpen ? controller.selectedNode : null;
    final headerTitle = activeNote?.label ?? 'Graphink';
    final headerFolder = activeNote?.note?.folder ?? '';
    final tabCount = state.allTabs.length.clamp(1, 99);

    final body = Column(
      children: [
        // Obsidian Mobile Top Header with proper Android/iOS top SafeArea.
        ColoredBox(
          color: AppTokens.surface,
          child: SafeArea(
            bottom: false,
            child: Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space1),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: AppTokens.border, width: 1),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: l10n.toggleLeftSidebar,
                    iconSize: 20,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    onPressed: () {
                      final next = !state.leftSidebarVisible;
                      _session.toggleLeftSidebar(visible: next);
                      _lastControllerSidebarOpen = next;
                      controller.setSidebarOpen(next);
                    },
                    icon: const Icon(LucideIcons.panelLeft),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (headerFolder.isNotEmpty)
                            Text(
                              headerFolder,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.ui(
                                size: 10.5,
                                color: AppTokens.inkMuted,
                              ),
                            ),
                          Text(
                            headerTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: AppTheme.ui(
                              size: AppTokens.textBody,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (activeNote != null && !activeNote.isGhost)
                    IconButton(
                      tooltip: l10n.mobileToggleMode,
                      iconSize: 19,
                      constraints: const BoxConstraints(
                        minWidth: 42,
                        minHeight: 42,
                      ),
                      onPressed: () =>
                          controller.setEditing(!controller.isEditing),
                      icon: Icon(
                        controller.isEditing
                            ? LucideIcons.bookOpen
                            : LucideIcons.pencil,
                      ),
                    )
                  else
                    IconButton(
                      tooltip: l10n.searchTooltip,
                      iconSize: 19,
                      constraints: const BoxConstraints(
                        minWidth: 42,
                        minHeight: 42,
                      ),
                      onPressed: () =>
                          controller.openOverlay(WorkspaceOverlay.globalSearch),
                      icon: const Icon(LucideIcons.search),
                    ),
                  PopupMenuButton<String>(
                    tooltip: l10n.mobileMore,
                    padding: EdgeInsets.zero,
                    iconSize: 20,
                    onSelected: (action) {
                      switch (action) {
                        case 'new':
                          _showNewNoteDialog();
                        case 'quick':
                          controller.openOverlay(
                            WorkspaceOverlay.quickSwitcher,
                          );
                        case 'search':
                          controller.openOverlay(WorkspaceOverlay.globalSearch);
                        case 'commands':
                          controller.openOverlay(
                            WorkspaceOverlay.commandPalette,
                          );
                        case 'graph':
                          _session.openOrFocusView(WorkspaceViewKind.graph);
                          controller.setDrawerOpen(false);
                        case 'quickNotes':
                          _session.openOrFocusView(
                            WorkspaceViewKind.quickNotes,
                          );
                          controller.setDrawerOpen(false);
                        case 'rss':
                          _session.openOrFocusView(WorkspaceViewKind.rss);
                          controller.setDrawerOpen(false);
                        case 'canvas':
                          _session.openOrFocusView(WorkspaceViewKind.canvas);
                          controller.setDrawerOpen(false);
                        case 'bases':
                          _session.openOrFocusView(WorkspaceViewKind.base);
                          controller.setDrawerOpen(false);
                        case 'rightSidebar':
                          _session.toggleRightSidebar();
                        case 'plugins':
                          controller.openOverlay(WorkspaceOverlay.plugins);
                        case 'settings':
                          controller.openOverlay(WorkspaceOverlay.settings);
                        case 'vault':
                          controller.openOverlay(WorkspaceOverlay.vaultManager);
                        case 'layouts':
                          controller.openOverlay(WorkspaceOverlay.workspace);
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'new',
                        child: Text(l10n.newNoteDialogTitle),
                      ),
                      PopupMenuItem(
                        value: 'quick',
                        child: Text(l10n.quickSwitcherTitle),
                      ),
                      PopupMenuItem(
                        value: 'search',
                        child: Text(l10n.globalSearchTitle),
                      ),
                      PopupMenuItem(
                        value: 'commands',
                        child: Text(l10n.commandPaletteTitle),
                      ),
                      PopupMenuItem(
                        value: 'rightSidebar',
                        child: Text(l10n.toggleRightSidebar),
                      ),
                      const PopupMenuDivider(height: 1),
                      if (_isModuleVisible('quick-notes'))
                        PopupMenuItem(
                          value: 'quickNotes',
                          child: Text(l10n.quickNotesTitle),
                        ),
                      if (_isModuleVisible('rss-reader'))
                        PopupMenuItem(
                          value: 'rss',
                          child: Text(l10n.rssTitle),
                        ),
                      PopupMenuItem(
                        value: 'graph',
                        child: Text(l10n.ribbonGraph),
                      ),
                      const PopupMenuItem(
                        value: 'canvas',
                        child: Text('Canvas'),
                      ),
                      const PopupMenuItem(
                        value: 'bases',
                        child: Text('Bases'),
                      ),
                      const PopupMenuDivider(height: 1),
                      PopupMenuItem(
                        value: 'plugins',
                        child: Text(l10n.pluginsTitle),
                      ),
                      PopupMenuItem(
                        value: 'vault',
                        child: Text(l10n.vaultManagerTitle),
                      ),
                      PopupMenuItem(
                        value: 'settings',
                        child: Text(l10n.settingsTitle),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: content),
        // Obsidian Mobile Bottom Bar with proper Android/iOS bottom SafeArea.
        ColoredBox(
          color: AppTokens.surface,
          child: SafeArea(
            top: false,
            child: AnimatedSwitcher(
              duration: AppTokens.duration(
                AppTokens.motionMicro,
                reducedMotion: controller.reducedMotion,
              ),
              switchInCurve: AppTokens.curveStandard,
              child: controller.isEditing
                  ? KeyedSubtree(
                      key: const ValueKey<String>('mobile_editor_toolbar'),
                      child: _buildMobileEditorToolbar(controller, l10n),
                    )
                  : Container(
                      key: const ValueKey<String>('mobile_nav_bar'),
                      height: 52,
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: AppTokens.border, width: 1),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          IconButton(
                            tooltip: l10n.mobileBack,
                            iconSize: 20,
                            constraints: const BoxConstraints(
                              minWidth: 46,
                              minHeight: 46,
                            ),
                            onPressed: canBack ? () => _historyMove(-1) : null,
                            icon: const Icon(LucideIcons.arrowLeft),
                          ),
                          IconButton(
                            tooltip: l10n.mobileForward,
                            iconSize: 20,
                            constraints: const BoxConstraints(
                              minWidth: 46,
                              minHeight: 46,
                            ),
                            onPressed: canForward ? () => _historyMove(1) : null,
                            icon: const Icon(LucideIcons.arrowRight),
                          ),
                          // Centered Obsidian-style primary "+" New Note button.
                          Tooltip(
                            message: l10n.newNoteDialogTitle,
                            child: InkWell(
                              onTap: _showNewNoteDialog,
                              onLongPress: () => controller.openOverlay(
                                WorkspaceOverlay.quickSwitcher,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: 42,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: AppTokens.accentPrimary,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  LucideIcons.plus,
                                  size: 20,
                                  color: AppTokens.accentOnPrimary,
                                ),
                              ),
                            ),
                          ),
                          // Obsidian-style Tab Switcher button with live tab count badge.
                          Tooltip(
                            message: l10n.mobileTabs,
                            child: InkWell(
                              onTap: () => _openTabSwitcherSheet(l10n),
                              borderRadius: BorderRadius.circular(8),
                              child: SizedBox(
                                width: 46,
                                height: 46,
                                child: Center(
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(
                                        color: AppTokens.inkSecondary,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Text(
                                      '$tabCount',
                                      style: AppTheme.mono(
                                        size: 11,
                                        weight: FontWeight.w700,
                                        color: AppTokens.inkSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: l10n.ribbonSearch,
                            iconSize: 20,
                            constraints: const BoxConstraints(
                              minWidth: 46,
                              minHeight: 46,
                            ),
                            onPressed: () => controller.openOverlay(
                              WorkspaceOverlay.globalSearch,
                            ),
                            icon: const Icon(LucideIcons.search),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ],
    );

    final width = MediaQuery.sizeOf(context).width;
    final drawerWidth = width < 260
        ? width
        : (width * 0.84).clamp(260.0, 360.0);
    return Listener(
      onPointerDown: (event) {
        if (event.position.dx <= 24) {
          _swipeFromLeft = true;
          _swipeStartX = event.position.dx;
          _swipeDx = 0;
        } else if (event.position.dx >= width - 24) {
          _swipeFromLeft = false;
          _swipeStartX = event.position.dx;
          _swipeDx = 0;
        }
      },
      onPointerMove: (event) {
        if (_swipeStartX != null) {
          _swipeDx = event.position.dx - _swipeStartX!;
        }
      },
      onPointerUp: (_) {
        if (_swipeStartX != null) {
          if (_swipeDx > 60) {
            if (_swipeFromLeft) {
              _session.toggleLeftSidebar(visible: true);
              _lastControllerSidebarOpen = true;
              controller.setSidebarOpen(true);
            } else {
              _session.toggleRightSidebar(visible: false);
            }
          } else if (_swipeDx < -60) {
            if (_swipeFromLeft) {
              _session.toggleLeftSidebar(visible: false);
              _lastControllerSidebarOpen = false;
              controller.setSidebarOpen(false);
            } else {
              _session.toggleRightSidebar(visible: true);
            }
          }
        }
        _swipeStartX = null;
        _swipeDx = 0;
      },
      onPointerCancel: (_) {
        _swipeStartX = null;
        _swipeDx = 0;
      },
      child: Stack(
        children: [
          Positioned.fill(child: body),
          Positioned.fill(
            child: AnimatedEdgeDrawer(
              visible: state.leftSidebarVisible,
              alignment: Alignment.centerLeft,
              beginOffset: const Offset(-1, 0),
              reducedMotion: controller.reducedMotion,
              onDismiss: () {
                _session.toggleLeftSidebar(visible: false);
                _lastControllerSidebarOpen = false;
                controller.setSidebarOpen(false);
              },
              child: SizedBox(
                width: drawerWidth,
                child: SafeArea(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(AppTokens.radiusMd),
                    ),
                    child: WorkspaceLeftSidebar(
                      controller: controller,
                      session: _session,
                      l10n: l10n,
                      onOpenVault: _pickVaultFolder,
                      onOpenInNewTab: (path) => _openNoteInNewTab(path),
                      onOpenToRight: (path) => _openNoteToRight(path),
                      isModuleEnabled: _isModuleVisible,
                      extraPanels: _modules.sidebarPanelsFor(SidebarSide.left),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: AnimatedEdgeDrawer(
              visible: state.rightSidebarVisible,
              alignment: Alignment.centerRight,
              beginOffset: const Offset(1, 0),
              reducedMotion: controller.reducedMotion,
              onDismiss: () => _session.toggleRightSidebar(visible: false),
              child: SizedBox(
                width: drawerWidth,
                child: SafeArea(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(AppTokens.radiusMd),
                    ),
                    child: WorkspaceRightSidebar(
                      controller: controller,
                      session: _session,
                      l10n: l10n,
                      extraPanels: _modules.sidebarPanelsFor(SidebarSide.right),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

}
