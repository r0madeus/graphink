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

/// Main Graphink instrument workspace shell supporting phone, tablet, and
/// desktop form factors in the Monochrome + REC design language.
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
  bool _appliedInitialPhoneDrawerState = false;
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

  String _occlusionLabel(OcclusionMode mode, {bool compact = false}) =>
      switch (mode) {
        OcclusionMode.off => compact ? 'Recall' : 'Recall: Off',
        OcclusionMode.nodeLabels => compact ? 'Nodes' : 'Recall: Nodes',
        OcclusionMode.relationLabels => compact ? 'Edges' : 'Recall: Edges',
        OcclusionMode.both => compact ? 'All' : 'Recall: All',
      };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final size = MediaQuery.sizeOf(context);
        final tier = _tierForWidth(size.width);

        // On phones, start with the drawer closed so the concept graph fills
        // the screen immediately; tapping a node or the Note tab opens it.
        if (tier == _LayoutTier.phone && !_appliedInitialPhoneDrawerState) {
          _appliedInitialPhoneDrawerState = true;
          if (controller.isDrawerOpen) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && controller.isDrawerOpen) {
                controller.toggleDrawer();
              }
            });
          }
        }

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
              } else if (_mobileSearchOpen || controller.searchQuery.isNotEmpty) {
                _searchController.clear();
                controller.setSearchQuery('');
                _searchFocusNode.unfocus();
                if (_mobileSearchOpen) {
                  setState(() => _mobileSearchOpen = false);
                }
              } else if (tier != _LayoutTier.desktop &&
                  controller.isDrawerOpen) {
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
                child: Column(
                  children: [
                    if (tier == _LayoutTier.phone)
                      _buildPhoneTopBar(controller)
                    else
                      _buildDesktopTabletTopBar(
                        controller,
                        isTablet: tier == _LayoutTier.tablet,
                      ),
                    const Divider(),
                    if (controller.graph.relationTypes.isNotEmpty) ...[
                      _buildFilterBar(controller),
                      const Divider(),
                    ],
                    Expanded(
                      child: _buildBody(controller, tier: tier),
                    ),
                    const Divider(),
                    if (tier == _LayoutTier.phone)
                      _buildPhoneBottomBar(controller)
                    else
                      _buildStatusBar(controller),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPhoneTopBar(WorkspaceController controller) {
    if (_mobileSearchOpen) {
      return Container(
        height: 52,
        color: AppTokens.surface,
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                autofocus: true,
                onChanged: controller.setSearchQuery,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: const InputDecoration(
                  hintText: 'Search concepts or #tags…',
                  prefixIcon: Icon(
                    LucideIcons.search,
                    size: 15,
                    color: AppTokens.inkMuted,
                  ),
                  prefixIconConstraints: BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppTokens.space2),
            _MobileIconButton(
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

    return Container(
      height: 52,
      color: AppTokens.surface,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: AppTokens.signalRec,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: Text(
              'GRAPHINK',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.mono(
                size: AppTokens.textMeta,
                weight: FontWeight.w700,
                color: AppTokens.inkPrimary,
                letterSpacing: 1.2,
              ),
            ),
          ),
          _MobileIconButton(
            icon: LucideIcons.search,
            tooltip: 'Search concepts',
            isHighlighted: controller.searchQuery.isNotEmpty,
            onPressed: () {
              setState(() => _mobileSearchOpen = true);
            },
          ),
          const SizedBox(width: AppTokens.space1),
          _MobileIconButton(
            icon: LucideIcons.download,
            tooltip: _availableUpdate?.hasUpdate == true
                ? 'Update available (${_availableUpdate!.release!.tagName})'
                : 'Check for updates',
            isHighlighted: _availableUpdate?.hasUpdate == true,
            onPressed: _openUpdateDialog,
          ),
          const SizedBox(width: AppTokens.space1),
          _MobileIconButton(
            icon: LucideIcons.filePlus,
            tooltip: 'New concept note',
            onPressed: controller.isLoading ? null : _showNewNoteDialog,
          ),
          const SizedBox(width: AppTokens.space1),
          FilledButton(
            onPressed: controller.isLoading ? null : _pickVaultFolder,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space3,
                vertical: AppTokens.space2,
              ),
              minimumSize: const Size(44, 36),
            ),
            child: const Icon(LucideIcons.folderOpen, size: 15),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopTabletTopBar(
    WorkspaceController controller, {
    required bool isTablet,
  }) {
    final isRecallActive = controller.occlusionMode != OcclusionMode.off;

    return Container(
      height: 52,
      color: AppTokens.surface,
      padding: EdgeInsets.symmetric(
        horizontal: isTablet ? AppTokens.space3 : AppTokens.space4,
      ),
      child: Row(
        children: [
          // Brand mark
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: AppTokens.signalRec,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppTokens.space2),
          Text(
            'GRAPHINK',
            style: AppTheme.mono(
              size: AppTokens.textMeta,
              weight: FontWeight.w700,
              color: AppTokens.inkPrimary,
              letterSpacing: 1.2,
            ),
          ),
          SizedBox(width: isTablet ? AppTokens.space3 : AppTokens.space4),

          // Primary action: Open Vault folder (single primary button on screen)
          FilledButton.icon(
            onPressed: controller.isLoading ? null : _pickVaultFolder,
            icon: const Icon(LucideIcons.folderOpen, size: 14),
            label: Text(isTablet ? 'Vault' : 'Open Vault'),
          ),
          const SizedBox(width: AppTokens.space2),

          // New concept note button (outlined)
          Tooltip(
            message: 'New concept note (Ctrl+N)',
            child: isTablet
                ? OutlinedButton(
                    onPressed: controller.isLoading ? null : _showNewNoteDialog,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space2,
                        vertical: AppTokens.space2,
                      ),
                      minimumSize: const Size(36, 36),
                    ),
                    child: const Icon(LucideIcons.filePlus, size: 14),
                  )
                : OutlinedButton.icon(
                    onPressed: controller.isLoading ? null : _showNewNoteDialog,
                    icon: const Icon(LucideIcons.filePlus, size: 14),
                    label: const Text('New Note'),
                  ),
          ),
          if (!controller.snapshot.isSample) ...[
            const SizedBox(width: AppTokens.space2),
            Tooltip(
              message: 'Reload vault from disk',
              child: OutlinedButton(
                onPressed: controller.isLoading
                    ? null
                    : controller.reloadCurrentVault,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2,
                    vertical: AppTokens.space2,
                  ),
                  minimumSize: const Size(34, 34),
                ),
                child: const Icon(LucideIcons.refreshCw, size: 14),
              ),
            ),
          ],

          const SizedBox(width: AppTokens.space3),

          // Concept search field
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                onChanged: controller.setSearchQuery,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  hintText: isTablet
                      ? 'Search…'
                      : 'Search concepts or #tags… (Ctrl+K)',
                  prefixIcon: const Icon(
                    LucideIcons.search,
                    size: 14,
                    color: AppTokens.inkMuted,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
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
                            size: 14,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                ),
              ),
            ),
          ),

          const SizedBox(width: AppTokens.space3),

          // Network vs Context Lens segmented switch
          Container(
            decoration: BoxDecoration(
              color: AppTokens.canvas,
              borderRadius: BorderRadius.circular(AppTokens.radiusXs),
              border: Border.all(color: AppTokens.border, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ModeSegment(
                  label: isTablet ? 'Net' : 'Network',
                  icon: LucideIcons.network,
                  isActive: controller.viewMode == GraphViewMode.network,
                  onTap: () => controller.setViewMode(GraphViewMode.network),
                ),
                Container(width: 1, height: 28, color: AppTokens.border),
                _ModeSegment(
                  label: isTablet ? 'Lens' : 'Context Lens',
                  icon: LucideIcons.focus,
                  isActive: controller.viewMode == GraphViewMode.lens,
                  onTap: () => controller.setViewMode(GraphViewMode.lens),
                ),
              ],
            ),
          ),

          const SizedBox(width: AppTokens.space2),

          // Active Recall (Occlusion) toggle
          OutlinedButton.icon(
            onPressed: controller.cycleOcclusionMode,
            style: OutlinedButton.styleFrom(
              side: BorderSide(
                color: isRecallActive ? AppTokens.signalRec : AppTokens.border,
                width: 1,
              ),
              foregroundColor:
                  isRecallActive ? AppTokens.signalRec : AppTokens.inkPrimary,
            ),
            icon: Icon(
              isRecallActive ? LucideIcons.eyeOff : LucideIcons.eye,
              size: 14,
            ),
            label: Text(
              _occlusionLabel(controller.occlusionMode, compact: isTablet),
            ),
          ),

          if (isRecallActive && !isTablet) ...[
            const SizedBox(width: AppTokens.space1),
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
                child: const Icon(LucideIcons.sparkles, size: 14),
              ),
            ),
          ],

          const SizedBox(width: AppTokens.space2),

          // Direct canvas link mode toggle (L)
          Tooltip(
            message: controller.isLinkMode
                ? 'Exit link mode (L)'
                : 'Drag node → node to link (L)',
            child: OutlinedButton(
              onPressed: controller.toggleLinkMode,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: AppTokens.space2,
                ),
                minimumSize: const Size(34, 34),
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
              child: const Icon(LucideIcons.link2, size: 14),
            ),
          ),

          const SizedBox(width: AppTokens.space2),

          // Drawer toggle
          Tooltip(
            message: controller.isDrawerOpen
                ? 'Hide note drawer'
                : 'Show note drawer',
            child: OutlinedButton(
              onPressed: controller.toggleDrawer,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: AppTokens.space2,
                ),
                minimumSize: const Size(34, 34),
                backgroundColor: controller.isDrawerOpen
                    ? AppTokens.elevated
                    : AppTokens.surface,
              ),
              child: const Icon(LucideIcons.panelRight, size: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhoneBottomBar(WorkspaceController controller) {
    final isLens = controller.viewMode == GraphViewMode.lens;
    final isRecallActive = controller.occlusionMode != OcclusionMode.off;

    return Container(
      height: 56,
      color: AppTokens.surface,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      child: Row(
        children: [
          Expanded(
            child: _PhoneBottomAction(
              icon: isLens ? LucideIcons.focus : LucideIcons.network,
              label: isLens ? 'Lens' : 'Network',
              isActive: isLens,
              onTap: () => controller.setViewMode(
                isLens ? GraphViewMode.network : GraphViewMode.lens,
              ),
            ),
          ),
          Expanded(
            child: _PhoneBottomAction(
              icon: LucideIcons.link2,
              label: 'Link',
              isSignal: controller.isLinkMode,
              onTap: controller.toggleLinkMode,
            ),
          ),
          Expanded(
            child: _PhoneBottomAction(
              icon: isRecallActive ? LucideIcons.eyeOff : LucideIcons.eye,
              label: _occlusionLabel(controller.occlusionMode, compact: true),
              isSignal: isRecallActive,
              onTap: controller.cycleOcclusionMode,
            ),
          ),
          Expanded(
            child: _PhoneBottomAction(
              icon: LucideIcons.fileText,
              label: 'Note',
              isActive: controller.isDrawerOpen,
              onTap: controller.toggleDrawer,
            ),
          ),
          Expanded(
            child: _PhoneBottomAction(
              icon: LucideIcons.maximize2,
              label: 'Fit',
              onTap: controller.requestFitToView,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(WorkspaceController controller) {
    final activeTypes = controller.activeRelationTypes;
    final allActive = activeTypes.isEmpty && controller.showUntypedLinks;

    return Container(
      height: 36,
      color: AppTokens.canvas,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Center(
            child: Text(
              'RELATIONS',
              style: AppTheme.mono(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(width: AppTokens.space3),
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
            isSelected: controller.showUntypedLinks && activeTypes.isEmpty,
            onTap: controller.toggleUntypedLinks,
          ),
          if (controller.graph.tags.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space2,
                vertical: 8,
              ),
              child: Container(width: 1, color: AppTokens.border),
            ),
            Center(
              child: Text(
                'CONTEXT',
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            const SizedBox(width: AppTokens.space2),
            for (final tag in controller.graph.tags)
              _FilterChip(
                label: '#$tag',
                isSelected: controller.activeTag == tag,
                onTap: () => controller.toggleTagFilter(tag),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildBody(
    WorkspaceController controller, {
    required _LayoutTier tier,
  }) {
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

    if (tier == _LayoutTier.phone) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final factor = _isDrawerExpanded ? 0.90 : 0.64;
          final sheetHeight =
              (constraints.maxHeight * factor).clamp(240.0, constraints.maxHeight);
          return Stack(
            children: [
              Positioned.fill(child: GraphCanvas(controller: controller)),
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

    if (tier == _LayoutTier.tablet) {
      return Stack(
        children: [
          Positioned.fill(child: GraphCanvas(controller: controller)),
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
                  width: _isDrawerExpanded ? 480 : 340,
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

    return Row(
      children: [
        Expanded(child: GraphCanvas(controller: controller)),
        if (controller.isDrawerOpen)
          NoteDrawer(
            controller: controller,
            width: _isDrawerExpanded ? 560 : 368,
            isExpanded: _isDrawerExpanded,
            onToggleExpand: () => setState(
              () => _isDrawerExpanded = !_isDrawerExpanded,
            ),
          ),
      ],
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

  Widget _buildStatusBar(WorkspaceController controller) {
    final ghostCount =
        controller.graph.nodes.values.where((n) => n.isGhost).length;
    final visibleEdgeCount = controller.visibleEdges.length;

    return Container(
      height: 28,
      color: AppTokens.surface,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
      child: Row(
        children: [
          Flexible(
            child: Text(
              controller.snapshot.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.mono(
                size: AppTokens.textKicker,
                color: AppTokens.inkSecondary,
              ),
            ),
          ),
          const Spacer(),
          Text(
            '${controller.graph.nodeCount} NODES · $visibleEdgeCount/${controller.graph.edgeCount} EDGES${ghostCount > 0 ? ' · $ghostCount GHOST' : ''}',
            style: AppTheme.mono(
              size: AppTokens.textKicker,
              color: AppTokens.inkMuted,
            ),
          ),
          const SizedBox(width: AppTokens.space3),
          InkWell(
            onTap: _openUpdateDialog,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_availableUpdate?.hasUpdate == true) ...[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppTokens.signalRec,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Icon(
                  LucideIcons.download,
                  size: 11,
                  color: _availableUpdate?.hasUpdate == true
                      ? AppTokens.signalRec
                      : AppTokens.inkMuted,
                ),
                const SizedBox(width: 4),
                Text(
                  _availableUpdate?.hasUpdate == true
                      ? 'UPDATE ${_availableUpdate!.release!.tagName.toUpperCase()}'
                      : 'UPDATES',
                  style: AppTheme.mono(
                    size: AppTokens.textKicker,
                    color: _availableUpdate?.hasUpdate == true
                        ? AppTokens.signalRec
                        : AppTokens.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileIconButton extends StatelessWidget {
  const _MobileIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.isHighlighted = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(38, 36),
          side: BorderSide(
            color: isHighlighted ? AppTokens.signalRec : AppTokens.border,
            width: 1,
          ),
        ),
        child: Icon(
          icon,
          size: 15,
          color: isHighlighted ? AppTokens.signalRec : AppTokens.inkPrimary,
        ),
      ),
    );
  }
}

class _PhoneBottomAction extends StatelessWidget {
  const _PhoneBottomAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isActive = false,
    this.isSignal = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isActive;
  final bool isSignal;

  @override
  Widget build(BuildContext context) {
    final color = isSignal
        ? AppTokens.signalRec
        : (isActive ? AppTokens.inkPrimary : AppTokens.inkSecondary);

    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 48,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.mono(size: 10, color: color),
            ),
          ],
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
          horizontal: AppTokens.space3,
          vertical: 6,
        ),
        color: isActive ? AppTokens.elevated : Colors.transparent,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: isActive ? AppTokens.inkPrimary : AppTokens.inkMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                weight: isActive ? FontWeight.w600 : FontWeight.w400,
                color: isActive ? AppTokens.inkPrimary : AppTokens.inkSecondary,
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
    return Padding(
      padding: const EdgeInsets.only(right: AppTokens.space2),
      child: Center(
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space2,
              vertical: 3,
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
