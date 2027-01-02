part of 'workspace_shell.dart';

extension _WorkspaceShellDesktop on _WorkspaceShellState {
  Future<void> _refreshWindowMaximized() async {
    if (!PlatformWindowChrome.usesCustomTitleBar) return;
    final maximized = await PlatformWindowChrome.isMaximized();
    if (mounted && maximized != _windowMaximized) {
      _updateState(() => _windowMaximized = maximized);
    }
  }

  Future<void> _toggleWindowMaximize() async {
    final next = !_windowMaximized;
    if (mounted) _updateState(() => _windowMaximized = next);
    await PlatformWindowChrome.toggleMaximize();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await _refreshWindowMaximized();
  }

  Widget _buildWindowDragHandle() {
    if (!PlatformWindowChrome.usesCustomTitleBar) {
      return const SizedBox.shrink();
    }
    return MouseRegion(
      key: const ValueKey('window-drag-handle'),
      cursor: SystemMouseCursors.move,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => unawaited(PlatformWindowChrome.startDrag()),
        onDoubleTap: () => unawaited(_toggleWindowMaximize()),
        child: const SizedBox.expand(),
      ),
    );
  }

  void _flattenDropItems(List<DropItem> items, List<String> paths) {
    for (final item in items) {
      if (item is DropItemDirectory) {
        _flattenDropItems(item.children, paths);
      } else if (item.path.isNotEmpty) {
        paths.add(item.path);
      }
    }
  }

  Future<void> _handleExternalDrop(List<DropItem> items) async {
    if (_externalDropBusy) return;
    final paths = <String>[];
    _flattenDropItems(items, paths);
    if (paths.isEmpty) return;
    _updateState(() => _externalDropBusy = true);
    try {
      final result = await widget.controller.importDroppedPaths(paths);
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      if (result.attachments.isNotEmpty) {
        final drawer =
            (_noteDrawerKey.currentState ?? _mobileNoteDrawerKey.currentState);
        final activeNote = widget.controller.selectedNode?.note;
        if (widget.controller.isEditing &&
            activeNote != null &&
            drawer != null) {
          drawer.insertDroppedAttachments(result.attachments);
        } else {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              backgroundColor: AppTokens.overlay,
              content: Text(
                l10n.droppedAttachmentsImported(result.attachments.length),
                style: AppTheme.ui(size: AppTokens.textMeta),
              ),
            ),
          );
        }
      }
      if (result.notes.isNotEmpty) {
        unawaited(
          widget.controller.openNoteByPath(
            result.notes.first,
            openDrawer: true,
          ),
        );
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              l10n.droppedNotesImported(result.notes.length),
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
        );
      }
      if (result.errors.isNotEmpty) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              l10n.droppedImportErrors(result.errors.length),
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.signalRec,
              ),
            ),
          ),
        );
      }
    } catch (err) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              '${l10n.errorTitle}: $err',
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        _updateState(() {
          _externalDropBusy = false;
          _isDraggingExternal = false;
        });
      }
    }
  }

  Widget _buildDropAware(Widget child, AppLocalizations l10n) {
    return DropTarget(
      onDragEntered: (_) {
        if (!_isDraggingExternal && mounted) {
          _updateState(() => _isDraggingExternal = true);
        }
      },
      onDragExited: (_) {
        if (_isDraggingExternal && mounted) {
          _updateState(() => _isDraggingExternal = false);
        }
      },
      onDragDone: (details) {
        if (mounted) _updateState(() => _isDraggingExternal = false);
        unawaited(_handleExternalDrop(details.files));
      },
      child: Stack(
        children: [
          Positioned.fill(child: child),
          if (_isDraggingExternal)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  color: AppTokens.scrimColor.withValues(alpha: 0.45),
                  alignment: Alignment.center,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space6,
                      vertical: AppTokens.space5,
                    ),
                    decoration: BoxDecoration(
                      color: AppTokens.overlay,
                      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                      border: Border.all(
                        color: AppTokens.accentPrimary,
                        width: 1.5,
                      ),
                      boxShadow: AppTheme.elevatedShadow(),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.download,
                          size: AppTokens.iconLg,
                          color: AppTokens.accentPrimary,
                        ),
                        const SizedBox(height: AppTokens.space2),
                        Text(
                          l10n.dropFilesHere,
                          style: AppTheme.ui(
                            size: AppTokens.textBody,
                            weight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppTokens.space1),
                        Text(
                          l10n.dropFilesHint,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildFramelessResizeHandles() {
    if (!Platform.isLinux || !PlatformWindowChrome.usesCustomTitleBar) {
      return const <Widget>[];
    }
    const thickness = 6.0;
    const corner = 10.0;
    Widget edge({
      required WindowResizeEdge edge,
      required MouseCursor cursor,
      double? left,
      double? right,
      double? top,
      double? bottom,
      double? width,
      double? height,
    }) {
      return Positioned(
        left: left,
        right: right,
        top: top,
        bottom: bottom,
        width: width,
        height: height,
        child: MouseRegion(
          cursor: cursor,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) =>
                unawaited(PlatformWindowChrome.startResize(edge)),
            child: const SizedBox.expand(),
          ),
        ),
      );
    }

    return <Widget>[
      edge(
        edge: WindowResizeEdge.left,
        cursor: SystemMouseCursors.resizeLeftRight,
        left: 0,
        top: corner,
        bottom: corner,
        width: thickness,
      ),
      edge(
        edge: WindowResizeEdge.right,
        cursor: SystemMouseCursors.resizeLeftRight,
        right: 0,
        top: corner,
        bottom: corner,
        width: thickness,
      ),
      edge(
        edge: WindowResizeEdge.top,
        cursor: SystemMouseCursors.resizeUpDown,
        top: 0,
        left: corner,
        right: corner,
        height: thickness,
      ),
      edge(
        edge: WindowResizeEdge.bottom,
        cursor: SystemMouseCursors.resizeUpDown,
        bottom: 0,
        left: corner,
        right: corner,
        height: thickness,
      ),
      edge(
        edge: WindowResizeEdge.topLeft,
        cursor: SystemMouseCursors.resizeUpLeftDownRight,
        left: 0,
        top: 0,
        width: corner,
        height: corner,
      ),
      edge(
        edge: WindowResizeEdge.topRight,
        cursor: SystemMouseCursors.resizeUpRightDownLeft,
        right: 0,
        top: 0,
        width: corner,
        height: corner,
      ),
      edge(
        edge: WindowResizeEdge.bottomLeft,
        cursor: SystemMouseCursors.resizeUpRightDownLeft,
        left: 0,
        bottom: 0,
        width: corner,
        height: corner,
      ),
      edge(
        edge: WindowResizeEdge.bottomRight,
        cursor: SystemMouseCursors.resizeUpLeftDownRight,
        right: 0,
        bottom: 0,
        width: corner,
        height: corner,
      ),
    ];
  }

  Widget _buildWindowControls(AppLocalizations l10n) {
    if (!PlatformWindowChrome.usesCustomTitleBar) {
      return const SizedBox.shrink();
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _WindowControlButton(
          buttonKey: const ValueKey('window-minimize'),
          icon: LucideIcons.minus,
          tooltip: l10n.windowMinimize,
          onTap: () => unawaited(PlatformWindowChrome.minimize()),
        ),
        _WindowControlButton(
          buttonKey: const ValueKey('window-maximize'),
          icon: _windowMaximized ? LucideIcons.copy : LucideIcons.square,
          tooltip: _windowMaximized ? l10n.windowRestore : l10n.windowMaximize,
          onTap: () => unawaited(_toggleWindowMaximize()),
        ),
        _WindowControlButton(
          buttonKey: const ValueKey('window-close'),
          icon: LucideIcons.x,
          tooltip: l10n.close,
          destructive: true,
          onTap: () => unawaited(PlatformWindowChrome.close()),
        ),
      ],
    );
  }

  Widget _buildDesktopTabActions(
    WorkspaceController controller,
    AppLocalizations l10n,
  ) {
    final state = _session.state;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: l10n.toggleRightSidebar,
          child: InkWell(
            onTap: () => _session.toggleRightSidebar(),
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            hoverColor: AppTokens.hoverBg,
            child: Container(
              width: 32,
              height: 30,
              decoration: BoxDecoration(
                color: state.rightSidebarVisible
                    ? AppTokens.activeBg
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              child: Icon(
                LucideIcons.panelRight,
                size: AppTokens.iconXs,
                color: state.rightSidebarVisible
                    ? AppTokens.accentPrimary
                    : AppTokens.inkSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        _buildWindowControls(l10n),
      ],
    );
  }

  Widget _buildDesktopWorkspace(
    WorkspaceController controller, {
    required AppLocalizations l10n,
    required _LayoutTier tier,
  }) {
    final state = _session.state;
    final activeTab = state.activeLeaf.activeTab;
    final main = Column(
      children: [
        Expanded(
          child: WorkspacePaneTree(
            session: _session,
            node: state.root,
            leafBuilder: (context, leaf, isActive) =>
                _buildWorkspacePane(controller, l10n, tier, leaf, isActive),
          ),
        ),
        ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[
            controller.statusBarListenable,
            _modules,
            _session,
          ]),
          builder: (context, _) {
            final currentState = _session.state;
            final currentTab = currentState.activeLeaf.activeTab;
            final currentIsNoteTab =
                currentTab?.kind == WorkspaceViewKind.note &&
                (currentTab?.notePath ?? '').isNotEmpty;
            final currentStatusItems = _modules.statusBarItems;
            final currentHasStatusItems = currentStatusItems.any(
              (item) => item.textBuilder(l10n).trim().isNotEmpty,
            );
            if (!currentIsNoteTab && !currentHasStatusItems) {
              return const SizedBox.shrink();
            }
            return WorkspaceStatusBar(
              l10n: l10n,
              vaultLabel: controller.snapshot.name.split('·').first.trim(),
              noteLabel: currentIsNoteTab
                  ? controller.selectedNode?.label
                  : null,
              showNoteMetrics:
                  currentIsNoteTab && controller.selectedNode != null,
              rightSidebarVisible: currentState.rightSidebarVisible,
              backlinks: controller.selectedNode == null
                  ? 0
                  : (controller
                            .graph
                            .incoming[controller.selectedNode!.id]
                            ?.length ??
                        0),
              words: currentIsNoteTab
                  ? _wordCount(controller.selectedNode?.note?.body ?? '')
                  : 0,
              chars: currentIsNoteTab
                  ? noteCharCount(controller.selectedNode?.note?.body ?? '')
                  : 0,
              modeLabel: controller.isEditing
                  ? l10n.statusEditing
                  : l10n.statusReading,
              onTapStats: controller.selectedNode == null
                  ? null
                  : () => showNoteStatsDialog(
                      context: context,
                      controller: controller,
                      node: controller.selectedNode!,
                      l10n: l10n,
                    ),
              onTapBacklinks: () =>
                  _session.setRightPanel(WorkspaceRightPanel.backlinks),
              onTapMode: () => controller.toggleEditing(),
              extraItems: currentStatusItems,
            );
          },
        ),
      ],
    );

    return Row(
      children: [
        if (state.ribbonVisible)
          WorkspaceRibbon(
            l10n: l10n,
            leftSidebarVisible: state.leftSidebarVisible,
            rightSidebarVisible: state.rightSidebarVisible,
            activeLeftSection: state.leftSidebarSection,
            activeViewKind: activeTab?.kind,
            isModuleEnabled: _isModuleVisible,
            hasUpdate: _availableUpdate?.hasUpdate == true,
            extraActions: <RibbonActionContribution>[
              RibbonActionContribution(
                id: 'builtin.canvas',
                moduleId: 'canvas',
                icon: LucideIcons.layoutDashboard,
                tooltipBuilder: (_) => 'Canvas',
                order: 10,
                isActive: () => activeTab?.kind == WorkspaceViewKind.canvas,
                onTap: () => _session.openOrFocusView(WorkspaceViewKind.canvas),
              ),
              RibbonActionContribution(
                id: 'builtin.bases',
                moduleId: 'bases',
                icon: LucideIcons.database,
                tooltipBuilder: (_) => 'Bases',
                order: 11,
                isActive: () => activeTab?.kind == WorkspaceViewKind.base,
                onTap: () => _session.openOrFocusView(WorkspaceViewKind.base),
              ),
              ..._modules.ribbonActions,
            ],
            onToggleLeft: () {
              final next = !state.leftSidebarVisible;
              _session.toggleLeftSidebar(visible: next);
              _lastControllerSidebarOpen = next;
              controller.setSidebarOpen(next);
            },
            onToggleRight: () => _session.toggleRightSidebar(),
            onFiles: () => _toggleOrSwitchLeftSection(
              controller,
              WorkspaceLeftSection.files,
            ),
            onSearch: () => _toggleOrSwitchLeftSection(
              controller,
              WorkspaceLeftSection.search,
            ),
            onBookmarks: () => _toggleOrSwitchLeftSection(
              controller,
              WorkspaceLeftSection.bookmarks,
            ),
            onQuickSwitcher: () =>
                controller.openOverlay(WorkspaceOverlay.quickSwitcher),
            onCommandPalette: () =>
                controller.openOverlay(WorkspaceOverlay.commandPalette),
            onGraph: () {
              _session.openOrFocusView(WorkspaceViewKind.graph);
            },
            onRelationQuery: () {
              _session.openOrFocusView(WorkspaceViewKind.relationQuery);
            },
            onSettings: () => controller.openOverlay(WorkspaceOverlay.settings),
            onPlugins: () => controller.openOverlay(WorkspaceOverlay.plugins),
            onVaultProfile: () =>
                controller.openOverlay(WorkspaceOverlay.vaultManager),
          ),
        AnimatedSidebarHost(
          visible: state.leftSidebarVisible,
          width: state.leftSidebarWidth,
          reducedMotion: controller.reducedMotion,
          isResizing: _isResizingLeft,
          child: WorkspaceLeftSidebar(
            controller: controller,
            session: _session,
            l10n: l10n,
            onOpenVault: _pickVaultFolder,
            onOpenInNewTab: (path) => _openNoteInNewTab(path),
            onOpenToRight: (path) => _openNoteToRight(path),
            onOpenView: (kind) => _session.openOrFocusView(kind),
            onOpenOverlay: (overlay) => controller.openOverlay(overlay),
            isModuleEnabled: _isModuleVisible,
            extraPanels: _modules.sidebarPanelsFor(SidebarSide.left),
          ),
        ),
        if (state.leftSidebarVisible)
          WorkspaceResizeHandle(
            onDragStart: () => _updateState(() => _isResizingLeft = true),
            onDragEnd: () => _updateState(() => _isResizingLeft = false),
            onDrag: (dx) => _session.setLeftWidth(state.leftSidebarWidth + dx),
            onDoubleTap: () => _session.setLeftWidth(260),
          ),
        Expanded(child: main),
        if (state.rightSidebarVisible)
          WorkspaceResizeHandle(
            onDragStart: () => _updateState(() => _isResizingRight = true),
            onDragEnd: () => _updateState(() => _isResizingRight = false),
            onDrag: (dx) =>
                _session.setRightWidth(state.rightSidebarWidth - dx),
            onDoubleTap: () => _session.setRightWidth(280),
          ),
        AnimatedSidebarHost(
          visible: state.rightSidebarVisible,
          width: state.rightSidebarWidth,
          reducedMotion: controller.reducedMotion,
          fromRight: true,
          isResizing: _isResizingRight,
          child: DragTarget<Object>(
            onWillAcceptWithDetails: (details) =>
                _draggedNotePath(details.data) != null,
            onAcceptWithDetails: (details) {
              final path = _draggedNotePath(details.data);
              if (path != null) _session.setPinnedSidebarNote(path);
            },
            builder: (context, candidates, rejected) => Container(
              decoration: BoxDecoration(
                border: candidates.isNotEmpty
                    ? Border.all(color: AppTokens.accentPrimary, width: 1.5)
                    : null,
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
      ],
    );
  }

  Widget _buildSplitDropZone({
    required WorkspacePaneLeafV2 leaf,
    required SplitAxis axis,
    required bool before,
    required bool canSplitSelf,
  }) {
    return DragTarget<Object>(
      onWillAcceptWithDetails: (details) {
        final data = details.data;
        if (data is WorkspaceTabDragData) {
          return data.paneId != leaf.id || canSplitSelf;
        }
        return _draggedNotePath(data) != null;
      },
      onAcceptWithDetails: (details) {
        final data = details.data;
        if (data is WorkspaceTabDragData) {
          _session.splitPaneByMovingTab(
            data.paneId,
            data.tabId,
            leaf.id,
            axis,
            before: before,
          );
          return;
        }
        final notePath = _draggedNotePath(data);
        if (notePath != null) {
          _session.splitPane(leaf.id, axis, notePath: notePath, before: before);
        }
      },
      builder: (context, hover, _) {
        if (hover.isEmpty) return const SizedBox.shrink();
        return IgnorePointer(
          child: Container(
            margin: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppTokens.accentPrimary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              border: Border.all(
                color: AppTokens.accentPrimary.withValues(alpha: 0.55),
                width: 1.5,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildWorkspacePane(
    WorkspaceController controller,
    AppLocalizations l10n,
    _LayoutTier tier,
    WorkspacePaneLeafV2 leaf,
    bool isActivePane,
  ) {
    final tab = leaf.activeTab;
    return DragTarget<Object>(
      onWillAcceptWithDetails: (details) {
        final data = details.data;
        if (data is WorkspaceTabDragData) return data.paneId != leaf.id;
        return _draggedNotePath(data) != null;
      },
      onAcceptWithDetails: (details) {
        final data = details.data;
        if (data is WorkspaceTabDragData) {
          _session.moveTab(data.paneId, data.tabId, leaf.id);
          return;
        }
        final notePath = _draggedNotePath(data);
        if (notePath != null) {
          _session.openNote(notePath, paneId: leaf.id, inNewTab: true);
        }
      },
      builder: (context, candidates, rejected) {
        return Container(
          decoration: BoxDecoration(
            color: AppTokens.canvas,
            border: candidates.isNotEmpty
                ? Border.all(color: AppTokens.accentPrimary, width: 1.5)
                : null,
          ),
          child: Column(
            children: [
              WorkspaceTabStrip(
                session: _session,
                leaf: leaf,
                isActivePane: isActivePane,
                l10n: l10n,
                onActivate: (tab) => _activateWorkspaceTab(leaf, tab),
                onClose: (tab) => _closeWorkspaceTab(leaf, tab),
                onNewTab: _openNoteTab,
                onBookmarkTabs: () => unawaited(_bookmarkOpenTabs()),
                noteIconResolver: (path) => controller.noteIconFor(path),
                dragHandle: isActivePane ? _buildWindowDragHandle() : null,
                trailing: isActivePane
                    ? _buildDesktopTabActions(controller, l10n)
                    : null,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, paneBox) {
                    final edgeW = (paneBox.maxWidth * 0.22).clamp(48.0, 128.0);
                    final edgeH = (paneBox.maxHeight * 0.22).clamp(48.0, 128.0);
                    final canSplitSelf = leaf.tabs.length > 1;
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: Listener(
                            behavior: HitTestBehavior.translucent,
                            onPointerDown: (_) {
                              if (!isActivePane) {
                                _session.focusPane(leaf.id);
                                unawaited(_syncFocusedPaneNote(leaf));
                              }
                            },
                            child: leaf.stacked && leaf.tabs.length > 1
                                ? _StackedTabsPageView(
                                    key: ValueKey('stacked-${leaf.id}'),
                                    activeIndex: leaf.tabs
                                        .indexWhere(
                                          (t) => t.id == leaf.activeTabId,
                                        )
                                        .clamp(0, leaf.tabs.length - 1),
                                    titles: [
                                      for (final t in leaf.tabs)
                                        workspaceViewTitle(l10n, t),
                                    ],
                                    icons: [
                                      for (final t in leaf.tabs)
                                        workspaceViewIcon(t),
                                    ],
                                    onPageChanged: (index) {
                                      if (index < 0 ||
                                          index >= leaf.tabs.length) {
                                        return;
                                      }
                                      final target = leaf.tabs[index];
                                      if (target.id != leaf.activeTabId) {
                                        unawaited(
                                          _activateWorkspaceTab(leaf, target),
                                        );
                                      }
                                    },
                                    children: [
                                      for (final stackedTab in leaf.tabs)
                                        TickerMode(
                                          enabled:
                                              isActivePane &&
                                              stackedTab.id == leaf.activeTabId,
                                          child: _buildTabContent(
                                            controller,
                                            l10n,
                                            tier,
                                            stackedTab,
                                            leaf: leaf,
                                            isActivePane:
                                                isActivePane &&
                                                stackedTab.id ==
                                                    leaf.activeTabId,
                                          ),
                                        ),
                                    ],
                                  )
                                : KeyedSubtree(
                                    // Instant tab swaps: animating the whole tab
                                    // content retained ~150 MB of GPU raster
                                    // cache in Skia/Impeller (K34).
                                    key: ValueKey<String>(
                                      'tab-${tab?.id ?? 'empty'}-${tab?.kind.name ?? 'none'}',
                                    ),
                                    child: TickerMode(
                                      enabled: isActivePane,
                                      child: _buildTabContent(
                                        controller,
                                        l10n,
                                        tier,
                                        tab,
                                        leaf: leaf,
                                        isActivePane: isActivePane,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        // 4-way Obsidian-style drag-to-split zones (left, right, top, bottom).
                        Positioned(
                          top: edgeH,
                          bottom: edgeH,
                          left: 0,
                          width: edgeW,
                          child: _buildSplitDropZone(
                            leaf: leaf,
                            axis: SplitAxis.horizontal,
                            before: true,
                            canSplitSelf: canSplitSelf,
                          ),
                        ),
                        Positioned(
                          top: edgeH,
                          bottom: edgeH,
                          right: 0,
                          width: edgeW,
                          child: _buildSplitDropZone(
                            leaf: leaf,
                            axis: SplitAxis.horizontal,
                            before: false,
                            canSplitSelf: canSplitSelf,
                          ),
                        ),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: edgeH,
                          child: _buildSplitDropZone(
                            leaf: leaf,
                            axis: SplitAxis.vertical,
                            before: true,
                            canSplitSelf: canSplitSelf,
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          height: edgeH,
                          child: _buildSplitDropZone(
                            leaf: leaf,
                            axis: SplitAxis.vertical,
                            before: false,
                            canSplitSelf: canSplitSelf,
                          ),
                        ),
                      ],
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

  Future<void> _syncFocusedPaneNote(WorkspacePaneLeafV2 leaf) async {
    final tab = leaf.activeTab;
    if (tab?.kind != WorkspaceViewKind.note) return;
    final path = tab?.notePath ?? '';
    if (path.isEmpty) return;
    _syncingNoteTab = true;
    try {
      await widget.controller.openNoteByPath(path, openDrawer: true);
    } finally {
      _syncingNoteTab = false;
    }
  }

  Widget _buildObsidianEmptyTab(
    WorkspaceController controller,
    AppLocalizations l10n,
    WorkspacePaneLeafV2? leaf,
  ) {
    Widget actionRow(
      IconData icon,
      String label,
      String shortcut,
      VoidCallback onTap,
    ) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AppTokens.iconSm, color: AppTokens.inkMuted),
              const SizedBox(width: 10),
              Text(
                label,
                style: AppTheme.ui(
                  size: AppTokens.textBody,
                  color: AppTokens.inkSecondary,
                  weight: FontWeight.w500,
                ),
              ),
              if (shortcut.isNotEmpty) ...[
                const SizedBox(width: 12),
                Text(
                  shortcut,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: FontWeight.w500,
                    color: AppTokens.inkMuted,
                    tabular: true,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppTokens.surface,
              shape: BoxShape.circle,
            ),
            child: Icon(
              LucideIcons.fileText,
              size: AppTokens.iconLg,
              color: AppTokens.inkMuted,
            ),
          ),
          const SizedBox(height: AppTokens.space3),
          Text(
            l10n.paneEmpty,
            style: AppTheme.ui(
              size: AppTokens.textSection,
              color: AppTokens.inkMuted,
              weight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: AppTokens.space4),
          actionRow(
            LucideIcons.filePlus,
            l10n.newNoteDialogTitle,
            'Ctrl+N',
            () => unawaited(_showNewNoteDialog()),
          ),
          actionRow(
            LucideIcons.search,
            l10n.quickSwitcherTitle,
            'Ctrl+O',
            () => controller.openOverlay(WorkspaceOverlay.quickSwitcher),
          ),
          actionRow(
            LucideIcons.network,
            l10n.ribbonGraph,
            'Ctrl+G',
            () => _session.openOrFocusView(WorkspaceViewKind.graph),
          ),
          if (leaf != null && leaf.activeTab != null && leaf.tabs.length > 1)
            actionRow(
              LucideIcons.x,
              l10n.close,
              'Ctrl+W',
              () => unawaited(_closeWorkspaceTab(leaf, leaf.activeTab!)),
            ),
        ],
      ),
    );
  }

  Widget _buildTabContent(
    WorkspaceController controller,
    AppLocalizations l10n,
    _LayoutTier tier,
    WorkspaceTabV2? tab, {
    WorkspacePaneLeafV2? leaf,
    bool isActivePane = true,
  }) {
    if (tab == null) {
      return _buildObsidianEmptyTab(controller, l10n, leaf);
    }
    final customView = _modules.viewType(tab.kind.name);
    if (customView != null) {
      return customView.builder(context, l10n, tab.notePath);
    }
    switch (tab.kind) {
      case WorkspaceViewKind.home:
        return _buildHomeView(controller, l10n);
      case WorkspaceViewKind.calendar:
        return _buildCalendarView(controller, l10n);
      case WorkspaceViewKind.graph:
        return _buildCanvasStage(controller, l10n: l10n, tier: tier);
      case WorkspaceViewKind.note:
        if ((tab.notePath ?? '').isEmpty &&
            (!controller.isDrawerOpen || controller.selectedNode == null)) {
          return _buildObsidianEmptyTab(controller, l10n, leaf);
        }
        if (!isActivePane) {
          return _InactiveNotePreview(
            controller: controller,
            relativePath: tab.notePath ?? '',
          );
        }
        return NoteDrawer(
          key: _noteDrawerKey,
          controller: controller,
          width: double.infinity,
          isExpanded: _isDrawerExpanded,
          onToggleExpand: () =>
              _updateState(() => _isDrawerExpanded = !_isDrawerExpanded),
          tabId: tab.id,
          tabStateStore: _tabStates,
          editorToolbarItems: _modules.editorToolbarItems,
          onNavigateBack: _historyIndex > 0 ? () => _historyMove(-1) : null,
          onNavigateForward:
              _historyIndex >= 0 && _historyIndex < _historyPaths.length - 1
              ? () => _historyMove(1)
              : null,
          onRevealInExplorer: () {
            if (!_session.state.leftSidebarVisible) {
              _session.toggleLeftSidebar(visible: true);
              _lastControllerSidebarOpen = true;
              controller.setSidebarOpen(true);
            }
            _session.setLeftSection(WorkspaceLeftSection.files);
          },
        );
      case WorkspaceViewKind.search:
        return WorkspaceSearchSidebar(controller: controller, l10n: l10n);
      case WorkspaceViewKind.bookmarks:
        return WorkspaceBookmarksSidebar(controller: controller, l10n: l10n);
      case WorkspaceViewKind.relationQuery:
        return RelationQueryOverlay(
          controller: controller,
          embedded: true,
          onClose: () => _session.activateTab(
            _session.state.activeLeaf.id,
            _session.state.activeLeaf.tabs.first.id,
          ),
        );
      case WorkspaceViewKind.canvas:
        final canvasPath = (tab.notePath ?? '').isNotEmpty
            ? tab.notePath!
            : 'Board.canvas';
        return CanvasBoardView(
          key: ValueKey('canvas-${tab.id}-$canvasPath'),
          controller: controller,
          canvasRelativePath: canvasPath,
        );
      case WorkspaceViewKind.base:
        final basePath = (tab.notePath ?? '').isNotEmpty
            ? tab.notePath!
            : 'Vault.base';
        return BasesWorkspaceView(
          key: ValueKey('base-${tab.id}-$basePath'),
          controller: controller,
          baseRelativePath: basePath,
        );
      case WorkspaceViewKind.quickNotes:
        return QuickNotesBoardView(
          key: ValueKey('quicknotes-${tab.id}'),
          controller: controller,
          onOpenNote: (path) => _openNoteInNewTab(path),
          showVoiceCapture: _isModuleVisible('media'),
          showCameraCapture: _isModuleVisible('camera'),
        );
      case WorkspaceViewKind.rss:
        final rssView = _modules.viewType('rss');
        if (rssView != null) {
          return rssView.builder(context, l10n, tab.viewKey);
        }
        return Center(
          child: Text(
            l10n.panelEmpty,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkMuted,
            ),
          ),
        );
      case WorkspaceViewKind.fileViewer:
        final path = tab.notePath ?? '';
        final reg = FileViewerRegistry.instance.viewerForPath(path);
        if (reg != null) {
          return reg.builder(context, controller, path, tab.viewKey);
        }
        if (path.isEmpty) {
          return Center(
            child: Text(
              l10n.panelEmpty,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkMuted,
              ),
            ),
          );
        }
        return UnknownFileCard(controller: controller, relativePath: path);
      case WorkspaceViewKind.sketch:
        final sketchView = _modules.viewType('sketch');
        if (sketchView != null) {
          return sketchView.builder(context, l10n, null);
        }
        return Center(
          child: Text(
            l10n.panelEmpty,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkMuted,
            ),
          ),
        );
      case WorkspaceViewKind.plugin:
        final pluginView = _modules.viewType('plugin:${tab.viewKey ?? ''}');
        if (pluginView != null) {
          return pluginView.builder(context, l10n, tab.viewKey);
        }
        return Center(
          child: Text(
            l10n.panelEmpty,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkMuted,
            ),
          ),
        );
    }
  }
}

class _WindowControlButton extends StatefulWidget {
  const _WindowControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.destructive = false,
    this.buttonKey,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool destructive;
  final Key? buttonKey;

  @override
  State<_WindowControlButton> createState() => _WindowControlButtonState();
}

class _WindowControlButtonState extends State<_WindowControlButton> {
  bool _hovered = false;
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final duration = AppTokens.duration(
      const Duration(milliseconds: 90),
      reducedMotion: reducedMotion,
    );
    final active = _hovered || _pressed;
    final background = widget.destructive
        ? (_pressed
              ? AppTokens.signalRec
              : _hovered
              ? AppTokens.signalRec.withValues(alpha: 0.9)
              : Colors.transparent)
        : _pressed
        ? AppTokens.activeBg
        : _hovered
        ? AppTokens.hoverBg
        : Colors.transparent;
    final destructiveOnFill =
        ThemeData.estimateBrightnessForColor(AppTokens.signalRec) ==
            Brightness.dark
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF111111);
    final iconColor = widget.destructive
        ? (active ? destructiveOnFill : AppTokens.inkSecondary)
        : (active ? AppTokens.inkPrimary : AppTokens.inkMuted);
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: Tooltip(
        message: widget.tooltip,
        waitDuration: const Duration(milliseconds: 320),
        exitDuration: const Duration(milliseconds: 80),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) {
            setState(() {
              _hovered = false;
              _pressed = false;
            });
          },
          child: GestureDetector(
            key: widget.buttonKey,
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            onTap: widget.onTap,
            child: AnimatedScale(
              scale: _pressed ? 0.92 : 1.0,
              duration: duration,
              curve: AppTokens.curveStandard,
              child: AnimatedContainer(
                duration: duration,
                curve: AppTokens.curveStandard,
                width: 44,
                height: AppTokens.topBarHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: background),
                child: Icon(
                  widget.icon,
                  size: AppTokens.iconXs,
                  color: iconColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
