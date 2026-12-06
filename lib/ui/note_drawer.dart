import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../graph/graph_models.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Right-hand (desktop/tablet) or bottom-sheet (phone) reading and
/// quick-edit drawer for the selected concept node.
class NoteDrawer extends StatefulWidget {
  const NoteDrawer({
    required this.controller,
    this.width = 368,
    this.isBottomSheet = false,
    super.key,
  });

  final WorkspaceController controller;
  final double? width;
  final bool isBottomSheet;

  @override
  State<NoteDrawer> createState() => _NoteDrawerState();
}

class _NoteDrawerState extends State<NoteDrawer> {
  final TextEditingController _editorController = TextEditingController();
  final TextEditingController _relationTypeController =
      TextEditingController(text: 'basis');
  final TextEditingController _relationTargetController =
      TextEditingController();
  String? _loadedNoteId;
  bool _isSaving = false;
  bool _isAddingRelation = false;

  static const List<String> _presetRelationTypes = <String>[
    'parent',
    'child',
    'basis',
    'cause',
    'exception',
    'contrast',
  ];

  static final RegExp _imageEmbedPattern = RegExp(
    r'!\[\[([^\r\n\]]+\.(?:png|jpe?g|webp|gif|bmp))(?:\|[^\r\n\]]+)?\]\]',
    caseSensitive: false,
  );

  static final RegExp _wikilinkPattern = RegExp(
    r'(?<!!)\[\[([^\r\n\]]+)\]\]',
  );

  @override
  void initState() {
    super.initState();
    _syncEditorText();
  }

  @override
  void didUpdateWidget(covariant NoteDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncEditorText();
  }

  @override
  void dispose() {
    _editorController.dispose();
    _relationTypeController.dispose();
    _relationTargetController.dispose();
    super.dispose();
  }

  void _syncEditorText() {
    final node = widget.controller.selectedNode;
    final note = node?.note;
    if (note == null) {
      _loadedNoteId = null;
      return;
    }
    if (_loadedNoteId != note.id || !widget.controller.isEditing) {
      _loadedNoteId = note.id;
      _editorController.text = note.rawContent;
    }
  }

  Future<void> _saveEdit() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await widget.controller.saveSelectedNote(_editorController.text);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// Transforms Obsidian wikilinks and image embeds into standard Markdown links
  /// so [MarkdownBody] renders clickable concept jumps and local images.
  String _prepareMarkdownForReading(String body, String vaultRoot) {
    var processed = body.replaceAllMapped(_imageEmbedPattern, (match) {
      final rawPath = match.group(1)?.trim() ?? '';
      return '![]($rawPath)';
    });

    processed = processed.replaceAllMapped(_wikilinkPattern, (match) {
      final inner = match.group(1)?.trim() ?? '';
      if (inner.isEmpty) return match.group(0)!;
      final parts = inner.split('|');
      final target = parts.first.split('#').first.trim();
      final display = parts.length > 1 ? parts[1].trim() : target;
      final encoded = Uri.encodeComponent(target);
      return '[$display](graphink://note/$encoded)';
    });

    return processed;
  }

