import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../graph/graph_models.dart';
import '../l10n/app_localizations.dart';
import '../l10n/relation_labels.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/markdown_parser.dart';
import '../vault/vault_scanner.dart';
import 'local_graph.dart';
import 'workspace/note_properties.dart';
import 'markdown_editing_controller.dart';

/// Right-hand (desktop/tablet) or bottom-sheet (phone) reading and
/// quick-edit drawer for the selected concept node.
class NoteDrawer extends StatefulWidget {
  const NoteDrawer({
    required this.controller,
    this.width = 368,
    this.isBottomSheet = false,
    this.isExpanded = false,
    this.onToggleExpand,
    super.key,
  });

  final WorkspaceController controller;
  final double? width;
  final bool isBottomSheet;
  final bool isExpanded;
  final VoidCallback? onToggleExpand;

  @override
  State<NoteDrawer> createState() => _NoteDrawerState();
}

class _NoteDrawerState extends State<NoteDrawer> {
  final MarkdownEditingController _editorController =
      MarkdownEditingController();
  final TextEditingController _findController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final TextEditingController _relationTypeController = TextEditingController(
    text: 'basis',
  );
  final TextEditingController _relationTargetController =
      TextEditingController();
  final TextEditingController _relationNoteController = TextEditingController();

  String? _loadedNoteId;
  String _preservedFrontmatter = '';
  bool _showRawFrontmatter = false;
  bool _wasEditing = false;
  bool _isSaving = false;
  bool _hasUnsavedChanges = false;
  bool _isAddingRelation = false;
  bool _isFindOpen = false;
  String? _saveError;
  Timer? _autoSaveTimer;

  // Active `[[query` autocomplete state in editor.
  int? _wikilinkStartOffset;
  String _wikilinkQuery = '';
  int _activeSuggestionIndex = 0;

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

  static final RegExp _wikilinkPattern = RegExp(r'(?<!!)\[\[([^\r\n\]]+)\]\]');

  @override
  void initState() {
    super.initState();
    _editorController.addListener(_onEditorChanged);
    _relationTargetController.addListener(_onRelationTargetChanged);
    _syncEditorText();
  }

  @override
  void didUpdateWidget(covariant NoteDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncEditorText();
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _editorController.removeListener(_onEditorChanged);
    _relationTargetController.removeListener(_onRelationTargetChanged);
    _editorController.dispose();
    _findController.dispose();
    _replaceController.dispose();
    _relationTypeController.dispose();
    _relationTargetController.dispose();
    _relationNoteController.dispose();
    super.dispose();
  }

