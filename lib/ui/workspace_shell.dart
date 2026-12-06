import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'graph_canvas.dart';
import 'note_drawer.dart';

/// Main Graphink instrument workspace shell.
class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    required this.controller,
    super.key,
  });

  final WorkspaceController controller;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool get _isTypingInTextField {
    final primary = FocusManager.instance.primaryFocus;
    final context = primary?.context;
    if (context == null) return false;
    return context.widget is EditableText ||
        context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  Future<void> _pickVaultFolder() async {
    final selectedDir = await getDirectoryPath(
      confirmButtonText: 'Open Vault',
    );
    if (selectedDir != null && selectedDir.isNotEmpty) {
      await widget.controller.openVaultDirectory(selectedDir);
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final isNarrow = MediaQuery.sizeOf(context).width < 920;

        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
              _searchFocusNode.requestFocus();
            },
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () {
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
              } else if (controller.searchQuery.isNotEmpty) {
                _searchController.clear();
                controller.setSearchQuery('');
                _searchFocusNode.unfocus();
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
                    _buildTopBar(controller, isNarrow: isNarrow),
                    const Divider(),
                    if (controller.graph.relationTypes.isNotEmpty) ...[
                      _buildFilterBar(controller),
                      const Divider(),
                    ],
                    Expanded(
                      child: _buildBody(controller, isNarrow: isNarrow),
                    ),
                    const Divider(),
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

  Widget _buildTopBar(
    WorkspaceController controller, {
    required bool isNarrow,
  }) {
    final isRecallActive = controller.occlusionMode != OcclusionMode.off;

    return Container(
      height: 52,
      color: AppTokens.surface,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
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
          const SizedBox(width: AppTokens.space4),

          // Primary action: Open Vault folder (single primary button on screen)
          FilledButton.icon(
            onPressed: controller.isLoading ? null : _pickVaultFolder,
            icon: const Icon(LucideIcons.folderOpen, size: 14),
            label: Text(isNarrow ? 'Vault' : 'Open Vault'),
          ),
          const SizedBox(width: AppTokens.space2),

          // New concept note button (outlined)
          Tooltip(
            message: 'New concept note (Ctrl+N)',
            child: OutlinedButton.icon(
              onPressed: controller.isLoading ? null : _showNewNoteDialog,
              icon: const Icon(LucideIcons.filePlus, size: 14),
              label: Text(isNarrow ? 'New' : 'New Note'),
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
                  hintText: 'Search concepts or #tags… (Ctrl+K)',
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
                  label: isNarrow ? 'Net' : 'Network',
                  icon: LucideIcons.network,
                  isActive: controller.viewMode == GraphViewMode.network,
                  onTap: () => controller.setViewMode(GraphViewMode.network),
                ),
                Container(width: 1, height: 28, color: AppTokens.border),
                _ModeSegment(
                  label: isNarrow ? 'Lens' : 'Context Lens',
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
            label: Text(_occlusionLabel(controller.occlusionMode)),
          ),

          if (isRecallActive) ...[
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
        ],
      ),
    );
  }

  Widget _buildBody(
    WorkspaceController controller, {
    required bool isNarrow,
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

    if (isNarrow) {
      return Stack(
        children: [
          Positioned.fill(child: GraphCanvas(controller: controller)),
          if (controller.isDrawerOpen)
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              child: NoteDrawer(controller: controller),
            ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: GraphCanvas(controller: controller)),
        if (controller.isDrawerOpen) NoteDrawer(controller: controller),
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
        ],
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
