import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:livemd_flutter/livemd_flutter.dart';
import 'package:path/path.dart' as p;

import '../core/bridge/generated/api/plugin_api.dart' as plugin_bridge;
import '../graph/graph_models.dart';
import '../l10n/app_localizations.dart';
import '../l10n/relation_labels.dart';
import '../state/note_tab_state.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/markdown_parser.dart';
import '../vault/models.dart';
import '../vault/vault_scanner.dart';
import 'local_graph.dart';
import 'plugin_manager.dart';
import 'workspace/note_properties.dart';
import 'markdown_editing_controller.dart';

part 'note_drawer_blocks.dart';

/// Right-hand (desktop/tablet) or bottom-sheet (phone) reading and
/// quick-edit drawer for the selected concept node.
class NoteDrawer extends StatefulWidget {
  const NoteDrawer({
    required this.controller,
    this.width = 368,
    this.isBottomSheet = false,
    this.isExpanded = false,
    this.onToggleExpand,
    this.tabId,
    this.tabStateStore,
    super.key,
  });

  final WorkspaceController controller;
  final double? width;
  final bool isBottomSheet;
  final bool isExpanded;
  final VoidCallback? onToggleExpand;
  final String? tabId;
  final NoteTabStateStore? tabStateStore;

  @override
  State<NoteDrawer> createState() => NoteDrawerState();
}

class NoteDrawerState extends State<NoteDrawer> {
  final MarkdownEditingController _editorController =
      MarkdownEditingController();
  final UndoHistoryController _sourceUndoController = UndoHistoryController();
  final LiveMarkdownController _liveController = LiveMarkdownController();
  final ScrollController _readerScrollController = ScrollController();
  final TextEditingController _findController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final TextEditingController _relationTypeController = TextEditingController(
    text: 'basis',
  );
  final TextEditingController _relationTargetController =
      TextEditingController();
  final TextEditingController _relationNoteController = TextEditingController();

  String? _loadedNoteId;
  String? _loadedTabKey;
  int _lastHandledJumpNonce = 0;
  String _preservedFrontmatter = '';
  bool _showRawFrontmatter = false;
  bool _wasEditing = false;
  bool _liveMode = true;
  late bool _lastDefaultLivePreview;
  int? _slashStartOffset;
  String _slashQuery = '';
  int _activeSlashIndex = 0;
  bool _isSaving = false;
  bool _hasUnsavedChanges = false;
  bool _isSyncingControllers = false;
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

  String? _effectiveTabKey(String? noteId) => widget.tabId ?? noteId;

  void _saveTabViewState(String? key) {
    final store = widget.tabStateStore;
    if (store == null || key == null) return;
    final state = store.ensure(key);
    state
      ..liveMode = _liveMode
      ..showRawFrontmatter = _showRawFrontmatter
      ..selection = _activeSelection;
    if (_readerScrollController.hasClients) {
      state.scrollOffset = _readerScrollController.offset;
    }
  }

  @override
  void initState() {
    super.initState();
    _lastDefaultLivePreview = widget.controller.defaultLivePreview;
    _liveMode = _lastDefaultLivePreview;
    _editorController.addListener(_onSourceControllerChanged);
    _liveController.addListener(_onLiveControllerChanged);
    _relationTargetController.addListener(_onRelationTargetChanged);
    _syncEditorText();
  }

