import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../update/app_updater.dart';
import '../vault/mobile_vault_storage.dart';
import 'graph_canvas.dart';
import 'note_drawer.dart';
import 'update_dialog.dart';

/// Responsive form-factor tier for Graphink's workspace shell.
enum _LayoutTier {
  phone,
  tablet,
  desktop,
}

enum _VaultMenuAction {
  openVault,
  reloadVault,
  loadDemo,
  checkUpdates,
}

/// Calm, full-bleed Obsidian-inspired workspace shell in Monochrome + REC.
///
/// The concept graph fills 100% of the viewport, framed only by minimal
/// floating controls:
/// - Top-left: Vault menu + inline concept search
/// - Top-right: New Note, Display & Filters popover (closed by default), Note Drawer
/// - Bottom-left: Minimal camera zoom/fit controls (inside [GraphCanvas])
/// - Bottom-right: Quiet node/edge counter (+ REC update dot when available)
class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    required this.controller,
    this.updater,
    this.autoCheckUpdates = false,
    super.key,
  });

  final WorkspaceController controller;
  final AppUpdater? updater;
  final bool autoCheckUpdates;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  late final AppUpdater _updater;
  late final bool _ownsUpdater;
  UpdateCheckResult? _availableUpdate;

  bool _mobileSearchOpen = false;
  bool _isFiltersOpen = false;
  bool _isDrawerExpanded = false;

  @override
  void initState() {
    super.initState();
    _ownsUpdater = widget.updater == null;
    _updater = widget.updater ?? AppUpdater();
    if (widget.autoCheckUpdates) {
      _silentUpdateCheck();
    }
  }

  Future<void> _silentUpdateCheck() async {
    try {
      final result = await _updater.checkForUpdates();
      if (mounted && result.hasUpdate) {
        setState(() => _availableUpdate = result);
      }
    } catch (_) {
      // Background update checks fail silently when offline.
    }
  }

  Future<void> _openUpdateDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => UpdateDialog(
        updater: _updater,
        initialCheck: _availableUpdate,
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    if (_ownsUpdater) {
      _updater.dispose();
    }
    super.dispose();
  }

  _LayoutTier _tierForWidth(double width) {
    if (width < 600) return _LayoutTier.phone;
    if (width < 960) return _LayoutTier.tablet;
    return _LayoutTier.desktop;
  }

  bool get _isTypingInTextField {
    final primary = FocusManager.instance.primaryFocus;
    final context = primary?.context;
    if (context == null) return false;
    return context.widget is EditableText ||
        context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  Future<void> _pickVaultFolder() async {
    await MobileVaultStorage.ensureStorageAccess();
    final selectedDir = await getDirectoryPath(
      confirmButtonText: 'Open Vault',
    );
    if (selectedDir != null && selectedDir.isNotEmpty) {
      final resolved = await MobileVaultStorage.resolveVaultPath(selectedDir);
      await widget.controller.openVaultDirectory(resolved);
    }
  }

  Future<void> _showNewNoteDialog() async {
    final created = await showDialog<String>(
      context: context,
      builder: (_) => const _NewNoteDialog(),
    );

    if (created != null && created.trim().isNotEmpty) {
      await widget.controller.createNote(title: created);
    }
  }

  String _occlusionLabel(OcclusionMode mode) => switch (mode) {
        OcclusionMode.off => 'Recall: Off',
        OcclusionMode.nodeLabels => 'Recall: Nodes',
        OcclusionMode.relationLabels => 'Recall: Edges',
        OcclusionMode.both => 'Recall: All',
      };

  bool _hasActiveFilterOrMode(WorkspaceController controller) {
    return controller.viewMode == GraphViewMode.lens ||
        controller.occlusionMode != OcclusionMode.off ||
        controller.isLinkMode ||
        controller.activeRelationTypes.isNotEmpty ||
        !controller.showUntypedLinks ||
        controller.activeTag != null;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final size = MediaQuery.sizeOf(context);
        final tier = _tierForWidth(size.width);

        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
              if (tier == _LayoutTier.phone && !_mobileSearchOpen) {
                setState(() => _mobileSearchOpen = true);
              }
              _searchFocusNode.requestFocus();
            },
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () {
              if (tier == _LayoutTier.phone && !_mobileSearchOpen) {
                setState(() => _mobileSearchOpen = true);
              }
              _searchFocusNode.requestFocus();
            },
            const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
              _showNewNoteDialog();
            },
            const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () {
              _showNewNoteDialog();
            },
            const SingleActivator(LogicalKeyboardKey.keyF): () {
              if (!_isTypingInTextField) controller.requestFitToView();
            },
            const SingleActivator(LogicalKeyboardKey.keyR): () {
              if (!_isTypingInTextField) controller.cycleOcclusionMode();
            },
            const SingleActivator(LogicalKeyboardKey.keyL): () {
              if (!_isTypingInTextField) controller.toggleLinkMode();
            },
            const SingleActivator(LogicalKeyboardKey.space): () {
              if (!_isTypingInTextField) {
                controller.setViewMode(
                  controller.viewMode == GraphViewMode.network
                      ? GraphViewMode.lens
                      : GraphViewMode.network,
                );
              }
            },
            const SingleActivator(LogicalKeyboardKey.escape): () {
              if (controller.isEditing) {
                controller.setEditing(false);
              } else if (_isFiltersOpen) {
                setState(() => _isFiltersOpen = false);
              } else if (_mobileSearchOpen ||
                  controller.searchQuery.isNotEmpty) {
                _searchController.clear();
                controller.setSearchQuery('');
                _searchFocusNode.unfocus();
                if (_mobileSearchOpen) {
                  setState(() => _mobileSearchOpen = false);
                }
              } else if (controller.isDrawerOpen) {
                controller.toggleDrawer();
              } else if (controller.selectedNodeId != null) {
                controller.selectNode(null, openDrawer: false);
              }
            },
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: AppTokens.canvas,
              body: SafeArea(
                child: _buildRootLayout(controller, tier: tier),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRootLayout(
    WorkspaceController controller, {
    required _LayoutTier tier,
  }) {
    final canvasStage = _buildCanvasStage(controller, tier: tier);

    if (tier == _LayoutTier.desktop) {
      return Row(
        children: [
          Expanded(child: canvasStage),
          if (controller.isDrawerOpen)
            NoteDrawer(
              controller: controller,
              width: _isDrawerExpanded ? 540 : 380,
              isExpanded: _isDrawerExpanded,
              onToggleExpand: () => setState(
                () => _isDrawerExpanded = !_isDrawerExpanded,
              ),
            ),
        ],
      );
    }

    if (tier == _LayoutTier.tablet) {
      return Stack(
        children: [
          Positioned.fill(child: canvasStage),
          if (controller.isDrawerOpen) ...[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: controller.toggleDrawer,
                child: ColoredBox(
                  color: AppTokens.canvas.withValues(alpha: 0.45),
                ),
              ),
            ),
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              child: GestureDetector(
                onHorizontalDragEnd: (details) {
                  if ((details.primaryVelocity ?? 0) > 260) {
                    controller.toggleDrawer();
                  }
                },
                child: NoteDrawer(
                  controller: controller,
                  width: _isDrawerExpanded ? 480 : 350,
                  isExpanded: _isDrawerExpanded,
                  onToggleExpand: () => setState(
                    () => _isDrawerExpanded = !_isDrawerExpanded,
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }

    // Phone layout: full-bleed canvas with swipeable bottom-sheet drawer.
    return LayoutBuilder(
      builder: (context, constraints) {
        final factor = _isDrawerExpanded ? 0.90 : 0.64;
        final sheetHeight = (constraints.maxHeight * factor)
            .clamp(240.0, constraints.maxHeight);
        return Stack(
          children: [
            Positioned.fill(child: canvasStage),
            if (controller.isDrawerOpen) ...[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: controller.toggleDrawer,
                  child: ColoredBox(
                    color: AppTokens.canvas.withValues(alpha: 0.55),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: sheetHeight,
                child: GestureDetector(
                  onVerticalDragEnd: (details) {
                    final vy = details.primaryVelocity ?? 0;
                    if (vy > 280) {
                      if (_isDrawerExpanded) {
                        setState(() => _isDrawerExpanded = false);
                      } else {
                        controller.toggleDrawer();
                      }
                    } else if (vy < -280 && !_isDrawerExpanded) {
                      setState(() => _isDrawerExpanded = true);
                    }
                  },
                  child: NoteDrawer(
                    controller: controller,
                    isBottomSheet: true,
                    isExpanded: _isDrawerExpanded,
                    onToggleExpand: () => setState(
                      () => _isDrawerExpanded = !_isDrawerExpanded,
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildCanvasStage(
    WorkspaceController controller, {
    required _LayoutTier tier,
  }) {
    final isPhone = tier == _LayoutTier.phone;

    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          children: [
            // 1. Full-bleed graph canvas (or loading/error/empty state).
            Positioned.fill(
              child: _buildCanvasContent(controller),
            ),

            // 2. Floating top controls (minimal Obsidian-style pills).
            if (isPhone && _mobileSearchOpen)
              Positioned(
                left: AppTokens.space3,
                right: AppTokens.space3,
                top: AppTokens.space3,
                child: _buildPhoneSearchPill(controller),
              )
            else ...[
              Positioned(
                left: isPhone ? AppTokens.space3 : AppTokens.space4,
                top: isPhone ? AppTokens.space3 : AppTokens.space4,
                child: _buildTopLeftPill(controller, tier: tier),
              ),
              Positioned(
                right: isPhone ? AppTokens.space3 : AppTokens.space4,
                top: isPhone ? AppTokens.space3 : AppTokens.space4,
                child: _buildTopRightPill(controller),
              ),
            ],

            // 3. Active mode pills (only visible in Context Lens or Link Mode).
            if ((controller.viewMode == GraphViewMode.lens &&
                    controller.selectedNode != null) ||
                controller.isLinkMode)
              Positioned(
                left: isPhone ? AppTokens.space3 : AppTokens.space4,
                right: isPhone ? AppTokens.space3 : AppTokens.space4,
                top: isPhone ? 58 : 62,
                child: _buildActiveModeBadges(controller),
              ),

            // 4. Floating Display & Filters popover (closed by default).
            if (_isFiltersOpen)
              Positioned(
                right: isPhone ? AppTokens.space3 : AppTokens.space4,
                top: isPhone ? 58 : 62,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isPhone
                        ? (constraints.maxWidth - AppTokens.space6)
                            .clamp(220.0, 310.0)
                        : 292,
                    maxHeight: (constraints.maxHeight - 104).clamp(160.0, 520.0),
                  ),
                  child: _buildFiltersPopover(controller),
                ),
              ),

            // 5. Quiet bottom-right graph stats + update indicator (desktop/tablet).
            if (!isPhone && controller.graph.nodeCount > 0)
              Positioned(
                right: AppTokens.space4,
                bottom: AppTokens.space4,
                child: _buildBottomRightPill(controller),
              ),
          ],
        );
      },
    );
  }

  Widget _buildCanvasContent(WorkspaceController controller) {
    if (controller.isLoading) {
      return _buildStateBox(
        icon: LucideIcons.loaderCircle,
        title: 'Indexing vault…',
        detail: 'Parsing Markdown notes and resolving typed relations.',
      );
    }

    if (controller.errorMessage != null) {
      return _buildStateBox(
        icon: LucideIcons.triangleAlert,
        title: 'Vault error',
        detail: controller.errorMessage!,
        isError: true,
        actionLabel: 'Load Demo Vault',
        onAction: controller.loadSampleVault,
      );
    }

    if (controller.graph.nodeCount == 0) {
      return _buildStateBox(
        icon: LucideIcons.fileQuestion,
        title: 'No Markdown notes found',
        detail:
            'This directory does not contain any .md files. Open another Obsidian vault or inspect the demo vault.',
        actionLabel: 'Load Demo Vault',
        onAction: controller.loadSampleVault,
      );
    }

    return GraphCanvas(controller: controller);
  }

  Widget _buildTopLeftPill(
    WorkspaceController controller, {
    required _LayoutTier tier,
  }) {
    final isPhone = tier == _LayoutTier.phone;
    final hasUpdate = _availableUpdate?.hasUpdate == true;

    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: AppTokens.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PopupMenuButton<_VaultMenuAction>(
            tooltip: 'Vault & app menu',
            offset: const Offset(0, 42),
            color: AppTokens.overlay,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              side: const BorderSide(color: AppTokens.borderStrong, width: 1),
            ),
            onSelected: (action) {
              switch (action) {
                case _VaultMenuAction.openVault:
                  _pickVaultFolder();
                case _VaultMenuAction.reloadVault:
                  controller.reloadCurrentVault();
                case _VaultMenuAction.loadDemo:
                  controller.loadSampleVault();
                case _VaultMenuAction.checkUpdates:
                  _openUpdateDialog();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<_VaultMenuAction>(
                enabled: false,
                height: 30,
                child: Text(
                  controller.snapshot.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.mono(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ),
              const PopupMenuDivider(height: 1),
              PopupMenuItem<_VaultMenuAction>(
                value: _VaultMenuAction.openVault,
                height: 36,
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.folderOpen,
                      size: 14,
                      color: AppTokens.inkPrimary,
                    ),
                    const SizedBox(width: AppTokens.space2),
                    Text(
                      'Open Vault…',
                      style: AppTheme.ui(size: AppTokens.textMeta),
                    ),
                  ],
                ),
              ),
              if (!controller.snapshot.isSample) ...[
                PopupMenuItem<_VaultMenuAction>(
                  value: _VaultMenuAction.reloadVault,
                  height: 36,
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.refreshCw,
                        size: 14,
                        color: AppTokens.inkSecondary,
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Text(
                        'Reload Vault',
                        style: AppTheme.ui(size: AppTokens.textMeta),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem<_VaultMenuAction>(
                  value: _VaultMenuAction.loadDemo,
                  height: 36,
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.bookOpen,
                        size: 14,
                        color: AppTokens.inkSecondary,
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Text(
                        'Load Demo Vault',
                        style: AppTheme.ui(size: AppTokens.textMeta),
                      ),
                    ],
                  ),
                ),
              ],
              const PopupMenuDivider(height: 1),
              PopupMenuItem<_VaultMenuAction>(
                value: _VaultMenuAction.checkUpdates,
                height: 36,
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.download,
                      size: 14,
                      color: hasUpdate
                          ? AppTokens.signalRec
                          : AppTokens.inkSecondary,
                    ),
                    const SizedBox(width: AppTokens.space2),
                    Text(
                      hasUpdate
                          ? 'Update (${_availableUpdate!.release!.tagName})'
                          : 'Check for Updates',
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
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: AppTokens.signalRec,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Text(
                    'GRAPHINK',
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w700,
                      color: AppTokens.inkPrimary,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    LucideIcons.chevronDown,
                    size: 12,
                    color: AppTokens.inkMuted,
                  ),
                ],
              ),
            ),
          ),
          Container(width: 1, height: 22, color: AppTokens.border),
          if (isPhone)
            _FloatingIconAction(
              icon: LucideIcons.search,
              tooltip: 'Search concepts',
              isHighlighted: controller.searchQuery.isNotEmpty,
              onPressed: () {
                setState(() => _mobileSearchOpen = true);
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
                  hintText: 'Search… (Ctrl+K)',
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
                  prefixIcon: const Icon(
                    LucideIcons.search,
                    size: 13,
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
                          child: const Icon(
                            LucideIcons.x,
                            size: 13,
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

  Widget _buildPhoneSearchPill(WorkspaceController controller) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: AppTokens.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.borderStrong, width: 1),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      child: Row(
        children: [
          const Icon(LucideIcons.search, size: 14, color: AppTokens.inkMuted),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              autofocus: true,
              onChanged: controller.setSearchQuery,
              style: AppTheme.ui(size: AppTokens.textMeta),
              decoration: const InputDecoration(
                hintText: 'Search concepts or #tags…',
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
            tooltip: 'Close search',
            onPressed: () {
              _searchController.clear();
              controller.setSearchQuery('');
              setState(() => _mobileSearchOpen = false);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTopRightPill(WorkspaceController controller) {
    final hasActiveFilters = _hasActiveFilterOrMode(controller);

    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: AppTokens.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _FloatingIconAction(
            icon: LucideIcons.filePlus,
            tooltip: 'New concept note (Ctrl+N)',
            onPressed: controller.isLoading ? null : _showNewNoteDialog,
          ),
          Container(width: 1, height: 22, color: AppTokens.border),
          _FloatingIconAction(
            icon: LucideIcons.slidersHorizontal,
            tooltip: 'Display & filters',
            isActive: _isFiltersOpen,
            showSignalDot: hasActiveFilters,
            onPressed: () => setState(() => _isFiltersOpen = !_isFiltersOpen),
          ),
          Container(width: 1, height: 22, color: AppTokens.border),
          _FloatingIconAction(
            icon: LucideIcons.panelRight,
            tooltip: controller.isDrawerOpen
                ? 'Hide note drawer'
                : 'Show note drawer',
            isActive: controller.isDrawerOpen,
            onPressed: controller.toggleDrawer,
          ),
        ],
      ),
    );
  }

  Widget _buildActiveModeBadges(WorkspaceController controller) {
    return Wrap(
      spacing: AppTokens.space2,
      runSpacing: AppTokens.space2,
      children: [
        if (controller.viewMode == GraphViewMode.lens &&
            controller.selectedNode != null)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: 5,
            ),
            decoration: BoxDecoration(
              color: AppTokens.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(color: AppTokens.borderStrong, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: AppTokens.signalRec,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                Flexible(
                  child: Text(
                    'CONTEXT LENS · ${controller.selectedNode!.label.toUpperCase()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkPrimary,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                InkWell(
                  onTap: controller.toggleLensDepth,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: controller.lensDepth == 2
                          ? AppTokens.accentPrimary
                          : AppTokens.canvas,
                      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                      border: Border.all(
                        color: controller.lensDepth == 2
                            ? AppTokens.accentPrimary
                            : AppTokens.borderStrong,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '${controller.lensDepth}-HOP',
                      style: AppTheme.mono(
                        size: 10,
                        color: controller.lensDepth == 2
                            ? AppTokens.accentOnPrimary
                            : AppTokens.inkSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                InkWell(
                  onTap: () => controller.setViewMode(GraphViewMode.network),
                  child: const Icon(
                    LucideIcons.x,
                    size: 12,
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
              vertical: 5,
            ),
            decoration: BoxDecoration(
              color: AppTokens.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(color: AppTokens.signalRec, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'LINK MODE · DRAG NODE → NODE',
                  style: AppTheme.mono(
                    size: AppTokens.textKicker,
                    color: AppTokens.signalRec,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                InkWell(
                  onTap: controller.toggleLinkMode,
                  child: const Icon(
                    LucideIcons.x,
                    size: 12,
                    color: AppTokens.signalRec,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildFiltersPopover(WorkspaceController controller) {
    final isRecallActive = controller.occlusionMode != OcclusionMode.off;
    final activeTypes = controller.activeRelationTypes;
    final allActive = activeTypes.isEmpty && controller.showUntypedLinks;

    return Container(
      decoration: BoxDecoration(
        color: AppTokens.overlay.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.borderStrong, width: 1),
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
                  'DISPLAY & FILTERS',
                  style: AppTheme.mono(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                    letterSpacing: 0.9,
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: () => setState(() => _isFiltersOpen = false),
                  child: const Icon(
                    LucideIcons.x,
                    size: 14,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.space3),

            // View mode segment
            Container(
              decoration: BoxDecoration(
                color: AppTokens.canvas,
                borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                border: Border.all(color: AppTokens.border, width: 1),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModeSegment(
                      label: 'Network',
                      icon: LucideIcons.network,
                      isActive: controller.viewMode == GraphViewMode.network,
                      onTap: () =>
                          controller.setViewMode(GraphViewMode.network),
                    ),
                  ),
                  Container(width: 1, height: 28, color: AppTokens.border),
                  Expanded(
                    child: _ModeSegment(
                      label: 'Context Lens',
                      icon: LucideIcons.focus,
                      isActive: controller.viewMode == GraphViewMode.lens,
                      onTap: () => controller.setViewMode(GraphViewMode.lens),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppTokens.space3),

            // Recall & Link tools
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: controller.cycleOcclusionMode,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space2,
                        vertical: AppTokens.space2,
                      ),
                      side: BorderSide(
                        color: isRecallActive
                            ? AppTokens.signalRec
                            : AppTokens.border,
                        width: 1,
                      ),
                      foregroundColor: isRecallActive
                          ? AppTokens.signalRec
                          : AppTokens.inkPrimary,
                    ),
                    icon: Icon(
                      isRecallActive ? LucideIcons.eyeOff : LucideIcons.eye,
                      size: 13,
                    ),
                    label: Text(
                      _occlusionLabel(controller.occlusionMode),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (isRecallActive) ...[
                  const SizedBox(width: AppTokens.space2),
                  Tooltip(
                    message: 'Reveal all hidden labels',
                    child: OutlinedButton(
                      onPressed: controller.revealAll,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space2,
                          vertical: AppTokens.space2,
                        ),
                        minimumSize: const Size(34, 34),
                      ),
                      child: const Icon(LucideIcons.sparkles, size: 13),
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
                  horizontal: AppTokens.space2,
                  vertical: AppTokens.space2,
                ),
                side: BorderSide(
                  color: controller.isLinkMode
                      ? AppTokens.signalRec
                      : AppTokens.border,
                  width: 1,
                ),
                foregroundColor: controller.isLinkMode
                    ? AppTokens.signalRec
                    : AppTokens.inkPrimary,
              ),
              icon: const Icon(LucideIcons.link2, size: 13),
              label: Text(
                controller.isLinkMode
                    ? 'Exit Link Mode (L)'
                    : 'Drag Node → Node Link (L)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),

            // Relations filter chips
            if (controller.graph.relationTypes.isNotEmpty) ...[
              const SizedBox(height: AppTokens.space4),
              Text(
                'RELATIONS',
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                children: [
                  _FilterChip(
                    label: 'all',
                    isSelected: allActive,
                    onTap: controller.clearRelationFilters,
                  ),
                  for (final type in controller.graph.relationTypes)
                    _FilterChip(
                      label: type,
                      isSelected: activeTypes.contains(type),
                      onTap: () => controller.toggleRelationType(type),
                    ),
                  _FilterChip(
                    label: 'untyped',
                    isSelected:
                        controller.showUntypedLinks && activeTypes.isEmpty,
                    onTap: controller.toggleUntypedLinks,
                  ),
                ],
              ),
            ],

            // Context #tag slice chips
            if (controller.graph.tags.isNotEmpty) ...[
              const SizedBox(height: AppTokens.space4),
              Text(
                'CONTEXT',
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                  letterSpacing: 0.8,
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
          ],
        ),
      ),
    );
  }

  Widget _buildBottomRightPill(WorkspaceController controller) {
    final visibleEdgeCount = controller.visibleEdges.length;
    final hasUpdate = _availableUpdate?.hasUpdate == true;

    return InkWell(
      onTap: _openUpdateDialog,
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: AppTokens.surface.withValues(alpha: 0.90),
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: Border.all(
            color: hasUpdate ? AppTokens.signalRec : AppTokens.border,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${controller.graph.nodeCount} nodes · $visibleEdgeCount edges',
              style: AppTheme.mono(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
            if (hasUpdate) ...[
              const SizedBox(width: AppTokens.space2),
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: AppTokens.signalRec,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                _availableUpdate!.release!.tagName,
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.signalRec,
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.space4),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.all(AppTokens.space6),
          decoration: BoxDecoration(
            color: AppTokens.surface,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            border: Border.all(
              color: isError ? AppTokens.signalRec : AppTokens.border,
              width: 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 20,
                color: isError ? AppTokens.signalRec : AppTokens.inkSecondary,
              ),
              const SizedBox(height: AppTokens.space3),
              Text(title, style: AppTheme.heading(size: AppTokens.textSection)),
              const SizedBox(height: AppTokens.space2),
              Text(
                detail,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: AppTokens.inkSecondary,
                  height: 1.45,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppTokens.space4),
                OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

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

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        child: Container(
          width: 36,
          height: 36,
          color: isActive ? AppTokens.elevated : Colors.transparent,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 15, color: iconColor),
              if (showSignalDot)
                Positioned(
                  right: 7,
                  top: 7,
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(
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
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space2,
          vertical: 6,
        ),
        color: isActive ? AppTokens.elevated : Colors.transparent,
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
                  color:
                      isActive ? AppTokens.inkPrimary : AppTokens.inkSecondary,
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
      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space2,
          vertical: 4,
        ),
        decoration: BoxDecoration(
          color: isSelected ? AppTokens.accentPrimary : AppTokens.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusXs),
          border: Border.all(
            color: isSelected ? AppTokens.accentPrimary : AppTokens.border,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: AppTheme.mono(
            size: AppTokens.textKicker,
            color: isSelected
                ? AppTokens.accentOnPrimary
                : AppTokens.inkSecondary,
          ),
        ),
      ),
    );
  }
}

class _NewNoteDialog extends StatefulWidget {
  const _NewNoteDialog();

  @override
  State<_NewNoteDialog> createState() => _NewNoteDialogState();
}

class _NewNoteDialogState extends State<_NewNoteDialog> {
  final TextEditingController _titleController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        side: const BorderSide(color: AppTokens.borderStrong, width: 1),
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
                'NEW CONCEPT NOTE',
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              TextField(
                controller: _titleController,
                autofocus: true,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: const InputDecoration(
                  hintText: 'Concept title (e.g. Separation of Powers)',
                ),
                onSubmitted: (value) => Navigator.of(context).pop(value),
              ),
              const SizedBox(height: AppTokens.space4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  FilledButton(
                    onPressed: () =>
                        Navigator.of(context).pop(_titleController.text),
                    child: const Text('Create'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
