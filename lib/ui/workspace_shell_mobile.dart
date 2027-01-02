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
      },
    );
  }

  Widget _buildMobileFloatingActions(
    WorkspaceController controller,
    AppLocalizations l10n, {
    required int tabCount,
  }) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              height: 48,
              decoration: BoxDecoration(
                color: AppTokens.elevated.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                border: Border.all(color: AppTokens.borderSubtle, width: 0.75),
                boxShadow: AppTheme.floatingShadow(),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Material(
                type: MaterialType.transparency,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: l10n.mobileTabs,
                      child: InkWell(
                        key: const ValueKey<String>('mobile-tabs-pill'),
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusFull,
                        ),
                        onTap: () => _openTabSwitcherSheet(l10n),
                        child: SizedBox(
                          width: kMinTouchTarget,
                          height: kMinTouchTarget,
                          child: Center(
                            child: Text(
                              '$tabCount',
                              style: AppTheme.ui(
                                size: AppTokens.textBody,
                                weight: FontWeight.w600,
                                color: AppTokens.inkSecondary,
                                tabular: true,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    IconButton(
                      tooltip: l10n.ribbonSearch,
                      iconSize: AppTokens.iconSm,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: kMinTouchTarget,
                        minHeight: kMinTouchTarget,
                      ),
                      onPressed: () =>
                          controller.openOverlay(WorkspaceOverlay.globalSearch),
                      icon: const Icon(LucideIcons.search),
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            Tooltip(
              message: l10n.newNoteDialogTitle,
              child: InkWell(
                key: const ValueKey<String>('mobile-new-note-fab'),
                customBorder: const CircleBorder(),
                onTap: _showNewNoteDialog,
                onLongPress: () =>
                    controller.openOverlay(WorkspaceOverlay.quickSwitcher),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppTokens.accentPrimary,
                    shape: BoxShape.circle,
                    boxShadow: AppTheme.floatingShadow(),
                  ),
                  child: Icon(
                    LucideIcons.plus,
                    size: 24,
                    color: AppTokens.accentOnPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhoneChrome(
    WorkspaceController controller,
    AppLocalizations l10n,
    Widget content,
  ) {
    final state = _session.state;
    final activeNote = controller.isDrawerOpen ? controller.selectedNode : null;
    final tabCount = state.allTabs.length.clamp(0, 99);
    final showEditorToolbar = activeNote != null && controller.isEditing;

    final header = ColoredBox(
      color: AppTokens.canvas,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: AppTokens.mobileTopBarHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.space1),
            child: Row(
              children: [
                IconButton(
                  key: const ValueKey<String>('mobile-header-left'),
                  tooltip: l10n.toggleLeftSidebar,
                  iconSize: 22,
                  onPressed: () {
                    final next = !state.leftSidebarVisible;
                    _session.toggleLeftSidebar(visible: next);
                    _lastControllerSidebarOpen = next;
                    controller.setSidebarOpen(next);
                  },
                  icon: const Icon(LucideIcons.panelLeft),
                ),
                const Spacer(),
                if (activeNote != null && !activeNote.isGhost)
                  IconButton(
                    key: const ValueKey<String>('mobile-header-edit-toggle'),
                    tooltip: controller.isEditing
                        ? l10n.statusReading
                        : l10n.edit,
                    iconSize: 20,
                    constraints: const BoxConstraints(
                      minWidth: kMinTouchTarget,
                      minHeight: kMinTouchTarget,
                    ),
                    onPressed: () =>
                        controller.setEditing(!controller.isEditing),
                    icon: Icon(
                      controller.isEditing
                          ? LucideIcons.eye
                          : LucideIcons.pencil,
                    ),
                  ),
                PopupMenuButton<String>(
                  key: const ValueKey<String>('mobile-header-more'),
                  tooltip: l10n.mobileMore,
                  padding: EdgeInsets.zero,
                  iconSize: 22,
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  icon: const Icon(LucideIcons.moreVertical),
                  onSelected: (action) {
                    switch (action) {
                      case 'toggleEditing':
                        controller.setEditing(!controller.isEditing);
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
                        controller.openOverlay(WorkspaceOverlay.quickSwitcher);
                      case 'search':
                        controller.openOverlay(WorkspaceOverlay.globalSearch);
                      case 'commands':
                        controller.openOverlay(WorkspaceOverlay.commandPalette);
                    }
                  },
                  itemBuilder: (context) {
                    final noteState = _activeMobileNoteDrawer;
                    final isLive = noteState?.isLiveMode ?? true;
                    final hasRealNote =
                        activeNote != null && !activeNote.isGhost;
                    if (hasRealNote) {
                      return [
                        PopupMenuItem(
                          value: 'toggleEditing',
                          child: Text(
                            controller.isEditing
                                ? l10n.statusReading
                                : l10n.edit,
                          ),
                        ),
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
                IconButton(
                  key: const ValueKey<String>('mobile-header-right'),
                  tooltip: l10n.toggleRightSidebar,
                  iconSize: 22,
                  onPressed: () => _session.toggleRightSidebar(),
                  icon: const Icon(LucideIcons.panelRight),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final floatingContent = Stack(
      children: [
        Positioned.fill(child: content),
        if (!showEditorToolbar)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildMobileFloatingActions(
              controller,
              l10n,
              tabCount: tabCount,
            ),
          ),
      ],
    );

    final body = Column(
      children: [
        header,
        Expanded(child: showEditorToolbar ? content : floatingContent),
        if (showEditorToolbar)
          KeyedSubtree(
            key: const ValueKey<String>('mobile_editor_toolbar'),
            child: _buildMobileEditorToolbar(controller, l10n),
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
        } else if (event.position.dx > 28 && event.position.dx <= 72) {
          // Avoid the 0..28dp Android Predictive Back gesture zone while still
          // supporting comfortable inward edge-swipes for the left drawer.
          _swipeFromLeft = true;
          _swipeStartX = event.position.dx;
          _swipeStartY = event.position.dy;
          _swipeDx = 0;
          _swipeDy = 0;
        } else if (event.position.dx >= width - 72 &&
            event.position.dx < width - 28) {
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
                  borderRadius: fullWidthDrawer
                      ? BorderRadius.zero
                      : const BorderRadius.horizontal(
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