  void _syncEditorText() {
    final node = widget.controller.selectedNode;
    final note = node?.note;
    if (note == null) {
      _loadedNoteId = null;
      _preservedFrontmatter = '';
      _hasUnsavedChanges = false;
      return;
    }

    final noteChanged = _loadedNoteId != note.id;
    final enteringEdit = widget.controller.isEditing && !_wasEditing;
    _wasEditing = widget.controller.isEditing;
    if (noteChanged || !widget.controller.isEditing || enteringEdit) {
      _autoSaveTimer?.cancel();
      _loadedNoteId = note.id;
      final (fm, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
      _preservedFrontmatter = fm;
      final nextText = _showRawFrontmatter ? note.rawContent : body;
      if (_editorController.text != nextText) {
        _editorController.value = TextEditingValue(
          text: nextText,
          selection: TextSelection.collapsed(offset: nextText.length),
        );
      }
      _hasUnsavedChanges = false;
      _wikilinkStartOffset = null;
      _wikilinkQuery = '';
    }
  }

  String _composeFullDocument() {
    if (_showRawFrontmatter) return _editorController.text;
    return '$_preservedFrontmatter${_editorController.text}';
  }

  void _onEditorChanged() {
    if (!widget.controller.isEditing) return;

    // 1. Detect active unclosed `[[query` at cursor for live autocomplete.
    final text = _editorController.text;
    final sel = _editorController.selection;
    int? nextStart;
    String nextQuery = '';

    if (sel.isValid && sel.isCollapsed && sel.baseOffset <= text.length) {
      final cursor = sel.baseOffset;
      final before = text.substring(0, cursor);
      final openIdx = before.lastIndexOf('[[');
      if (openIdx != -1) {
        final afterOpen = before.substring(openIdx + 2);
        if (!afterOpen.contains(']]') &&
            !afterOpen.contains('\n') &&
            !afterOpen.contains('\r')) {
          nextStart = openIdx;
          nextQuery = afterOpen;
        }
      }
    }

    final note = widget.controller.selectedNode?.note;
    final dirty = note != null && _composeFullDocument() != note.rawContent;

    if (dirty) {
      _autoSaveTimer?.cancel();
      _autoSaveTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted && widget.controller.isEditing && _hasUnsavedChanges) {
          _saveEdit(exitEditMode: false);
        }
      });
    }

    if (nextStart != _wikilinkStartOffset ||
        nextQuery != _wikilinkQuery ||
        dirty != _hasUnsavedChanges) {
      setState(() {
        _wikilinkStartOffset = nextStart;
        _wikilinkQuery = nextQuery;
        _hasUnsavedChanges = dirty;
      });
    }
  }

  void _onRelationTargetChanged() {
    if (_isAddingRelation && mounted) {
      setState(() {});
    }
  }

  List<GraphNode> _matchingConcepts(String query, {int limit = 6}) {
    final currentId = widget.controller.selectedNodeId;
    final q = query.trim().toLowerCase();
    final candidates = widget.controller.graph.nodes.values
        .where((n) => n.id != currentId)
        .toList(growable: false);

    if (q.isEmpty) {
      candidates.sort((a, b) => b.degree.compareTo(a.degree));
      return candidates.take(limit).toList(growable: false);
    }

    final prefix = <GraphNode>[];
    final contains = <GraphNode>[];
    for (final node in candidates) {
      final lower = node.label.toLowerCase();
      if (lower.startsWith(q)) {
        prefix.add(node);
      } else if (lower.contains(q)) {
        contains.add(node);
      }
    }
    return <GraphNode>[
      ...prefix,
      ...contains,
    ].take(limit).toList(growable: false);
  }

  void _applyWikilinkSuggestion(GraphNode target) {
    final start = _wikilinkStartOffset;
    final sel = _editorController.selection;
    if (start == null || !sel.isValid) return;

    final text = _editorController.text;
    final cursor = sel.baseOffset.clamp(start, text.length);
    final replacement = '[[${target.label}]]';
    final updated = text.replaceRange(start, cursor, replacement);
    final nextCursor = start + replacement.length;

    _editorController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: nextCursor),
    );
  }

  void _insertSnippet(String snippet, {int cursorOffsetFromEnd = 0}) {
    final text = _editorController.text;
    final sel = _editorController.selection;
    final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final end = sel.isValid ? sel.end.clamp(0, text.length) : text.length;

    final updated = text.replaceRange(start, end, snippet);
    final nextCursor = (start + snippet.length - cursorOffsetFromEnd).clamp(
      0,
      updated.length,
    );

    _editorController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: nextCursor),
    );
  }

  void _toggleRawFrontmatter() {
    final fullDoc = _composeFullDocument();
    final (fm, body) = MarkdownNoteParser.splitFrontmatter(fullDoc);
    setState(() {
      _preservedFrontmatter = fm;
      _showRawFrontmatter = !_showRawFrontmatter;
      final nextText = _showRawFrontmatter ? fullDoc : body;
      _editorController.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: nextText.length),
      );
    });
  }

  Future<void> _saveEdit({bool exitEditMode = true}) async {
    if (_isSaving) return;
    _autoSaveTimer?.cancel();
    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    try {
      await widget.controller.saveSelectedNote(
        _composeFullDocument(),
        exitEditMode: exitEditMode,
      );
      if (mounted) {
        setState(() => _hasUnsavedChanges = false);
      }
    } on NoteSaveConflictException {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        setState(() => _saveError = l10n.saveConflict);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              l10n.saveConflict,
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
        );
      }
    } catch (err) {
      if (mounted) {
        setState(() => _saveError = '$err');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  int get _wordCount {
    final note = widget.controller.selectedNode?.note;
    if (note == null) return 0;
    final text = widget.controller.isEditing
        ? _editorController.text
        : note.body;
    return text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;
  }

  void _findNext() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final text = _editorController.text;
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final selection = _editorController.selection;
    final start = selection.isValid ? selection.end.clamp(0, text.length) : 0;
    var index = lowerText.indexOf(lowerQuery, start);
    if (index == -1 && start > 0) {
      index = lowerText.indexOf(lowerQuery);
    }
    if (index == -1) return;
    _editorController.selection = TextSelection(
      baseOffset: index,
      extentOffset: index + query.length,
    );
  }

  void _replaceOne() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final selection = _editorController.selection;
    if (selection.isValid &&
        !selection.isCollapsed &&
        selection.end - selection.start == query.length) {
      _editorController.value = TextEditingValue(
        text: _editorController.text.replaceRange(
          selection.start,
          selection.end,
          _replaceController.text,
        ),
        selection: TextSelection.collapsed(
          offset: selection.start + _replaceController.text.length,
        ),
      );
    }
    _findNext();
  }

  void _replaceAll() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final pattern = RegExp(RegExp.escape(query), caseSensitive: false);
    final updated = _editorController.text.replaceAll(
      pattern,
      _replaceController.text,
    );
    _editorController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
  }

  Future<void> _openHistory() async {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final entries = await controller.versionHistoryForSelected();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.historyTitle),
        content: SizedBox(
          width: 420,
          child: entries.isEmpty
              ? Text(
                  l10n.historyEmpty,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkMuted,
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final date = DateTime.fromMillisecondsSinceEpoch(
                      entry.createdAtMs.toInt(),
                    );
                    String two(int value) => value.toString().padLeft(2, '0');
                    final label =
                        '${date.year}-${two(date.month)}-${two(date.day)} ${two(date.hour)}:${two(date.minute)}:${two(date.second)}';
                    return ListTile(
                      dense: true,
                      title: Text(
                        l10n.historySnapshotAt(label),
                        style: AppTheme.ui(size: AppTokens.textMeta),
                      ),
                      subtitle: Text(
                        '${entry.size} B',
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                      trailing: TextButton(
                        onPressed: () async {
                          Navigator.of(context).pop();
                          await controller.restoreHistoryVersion(entry.id);
                          if (this.context.mounted) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                backgroundColor: AppTokens.overlay,
                                content: Text(
                                  l10n.historyRestored,
                                  style: AppTheme.ui(size: AppTokens.textMeta),
                                ),
                              ),
                            );
                          }
                        },
                        child: Text(l10n.historyRestore),
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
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

      final fromAttachments = File(
        p.join(vaultRoot, 'attachments', p.basename(cleaned)),
      );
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
            : const Border(left: BorderSide(color: AppTokens.border, width: 1)),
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
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.space6),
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
              l10n.noNoteSelected,
              textAlign: TextAlign.center,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkSecondary,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(GraphNode node, WorkspaceController controller) {
    final l10n = AppLocalizations.of(context)!;
    final hidden = controller.isNodeLabelHidden(node.id);
    final displayTitle = hidden ? '••••••' : node.label;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space4,
        AppTokens.space3,
        AppTokens.space3,
        AppTokens.space3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  displayTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.heading(size: AppTokens.textPageTitle),
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              Tooltip(
                message: l10n.focusNoteTooltip,
                child: InkWell(
                  onTap: () => controller.focusNodeInLens(node.id),
                  child: const Padding(
                    padding: EdgeInsets.all(AppTokens.space1),
                    child: Icon(
                      LucideIcons.focus,
                      size: 15,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ),
              if (widget.onToggleExpand != null) ...[
                const SizedBox(width: AppTokens.space1),
                Tooltip(
                  message: widget.isExpanded
                      ? l10n.restorePanelTooltip
                      : l10n.expandPanelTooltip,
                  child: InkWell(
                    onTap: widget.onToggleExpand,
                    child: Padding(
                      padding: const EdgeInsets.all(AppTokens.space1),
                      child: Icon(
                        widget.isExpanded
                            ? LucideIcons.minimize2
                            : LucideIcons.maximize2,
                        size: 14,
                        color: AppTokens.inkSecondary,
                      ),
                    ),
                  ),
                ),
              ],
              if (node.note != null) ...[
                const SizedBox(width: AppTokens.space1),
                Tooltip(
                  message: l10n.toggleBookmarkCommand,
                  child: InkWell(
                    onTap: () => controller.toggleBookmark(),
                    child: Padding(
                      padding: const EdgeInsets.all(AppTokens.space1),
                      child: Icon(
                        controller.isBookmarked(node.note!.relativePath)
                            ? LucideIcons.bookmarkCheck
                            : LucideIcons.bookmark,
                        size: 14,
                        color: controller.isBookmarked(node.note!.relativePath)
                            ? AppTokens.inkPrimary
                            : AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ),
                Tooltip(
                  message: l10n.editorHistoryTooltip,
                  child: InkWell(
                    onTap: _openHistory,
                    child: const Padding(
                      padding: EdgeInsets.all(AppTokens.space1),
                      child: Icon(
                        LucideIcons.history,
                        size: 14,
                        color: AppTokens.inkSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space1),
                if (controller.isEditing)
                  FilledButton.icon(
                    onPressed: _isSaving ? null : () => _saveEdit(),
                    icon: const Icon(LucideIcons.check, size: 13),
                    label: Text(_isSaving ? l10n.savingLabel : l10n.save),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: () {
                      final (fm, body) = MarkdownNoteParser.splitFrontmatter(
                        node.note!.rawContent,
                      );
                      _preservedFrontmatter = fm;
                      _editorController.text = _showRawFrontmatter
                          ? node.note!.rawContent
                          : body;
                      _hasUnsavedChanges = false;
                      controller.setEditing(true);
                    },
                    icon: const Icon(LucideIcons.pencil, size: 13),
                    label: Text(l10n.edit),
                  ),
              ],
              const SizedBox(width: AppTokens.space1),
              Tooltip(
                message: l10n.close,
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
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkMuted,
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
    final note = _relationNoteController.text.trim();
    if (type.isEmpty || target.isEmpty) return;

    await widget.controller.addTypedRelation(
      sourceId: node.id,
      relationType: type,
      targetTitle: target,
      note: note.isEmpty ? null : note,
    );
    _relationTargetController.clear();
    _relationNoteController.clear();
    if (mounted) {
      setState(() => _isAddingRelation = false);
    }
  }

  Widget _buildEditor() {
    final l10n = AppLocalizations.of(context)!;
    final suggestions = _wikilinkStartOffset != null
        ? _matchingConcepts(_wikilinkQuery)
        : const <GraphNode>[];

    final statusLabel = _isSaving
        ? l10n.savingLabel
        : (_hasUnsavedChanges ? l10n.unsavedLabel : l10n.savedLabel);
    final statusColor = _hasUnsavedChanges
        ? AppTokens.statusWarn
        : AppTokens.statusOk;

    final clampedIndex = suggestions.isEmpty
        ? 0
        : _activeSuggestionIndex.clamp(0, suggestions.length - 1);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            _saveEdit(exitEditMode: false),
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () =>
            _saveEdit(exitEditMode: false),
        if (suggestions.isNotEmpty) ...{
          const SingleActivator(LogicalKeyboardKey.tab): () {
            _applyWikilinkSuggestion(suggestions[clampedIndex]);
          },
          const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true): () {
            setState(() {
              _activeSuggestionIndex = (clampedIndex + 1) % suggestions.length;
            });
          },
          const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () {
            setState(() {
              _activeSuggestionIndex =
                  (clampedIndex - 1 + suggestions.length) % suggestions.length;
            });
          },
        },
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Calm editor status bar
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space4,
              vertical: AppTokens.space1,
            ),
            color: AppTokens.canvas,
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                Expanded(
                  child: Text(
                    statusLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: statusColor,
                    ),
                  ),
                ),
                Text(
                  l10n.wordCountOnly(_wordCount),
                  style: AppTheme.mono(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                Tooltip(
                  message: l10n.editorFindHint,
                  child: InkWell(
                    onTap: () => setState(() => _isFindOpen = !_isFindOpen),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        LucideIcons.search,
                        size: 13,
                        color: _isFindOpen
                            ? AppTokens.inkPrimary
                            : AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ),
                Tooltip(
                  message: l10n.editorHistoryTooltip,
                  child: InkWell(
                    onTap: _openHistory,
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        LucideIcons.history,
                        size: 13,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ),
                Tooltip(
                  message: l10n.advancedFrontmatterTooltip,
                  child: InkWell(
                    onTap: _toggleRawFrontmatter,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        LucideIcons.code2,
                        size: 13,
                        color: _showRawFrontmatter
                            ? AppTokens.inkPrimary
                            : AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space1),
                TextButton(
                  onPressed: () {
                    _autoSaveTimer?.cancel();
                    widget.controller.setEditing(false);
                  },
                  child: Text(
                    l10n.cancel,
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
          if (_saveError != null)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space4,
                vertical: AppTokens.space1,
              ),
              color: AppTokens.signalRec.withValues(alpha: 0.12),
              child: Text(
                _saveError!,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.signalRec,
                ),
              ),
            ),
          if (_isFindOpen) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space3,
                AppTokens.space2,
                AppTokens.space3,
                AppTokens.space1,
              ),
              color: AppTokens.canvas,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _findController,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                          decoration: InputDecoration(
                            hintText: l10n.editorFindHint,
                            isDense: true,
                          ),
                          onSubmitted: (_) => _findNext(),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.editorFindNext,
                        iconSize: 14,
                        visualDensity: VisualDensity.compact,
                        onPressed: _findNext,
                        icon: const Icon(Icons.keyboard_arrow_down),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.space1),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _replaceController,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                          decoration: InputDecoration(
                            hintText: l10n.editorReplaceHint,
                            isDense: true,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _replaceOne,
                        child: Text(
                          l10n.editorReplace,
                          style: AppTheme.ui(size: AppTokens.textKicker),
                        ),
                      ),
                      TextButton(
                        onPressed: _replaceAll,
                        child: Text(
                          l10n.editorReplaceAll,
                          style: AppTheme.ui(size: AppTokens.textKicker),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(),
          ],

          // Quick-insert formatting & link toolbar
          Container(
            height: 36,
            color: AppTokens.surface,
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _EditorToolChip(
                  label: l10n.quickLinkButton,
                  onTap: () => _insertSnippet('[['),
                ),
                _EditorToolChip(
                  label: l10n.relBasis,
                  onTap: () => _insertSnippet('basis:: [['),
                ),
                _EditorToolChip(
                  label: l10n.relException,
                  isSignal: true,
                  onTap: () => _insertSnippet('exception:: [['),
                ),
                _EditorToolChip(
                  label: 'H2',
                  onTap: () => _insertSnippet('## '),
                ),
                _EditorToolChip(label: '•', onTap: () => _insertSnippet('- ')),
                _EditorToolChip(
                  label: 'B',
                  onTap: () => _insertSnippet('****', cursorOffsetFromEnd: 2),
                ),
              ],
            ),
          ),

          // Live `[[` wikilink autocomplete strip
          if (suggestions.isNotEmpty) ...[
            const Divider(),
            Container(
              height: 38,
              color: AppTokens.elevated,
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  Center(
                    child: Text(
                      l10n.linkSuggestionsPrefix,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        weight: FontWeight.w600,
                        color: AppTokens.signalRec,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  for (var i = 0; i < suggestions.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: AppTokens.space2),
                      child: Center(
                        child: InkWell(
                          onTap: () => _applyWikilinkSuggestion(suggestions[i]),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.space2,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: i == clampedIndex
                                  ? AppTokens.accentPrimary
                                  : AppTokens.canvas,
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusXs,
                              ),
                              border: Border.all(
                                color: i == clampedIndex
                                    ? AppTokens.accentPrimary
                                    : AppTokens.borderStrong,
                                width: 1,
                              ),
                            ),
                            child: Text(
                              suggestions[i].label,
                              style: AppTheme.ui(
                                size: AppTokens.textMeta,
                                weight: FontWeight.w500,
                                color: i == clampedIndex
                                    ? AppTokens.accentOnPrimary
                                    : AppTokens.inkPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],

          const Divider(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(AppTokens.space3),
              child: TextField(
                controller: _editorController,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: AppTheme.ui(
                  size: AppTokens.textBody,
                  color: AppTokens.inkPrimary,
                  height: 1.6,
                ),
                decoration: InputDecoration(
                  hintText: l10n.emptyNoteBody,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  fillColor: AppTokens.canvas,
                  filled: true,
                  contentPadding: const EdgeInsets.all(AppTokens.space3),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReader(GraphNode node, WorkspaceController controller) {
    final l10n = AppLocalizations.of(context)!;
    final outgoing = controller.graph.outgoing[node.id] ?? const <GraphEdge>[];
    final incoming = controller.graph.incoming[node.id] ?? const <GraphEdge>[];
    final totalConnections = outgoing.length + incoming.length;

    return ListView(
      padding: const EdgeInsets.all(AppTokens.space4),
      children: [
        // Obsidian-style structured properties at the top of the note.
        if (!node.isGhost)
          NotePropertiesPanel(controller: controller, node: node),
        // 1. Note body FIRST — calm, readable, immediate.
        if (node.isGhost)
          _buildGhostCard(node, controller, l10n)
        else
          _buildMarkdownContent(node, controller, l10n),

        if (!node.isGhost && totalConnections > 0) ...[
          const SizedBox(height: AppTokens.space4),
          LocalMiniGraph(controller: controller, focusNodeId: node.id),
        ],
        const SizedBox(height: AppTokens.space6),
        const Divider(),
        const SizedBox(height: AppTokens.space4),

        // 2. Single clean Connections section below the note.
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.connectionsTitle(totalConnections),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  weight: FontWeight.w600,
                  color: AppTokens.inkSecondary,
                ),
              ),
            ),
            const SizedBox(width: AppTokens.space2),
            if (!node.isGhost)
              InkWell(
                onTap: () =>
                    setState(() => _isAddingRelation = !_isAddingRelation),
                borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2,
                    vertical: 3,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isAddingRelation ? LucideIcons.x : LucideIcons.plus,
                        size: 13,
                        color: AppTokens.inkSecondary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _isAddingRelation ? l10n.close : l10n.addLink,
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight: FontWeight.w500,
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
          _buildQuickRelationForm(node, l10n),
          const SizedBox(height: AppTokens.space3),
        ],
        if (totalConnections == 0)
          Text(
            l10n.noConnectionsYet,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkMuted,
            ),
          )
        else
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
                        : (edge.rawType != null
                              ? localizedRelationLabel(l10n, edge.rawType!)
                              : edge.displayLabel),
                    targetLabel: controller.isNodeLabelHidden(edge.targetId)
                        ? '••••••'
                        : (controller.graph.nodes[edge.targetId]?.label ??
                              edge.targetId),
                    qualificationNote: controller.isEdgeLabelHidden(edge.id)
                        ? null
                        : edge.note,
                    isSignal: edge.category.isSignal,
                    onTap: () => controller.selectNode(edge.targetId),
                    onRetype: (newType) =>
                        controller.retypeRelation(edge, newType),
                    onRemove: () => controller.removeRelation(edge),
                  ),
                for (final edge in incoming)
                  _RelationRow(
                    directionIcon: LucideIcons.arrowDownLeft,
                    relationLabel: controller.isEdgeLabelHidden(edge.id)
                        ? '[ ??? ]'
                        : (edge.rawType != null
                              ? localizedRelationLabel(l10n, edge.rawType!)
                              : edge.inverseDisplayLabel),
                    targetLabel: controller.isNodeLabelHidden(edge.sourceId)
                        ? '••••••'
                        : (controller.graph.nodes[edge.sourceId]?.label ??
                              edge.sourceId),
                    qualificationNote: controller.isEdgeLabelHidden(edge.id)
                        ? null
                        : edge.note,
                    isSignal: edge.category.isSignal,
                    onTap: () => controller.selectNode(edge.sourceId),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildQuickRelationForm(GraphNode node, AppLocalizations l10n) {
    final targetSuggestions = _matchingConcepts(
      _relationTargetController.text,
      limit: 5,
    );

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
            children: _presetRelationTypes
                .map((preset) {
                  final selected =
                      _relationTypeController.text.trim() == preset;
                  return InkWell(
                    onTap: () {
                      setState(() => _relationTypeController.text = preset);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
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
                        localizedRelationLabel(l10n, preset),
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight: selected ? FontWeight.w500 : FontWeight.w400,
                          color: selected
                              ? AppTokens.accentOnPrimary
                              : AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  );
                })
                .toList(growable: false),
          ),
          const SizedBox(height: AppTokens.space2),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _relationTargetController,
                  style: AppTheme.ui(size: AppTokens.textMeta),
                  decoration: InputDecoration(hintText: l10n.targetNoteHint),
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
          const SizedBox(height: AppTokens.space2),
          TextField(
            controller: _relationNoteController,
            style: AppTheme.ui(size: AppTokens.textKicker),
            decoration: InputDecoration(hintText: l10n.optionalConditionHint),
            onSubmitted: (_) => _submitQuickRelation(node),
          ),
          if (targetSuggestions.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space2),
            Wrap(
              spacing: AppTokens.space1,
              runSpacing: AppTokens.space1,
              children: targetSuggestions
                  .map(
                    (candidate) => InkWell(
                      onTap: () {
                        _relationTargetController.text = candidate.label;
                        _submitQuickRelation(node);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppTokens.surface,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusXs,
                          ),
                          border: Border.all(color: AppTokens.border, width: 1),
                        ),
                        child: Text(
                          candidate.label,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkSecondary,
                          ),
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

  Widget _buildGhostCard(
    GraphNode node,
    WorkspaceController controller,
    AppLocalizations l10n,
  ) {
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
            l10n.missingNoteBanner,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkSecondary,
              height: 1.45,
            ),
          ),
          if (!controller.snapshot.isSample) ...[
            const SizedBox(height: AppTokens.space3),
            FilledButton.icon(
              onPressed: () => controller.createNoteForGhost(node.id),
              icon: const Icon(LucideIcons.filePlus, size: 14),
              label: Text(l10n.createNoteButton),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMarkdownContent(
    GraphNode node,
    WorkspaceController controller,
    AppLocalizations l10n,
  ) {
    final note = node.note!;
    final prepared = _prepareMarkdownForReading(
      note.body,
      controller.snapshot.rootPath,
    );

    if (prepared.trim().isEmpty) {
      return Text(
        l10n.emptyNoteBody,
        style: AppTheme.ui(
          size: AppTokens.textMeta,
          color: AppTokens.inkMuted,
          height: 1.5,
        ),
      );
    }

    return MarkdownBody(
      data: prepared,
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
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final logicalMax = (widget.width ?? 420.0).clamp(280.0, 720.0);
        final targetCacheWidth = (logicalMax * dpr).round().clamp(320, 1600);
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
              cacheWidth: targetCacheWidth,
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
        a:
            AppTheme.ui(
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

class _EditorToolChip extends StatelessWidget {
  const _EditorToolChip({
    required this.label,
    required this.onTap,
    this.isSignal = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool isSignal;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: AppTokens.space1),
      child: Center(
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: AppTokens.canvas,
              borderRadius: BorderRadius.circular(AppTokens.radiusXs),
              border: Border.all(
                color: isSignal
                    ? AppTokens.signalRec.withValues(alpha: 0.6)
                    : AppTokens.border,
                width: 1,
              ),
            ),
            child: Text(
              label,
              style: AppTheme.mono(
                size: 10,
                color: isSignal ? AppTokens.signalRec : AppTokens.inkSecondary,
              ),
            ),
          ),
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
    this.qualificationNote,
    this.onRetype,
    this.onRemove,
  });

  final IconData directionIcon;
  final String relationLabel;
  final String targetLabel;
  final String? qualificationNote;
  final bool isSignal;
  final VoidCallback onTap;
  final ValueChanged<String>? onRetype;
  final VoidCallback? onRemove;

  static const List<String> _retypeChoices = <String>[
    'parent',
    'child',
    'basis',
    'cause',
    'exception',
    'contrast',
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: AppTokens.space2,
        ),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppTokens.border, width: 1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  directionIcon,
                  size: 13,
                  color: isSignal ? AppTokens.signalRec : AppTokens.inkMuted,
                ),
                const SizedBox(width: AppTokens.space2),
                Text(
                  relationLabel,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: FontWeight.w500,
                    color: isSignal
                        ? AppTokens.signalRec
                        : AppTokens.inkSecondary,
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
                if (onRemove != null || onRetype != null) ...[
                  const SizedBox(width: AppTokens.space1),
                  PopupMenuButton<String>(
                    tooltip: l10n.changeLinkTypeTooltip,
                    color: AppTokens.overlay,
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                      side: const BorderSide(
                        color: AppTokens.borderStrong,
                        width: 1,
                      ),
                    ),
                    onSelected: (value) {
                      if (value == '__remove__') {
                        onRemove?.call();
                      } else {
                        onRetype?.call(value);
                      }
                    },
                    itemBuilder: (context) => <PopupMenuEntry<String>>[
                      if (onRetype != null)
                        for (final type in _retypeChoices)
                          PopupMenuItem<String>(
                            value: type,
                            height: 30,
                            child: Text(
                              localizedRelationLabel(l10n, type),
                              style: AppTheme.ui(
                                size: AppTokens.textKicker,
                                color: AppTokens.inkPrimary,
                              ),
                            ),
                          ),
                      if (onRetype != null && onRemove != null)
                        const PopupMenuDivider(height: 1),
                      if (onRemove != null)
                        PopupMenuItem<String>(
                          value: '__remove__',
                          height: 30,
                          child: Text(
                            l10n.removeLinkTooltip,
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.signalRec,
                            ),
                          ),
                        ),
                    ],
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        LucideIcons.ellipsisVertical,
                        size: 13,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (qualificationNote != null &&
                qualificationNote!.trim().isNotEmpty) ...[
              const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.only(left: 21),
                child: Text(
                  '— $qualificationNote',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
