part of 'workspace_shell.dart';

extension _WorkspaceShellMobile on _WorkspaceShellState {
  Future<void> _openTabSwitcherSheet(AppLocalizations l10n) async {
    await MobileTabSwitcherScreen.show(
      context: context,
      controller: widget.controller,
      session: _session,
      onSelectTab: (leaf, tab) async {
        await _activateWorkspaceTab(leaf, tab);
        if (tab.kind == WorkspaceViewKind.note) {
          widget.controller.setDrawerOpen(true);
        } else {
          widget.controller.setDrawerOpen(false);
        }
      },
      onCloseTab: (leaf, tab) => _closeWorkspaceTab(leaf, tab),
      onNewTab: _openNoteTab,
    );
  }

  Widget _buildMobileEditorToolbar(
    WorkspaceController controller,
    AppLocalizations l10n,
  ) {
    // Single borderless 44px bar above the mobile keyboard.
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
      onOpenInsertSheet: () =>
          _noteDrawerKey.currentState?.showInsertSheet(context),
      onUndo: () => _noteDrawerKey.currentState?.toolbarUndo(),
      onRedo: () => _noteDrawerKey.currentState?.toolbarRedo(),
      onDismissKeyboard: () => _noteDrawerKey.currentState?.dismissKeyboard(),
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
    final headerTitle = activeNote?.label ?? 'Locus';
    final headerFolder = activeNote?.note?.folder ?? '';
    final tabCount = state.allTabs.length.clamp(1, 99);

    final body = Column(
      children: [
        // Calm Paper borderless 48px mobile top header.
        ColoredBox(
          color: AppTokens.canvas,
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 48,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space1,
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
                          minWidth: 44,
                          minHeight: 44,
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
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        onPressed: () => controller.openOverlay(
                          WorkspaceOverlay.globalSearch,
                        ),
                        icon: const Icon(LucideIcons.search),
                      ),
                    PopupMenuButton<String>(
                      tooltip: l10n.mobileMore,
                      padding: EdgeInsets.zero,
                      iconSize: 20,
                      onSelected: (action) {
                        switch (action) {
                          case 'editorMode':
                            _noteDrawerKey.currentState?.toolbarToggleMode();
                          case 'editorFind':
                            _noteDrawerKey.currentState?.toggleFind();
                          case 'editorHistory':
                            unawaited(
                              _noteDrawerKey.currentState?.openHistory(),
                            );
                          case 'editorYaml':
                            _noteDrawerKey.currentState?.toggleRawFrontmatter();
                          case 'bookmark':
                            controller.toggleBookmark();
                          case 'rightSidebar':
                            _session.toggleRightSidebar();
                          case 'quick':
                            controller.openOverlay(
                              WorkspaceOverlay.quickSwitcher,
                            );
                          case 'search':
                            controller.openOverlay(
                              WorkspaceOverlay.globalSearch,
                            );
                          case 'commands':
                            controller.openOverlay(
                              WorkspaceOverlay.commandPalette,
                            );
                        }
                      },
                      itemBuilder: (context) {
                        final noteState = _noteDrawerKey.currentState;
                        final isLive = noteState?.isLiveMode ?? true;
                        final hasRealNote =
                            activeNote != null && !activeNote.isGhost;
                        if (hasRealNote) {
                          return [
                            if (controller.isEditing) ...[
                              PopupMenuItem(
                                value: 'editorMode',
                                child: Text(
                                  isLive
                                      ? l10n.editorModeSource
                                      : l10n.editorModeLive,
                                ),
                              ),
                              PopupMenuItem(
                                value: 'editorFind',
                                child: Text(l10n.editorFindHint),
                              ),
                              PopupMenuItem(
                                value: 'editorYaml',
                                child: Text(l10n.advancedFrontmatterTooltip),
                              ),
                            ],
                            PopupMenuItem(
                              value: 'bookmark',
                              child: Text(l10n.toggleBookmarkCommand),
                            ),
                            PopupMenuItem(
                              value: 'editorHistory',
                              child: Text(l10n.editorHistoryTooltip),
                            ),
                            PopupMenuItem(
                              value: 'rightSidebar',
                              child: Text(l10n.toggleRightSidebar),
                            ),
                            const PopupMenuDivider(height: 1),
                            PopupMenuItem(
                              value: 'commands',
                              child: Text(l10n.commandPaletteTitle),
                            ),
                          ];
                        }
                        return [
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
                        ];
                      },
                    ),
                  ],
                ),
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
                          top: BorderSide(
                            color: AppTokens.border.withValues(alpha: 0.45),
                            width: 0.75,
                          ),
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
                              child: SizedBox(
                                width: 46,
                                height: 46,
                                child: Center(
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
                      showMobileNavigation: true,
                      onOpenView: (kind) {
                        _session.toggleLeftSidebar(visible: false);
                        _lastControllerSidebarOpen = false;
                        controller.setSidebarOpen(false);
                        _session.openOrFocusView(kind);
                        controller.setDrawerOpen(false);
                      },
                      onOpenOverlay: (overlay) {
                        _session.toggleLeftSidebar(visible: false);
                        _lastControllerSidebarOpen = false;
                        controller.setSidebarOpen(false);
                        controller.openOverlay(overlay);
                      },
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