  File? _resolveLocalImage(String rawSrc, String vaultRoot, String notePath) {
    if (rawSrc.startsWith('http://') || rawSrc.startsWith('https://')) {
      return null;
    }
    final cleaned = Uri.decodeFull(rawSrc);
    if (p.isAbsolute(cleaned)) {
      final file = File(cleaned);
      if (file.existsSync()) return file;
    }

    if (notePath.isNotEmpty) {
      final sibling = File(p.join(p.dirname(notePath), cleaned));
      if (sibling.existsSync()) return sibling;
    }

    if (vaultRoot.isNotEmpty) {
      final fromRoot = File(p.join(vaultRoot, cleaned));
      if (fromRoot.existsSync()) return fromRoot;

      final fromAttachments =
          File(p.join(vaultRoot, 'attachments', p.basename(cleaned)));
      if (fromAttachments.existsSync()) return fromAttachments;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final node = controller.selectedNode;

    return Container(
      width: widget.isBottomSheet ? double.infinity : widget.width,
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: widget.isBottomSheet
            ? const Border(
                top: BorderSide(color: AppTokens.borderStrong, width: 1),
              )
            : const Border(
                left: BorderSide(color: AppTokens.border, width: 1),
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.isBottomSheet)
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: AppTokens.space2),
                width: 36,
                height: 3,
                decoration: BoxDecoration(
                  color: AppTokens.borderStrong,
                  borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                ),
              ),
            ),
          Expanded(
            child: node == null
                ? _buildEmptySelection()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeader(node, controller),
                      const Divider(),
                      if (controller.isEditing && node.note != null)
                        Expanded(child: _buildEditor())
                      else
                        Expanded(child: _buildReader(node, controller)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptySelection() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.space6),
        child: Container(
          padding: const EdgeInsets.all(AppTokens.space4),
          decoration: BoxDecoration(
            color: AppTokens.canvas,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            border: Border.all(color: AppTokens.border, width: 1),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.compass,
                size: 20,
                color: AppTokens.inkMuted,
              ),
              const SizedBox(height: AppTokens.space3),
              Text(
                'No concept selected',
                style: AppTheme.heading(size: AppTokens.textSection),
              ),
              const SizedBox(height: AppTokens.space2),
              Text(
                'Click a node to inspect its note and typed relations, or double-click to enter Context Lens.',
                textAlign: TextAlign.center,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: AppTokens.inkSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(GraphNode node, WorkspaceController controller) {
    final hidden = controller.isNodeLabelHidden(node.id);
    final displayTitle = hidden ? '••••••' : node.label;

    return Padding(
      padding: const EdgeInsets.all(AppTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: AppTokens.elevated,
                  borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                  border: Border.all(
                    color: node.isGhost
                        ? AppTokens.signalRec
                        : AppTokens.border,
                    width: 1,
                  ),
                ),
                child: Text(
                  node.isGhost ? 'GHOST NODE' : 'CONCEPT',
                  style: AppTheme.mono(
                    size: AppTokens.textKicker,
                    color: node.isGhost
                        ? AppTokens.signalRec
                        : AppTokens.inkSecondary,
                  ),
                ),
              ),
              const Spacer(),
              Tooltip(
                message: 'Focus in Context Lens',
                child: InkWell(
                  onTap: () => controller.focusNodeInLens(node.id),
                  child: const Padding(
                    padding: EdgeInsets.all(AppTokens.space1),
                    child: Icon(
                      LucideIcons.focus,
                      size: 15,
                      color: AppTokens.inkPrimary,
                    ),
                  ),
                ),
              ),
              if (node.note != null) ...[
                const SizedBox(width: AppTokens.space2),
                if (controller.isEditing)
                  FilledButton.icon(
                    onPressed: _isSaving ? null : _saveEdit,
                    icon: const Icon(LucideIcons.check, size: 13),
                    label: Text(_isSaving ? 'Saving…' : 'Save'),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: () {
                      _editorController.text = node.note!.rawContent;
                      controller.setEditing(true);
                    },
                    icon: const Icon(LucideIcons.pencil, size: 13),
                    label: const Text('Edit'),
                  ),
              ],
              const SizedBox(width: AppTokens.space1),
              Tooltip(
                message: 'Close drawer',
                child: InkWell(
                  onTap: controller.toggleDrawer,
                  child: const Padding(
                    padding: EdgeInsets.all(AppTokens.space1),
                    child: Icon(
                      LucideIcons.x,
                      size: 15,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space3),
          Text(
            displayTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.heading(size: AppTokens.textPageTitle),
          ),
          if (node.note != null) ...[
            const SizedBox(height: AppTokens.space1),
            Text(
              node.note!.relativePath,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.mono(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
          ],
          if (node.tags.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space2),
            Wrap(
              spacing: AppTokens.space1,
              runSpacing: AppTokens.space1,
              children: node.tags
                  .map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTokens.canvas,
                        borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                        border: Border.all(color: AppTokens.border, width: 1),
                      ),
                      child: Text(
                        '#$tag',
                        style: AppTheme.mono(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _submitQuickRelation(GraphNode node) async {
    final type = _relationTypeController.text.trim();
    final target = _relationTargetController.text.trim();
    if (type.isEmpty || target.isEmpty) return;

    await widget.controller.addTypedRelation(
      sourceId: node.id,
      relationType: type,
      targetTitle: target,
    );
    _relationTargetController.clear();
    if (mounted) {
      setState(() => _isAddingRelation = false);
    }
  }

  Widget _buildEditor() {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            _saveEdit,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _saveEdit,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space4,
              vertical: AppTokens.space2,
            ),
            color: AppTokens.canvas,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'MARKDOWN SOURCE',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                TextButton(
                  onPressed: () => widget.controller.setEditing(false),
                  child: Text(
                    'Cancel',
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(AppTokens.space3),
              child: TextField(
                controller: _editorController,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: AppTheme.mono(
                  size: AppTokens.textBody,
                  color: AppTokens.inkPrimary,
                ),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  fillColor: AppTokens.canvas,
                  filled: true,
                  contentPadding: EdgeInsets.all(AppTokens.space3),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReader(GraphNode node, WorkspaceController controller) {
    final outgoing = controller.graph.outgoing[node.id] ?? const <GraphEdge>[];
    final incoming = controller.graph.incoming[node.id] ?? const <GraphEdge>[];

    return ListView(
      padding: const EdgeInsets.all(AppTokens.space4),
      children: [
        if (!node.isGhost || outgoing.isNotEmpty || incoming.isNotEmpty) ...[
          Row(
            children: [
              Text(
                'RELATIONS (${outgoing.length + incoming.length})',
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                  letterSpacing: 0.8,
                ),
              ),
              const Spacer(),
              if (!node.isGhost)
                InkWell(
                  onTap: () =>
                      setState(() => _isAddingRelation = !_isAddingRelation),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space1,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isAddingRelation ? LucideIcons.x : LucideIcons.plus,
                          size: 12,
                          color: AppTokens.inkSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _isAddingRelation ? 'Close' : 'Add',
                          style: AppTheme.mono(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppTokens.space2),
          if (_isAddingRelation && !node.isGhost) ...[
            _buildQuickRelationForm(node),
            const SizedBox(height: AppTokens.space2),
          ],
          if (outgoing.isNotEmpty || incoming.isNotEmpty) ...[
            Container(
              decoration: BoxDecoration(
                color: AppTokens.canvas,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                border: Border.all(color: AppTokens.border, width: 1),
              ),
              child: Column(
                children: [
                  for (final edge in outgoing)
                    _RelationRow(
                      directionIcon: LucideIcons.arrowUpRight,
                      relationLabel: controller.isEdgeLabelHidden(edge.id)
                          ? '[ ??? ]'
                          : edge.displayLabel,
                      targetLabel: controller.isNodeLabelHidden(edge.targetId)
                          ? '••••••'
                          : (controller.graph.nodes[edge.targetId]?.label ??
                              edge.targetId),
                      isSignal: edge.category.isSignal,
                      onTap: () => controller.selectNode(edge.targetId),
                    ),
                  for (final edge in incoming)
                    _RelationRow(
                      directionIcon: LucideIcons.arrowDownLeft,
                      relationLabel: controller.isEdgeLabelHidden(edge.id)
                          ? '[ ??? ]'
                          : edge.displayLabel,
                      targetLabel: controller.isNodeLabelHidden(edge.sourceId)
                          ? '••••••'
                          : (controller.graph.nodes[edge.sourceId]?.label ??
                              edge.sourceId),
                      isSignal: edge.category.isSignal,
                      onTap: () => controller.selectNode(edge.sourceId),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppTokens.space4),
        ],
        if (node.isGhost)
          _buildGhostCard(node, controller)
        else
          _buildMarkdownContent(node, controller),
      ],
    );
  }

  Widget _buildQuickRelationForm(GraphNode node) {
    return Container(
      padding: const EdgeInsets.all(AppTokens.space3),
      decoration: BoxDecoration(
        color: AppTokens.canvas,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.borderStrong, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppTokens.space1,
            runSpacing: AppTokens.space1,
            children: _presetRelationTypes.map((preset) {
              final selected = _relationTypeController.text.trim() == preset;
              return InkWell(
                onTap: () {
                  setState(() => _relationTypeController.text = preset);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppTokens.accentPrimary
                        : AppTokens.surface,
                    borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                    border: Border.all(
                      color: selected
                          ? AppTokens.accentPrimary
                          : AppTokens.border,
                      width: 1,
                    ),
                  ),
                  child: Text(
                    preset,
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: selected
                          ? AppTokens.accentOnPrimary
                          : AppTokens.inkSecondary,
                    ),
                  ),
                ),
              );
            }).toList(growable: false),
          ),
          const SizedBox(height: AppTokens.space2),
          Row(
            children: [
              SizedBox(
                width: 96,
                child: TextField(
                  controller: _relationTypeController,
                  style: AppTheme.mono(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkPrimary,
                  ),
                  decoration: const InputDecoration(hintText: 'type'),
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              Expanded(
                child: TextField(
                  controller: _relationTargetController,
                  style: AppTheme.ui(size: AppTokens.textMeta),
                  decoration: const InputDecoration(hintText: 'Target concept'),
                  onSubmitted: (_) => _submitQuickRelation(node),
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              OutlinedButton(
                onPressed: () => _submitQuickRelation(node),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2,
                    vertical: AppTokens.space2,
                  ),
                  minimumSize: const Size(36, 34),
                ),
                child: const Icon(LucideIcons.check, size: 14),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGhostCard(GraphNode node, WorkspaceController controller) {
    return Container(
      padding: const EdgeInsets.all(AppTokens.space4),
      decoration: BoxDecoration(
        color: AppTokens.canvas,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Unresolved wikilink',
            style: AppTheme.heading(size: AppTokens.textSection),
          ),
          const SizedBox(height: AppTokens.space2),
          Text(
            'Referenced by other notes, but no local Markdown file exists yet.',
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkSecondary,
              height: 1.4,
            ),
          ),
          if (!controller.snapshot.isSample) ...[
            const SizedBox(height: AppTokens.space3),
            FilledButton.icon(
              onPressed: () => controller.createNoteForGhost(node.id),
              icon: const Icon(LucideIcons.filePlus, size: 14),
              label: const Text('Create note file'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMarkdownContent(GraphNode node, WorkspaceController controller) {
    final note = node.note!;
    final prepared = _prepareMarkdownForReading(
      note.body,
      controller.snapshot.rootPath,
    );

    return MarkdownBody(
      data: prepared.trim().isEmpty ? '_Empty note._' : prepared,
      selectable: true,
      onTapLink: (text, href, title) {
        if (href != null && href.startsWith('graphink://note/')) {
          final target = Uri.decodeComponent(
            href.substring('graphink://note/'.length),
          );
          controller.navigateToWikilink(target);
        }
      },
      imageBuilder: (uri, title, alt) {
        final file = _resolveLocalImage(
          uri.toString(),
          controller.snapshot.rootPath,
          note.absolutePath,
        );
        if (file == null) {
          return Container(
            margin: const EdgeInsets.symmetric(vertical: AppTokens.space2),
            padding: const EdgeInsets.all(AppTokens.space3),
            decoration: BoxDecoration(
              color: AppTokens.canvas,
              borderRadius: BorderRadius.circular(AppTokens.radiusXs),
              border: Border.all(color: AppTokens.border, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.imageOff,
                  size: 14,
                  color: AppTokens.inkMuted,
                ),
                const SizedBox(width: AppTokens.space2),
                Flexible(
                  child: Text(
                    uri.toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return Container(
          margin: const EdgeInsets.symmetric(vertical: AppTokens.space2),
          decoration: BoxDecoration(
            border: Border.all(color: AppTokens.border, width: 1),
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
            child: Image.file(
              file,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
        );
      },
      styleSheet: MarkdownStyleSheet(
        h1: AppTheme.heading(size: AppTokens.textPageTitle),
        h2: AppTheme.heading(size: AppTokens.textSection),
        h3: AppTheme.ui(
          size: AppTokens.textBody,
          weight: FontWeight.w600,
          color: AppTokens.inkPrimary,
        ),
        p: AppTheme.ui(
          size: AppTokens.textBody,
          color: AppTokens.inkPrimary,
          height: 1.55,
        ),
        a: AppTheme.ui(
          size: AppTokens.textBody,
          weight: FontWeight.w600,
          color: AppTokens.inkPrimary,
        ).copyWith(
          decoration: TextDecoration.underline,
          decorationColor: AppTokens.borderStrong,
        ),
        code: AppTheme.mono(
          size: AppTokens.textMeta,
          color: AppTokens.inkPrimary,
        ).copyWith(backgroundColor: AppTokens.canvas),
        codeblockDecoration: BoxDecoration(
          color: AppTokens.canvas,
          borderRadius: BorderRadius.circular(AppTokens.radiusXs),
          border: Border.all(color: AppTokens.border, width: 1),
        ),
        blockquoteDecoration: const BoxDecoration(
          border: Border(
            left: BorderSide(color: AppTokens.borderStrong, width: 2),
          ),
        ),
        listBullet: AppTheme.ui(
          size: AppTokens.textBody,
          color: AppTokens.inkSecondary,
        ),
      ),
    );
  }
}

class _RelationRow extends StatelessWidget {
  const _RelationRow({
    required this.directionIcon,
    required this.relationLabel,
    required this.targetLabel,
    required this.isSignal,
    required this.onTap,
  });

  final IconData directionIcon;
  final String relationLabel;
  final String targetLabel;
  final bool isSignal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: AppTokens.space2,
        ),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppTokens.border, width: 1),
          ),
        ),
        child: Row(
          children: [
            Icon(
              directionIcon,
              size: 13,
              color: isSignal ? AppTokens.signalRec : AppTokens.inkMuted,
            ),
            const SizedBox(width: AppTokens.space2),
            Text(
              relationLabel,
              style: AppTheme.mono(
                size: AppTokens.textKicker,
                color: isSignal ? AppTokens.signalRec : AppTokens.inkSecondary,
              ),
            ),
            const SizedBox(width: AppTokens.space2),
            Expanded(
              child: Text(
                targetLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  weight: FontWeight.w500,
                  color: AppTokens.inkPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
