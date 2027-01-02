part of 'workspace_shell.dart';

extension _WorkspaceShellShortcuts on _WorkspaceShellState {
  _LayoutTier _tierForWidth(double width, [double height = double.infinity]) {
    // Landscape phones (short height) stay in the full-screen phone layout
    // instead of becoming a cramped tablet/desktop drawer layout.
    if (height < 500 && width < 1000) return _LayoutTier.phone;
    if (width < 600) return _LayoutTier.phone;
    if (width < 960) return _LayoutTier.tablet;
    return _LayoutTier.desktop;
  }

  bool get _isTypingInTextField {
    final primary = FocusManager.instance.primaryFocus;
    final primaryContext = primary?.context;
    if (primaryContext == null) return false;
    return primaryContext.widget is EditableText ||
        primaryContext.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  _LayoutTier _currentLayoutTier() {
    final size = MediaQuery.sizeOf(context);
    return _tierForWidth(size.width, size.height);
  }

  bool _isGraphCurrentlyActive(
    WorkspaceController controller,
    _LayoutTier tier,
  ) {
    final activeTabKind = _session.state.activeLeaf.activeTab?.kind;
    return tier != _LayoutTier.desktop
        ? !controller.isDrawerOpen
        : activeTabKind == WorkspaceViewKind.graph;
  }

  bool _canFireGraphSingleKey(WorkspaceController controller) {
    final tier = _currentLayoutTier();
    return _isGraphCurrentlyActive(controller, tier) &&
        controller.overlay == WorkspaceOverlay.none &&
        !_isTypingInTextField;
  }

  Map<ShortcutActivator, VoidCallback> _buildShortcuts(
    WorkspaceController controller,
  ) {
    void handleSearchOrQuickSwitcher() {
      final tier = _currentLayoutTier();
      if (_isGraphCurrentlyActive(controller, tier)) {
        if (tier == _LayoutTier.phone && !_mobileSearchOpen) {
          _updateState(() => _mobileSearchOpen = true);
        }
        _searchFocusNode.requestFocus();
      } else {
        controller.openOverlay(WorkspaceOverlay.quickSwitcher);
      }
    }

    void handleToggleEditMode() {
      final activeTabKind = _session.state.activeLeaf.activeTab?.kind;
      if (controller.overlay == WorkspaceOverlay.none &&
          (activeTabKind == WorkspaceViewKind.note ||
              controller.isDrawerOpen)) {
        controller.toggleEditing();
      }
    }

    void handleCloseActiveTab() {
      final leaf = _session.state.activeLeaf;
      final tab = leaf.activeTab;
      if (tab != null && !tab.pinned) {
        unawaited(_closeWorkspaceTab(leaf, tab));
      }
    }

    return <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyK, control: true):
          handleSearchOrQuickSwitcher,
      const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
          handleSearchOrQuickSwitcher,
      const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
        _showNewNoteDialog();
      },
      const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () {
        _showNewNoteDialog();
      },
      const SingleActivator(LogicalKeyboardKey.keyG, control: true): () {
        _session.openOrFocusView(WorkspaceViewKind.graph);
      },
      const SingleActivator(LogicalKeyboardKey.keyG, meta: true): () {
        _session.openOrFocusView(WorkspaceViewKind.graph);
      },
      const SingleActivator(LogicalKeyboardKey.keyF): () {
        if (_canFireGraphSingleKey(controller)) controller.requestFitToView();
      },
      const SingleActivator(LogicalKeyboardKey.keyR): () {
        if (_canFireGraphSingleKey(controller)) controller.cycleOcclusionMode();
      },
      const SingleActivator(LogicalKeyboardKey.keyL): () {
        if (_canFireGraphSingleKey(controller)) controller.toggleLinkMode();
      },
      const SingleActivator(LogicalKeyboardKey.space): () {
        if (_canFireGraphSingleKey(controller)) {
          controller.setViewMode(
            controller.viewMode == GraphViewMode.network
                ? GraphViewMode.lens
                : GraphViewMode.network,
          );
        }
      },
      const SingleActivator(LogicalKeyboardKey.escape): () {
        final tier = _currentLayoutTier();
        final isGraphActive = _isGraphCurrentlyActive(controller, tier);
        if (controller.overlay != WorkspaceOverlay.none) {
          controller.closeOverlay();
        } else if (_popoutNotePath != null) {
          _updateState(() => _popoutNotePath = null);
        } else if (_isFiltersOpen) {
          _updateState(() => _isFiltersOpen = false);
        } else if (_mobileSearchOpen || controller.searchQuery.isNotEmpty) {
          _searchController.clear();
          controller.setSearchQuery('');
          _searchFocusNode.unfocus();
          if (_mobileSearchOpen) {
            _updateState(() => _mobileSearchOpen = false);
          }
        } else if (controller.isEditing) {
          controller.setEditing(false);
        } else if (tier != _LayoutTier.desktop && controller.isDrawerOpen) {
          controller.toggleDrawer();
        } else if (isGraphActive && controller.selectedNodeId != null) {
          controller.selectNode(null, openDrawer: false);
        }
      },
      const SingleActivator(LogicalKeyboardKey.keyT, control: true): () {
        _openNoteTab();
      },
      const SingleActivator(LogicalKeyboardKey.keyT, meta: true): () {
        _openNoteTab();
      },
      const SingleActivator(LogicalKeyboardKey.keyE, control: true):
          handleToggleEditMode,
      const SingleActivator(LogicalKeyboardKey.keyE, meta: true):
          handleToggleEditMode,
      const SingleActivator(LogicalKeyboardKey.keyW, control: true):
          handleCloseActiveTab,
      const SingleActivator(LogicalKeyboardKey.keyW, meta: true):
          handleCloseActiveTab,
      const SingleActivator(LogicalKeyboardKey.tab, control: true): () {
        _cycleActivePaneTab(1);
      },
      const SingleActivator(
        LogicalKeyboardKey.tab,
        control: true,
        shift: true,
      ): () {
        _cycleActivePaneTab(-1);
      },
      ..._modules.keybindings.buildBindings(_modules.commands),
    };
  }

  void _handleBack(WorkspaceController controller) {
    if (controller.overlay != WorkspaceOverlay.none) {
      controller.closeOverlay();
    } else if (_session.state.rightSidebarVisible) {
      _session.toggleRightSidebar(visible: false);
    } else if (_session.state.leftSidebarVisible || controller.isSidebarOpen) {
      _session.toggleLeftSidebar(visible: false);
      _lastControllerSidebarOpen = false;
      controller.setSidebarOpen(false);
    } else if (_isFiltersOpen) {
      _updateState(() => _isFiltersOpen = false);
    } else if (_mobileSearchOpen) {
      _updateState(() => _mobileSearchOpen = false);
    } else if (controller.isDrawerOpen && _historyIndex > 0) {
      _historyMove(-1);
    } else if (controller.isEditing) {
      controller.setEditing(false);
    } else if (controller.isDrawerOpen) {
      controller.toggleDrawer();
    } else if (controller.selectedNodeId != null) {
      controller.selectNode(null, openDrawer: false);
    } else {
      SystemNavigator.pop();
    }
  }
}
