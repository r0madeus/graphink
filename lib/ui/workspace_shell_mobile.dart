part of 'workspace_shell.dart';

/// Resolves the mobile left drawer width: phones use a full-width drawer so
/// underlying top-bar controls (e.g. the overflow button) cannot bleed through
/// on the right; larger screens use the classic 84% capped sidebar.
double mobileDrawerWidthFor(double viewportWidth) {
  if (viewportWidth < 480) return viewportWidth;
  return (viewportWidth * 0.84).clamp(260.0, 360.0);
}

extension _WorkspaceShellMobile on _WorkspaceShellState {
  NoteDrawerState? get _activeMobileNoteDrawer =>
      _mobileNoteDrawerKey.currentState ?? _noteDrawerKey.currentState;

  void _closeMobileDrawers(WorkspaceController controller) {
    if (_session.state.leftSidebarVisible) {
      _session.toggleLeftSidebar(visible: false);
      _lastControllerSidebarOpen = false;
      controller.setSidebarOpen(false);
    }
    if (_session.state.rightSidebarVisible) {
      _session.toggleRightSidebar(visible: false);
    }
  }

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
    final drawer = _activeMobileNoteDrawer;
    // Single borderless 44px bar above the mobile keyboard.
    return MobileMarkdownGamepad(
      onInsertSnippet: (snippet, offset) =>
          _activeMobileNoteDrawer?.toolbarInsertSnippet(snippet, offset),
      onWrapSelection: (prefix, [suffix]) =>
          _activeMobileNoteDrawer?.toolbarWrapSelection(prefix, suffix),
      onToggleLinePrefix: (prefix) =>
          _activeMobileNoteDrawer?.toolbarToggleLinePrefix(prefix),
      onMoveCursor: ({int charDelta = 0, int lineDelta = 0}) =>
          _activeMobileNoteDrawer?.toolbarMoveCursor(
            charDelta: charDelta,
            lineDelta: lineDelta,
          ),
      onIndent: (delta) => _activeMobileNoteDrawer?.toolbarIndentLine(delta),
      onOpenInsertSheet: () =>
          _activeMobileNoteDrawer?.showInsertSheet(context),
      onUndo: () => _activeMobileNoteDrawer?.toolbarUndo(),
      onRedo: () => _activeMobileNoteDrawer?.toolbarRedo(),
      canUndo: drawer?.canUndo ?? true,
      canRedo: drawer?.canRedo ?? true,
      onDismissKeyboard: () {
        _activeMobileNoteDrawer?.dismissKeyboard();
        controller.setEditing(false);
      },
    );
  }

  Widget _buildPhoneChrome(
    WorkspaceController controller,
    AppLocalizations l10n,
    Widget content,
  ) {
    final state = _session.state;
    final activeTab = state.activeLeaf.activeTab;
    final canBack = _historyIndex > 0;
    final canForward =
        _historyIndex >= 0 && _historyIndex < _historyPaths.length - 1;
    final activeNote = controller.isDrawerOpen ? controller.selectedNode : null;
    // Note views show the folder breadcrumb in the header; the note title is
    // already the inline H1 in the document, so repeating it here duplicated
    // the title on phones.
    final headerTitle = activeNote != null
        ? ''
        : (activeTab != null
              ? workspaceViewTitle(l10n, activeTab)
              : 'Locus');
    final headerFolder = activeNote?.note?.folder ?? '';
    final tabCount = state.allTabs.length.clamp(0, 99);

    final showEditorToolbar = activeNote != null && controller.isEditing;

    final body = Column(
      children: [
        // Calm Paper borderless 52px mobile top header.
        ColoredBox(
          color: AppTokens.canvas,
          child: SafeArea(
            bottom: false,
            child: Container(
              height: AppTokens.mobileTopBarHeight,
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: AppTokens.borderSubtle,
                    width: 0.75,
                  ),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: l10n.toggleLeftSidebar,
                    iconSize: AppTokens.iconMd,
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space1,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (activeNote != null) ...[
                            if (headerFolder.isNotEmpty)
                              Text(
                                headerFolder,
                                key: const ValueKey('mobile-header-breadcrumb'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: AppTheme.ui(
                                  size: AppTokens.textKicker,
                                  color: AppTokens.inkMuted,
                                ),
                              ),
                          ] else
                            Text(
                              headerTitle,
                              key: const ValueKey('mobile-header-title'),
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
                      iconSize: AppTokens.iconMd,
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
                      iconSize: AppTokens.iconMd,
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
                    iconSize: AppTokens.iconMd,
                      onSelected: (action) {
                        switch (action) {
                          case 'editorMode':
                            _activeMobileNoteDrawer?.toolbarToggleMode();
                          case 'editorFind':
                            _activeMobileNoteDrawer?.toggleFind();
                          case 'editorHistory':
                            unawaited(_activeMobileNoteDrawer?.openHistory());
                          case 'editorYaml':
                            _activeMobileNoteDrawer?.toggleRawFrontmatter();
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
                        final noteState = _activeMobileNoteDrawer;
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
              child: showEditorToolbar
                  ? KeyedSubtree(
                      key: const ValueKey<String>('mobile_editor_toolbar'),
                      child: _buildMobileEditorToolbar(controller, l10n),
                    )
                  : Container(
                      key: const ValueKey<String>('mobile_nav_bar'),
                      height: 56,
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: AppTokens.borderSubtle,
                            width: 0.75,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          if (canBack)
                            IconButton(
                              tooltip: l10n.mobileBack,
                              iconSize: AppTokens.iconMd,
                              constraints: const BoxConstraints(
                                minWidth: 46,
                                minHeight: 46,
                              ),
                              onPressed: () => _historyMove(-1),
                              icon: const Icon(LucideIcons.arrowLeft),
                            ),
                          if (canForward)
                            IconButton(
                              tooltip: l10n.mobileForward,
                              iconSize: AppTokens.iconMd,
                              constraints: const BoxConstraints(
                                minWidth: 46,
                                minHeight: 46,
                              ),
                              onPressed: () => _historyMove(1),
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
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusMd,
                              ),
                              child: SizedBox(
                                width: 46,
                                height: 46,
                                child: Center(
                                  child: Container(
                                    width: 42,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: AppTokens.accentPrimary,
                                      borderRadius: BorderRadius.circular(
                                        AppTokens.radiusSm + 2,
                                      ),
                                    ),
                                    child: Icon(
                                      LucideIcons.plus,
                                      size: AppTokens.iconMd,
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
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusSm,
                              ),
                              child: SizedBox(
                                width: 46,
                                height: 46,
                                child: Center(
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minWidth: 24,
                                      minHeight: 24,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                    ),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(
                                        AppTokens.radiusSm,
                                      ),
                                      border: Border.all(
                                        color: AppTokens.inkSecondary,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Text(
                                      '$tabCount',
                                      style: AppTheme.ui(
                                        size: AppTokens.textKicker,
                                        weight: FontWeight.w700,
                                        color: AppTokens.inkSecondary,
                                        tabular: true,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: l10n.ribbonSearch,
                            iconSize: AppTokens.iconMd,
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
    final fullWidthDrawer = width < 480;
    final drawerWidth = mobileDrawerWidthFor(width);
    return Listener(
      onPointerDown: (event) {
        final anyDrawerOpen =
            state.leftSidebarVisible || state.rightSidebarVisible;
        if (anyDrawerOpen) {
          _swipeStartX = event.position.dx;
          _swipeStartY = event.position.dy;
          _swipeFromLeft = state.leftSidebarVisible;
          _swipeDx = 0;
          _swipeDy = 0;
        } else if (event.position.dx <= 28) {
          _swipeFromLeft = true;
          _swipeStartX = event.position.dx;
          _swipeStartY = event.position.dy;
          _swipeDx = 0;
          _swipeDy = 0;
        } else if (event.position.dx >= width - 28) {
          _swipeFromLeft = false;
          _swipeStartX = event.position.dx;
          _swipeStartY = event.position.dy;
          _swipeDx = 0;
          _swipeDy = 0;
        }
      },
      onPointerMove: (event) {
        if (_swipeStartX != null && _swipeStartY != null) {
          _swipeDx = event.position.dx - _swipeStartX!;
          _swipeDy = event.position.dy - _swipeStartY!;
        }
      },
      onPointerUp: (_) {
        if (_swipeStartX != null && _swipeDx.abs() > _swipeDy.abs() * 1.3) {
          if (state.leftSidebarVisible && _swipeDx < -55) {
            _session.toggleLeftSidebar(visible: false);
            _lastControllerSidebarOpen = false;
            controller.setSidebarOpen(false);
          } else if (state.rightSidebarVisible && _swipeDx > 55) {
            _session.toggleRightSidebar(visible: false);
          } else if (!state.leftSidebarVisible &&
              !state.rightSidebarVisible) {
            if (_swipeFromLeft && _swipeDx > 55) {
              _session.toggleLeftSidebar(visible: true);
              _lastControllerSidebarOpen = true;
              controller.setSidebarOpen(true);
            } else if (!_swipeFromLeft && _swipeDx < -55) {
              _session.toggleRightSidebar(visible: true);
            }
          }
        }
        _swipeStartX = null;
        _swipeStartY = null;
        _swipeDx = 0;
        _swipeDy = 0;
      },
      onPointerCancel: (_) {
        _swipeStartX = null;
        _swipeStartY = null;
        _swipeDx = 0;
        _swipeDy = 0;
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
              onDismiss: () => _closeMobileDrawers(controller),
              child: SizedBox(
                width: drawerWidth,
                child: ClipRRect(
                  borderRadius: fullWidthDrawer
                      ? BorderRadius.zero
                      : const BorderRadius.horizontal(
                          right: Radius.circular(AppTokens.radiusMd),
                        ),
                  child: ColoredBox(
                    color: AppTokens.surface,
                    child: SafeArea(
                      child: WorkspaceLeftSidebar(
                        controller: controller,
                        session: _session,
                        l10n: l10n,
                        onOpenVault: () {
                          _closeMobileDrawers(controller);
                          _pickVaultFolder();
                        },
                        onOpenInNewTab: (path) {
                          _closeMobileDrawers(controller);
                          _openNoteInNewTab(path);
                        },
                        onOpenToRight: null,
                        isModuleEnabled: _isModuleVisible,
                        extraPanels: _modules.sidebarPanelsFor(
                          SidebarSide.left,
                        ),
                        showMobileNavigation: true,
                        onOpenView: (kind) {
                          _closeMobileDrawers(controller);
                          _session.openOrFocusView(kind);
                          controller.setDrawerOpen(false);
                        },
                        onOpenOverlay: (overlay) {
                          _closeMobileDrawers(controller);
                          controller.openOverlay(overlay);
                        },
                      ),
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
                child: ClipRRect(
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(AppTokens.radiusMd),
                  ),
                  child: ColoredBox(
                    color: AppTokens.surface,
                    child: SafeArea(
                      child: WorkspaceRightSidebar(
                        controller: controller,
                        session: _session,
                        l10n: l10n,
                        extraPanels: _modules.sidebarPanelsFor(
                          SidebarSide.right,
                        ),
                      ),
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
