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
    Widget action(IconData icon, String tooltip, VoidCallback onTap) {
      return Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 16, color: AppTokens.inkSecondary),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MobileMarkdownGamepad(
          onInsertSnippet: (snippet, offset) =>
              _noteDrawerKey.currentState?.toolbarInsertSnippet(snippet, offset),
          onMoveCursor: ({int charDelta = 0, int lineDelta = 0}) =>
              _noteDrawerKey.currentState?.toolbarMoveCursor(
                charDelta: charDelta,
                lineDelta: lineDelta,
              ),
          onIndent: (delta) =>
              _noteDrawerKey.currentState?.toolbarIndentLine(delta),
        ),
        Container(
          height: 44,
          decoration: BoxDecoration(
            color: AppTokens.surface,
            border: Border(top: BorderSide(color: AppTokens.border, width: 1)),
          ),
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
          action(
            LucideIcons.link2,
            l10n.quickLinkButton,
            () => _noteDrawerKey.currentState?.toolbarInsertLink(),
          ),
          action(
            LucideIcons.check,
            l10n.slashTaskList,
            () => _noteDrawerKey.currentState?.toolbarInsertTask(),
          ),
          action(
            LucideIcons.fileText,
            l10n.slashCallout,
            () => _noteDrawerKey.currentState?.toolbarInsertCallout(),
          ),
          action(
            LucideIcons.pencil,
            l10n.mobileEditorBold,
            () => _noteDrawerKey.currentState?.toolbarInsertBold(),
          ),
          action(
            LucideIcons.terminal,
            l10n.ribbonCommands,
            () => controller.openOverlay(WorkspaceOverlay.commandPalette),
          ),
          action(
            LucideIcons.code,
            l10n.mobileToggleMode,
            () => _noteDrawerKey.currentState?.toolbarToggleMode(),
          ),
          action(
            LucideIcons.search,
            l10n.mobileFind,
            () => _noteDrawerKey.currentState?.toolbarOpenFind(),
          ),
          action(
            LucideIcons.undo2,
            l10n.undoLabel,
            () => _noteDrawerKey.currentState?.toolbarUndo(),
          ),
              action(
                LucideIcons.redo2,
                l10n.redoLabel,
                () => _noteDrawerKey.currentState?.toolbarRedo(),
              ),
            ],
          ),
        ),
      ],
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
    final headerTitle =
        controller.isDrawerOpen && controller.selectedNode != null
        ? controller.selectedNode!.label
        : 'Graphink';
    final body = Column(
      children: [
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space1),
          decoration: BoxDecoration(
            color: AppTokens.surface,
            border: Border(
              bottom: BorderSide(color: AppTokens.border, width: 1),
            ),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: l10n.toggleLeftSidebar,
                iconSize: 19,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                onPressed: () {
                  final next = !state.leftSidebarVisible;
                  _session.toggleLeftSidebar(visible: next);
                  _lastControllerSidebarOpen = next;
                  controller.setSidebarOpen(next);
                },
                icon: const Icon(LucideIcons.layoutPanelLeft),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space1,
                  ),
                  child: Text(
                    headerTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppTheme.ui(
                      size: AppTokens.textBody,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.searchTooltip,
                iconSize: 18,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                onPressed: () {
                  _updateState(() => _mobileSearchOpen = true);
                  _searchFocusNode.requestFocus();
                },
                icon: const Icon(LucideIcons.search),
              ),
              PopupMenuButton<String>(
                tooltip: l10n.mobileMore,
                padding: EdgeInsets.zero,
                iconSize: 19,
                onSelected: (action) {
                  switch (action) {
                    case 'new':
                      _showNewNoteDialog();
                    case 'quick':
                      controller.openOverlay(WorkspaceOverlay.quickSwitcher);
                    case 'search':
                      controller.openOverlay(WorkspaceOverlay.globalSearch);
                    case 'commands':
                      controller.openOverlay(WorkspaceOverlay.commandPalette);
                    case 'graph':
                      _session.openOrFocusView(WorkspaceViewKind.graph);
                      controller.setDrawerOpen(false);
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
                  PopupMenuItem(value: 'graph', child: Text(l10n.ribbonGraph)),
                  const PopupMenuDivider(height: 1),
                  PopupMenuItem(
                    value: 'layouts',
                    child: Text(l10n.workspaceLayoutsTitle),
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
              IconButton(
                tooltip: l10n.toggleRightSidebar,
                iconSize: 19,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                onPressed: () => _session.toggleRightSidebar(),
                icon: const Icon(LucideIcons.panelRight),
              ),
            ],
          ),
        ),
        Expanded(child: content),
        AnimatedSwitcher(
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
                  height: 50,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTokens.surface,
                    border: Border(
                      top: BorderSide(color: AppTokens.border, width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: l10n.mobileTabs,
                        iconSize: 18,
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                        onPressed: () => _openTabSwitcherSheet(l10n),
                        icon: const Icon(LucideIcons.files),
                      ),
                      IconButton(
                        tooltip: l10n.mobileBack,
                        iconSize: 18,
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                        onPressed: canBack ? () => _historyMove(-1) : null,
                        icon: const Icon(LucideIcons.arrowLeft),
                      ),
                      IconButton(
                        tooltip: l10n.mobileForward,
                        iconSize: 18,
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                        onPressed: canForward ? () => _historyMove(1) : null,
                        icon: const Icon(LucideIcons.arrowRight),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: l10n.quickSwitcherTitle,
                        iconSize: 18,
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                        onPressed: () => controller.openOverlay(
                          WorkspaceOverlay.quickSwitcher,
                        ),
                        icon: const Icon(LucideIcons.zap),
                      ),
                      IconButton(
                        tooltip: l10n.ribbonSearch,
                        iconSize: 18,
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                        onPressed: () => controller.openOverlay(
                          WorkspaceOverlay.globalSearch,
                        ),
                        icon: const Icon(LucideIcons.search),
                      ),
                      IconButton(
                        tooltip: l10n.newNoteDialogTitle,
                        iconSize: 18,
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                        onPressed: _showNewNoteDialog,
                        icon: const Icon(LucideIcons.filePlus),
                      ),
                    ],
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