  @override
  void didUpdateWidget(covariant NoteDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller.defaultLivePreview != _lastDefaultLivePreview) {
      _lastDefaultLivePreview = widget.controller.defaultLivePreview;
      _setLiveMode(_lastDefaultLivePreview);
    }
    _syncEditorText();
  }

  @override
  void dispose() {
    _saveTabViewState(_loadedTabKey);
    _flushPendingChanges();
    _editorController.removeListener(_onSourceControllerChanged);
    _liveController.removeListener(_onLiveControllerChanged);
    _relationTargetController.removeListener(_onRelationTargetChanged);
    _editorController.dispose();
    _sourceUndoController.dispose();
    _liveController.dispose();
    _readerScrollController.dispose();
    _findController.dispose();
    _replaceController.dispose();
    _relationTypeController.dispose();
    _relationTargetController.dispose();
    _relationNoteController.dispose();
    super.dispose();
  }

  Future<void>? _pendingFlush;

  /// In-flight flush future started when switching notes or disposing with
  /// unsaved edits.
  Future<void>? get pendingFlush => _pendingFlush;

  void _flushPendingChanges() {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = null;
    final pendingNoteId = _loadedNoteId;
    if (!_hasUnsavedChanges || pendingNoteId == null || _isSaving) return;
    final pendingContent = _composeFullDocument();
    _hasUnsavedChanges = false;
    final future = widget.controller.saveNoteById(
      pendingNoteId,
      pendingContent,
      exitEditMode: false,
    );
    _pendingFlush = future;
    unawaited(future);
  }

  void _loadBothControllers(String nextText, {TextSelection? selection}) {
    final targetSelection =
        selection ?? TextSelection.collapsed(offset: nextText.length);
    _isSyncingControllers = true;
    try {
      if (_editorController.text != nextText ||
          _editorController.selection != targetSelection) {
        _editorController.value = TextEditingValue(
          text: nextText,
          selection: targetSelection,
        );
      }
      if (_liveController.text != nextText ||
          _liveController.selection != targetSelection) {
        _liveController.setText(
          nextText,
          selection: targetSelection,
          addToHistory: false,
        );
      }
    } finally {
      _isSyncingControllers = false;
    }
  }

  void _setLiveMode(bool nextLiveMode) {
    if (_liveMode == nextLiveMode) return;
    final currentText = _activeText;
    final currentSelection = _activeSelection;
    final clampedSelection = currentSelection.isValid
        ? TextSelection(
            baseOffset: currentSelection.baseOffset.clamp(
              0,
              currentText.length,
            ),
            extentOffset: currentSelection.extentOffset.clamp(
              0,
              currentText.length,
            ),
          )
        : TextSelection.collapsed(offset: currentText.length);

    _isSyncingControllers = true;
    try {
      if (nextLiveMode) {
        if (_liveController.text != currentText ||
            _liveController.selection != clampedSelection) {
          _liveController.setText(
            currentText,
            selection: clampedSelection,
            addToHistory: false,
          );
        }
      } else {
        if (_editorController.text != currentText ||
            _editorController.selection != clampedSelection) {
          _editorController.value = TextEditingValue(
            text: currentText,
            selection: clampedSelection,
          );
        }
      }
    } finally {
      _isSyncingControllers = false;
    }

    setState(() => _liveMode = nextLiveMode);
  }

  void _syncEditorText() {
    final node = widget.controller.selectedNode;
    final note = node?.note;
    if (note == null) {
      _saveTabViewState(_loadedTabKey);
      _flushPendingChanges();
      _loadedNoteId = null;
      _loadedTabKey = null;
      _preservedFrontmatter = '';
      _hasUnsavedChanges = false;
      return;
    }

    final nextTabKey = _effectiveTabKey(note.id);
    final noteChanged = _loadedNoteId != note.id || _loadedTabKey != nextTabKey;
    final enteringEdit = widget.controller.isEditing && !_wasEditing;
    final exitingEdit = !widget.controller.isEditing && _wasEditing;
    _wasEditing = widget.controller.isEditing;
    if (noteChanged || !widget.controller.isEditing || enteringEdit) {
      if (noteChanged || exitingEdit) {
        _saveTabViewState(_loadedTabKey);
        _flushPendingChanges();
      } else {
        _autoSaveTimer?.cancel();
        _autoSaveTimer = null;
      }
      _loadedNoteId = note.id;
      _loadedTabKey = nextTabKey;
      final savedState = nextTabKey == null
          ? null
          : widget.tabStateStore?.get(nextTabKey);
      if (noteChanged && savedState != null) {
        _showRawFrontmatter = savedState.showRawFrontmatter;
        if (savedState.liveMode != null) {
          _liveMode = savedState.liveMode!;
        }
      }
      final (fm, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
      _preservedFrontmatter = fm;
      final nextText = _showRawFrontmatter ? note.rawContent : body;
      final savedSelection = savedState?.selection;
      final restoredSelection =
          (noteChanged && savedSelection != null && savedSelection.isValid)
          ? TextSelection(
              baseOffset: savedSelection.baseOffset.clamp(0, nextText.length),
              extentOffset: savedSelection.extentOffset.clamp(
                0,
                nextText.length,
              ),
            )
          : null;
      _loadBothControllers(nextText, selection: restoredSelection);
      if (noteChanged && savedState != null && savedState.scrollOffset > 0) {
        final targetOffset = savedState.scrollOffset;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _readerScrollController.hasClients) {
            final max = _readerScrollController.position.maxScrollExtent;
            _readerScrollController.jumpTo(targetOffset.clamp(0.0, max));
          }
        });
      }
      _hasUnsavedChanges = false;
      _wikilinkStartOffset = null;
      _wikilinkQuery = '';
      _slashStartOffset = null;
      _slashQuery = '';
    }
    _handlePendingJumpIfNeeded(note, widget.controller);
  }

  void _handlePendingJumpIfNeeded(
    NoteDocument? note,
    WorkspaceController controller,
  ) {
    if (note == null) return;
    final nonce = controller.jumpRequestNonce;
    if (nonce == 0 || nonce == _lastHandledJumpNonce) return;
    final targetLine = controller.pendingJumpLine;
    final targetHeading = controller.pendingJumpHeading;
    if (targetLine == null && targetHeading == null) return;
    _lastHandledJumpNonce = nonce;
    controller.clearPendingJump();

    final text = _activeText;
    final lines = text.split('\n');
    int? resolvedLineIndex;
    if (targetLine != null && targetLine > 0) {
      resolvedLineIndex = (targetLine - 1).clamp(0, lines.length - 1);
    } else if (targetHeading != null && targetHeading.isNotEmpty) {
      final needle = targetHeading.trim().toLowerCase();
      for (var i = 0; i < lines.length; i++) {
        final match = RegExp(
          r'^\s{0,3}#{1,6}\s+(.+?)\s*#*\s*$',
        ).firstMatch(lines[i]);
        if (match != null && match.group(1)!.trim().toLowerCase() == needle) {
          resolvedLineIndex = i;
          break;
        }
      }
    }
    if (resolvedLineIndex == null) return;

    var charOffset = 0;
    for (var i = 0; i < resolvedLineIndex; i++) {
      charOffset += lines[i].length + 1;
    }
    final clampedOffset = charOffset.clamp(0, text.length);
    final selection = TextSelection.collapsed(offset: clampedOffset);
    if (controller.isEditing) {
      _setActiveValue(text, selection);
    } else {
      final ratio = lines.length <= 1
          ? 0.0
          : (resolvedLineIndex / (lines.length - 1)).clamp(0.0, 1.0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _readerScrollController.hasClients) {
          final max = _readerScrollController.position.maxScrollExtent;
          _readerScrollController.jumpTo((max * ratio).clamp(0.0, max));
        }
      });
    }
  }

  /// Imports [sourcePath] into `attachments/` and inserts an Obsidian image
  /// embed `![[attachments/<file>]]` at the current cursor position.
  Future<bool> insertImageFromPath(String sourcePath) async {
    final rel = await widget.controller.importAttachmentFile(sourcePath);
    if (rel == null || !mounted) return false;
    final embed = '![[$rel]]';
    final text = _activeText;
    final sel = _activeSelection;
    final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final end = sel.isValid ? sel.end.clamp(start, text.length) : text.length;
    final nextText = text.replaceRange(start, end, embed);
    final caret = start + embed.length;
    _setActiveValue(nextText, TextSelection.collapsed(offset: caret));
    _hasUnsavedChanges = true;
    await _saveEdit(exitEditMode: false);
    return true;
  }

  String get _activeText =>
      _liveMode ? _liveController.text : _editorController.text;

  TextSelection get _activeSelection =>
      _liveMode ? _liveController.selection : _editorController.selection;

  void _setActiveValue(String text, TextSelection selection) {
    if (_liveMode) {
      _liveController.setValue(
        TextEditingValue(text: text, selection: selection),
      );
    } else {
      _editorController.value = TextEditingValue(
        text: text,
        selection: selection,
      );
    }
  }

  String _composeFullDocument() {
    if (_showRawFrontmatter) return _activeText;
    return '$_preservedFrontmatter$_activeText';
  }

  void _onSourceControllerChanged() {
    if (_isSyncingControllers || _liveMode) return;
    _onEditorChanged();
  }

  void _onLiveControllerChanged() {
    if (_isSyncingControllers || !_liveMode) return;
    _onEditorChanged();
  }

  void _onEditorChanged() {
    if (_isSyncingControllers || !widget.controller.isEditing) return;

    // 1. Detect active unclosed `[[query` and `/slash` at cursor.
    final text = _activeText;
    final sel = _activeSelection;
    int? nextStart;
    String nextQuery = '';
    int? nextSlashStart;
    String nextSlashQuery = '';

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
      if (nextStart == null) {
        final slashMatch = RegExp(r'(^|[\s])/([^\s/]*)$').firstMatch(before);
        if (slashMatch != null) {
          nextSlashQuery = slashMatch.group(2) ?? '';
          nextSlashStart = cursor - nextSlashQuery.length - 1;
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
        nextSlashStart != _slashStartOffset ||
        nextSlashQuery != _slashQuery ||
        dirty != _hasUnsavedChanges) {
      setState(() {
        _wikilinkStartOffset = nextStart;
        _wikilinkQuery = nextQuery;
        _slashStartOffset = nextSlashStart;
        _slashQuery = nextSlashQuery;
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
      final names = <String>[
        node.label.toLowerCase(),
        ...?node.note?.aliases.map((alias) => alias.toLowerCase()),
      ];
      if (names.any((name) => name.startsWith(q))) {
        prefix.add(node);
      } else if (names.any((name) => name.contains(q))) {
        contains.add(node);
      }
    }
    return <GraphNode>[
      ...prefix,
      ...contains,
    ].take(limit).toList(growable: false);
  }

  void _applyWikilinkSuggestion(({String label, String insert}) target) {
    final start = _wikilinkStartOffset;
    final sel = _activeSelection;
    if (start == null || !sel.isValid) return;

    final text = _activeText;
    final cursor = sel.baseOffset.clamp(start, text.length);
    final replacement = '[[${target.insert}]]';
    final updated = text.replaceRange(start, cursor, replacement);
    final nextCursor = start + replacement.length;

    _setActiveValue(updated, TextSelection.collapsed(offset: nextCursor));
  }

  List<({String label, String insert})> _linkSuggestions(
    String query, {
    int limit = 6,
  }) {
    final trimmed = query.trim();
    if (!trimmed.contains('#')) {
      return _matchingConcepts(trimmed, limit: limit)
          .map((node) => (label: node.label, insert: node.label))
          .toList(growable: false);
    }
    final hashIndex = trimmed.indexOf('#');
    final noteQuery = trimmed.substring(0, hashIndex).trim();
    final afterHash = trimmed.substring(hashIndex + 1);
    final vaultWide = noteQuery.isEmpty && afterHash.startsWith('#');
    final sectionQuery = (vaultWide ? afterHash.substring(1) : afterHash)
        .trim();
    final isBlock = sectionQuery.startsWith('^');
    final needle = (isBlock ? sectionQuery.substring(1) : sectionQuery)
        .toLowerCase();
    final notes = <NoteDocument>[];
    if (noteQuery.isEmpty) {
      final current = widget.controller.selectedNode?.note;
      if (current != null) notes.add(current);
      if (vaultWide) {
        for (final note in widget.controller.snapshot.notes) {
          if (current == null || note.relativePath != current.relativePath) {
            notes.add(note);
          }
        }
      }
    } else {
      final nodeId = widget.controller.graph.findNodeByQuery(noteQuery);
      final note = nodeId == null
          ? null
          : widget.controller.graph.nodes[nodeId]?.note;
      if (note != null) notes.add(note);
    }
    final sameNoteOnly = noteQuery.isEmpty && !vaultWide;
    final results = <({String label, String insert})>[];
    for (final note in notes) {
      final rawLines = note.body.split('\n');
      var inCodeFence = false;
      for (final rawLine in rawLines) {
        final trimmedLine = rawLine.trim();
        if (trimmedLine.startsWith('```') || trimmedLine.startsWith('~~~')) {
          inCodeFence = !inCodeFence;
          continue;
        }
        if (inCodeFence) continue;
        if (isBlock) {
          final match = RegExp(r'\^([A-Za-z0-9-]+)\s*$').firstMatch(rawLine);
          if (match == null) continue;
          final id = match.group(1)!;
          if (needle.isEmpty || id.toLowerCase().contains(needle)) {
            final prefix = sameNoteOnly ? '#^' : '${note.title}#^';
            results.add((label: '^$id', insert: '$prefix$id'));
          }
        } else {
          final match = RegExp(r'^#{1,6}\s+(.+)$').firstMatch(trimmedLine);
          if (match == null) continue;
          final heading = match.group(1)!.trim();
          if (needle.isEmpty || heading.toLowerCase().contains(needle)) {
            results.add((
              label: sameNoteOnly ? heading : '${note.title} › $heading',
              insert: sameNoteOnly ? '#$heading' : '${note.title}#$heading',
            ));
          }
        }
        if (results.length >= limit) break;
      }
      if (results.length >= limit) break;
    }
    return results.take(limit).toList(growable: false);
  }

  void _insertSnippet(String snippet, {int cursorOffsetFromEnd = 0}) {
    final text = _activeText;
    final sel = _activeSelection;
    final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final end = sel.isValid ? sel.end.clamp(0, text.length) : text.length;

    final updated = text.replaceRange(start, end, snippet);
    final nextCursor = (start + snippet.length - cursorOffsetFromEnd).clamp(
      0,
      updated.length,
    );

    _setActiveValue(updated, TextSelection.collapsed(offset: nextCursor));
  }

  /// Public toolbar hooks used by the mobile shell's editor toolbar.
  void toolbarInsertLink() => _insertSnippet('[[');

  void toolbarInsertTask() => _insertSnippet('- [ ] ');

  void toolbarInsertCallout() => _insertSnippet('> [!note] ');

  void toolbarInsertBold() {
    final text = _activeText;
    final sel = _activeSelection;
    if (sel.isValid && !sel.isCollapsed) {
      final selected = text.substring(sel.start, sel.end);
      final updated = text.replaceRange(sel.start, sel.end, '**$selected**');
      _setActiveValue(
        updated,
        TextSelection.collapsed(offset: sel.start + selected.length + 4),
      );
    } else {
      _insertSnippet('****', cursorOffsetFromEnd: 2);
    }
  }

  void toolbarOpenFind() => setState(() => _isFindOpen = true);

  void toolbarUndo() {
    if (_liveMode) {
      _liveController.undo();
    } else {
      _sourceUndoController.undo();
    }
  }

  void toolbarRedo() {
    if (_liveMode) {
      _liveController.redo();
    } else {
      _sourceUndoController.redo();
    }
  }

  void toolbarToggleMode() => _setLiveMode(!_liveMode);

  void toolbarInsertAtCursor(String snippet) => _insertSnippet(snippet);

  void _applySlashCommand(String snippet) {
    final start = _slashStartOffset;
    final sel = _activeSelection;
    if (start == null || !sel.isValid) return;
    final text = _activeText;
    final cursor = sel.baseOffset.clamp(start, text.length);
    final updated = text.replaceRange(start, cursor, snippet);
    final nextCursor = start + snippet.length;
    setState(() {
      _slashStartOffset = null;
      _slashQuery = '';
    });
    _setActiveValue(updated, TextSelection.collapsed(offset: nextCursor));
  }

  List<({String label, String snippet})> _slashCommands(AppLocalizations l10n) {
    final all = <({String label, String snippet})>[
      (label: l10n.slashHeading1, snippet: '# '),
      (label: l10n.slashHeading2, snippet: '## '),
      (label: l10n.slashBulletList, snippet: '- '),
      (label: l10n.slashNumberedList, snippet: '1. '),
      (label: l10n.slashTaskList, snippet: '- [ ] '),
      (label: l10n.slashQuote, snippet: '> '),
      (label: l10n.slashCallout, snippet: '> [!note] '),
      (label: l10n.slashCodeBlock, snippet: '```\n\n```'),
      (label: l10n.slashTable, snippet: '| A | B |\n| --- | --- |\n|  |  |'),
      (label: l10n.slashDivider, snippet: '---'),
      (label: l10n.slashInternalLink, snippet: '[['),
    ];
    final q = _slashQuery.trim().toLowerCase();
    if (q.isEmpty) return all.take(6).toList(growable: false);
    return all
        .where((item) => item.label.toLowerCase().contains(q))
        .take(6)
        .toList(growable: false);
  }

  void _onDropNote(NoteDocument note) {
    _insertSnippet('[[${note.title}]]');
  }

  void _toggleRawFrontmatter() {
    final fullDoc = _composeFullDocument();
    final (fm, body) = MarkdownNoteParser.splitFrontmatter(fullDoc);
    setState(() {
      _preservedFrontmatter = fm;
      _showRawFrontmatter = !_showRawFrontmatter;
      final nextText = _showRawFrontmatter ? fullDoc : body;
      _loadBothControllers(nextText);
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
    final text = widget.controller.isEditing ? _activeText : note.body;
    return text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;
  }

  void _findNext() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final text = _activeText;
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final selection = _activeSelection;
    final start = selection.isValid ? selection.end.clamp(0, text.length) : 0;
    var index = lowerText.indexOf(lowerQuery, start);
    if (index == -1 && start > 0) {
      index = lowerText.indexOf(lowerQuery);
    }
    if (index == -1) return;
    _setActiveValue(
      text,
      TextSelection(baseOffset: index, extentOffset: index + query.length),
    );
  }

  void _replaceOne() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final selection = _activeSelection;
    if (selection.isValid &&
        !selection.isCollapsed &&
        selection.end - selection.start == query.length) {
      _setActiveValue(
        _activeText.replaceRange(
          selection.start,
          selection.end,
          _replaceController.text,
        ),
        TextSelection.collapsed(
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
    final updated = _activeText.replaceAll(pattern, _replaceController.text);
    _setActiveValue(updated, TextSelection.collapsed(offset: updated.length));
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
    final isFullTab = !widget.isBottomSheet && widget.width == double.infinity;

    Widget body = node == null
        ? _buildEmptySelection()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(node, controller),
              const Divider(),
              Expanded(
                child: AnimatedSwitcher(
                  duration: AppTokens.duration(
                    AppTokens.motionMicro,
                    reducedMotion: controller.reducedMotion,
                  ),
                  switchInCurve: AppTokens.curveStandard,
                  child: controller.isEditing && node.note != null
                      ? KeyedSubtree(
                          key: ValueKey<String>('edit-${node.id}'),
                          child: _buildEditor(),
                        )
                      : KeyedSubtree(
                          key: ValueKey<String>('read-${node.id}'),
                          child: _buildReader(node, controller),
                        ),
                ),
              ),
            ],
          );

    if (isFullTab) {
      body = Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: body,
        ),
      );
    }

    return Container(
      width: widget.isBottomSheet ? double.infinity : widget.width,
      decoration: BoxDecoration(
        color: isFullTab ? AppTokens.canvas : AppTokens.surface,
        borderRadius: widget.isBottomSheet
            ? const BorderRadius.vertical(
                top: Radius.circular(AppTokens.radiusLg),
              )
            : null,
        border: widget.isBottomSheet
            ? Border(
                top: BorderSide(color: AppTokens.borderStrong, width: 1),
              )
            : isFullTab
            ? null
            : Border(left: BorderSide(color: AppTokens.border, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.isBottomSheet)
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: AppTokens.space2),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTokens.borderStrong,
                  borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                ),
              ),
            ),
          Expanded(child: body),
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
            Icon(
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
                  child: Padding(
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
                    child: Padding(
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
                      _loadBothControllers(
                        _showRawFrontmatter ? node.note!.rawContent : body,
                      );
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
                  child: Padding(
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
        ? _linkSuggestions(_wikilinkQuery)
        : const <({String label, String insert})>[];
    final slashCommands = _slashStartOffset != null
        ? _slashCommands(l10n)
        : const <({String label, String snippet})>[];
    final clampedSlash = slashCommands.isEmpty
        ? 0
        : _activeSlashIndex.clamp(0, slashCommands.length - 1);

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
        if (suggestions.isEmpty && slashCommands.isNotEmpty) ...{
          const SingleActivator(LogicalKeyboardKey.tab): () {
            _applySlashCommand(slashCommands[clampedSlash].snippet);
          },
          const SingleActivator(LogicalKeyboardKey.arrowDown): () {
            setState(() {
              _activeSlashIndex = (clampedSlash + 1) % slashCommands.length;
            });
          },
          const SingleActivator(LogicalKeyboardKey.arrowUp): () {
            setState(() {
              _activeSlashIndex =
                  (clampedSlash - 1 + slashCommands.length) %
                  slashCommands.length;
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
                    child: Padding(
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
                  label: l10n.editorModeLive,
                  isSignal: _liveMode,
                  onTap: () => _setLiveMode(true),
                ),
                _EditorToolChip(
                  label: l10n.editorModeSource,
                  isSignal: !_liveMode,
                  onTap: () => _setLiveMode(false),
                ),
                const SizedBox(width: AppTokens.space1),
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

          if (slashCommands.isNotEmpty) ...[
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
                      '/',
                      style: AppTheme.mono(
                        size: AppTokens.textMeta,
                        color: AppTokens.signalRec,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  for (var i = 0; i < slashCommands.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: AppTokens.space2),
                      child: Center(
                        child: InkWell(
                          onTap: () =>
                              _applySlashCommand(slashCommands[i].snippet),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.space2,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: i == clampedSlash
                                  ? AppTokens.accentPrimary
                                  : AppTokens.canvas,
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusXs,
                              ),
                              border: Border.all(
                                color: i == clampedSlash
                                    ? AppTokens.accentPrimary
                                    : AppTokens.borderStrong,
                                width: 1,
                              ),
                            ),
                            child: Text(
                              slashCommands[i].label,
                              style: AppTheme.ui(
                                size: AppTokens.textMeta,
                                weight: FontWeight.w500,
                                color: i == clampedSlash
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
            child: DragTarget<NoteDocument>(
              onWillAcceptWithDetails: (_) => true,
              onAcceptWithDetails: (details) => _onDropNote(details.data),
              builder: (context, candidates, rejected) {
                return Container(
                  color: candidates.isNotEmpty
                      ? AppTokens.elevated
                      : Colors.transparent,
                  child: _liveMode
                      ? LiveMarkdownEditor(
                          controller: _liveController,
                          padding: const EdgeInsets.all(AppTokens.space3),
                          autofocus: false,
                          onWikiLinkTap: (target, alias) {
                            widget.controller.navigateToWikilink(target);
                          },
                          imageResolver: (destination) {
                            final notePath =
                                widget
                                    .controller
                                    .selectedNode
                                    ?.note
                                    ?.absolutePath ??
                                '';
                            final file = _resolveLocalImage(
                              destination,
                              widget.controller.snapshot.rootPath,
                              notePath,
                            );
                            if (file != null) return FileImage(file);
                            return defaultLiveMarkdownImageResolver(
                              destination,
                            );
                          },
                          theme: LiveMarkdownThemeData(
                            bodyStyle: AppTheme.ui(
                              size: 15,
                              color: AppTokens.inkPrimary,
                              height: 1.6,
                            ),
                            linkStyle:
                                AppTheme.ui(
                                  size: 15,
                                  color: AppTokens.inkPrimary,
                                  height: 1.6,
                                ).copyWith(
                                  decoration: TextDecoration.underline,
                                  decorationColor: AppTokens.borderStrong,
                                ),
                            codeStyle: AppTheme.mono(
                              size: AppTokens.textMeta,
                              color: AppTokens.inkPrimary,
                            ),
                            codeBlockDecoration: BoxDecoration(
                              color: AppTokens.canvas,
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusXs,
                              ),
                              border: Border.all(
                                color: AppTokens.border,
                                width: 1,
                              ),
                            ),
                            appearance: LiveMarkdownAppearance(
                              syntaxColor: AppTokens.inkMuted,
                              highlightColor: AppTokens.signalRec.withValues(
                                alpha: 0.2,
                              ),
                              quoteColor: AppTokens.borderStrong,
                              taskColor: AppTokens.inkPrimary,
                              calloutAccentColor: AppTokens.signalRec,
                              calloutBackgroundColor: AppTokens.surface,
                              calloutBorderRadius: BorderRadius.all(
                                Radius.circular(AppTokens.radiusXs),
                              ),
                            ),
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.all(AppTokens.space3),
                          child: TextField(
                            controller: _editorController,
                            undoController: _sourceUndoController,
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
                              contentPadding: const EdgeInsets.all(
                                AppTokens.space3,
                              ),
                            ),
                          ),
                        ),
                );
              },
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
      controller: _readerScrollController,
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
    final body = node.note?.body ?? '';
    if (body.trim().isEmpty) {
      return Text(
        l10n.emptyNoteBody,
        style: AppTheme.ui(
          size: AppTokens.textMeta,
          color: AppTokens.inkMuted,
          height: 1.5,
        ),
      );
    }
    final blocks = _buildReadingBlocks(node, controller, l10n, body, depth: 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...blocks,
        _InlineBacklinksSection(node: node, controller: controller, l10n: l10n),
      ],
    );
  }

  List<Widget> _buildReadingBlocks(
    GraphNode node,
    WorkspaceController controller,
    AppLocalizations l10n,
    String body, {
    required int depth,
  }) {
    final lines = body.split('\n');
    final widgets = <Widget>[];
    final buffer = <String>[];
    var inFence = false;

    void flush() {
      if (buffer.isEmpty) return;
      final chunk = buffer.join('\n');
      buffer.clear();
      if (chunk.trim().isEmpty) return;
      widgets.add(
        _buildPreparedMarkdownBody(
          node,
          controller,
          l10n,
          _prepareMarkdownForReading(chunk, controller.snapshot.rootPath),
        ),
      );
    }

    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trimLeft();
      if (!inFence &&
          (trimmed.startsWith('```') || trimmed.startsWith('~~~'))) {
        flush();
        final fence = trimmed.startsWith('```') ? '```' : '~~~';
        final language = trimmed.substring(3).trim();
        final codeLines = <String>[];
        i += 1;
        while (i < lines.length && !lines[i].trimLeft().startsWith(fence)) {
          codeLines.add(lines[i]);
          i += 1;
        }
        if (i < lines.length) i += 1;
        if (language.toLowerCase() == 'query') {
          widgets.add(
            _ReadingQueryEmbed(
              controller: controller,
              query: codeLines.join('\n').trim(),
              l10n: l10n,
              onOpen: (path) =>
                  controller.openNoteByPath(path, openDrawer: true),
            ),
          );
        } else if (language.isNotEmpty &&
            controller.hasPluginCodeBlock(language)) {
          widgets.add(
            _ReadingPluginCodeBlock(
              controller: controller,
              language: language,
              code: codeLines.join('\n'),
              notePath: controller.selectedNode?.note?.relativePath ?? '',
              copyLabel: l10n.copyCode,
            ),
          );
        } else {
          widgets.add(
            _ReadingCodeBlock(
              code: codeLines.join('\n'),
              language: language,
              copyLabel: l10n.copyCode,
            ),
          );
        }
        continue;
      }
      if (!inFence) {
        final calloutMatch = RegExp(
          r'^>\s*\[!([A-Za-z0-9_-]+)\]([+-]?)\s*(.*)$',
        ).firstMatch(trimmed);
        if (calloutMatch != null) {
          flush();
          final type = calloutMatch.group(1)!.toLowerCase();
          final titleRaw = calloutMatch.group(3)!.trim();
          final calloutLines = <String>[];
          i += 1;
          while (i < lines.length && lines[i].trimLeft().startsWith('>')) {
            final quoted = lines[i].trimLeft().substring(1);
            calloutLines.add(
              quoted.startsWith(' ') ? quoted.substring(1) : quoted,
            );
            i += 1;
          }
          final calloutBody = calloutLines.join('\n');
          widgets.add(
            _ReadingCallout(
              type: type,
              foldMarker: calloutMatch.group(2) ?? '',
              title: titleRaw.isEmpty
                  ? type[0].toUpperCase() + type.substring(1)
                  : titleRaw,
              child: calloutBody.trim().isEmpty
                  ? const SizedBox.shrink()
                  : _buildPreparedMarkdownBody(
                      node,
                      controller,
                      l10n,
                      _prepareMarkdownForReading(
                        calloutBody,
                        controller.snapshot.rootPath,
                      ),
                    ),
            ),
          );
          continue;
        }

        final embedMatch = RegExp(r'^!\[\[([^\]]+)\]\]$').firstMatch(trimmed);
        if (embedMatch != null && depth < 1) {
          flush();
          final inner = embedMatch.group(1)!.trim();
          final target = inner.split('|').first.split('#').first.trim();
          final isImage = RegExp(
            r'\.(png|jpe?g|webp|gif|bmp|svg)$',
            caseSensitive: false,
          ).hasMatch(target);
          if (isImage) {
            widgets.add(
              _buildPreparedMarkdownBody(
                node,
                controller,
                l10n,
                _prepareMarkdownForReading(
                  '![]($target)',
                  controller.snapshot.rootPath,
                ),
              ),
            );
          } else {
            final embedded = _findEmbeddedNote(controller, target);
            if (embedded != null) {
              widgets.add(
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(AppTokens.space3),
                  decoration: BoxDecoration(
                    color: AppTokens.canvas,
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    border: Border.all(color: AppTokens.border, width: 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        embedded.title,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          weight: FontWeight.w600,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: AppTokens.space2),
                      ..._buildReadingBlocks(
                        node,
                        controller,
                        l10n,
                        embedded.body,
                        depth: depth + 1,
                      ),
                    ],
                  ),
                ),
              );
            } else {
              widgets.add(
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(AppTokens.space2),
                  decoration: BoxDecoration(
                    color: AppTokens.canvas,
                    borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                    border: Border.all(color: AppTokens.border, width: 1),
                  ),
                  child: Text(
                    '![[${embedMatch.group(1)}]]',
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
              );
            }
          }
          i += 1;
          continue;
        }

        final taskMatch = RegExp(r'^(\s*)[-*+]\s+\[([ xX])\]\s+(.*)$')
            .firstMatch(line);
        if (taskMatch != null) {
          flush();
          final indent = taskMatch.group(1)!.length;
          final checked = taskMatch.group(2)!.toLowerCase() == 'x';
          final taskText = taskMatch.group(3)!;
          final lineIndex = i;
          widgets.add(
            _ReadingTaskRow(
              checkboxKey: ValueKey<String>('reading-task-$lineIndex'),
              checked: checked,
              indent: indent,
              text: taskText,
              child: _buildPreparedMarkdownBody(
                node,
                controller,
                l10n,
                _prepareMarkdownForReading(
                  taskText,
                  controller.snapshot.rootPath,
                ),
              ),
              onToggle: () async {
                final current = controller.selectedNode?.note;
                if (current == null) return;
                final (fm, body) = MarkdownNoteParser.splitFrontmatter(
                  current.rawContent,
                );
                final bodyLines = body.split('\n');
                if (lineIndex < 0 || lineIndex >= bodyLines.length) {
                  return;
                }
                final targetLine = bodyLines[lineIndex];
                final updatedLine = targetLine.replaceFirstMapped(
                  RegExp(r'\[([ xX])\]'),
                  (match) =>
                      match.group(1)!.toLowerCase() == 'x' ? '[ ]' : '[x]',
                );
                if (updatedLine == targetLine) return;
                bodyLines[lineIndex] = updatedLine;
                try {
                  await controller.saveSelectedNote(
                    '$fm${bodyLines.join('\n')}',
                    exitEditMode: false,
                  );
                } catch (err) {
                  if (mounted) {
                    setState(() => _saveError = '$err');
                  }
                }
              },
            ),
          );
          i += 1;
          continue;
        }
      }
      buffer.add(line);
      i += 1;
    }
    flush();
    return widgets;
  }

  Future<void> _openExternalUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return;
    }
    try {
      if (Platform.isLinux) {
        await Process.start('xdg-open', [uri.toString()]);
      } else if (Platform.isMacOS) {
        await Process.start('open', [uri.toString()]);
      } else if (Platform.isWindows) {
        await Process.start('cmd', ['/c', 'start', '', uri.toString()]);
      }
    } catch (_) {
      // Ignore launch failures in headless environments.
    }
  }

  NoteDocument? _findEmbeddedNote(
    WorkspaceController controller,
    String target,
  ) {
    final query = target.toLowerCase();
    for (final note in controller.snapshot.notes) {
      if (note.relativePath.toLowerCase() == query ||
          note.relativePath.toLowerCase() == '$query.md' ||
          note.title.toLowerCase() == query ||
          note.aliases.any((alias) => alias.toLowerCase() == query)) {
        return note;
      }
    }
    return null;
  }

  Widget _buildPreparedMarkdownBody(
    GraphNode node,
    WorkspaceController controller,
    AppLocalizations l10n,
    String prepared,
  ) {
    final note = node.note;
    return MarkdownBody(
      data: prepared,
      selectable: true,
      onTapLink: (text, href, title) {
        if (href == null || href.isEmpty) return;
        if (href.startsWith('graphink://note/')) {
          final target = Uri.decodeComponent(
            href.substring('graphink://note/'.length),
          );
          controller.navigateToWikilink(target);
        } else if (href.startsWith('http://') || href.startsWith('https://')) {
          unawaited(_openExternalUrl(href));
        }
      },
      imageBuilder: (uri, title, alt) {
        final file = _resolveLocalImage(
          uri.toString(),
          controller.snapshot.rootPath,
          note?.absolutePath ?? '',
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
                Icon(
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
        blockquoteDecoration: BoxDecoration(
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
