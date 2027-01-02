import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:livemd_flutter/livemd_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';

import '../core/bridge/generated/api/plugin_api.dart' as plugin_bridge;
import '../core/dictionary_lookup_coordinator.dart';
import '../core/dictionary_service.dart';
import '../core/file_viewer_registry.dart';
import '../core/markdown_table_editor.dart';
import '../core/mcp_service.dart';
import '../core/media_service.dart';
import '../core/module.dart';
import '../core/note_composer.dart';
import '../core/file_formats.dart';
import '../core/auto_pair.dart';
import '../core/note_lock_service.dart';
import '../core/mermaid_export.dart';
import '../core/note_exporter.dart';
import '../core/spellcheck_service.dart';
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
import 'dictionary_lookup_card.dart';
import 'local_graph.dart';
import 'version_history_dialog.dart';
import 'file_viewers.dart';
import 'latex_math.dart';
import 'media_player_view.dart';
import 'mermaid_diagram.dart';
import 'plugin_manager.dart';
import 'note_stats_dialog.dart';
import 'workspace/note_properties.dart';
import 'markdown_editing_controller.dart';
import 'responsive_utils.dart';

part 'note_drawer_blocks.dart';
part 'note_drawer_reader.dart';

/// Right-hand (desktop/tablet) or full-screen (phone) reading and
/// live-preview editing view for the selected concept node.
class NoteDrawer extends StatefulWidget {
  const NoteDrawer({
    required this.controller,
    this.width = 368,
    this.isBottomSheet = false,
    this.isExpanded = false,
    this.hideChromeHeader = false,
    this.onToggleExpand,
    this.tabId,
    this.tabStateStore,
    this.editorToolbarItems = const <EditorToolbarContribution>[],
    this.onNavigateBack,
    this.onNavigateForward,
    this.onRevealInExplorer,
    super.key,
  });

  final WorkspaceController controller;
  final double? width;
  final bool isBottomSheet;
  final bool isExpanded;
  final bool hideChromeHeader;
  final VoidCallback? onToggleExpand;
  final String? tabId;
  final NoteTabStateStore? tabStateStore;
  final List<EditorToolbarContribution> editorToolbarItems;
  final VoidCallback? onNavigateBack;
  final VoidCallback? onNavigateForward;
  final VoidCallback? onRevealInExplorer;

  @override
  State<NoteDrawer> createState() => NoteDrawerState();
}

class NoteDrawerState extends State<NoteDrawer> {
  final MarkdownEditingController _editorController =
      MarkdownEditingController();
  bool _focusMode = false;
  bool _typewriterMode = false;
  bool _autoPairEnabled = true;
  late UndoHistoryController _sourceUndoController;
  late LiveMarkdownController _liveController;
  final ScrollController _readerScrollController = ScrollController();
  final ScrollController _editorScrollController = ScrollController();
  final ValueNotifier<double> _editorScrollNotifier = ValueNotifier<double>(0);
  GlobalKey _titleBlockKey = GlobalKey();
  String? _titleBlockOwner;
  double _titleBlockHeight = 0;
  String? _lastTitleMeasureSignature;
  final FocusNode _editorFocusNode = FocusNode();
  final TextEditingController _inlineTitleController = TextEditingController();
  final FocusNode _inlineTitleFocusNode = FocusNode();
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
  int _editRevision = 0;
  bool _isRenamingTitle = false;
  bool _isSyncingControllers = false;
  bool _isAddingRelation = false;
  String _lastObservedText = '';
  TextSelection _lastObservedSelection = const TextSelection.collapsed(
    offset: 0,
  );
  bool _convertingPastedTable = false;
  bool _isFindOpen = false;
  bool? _connectionsExpanded;
  String? _saveError;
  Timer? _autoSaveTimer;
  final Set<String> _foldedHeadings = <String>{};
  final Map<String, bool> _foldedCallouts = <String, bool>{};

  // Dictionary lookup popover state.
  final GlobalKey _dictionaryStackKey = GlobalKey();
  final TextEditingController _dictionarySearchController =
      TextEditingController();
  final FocusNode _dictionarySearchFocus = FocusNode();
  DictionaryLookupResult? _dictionaryResult;
  Offset? _dictionaryAnchor;
  bool _dictionaryOpen = false;
  bool _dictionarySearchMode = false;
  int _dictionaryRequestId = 0;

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

  void _resetDocumentControllers() {
    _liveController.removeListener(_onLiveControllerChanged);
    _liveController.dispose();
    _sourceUndoController.dispose();
    _liveController = LiveMarkdownController();
    _sourceUndoController = UndoHistoryController();
    _liveController.addListener(_onLiveControllerChanged);
  }

  void _saveTabViewState(String? key) {
    final store = widget.tabStateStore;
    if (store == null || key == null) return;
    final state = store.ensure(key);
    state
      ..liveMode = _liveMode
      ..showRawFrontmatter = _showRawFrontmatter
      ..selection = _activeSelection;
    if (widget.controller.isEditing) {
      state.scrollOffset = _editorScrollController.hasClients
          ? _editorScrollController.offset
          : _editorScrollNotifier.value;
    } else if (_readerScrollController.hasClients) {
      state.scrollOffset = _readerScrollController.offset;
    }
  }

  @override
  void initState() {
    super.initState();
    _sourceUndoController = UndoHistoryController();
    _liveController = LiveMarkdownController();
    _lastDefaultLivePreview = widget.controller.defaultLivePreview;
    _liveMode = _lastDefaultLivePreview;
    _editorController.addListener(_onSourceControllerChanged);
    DictionaryLookupCoordinator.instance.register(_handleDictionaryCommand);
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
    _editorScrollController.dispose();
    _editorScrollNotifier.dispose();
    _editorFocusNode.dispose();
    _inlineTitleController.dispose();
    _inlineTitleFocusNode.dispose();
    _findController.dispose();
    _replaceController.dispose();
    _relationTypeController.dispose();
    _relationTargetController.dispose();
    _relationNoteController.dispose();
    _dictionarySearchController.dispose();
    _dictionarySearchFocus.dispose();
    DictionaryLookupCoordinator.instance.unregister(_handleDictionaryCommand);
    super.dispose();
  }

  Future<void>? _pendingFlush;

  /// Flushes any pending autosave before a vault-wide operation runs.
  /// Inserts dropped attachment embeds at the current editor selection.
  void insertDroppedAttachments(List<String> relativePaths) {
    if (relativePaths.isEmpty) return;
    final snippets = relativePaths
        .map((rel) {
          final lower = rel.toLowerCase();
          if (lower.endsWith('.pdf') ||
              lower.endsWith('.md') ||
              lower.endsWith('.csv')) {
            return '[[$rel]]';
          }
          return '![[$rel]]';
        })
        .join('\n');
    _insertSnippet('$snippets\n');
    _hasUnsavedChanges = true;
    unawaited(_saveEdit(exitEditMode: false));
  }

  void flushPendingChanges() {
    if (_hasUnsavedChanges && !_isSaving) {
      unawaited(_saveEdit(exitEditMode: false));
    }
  }

  /// In-flight flush future started when switching notes or disposing with
  /// unsaved edits.
  Future<void>? get pendingFlush => _pendingFlush;

  void _flushPendingChanges() {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = null;
    final pendingNoteId = _loadedNoteId;
    if (!_hasUnsavedChanges || pendingNoteId == null) return;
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
    _lastObservedText = nextText;
    _lastObservedSelection = targetSelection;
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
    final currentScroll = _editorScrollController.hasClients
        ? _editorScrollController.offset
        : _editorScrollNotifier.value;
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

    _editorScrollNotifier.value = currentScroll;
    _lastObservedText = currentText;
    _lastObservedSelection = clampedSelection;
    setState(() => _liveMode = nextLiveMode);
    if (currentScroll > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (!nextLiveMode && _editorScrollController.hasClients) {
          _editorScrollController.jumpTo(
            currentScroll.clamp(
              0.0,
              _editorScrollController.position.maxScrollExtent,
            ),
          );
        }
      });
    }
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
      _saveError = null;
      return;
    }

    final nextTabKey = _effectiveTabKey(note.id);
    final noteChanged = _loadedNoteId != note.id || _loadedTabKey != nextTabKey;
    final enteringEdit = widget.controller.isEditing && !_wasEditing;
    final exitingEdit = !widget.controller.isEditing && _wasEditing;
    final prevScrollOffset = enteringEdit && _readerScrollController.hasClients
        ? _readerScrollController.offset
        : exitingEdit
        ? (_editorScrollController.hasClients
              ? _editorScrollController.offset
              : _editorScrollNotifier.value)
        : 0.0;
    _wasEditing = widget.controller.isEditing;
    if (noteChanged || !widget.controller.isEditing || enteringEdit) {
      if (noteChanged || exitingEdit) {
        _saveTabViewState(_loadedTabKey);
        _flushPendingChanges();
      } else {
        _autoSaveTimer?.cancel();
        _autoSaveTimer = null;
      }
      if (noteChanged) {
        _resetDocumentControllers();
        _saveError = null;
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
          : enteringEdit && _activeSelection.isValid
          ? TextSelection(
              baseOffset: _activeSelection.baseOffset.clamp(0, nextText.length),
              extentOffset: _activeSelection.extentOffset.clamp(
                0,
                nextText.length,
              ),
            )
          : TextSelection.collapsed(offset: 0);
      _loadBothControllers(nextText, selection: restoredSelection);
      _reportMcpSelection();
      final targetOffset = noteChanged
          ? (savedState?.scrollOffset ?? 0.0)
          : prevScrollOffset;
      if (noteChanged || enteringEdit) {
        _editorScrollNotifier.value = targetOffset;
      }
      if (targetOffset > 0 || enteringEdit) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (targetOffset > 0) {
            final ctrl = widget.controller.isEditing
                ? _editorScrollController
                : _readerScrollController;
            if (ctrl.hasClients) {
              ctrl.jumpTo(
                targetOffset.clamp(0.0, ctrl.position.maxScrollExtent),
              );
            }
          }
          if (enteringEdit && !_inlineTitleFocusNode.hasFocus) {
            _editorFocusNode.requestFocus();
          }
        });
      }
      _hasUnsavedChanges = false;
      _wikilinkStartOffset = null;
      _wikilinkQuery = '';
      _activeSuggestionIndex = 0;
      _slashStartOffset = null;
      _slashQuery = '';
      _activeSlashIndex = 0;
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
        final match = RegExp(r'^\s{0,3}#{1,6}\s+(.+?)\s*#*\s*$')
            .firstMatch(lines[i]);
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

  /// Opens the native image picker and embeds the selected image into the note.
  Future<bool> _pickAndInsertImage() async {
    const imageGroup = XTypeGroup(
      label: 'Images',
      extensions: <String>['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'],
    );
    final file = await openFile(acceptedTypeGroups: const [imageGroup]);
    if (file == null || file.path.isEmpty) return false;
    return insertImageFromPath(file.path);
  }

  Future<void> _insertSnippetAndSave(String snippet) async {
    _insertSnippet(snippet);
    _hasUnsavedChanges = true;
    await _saveEdit(exitEditMode: false);
  }

  /// Pastes an image from the OS clipboard (PNG bytes on Linux/Windows, or an
  /// image file path in clipboard text) into `attachments/` and embeds it.
  Future<bool> pasteImageFromClipboard() async {
    if (widget.controller.snapshot.isSample) return false;
    final tmpPath = p.join(
      Directory.systemTemp.path,
      'locus_paste_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    try {
      if (Platform.isLinux) {
        for (final cmd in const <List<String>>[
          <String>['wl-paste', '--type', 'image/png'],
          <String>['xclip', '-selection', 'clipboard', '-t', 'image/png', '-o'],
        ]) {
          try {
            final res = await Process.run(
              cmd.first,
              cmd.sublist(1),
              stdoutEncoding: null,
            );
            if (res.exitCode == 0 && res.stdout is List<int>) {
              final bytes = res.stdout as List<int>;
              if (bytes.length > 8) {
                final f = File(tmpPath);
                await f.writeAsBytes(bytes, flush: true);
                final ok = await insertImageFromPath(tmpPath);
                try {
                  await f.delete();
                } catch (_) {}
                if (ok) return true;
              }
            }
          } catch (_) {
            // Command not installed; try next fallback.
          }
        }
      } else if (Platform.isWindows) {
        try {
          final safePath = tmpPath.replaceAll("'", "''");
          final res = await Process.run('powershell', <String>[
            '-NoProfile',
            '-Command',
            '\$img = Get-Clipboard -Format Image; '
                'if (\$img -ne \$null) { '
                "\$img.Save('$safePath', [System.Drawing.Imaging.ImageFormat]::Png); "
                'exit 0 } else { exit 1 }',
          ]);
          final f = File(tmpPath);
          if (res.exitCode == 0 && f.existsSync() && f.lengthSync() > 8) {
            final ok = await insertImageFromPath(tmpPath);
            try {
              await f.delete();
            } catch (_) {}
            if (ok) return true;
          }
        } catch (_) {}
      }

      // Fallback: clipboard contains a local image file path or file:// URI.
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text?.trim() ?? '';
      if (raw.isNotEmpty) {
        final cleaned = raw.startsWith('file://')
            ? Uri.parse(raw).toFilePath()
            : raw.replaceAll('"', '');
        final ext = p.extension(cleaned).toLowerCase();
        if (const <String>{
              '.png',
              '.jpg',
              '.jpeg',
              '.webp',
              '.gif',
              '.bmp',
            }.contains(ext) &&
            File(cleaned).existsSync()) {
          return await insertImageFromPath(cleaned);
        }
      }
    } catch (_) {}
    return false;
  }

  void _enterEditMode(GraphNode node) {
    final note = node.note;
    if (note == null || node.isGhost) return;
    final (fm, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
    _preservedFrontmatter = fm;
    _loadBothControllers(_showRawFrontmatter ? note.rawContent : body);
    _hasUnsavedChanges = false;
    widget.controller.setEditing(true);
  }

  Future<void> _commitInlineTitleRename(GraphNode node) async {
    if (_isRenamingTitle) return;
    final note = node.note;
    if (note == null || node.isGhost || widget.controller.snapshot.isSample) {
      return;
    }
    final cleaned = _inlineTitleController.text.trim().replaceAll(
      RegExp(r'[/\\:*?"<>|]'),
      '',
    );
    if (cleaned.isEmpty || cleaned == note.title) {
      _inlineTitleController.text = note.title;
      return;
    }
    _isRenamingTitle = true;
    try {
      _flushPendingChanges();
      if (_pendingFlush != null) {
        await _pendingFlush;
      }
      final dir = p.posix.dirname(note.relativePath);
      final nextRel = (dir == '.' || dir.isEmpty)
          ? '$cleaned.md'
          : '$dir/$cleaned.md';
      await widget.controller.renameEntry(note.relativePath, nextRel);
    } catch (err) {
      if (mounted) {
        _inlineTitleController.text = note.title;
        setState(() => _saveError = '$err');
      }
    } finally {
      _isRenamingTitle = false;
    }
  }

  String get _activeText =>
      _liveMode ? _liveController.text : _editorController.text;

  TextSelection get _activeSelection =>
      _liveMode ? _liveController.selection : _editorController.selection;

  void _reportMcpSelection() {
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    final selection = _activeSelection;
    String? selectedText;
    if (selection.isValid && !selection.isCollapsed) {
      final text = _activeText;
      final start = selection.start.clamp(0, text.length);
      final end = selection.end.clamp(0, text.length);
      if (end > start) selectedText = text.substring(start, end);
    }
    McpService.instance.setSelection(
      path: note.relativePath,
      start: selection.isValid ? selection.start : null,
      end: selection.isValid ? selection.end : null,
      text: selectedText,
    );
  }

  /// Inserts [text] at the active editor selection and saves the note.
  /// Returns the note path, or null when no note is selected.
  Future<String?> insertAtSelection(String text) async {
    final note = widget.controller.selectedNode?.note;
    if (note == null) return null;
    final current = _activeText;
    final selection = _activeSelection;
    final start = selection.isValid
        ? selection.start.clamp(0, current.length)
        : current.length;
    final end = selection.isValid
        ? selection.end.clamp(0, current.length)
        : start;
    final nextText = current.replaceRange(
      start < end ? start : end,
      start < end ? end : start,
      text,
    );
    final cursor = (start < end ? start : end) + text.length;
    _setActiveValue(nextText, TextSelection.collapsed(offset: cursor));
    _hasUnsavedChanges = true;
    _editRevision++;
    _reportMcpSelection();
    await _saveEdit(exitEditMode: false);
    return note.relativePath;
  }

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

  bool _isDocumentDirty(NoteDocument note) {
    final active = _activeText;
    if (_showRawFrontmatter) {
      if (active.length != note.rawContent.length) return true;
      return active != note.rawContent;
    }
    if (_preservedFrontmatter.length + active.length !=
        note.rawContent.length) {
      return true;
    }
    return _composeFullDocument() != note.rawContent;
  }

  void _onSourceControllerChanged() {
    if (_isSyncingControllers || _liveMode) return;
    _onEditorChanged();
    _maybeTypewriterScroll();
  }

  void _maybeTypewriterScroll() {
    if (!_typewriterMode || _liveMode || !widget.controller.isEditing) return;
    final selection = _editorController.selection;
    if (!selection.isValid) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_editorScrollController.hasClients) return;
      final text = _editorController.text;
      final offset = selection.extentOffset.clamp(0, text.length);
      final lineIndex = '\n'.allMatches(text.substring(0, offset)).length;
      final touch = isTouchLayout(context);
      final fontSize = touch ? 16.0 : AppTokens.textEditorDesktop;
      final lineHeight = fontSize * AppTokens.editorLineHeight;
      final viewport = _editorScrollController.position.viewportDimension;
      final max = _editorScrollController.position.maxScrollExtent;
      final target = (lineIndex * lineHeight - viewport * 0.45).clamp(0.0, max);
      if ((_editorScrollController.offset - target).abs() > 8) {
        _editorScrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _toggleFocusMode() {
    setState(() {
      _focusMode = !_focusMode;
      _editorController.focusMode = _focusMode;
    });
    if (_focusMode && _liveMode) {
      _setLiveMode(false);
    }
  }

  void _toggleTypewriterMode() {
    if (_liveMode) _setLiveMode(false);
    setState(() => _typewriterMode = !_typewriterMode);
  }

  void _toggleAutoPair() {
    setState(() => _autoPairEnabled = !_autoPairEnabled);
  }

  void _onLiveControllerChanged() {
    if (_isSyncingControllers || !_liveMode) return;
    _onEditorChanged();
  }

  void _onEditorChanged() {
    if (_isSyncingControllers || !widget.controller.isEditing) return;
    _maybeConvertPastedTable();
    _lastObservedSelection = _activeSelection;
    _reportMcpSelection();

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
        final slashMatch = RegExp(r'(?:^|\n|\s)/([a-zA-Z0-9_\u00C0-\u024F-]*)$')
            .firstMatch(before);
        if (slashMatch != null) {
          nextSlashQuery = slashMatch.group(1) ?? '';
          nextSlashStart = cursor - nextSlashQuery.length - 1;
        }
      }
    }

    final note = widget.controller.selectedNode?.note;
    final dirty = note != null && _isDocumentDirty(note);

    if (dirty) {
      _editRevision++;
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
        if (nextQuery != _wikilinkQuery || nextStart != _wikilinkStartOffset) {
          _activeSuggestionIndex = 0;
        }
        if (nextSlashQuery != _slashQuery ||
            nextSlashStart != _slashStartOffset) {
          _activeSlashIndex = 0;
        }
        _wikilinkStartOffset = nextStart;
        _wikilinkQuery = nextQuery;
        _slashStartOffset = nextSlashStart;
        _slashQuery = nextSlashQuery;
        _hasUnsavedChanges = dirty;
      });
    }
  }

  bool _isInsideCodeFence(String before) {
    var inFence = false;
    for (final line in before.split('\n')) {
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inFence = !inFence;
      }
    }
    return inFence;
  }

  /// Automatically converts pasted TSV (Excel/Sheets/browser table) into a
  /// GFM Markdown table, while leaving table-cell and code-fence pastes alone.
  void _maybeConvertPastedTable() {
    if (_convertingPastedTable || !widget.controller.isEditing) return;
    final current = _activeText;
    final previous = _lastObservedText;
    final previousSelection = _lastObservedSelection;
    if (current == previous) return;
    _lastObservedText = current;
    if (current.length <= previous.length) return;

    final minLength = math.min(previous.length, current.length);
    var prefix = 0;
    while (prefix < minLength &&
        previous.codeUnitAt(prefix) == current.codeUnitAt(prefix)) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < minLength - prefix &&
        previous.codeUnitAt(previous.length - 1 - suffix) ==
            current.codeUnitAt(current.length - 1 - suffix)) {
      suffix++;
    }
    final insertedEnd = current.length - suffix;
    final inserted = current.substring(prefix, insertedEnd);

    // 1) Selection + pasted URL → [selected](url).
    if (previousSelection.isValid &&
        !previousSelection.isCollapsed &&
        prefix == previousSelection.start &&
        inserted.trim() == inserted &&
        RegExp(r'^https?://[^\s]+$').hasMatch(inserted)) {
      final selected = previous.substring(
        previousSelection.start.clamp(0, previous.length),
        previousSelection.end.clamp(0, previous.length),
      );
      if (selected.trim().isNotEmpty) {
        final replacement = '[$selected]($inserted)';
        final updated = current.replaceRange(prefix, insertedEnd, replacement);
        final caret = prefix + replacement.length;
        _convertingPastedTable = true;
        try {
          _lastObservedText = updated;
          _setActiveValue(updated, TextSelection.collapsed(offset: caret));
        } finally {
          _convertingPastedTable = false;
        }
        if (mounted) setState(() {});
        return;
      }
    }

    if (inserted.length < 3 ||
        !MarkdownTableEditor.isTableLikeClipboard(inserted)) {
      return;
    }

    final lineStart = prefix == 0
        ? 0
        : current.lastIndexOf('\n', prefix - 1) + 1;
    final beforeLine = current.substring(lineStart, prefix);
    // Do not transform pastes made inside an existing table row/cell.
    if (beforeLine.contains('|')) return;
    if (_isInsideCodeFence(current.substring(0, prefix))) return;

    final table = MarkdownTableEditor.fromTsv(inserted);
    if (table.isEmpty) return;
    final before = current.substring(0, prefix);
    final after = current.substring(insertedEnd);
    final leading = before.isNotEmpty && !before.endsWith('\n') ? '\n' : '';
    final trailing = after.isEmpty || !after.startsWith('\n') ? '\n' : '';
    final replacement = '$leading$table$trailing';
    final updated = current.replaceRange(prefix, insertedEnd, replacement);
    final caret = (prefix + replacement.length).clamp(0, updated.length);
    _convertingPastedTable = true;
    try {
      _lastObservedText = updated;
      _setActiveValue(updated, TextSelection.collapsed(offset: caret));
    } finally {
      _convertingPastedTable = false;
    }
    if (mounted) setState(() {});
  }

  MarkdownTableEditor? _tableAtSelection() {
    final text = _activeText;
    final selection = _activeSelection;
    final offset = selection.isValid
        ? selection.extentOffset.clamp(0, text.length)
        : text.length;
    return MarkdownTableEditor.parseAt(text, offset);
  }

  ({int row, int col}) _tableCellFor(
    String text,
    MarkdownTableEditor table,
    int offset,
  ) {
    final clamped = offset.clamp(table.startOffset, table.endOffset);
    final before = text.substring(table.startOffset, clamped);
    final line = '\n'.allMatches(before).length;
    final lineStart = clamped == 0
        ? 0
        : text.lastIndexOf('\n', clamped - 1) + 1;
    final nextNewline = text.indexOf('\n', clamped);
    final lineEnd = nextNewline == -1 ? text.length : nextNewline;
    final rowText = text.substring(lineStart, lineEnd);
    final indexInLine = (clamped - lineStart).clamp(0, rowText.length);
    var pipes = 0;
    var escaped = false;
    for (var i = 0; i < indexInLine; i++) {
      final ch = rowText[i];
      if (escaped) {
        escaped = false;
        continue;
      }
      if (ch == r'\') {
        escaped = true;
        continue;
      }
      if (ch == '|') pipes++;
    }
    final col = (pipes - 1).clamp(0, table.columnCount - 1);
    final row = line <= 1 ? -1 : (line - 2).clamp(-1, table.rows.length - 1);
    return (row: row, col: col);
  }

  MarkdownTableEditor? _applyTableTransform(
    MarkdownTableEditor Function(MarkdownTableEditor) transform,
  ) {
    final current = _tableAtSelection();
    if (current == null) return null;
    final next = transform(current);
    final updated = MarkdownTableEditor.replaceTable(
      _activeText,
      current,
      next,
    );
    final caret = (current.startOffset + 2).clamp(0, updated.length);
    _lastObservedText = updated;
    _setActiveValue(updated, TextSelection.collapsed(offset: caret));
    if (mounted) setState(() {});
    return MarkdownTableEditor.parseAt(updated, caret) ?? next;
  }

  void _handleTableTab({required bool reverse}) {
    final text = _activeText;
    final selection = _activeSelection;
    final offset = selection.isValid
        ? selection.extentOffset.clamp(0, text.length)
        : text.length;
    final result = MarkdownTableEditor.navigateCell(
      text,
      offset,
      reverse: reverse,
    );
    if (result == null) return;
    _lastObservedText = result.text;
    _setActiveValue(
      result.text,
      TextSelection(baseOffset: result.start, extentOffset: result.end),
    );
    if (!_liveMode) {
      _editorFocusNode.requestFocus();
    }
    if (mounted) setState(() {});
  }

  bool _documentBodyStartsWithH1(NoteDocument? note) {
    if (note == null) return false;
    final (_, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
    for (final line in body.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      return RegExp(r'^#\s+\S').hasMatch(trimmed);
    }
    return false;
  }

  String _uniqueNoteTitle(String base) {
    final existing = widget.controller.snapshot.notes
        .map((note) => note.title.toLowerCase())
        .toSet();
    var candidate = base.trim();
    if (candidate.isEmpty) candidate = 'Yeni Not';
    if (!existing.contains(candidate.toLowerCase())) return candidate;
    var counter = 2;
    while (existing.contains('$candidate $counter'.toLowerCase())) {
      counter++;
    }
    return '$candidate $counter';
  }

  void _showComposerNotice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(message, style: AppTheme.ui(size: AppTokens.textMeta)),
      ),
    );
  }

  Future<void> _copyNoteText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _showComposerNotice(AppLocalizations.of(context)!.copyPathDone);
  }

  Future<void> _openNoteInDefaultApp(NoteDocument note) async {
    if (note.absolutePath.isEmpty) return;
    try {
      if (Platform.isLinux) {
        await Process.start('xdg-open', [note.absolutePath]);
      } else if (Platform.isMacOS) {
        await Process.start('open', [note.absolutePath]);
      } else if (Platform.isWindows) {
        await Process.start('cmd', ['/c', 'start', '', note.absolutePath]);
      }
    } catch (_) {
      // Headless/test environments may not have an opener available.
    }
  }

  Future<void> _revealNoteInFilesystem(NoteDocument note) async {
    if (note.absolutePath.isEmpty) return;
    final target = p.dirname(note.absolutePath);
    try {
      if (Platform.isLinux) {
        await Process.start('xdg-open', [target]);
      } else if (Platform.isMacOS) {
        await Process.start('open', [target]);
      } else if (Platform.isWindows) {
        await Process.start('explorer', [target]);
      }
    } catch (_) {
      // Ignore opener failures.
    }
  }

  Future<void> _showNoteIconPicker(GraphNode node) async {
    final note = node.note;
    if (note == null) return;
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(
      text: widget.controller.noteIconFor(note.relativePath) ?? '',
    );
    const presets = <String>[
      '📄', '📝', '📌', '⭐', '🔥', '💡', '✅', '⚠️', '📚', '🧠',
      '🔍', '🧩', '📅', '🚀', '❤️', '🎯', '📊', '🗂️', '📎', '🔒',
      '🌱', '⚖️', '🧭', '🏛️', '💬', '🧪', '🎨', '🎵', '🎬', '🛠️',
    ];
    final current = controller.text.trim();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          side: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
        ),
        title: Text(
          l10n.noteIconPickerTitle,
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: AppTokens.space1,
                runSpacing: AppTokens.space1,
                children: [
                  for (final emoji in presets)
                    InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: () => Navigator.of(dialogContext).pop(emoji),
                      child: Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: emoji == current
                              ? AppTokens.activeBg
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusSm,
                          ),
                        ),
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 20, height: 1.0),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppTokens.space4),
              TextField(
                controller: controller,
                autofocus: true,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  labelText: l10n.noteIconCustomHint,
                  isDense: true,
                ),
                onSubmitted: (value) =>
                    Navigator.of(dialogContext).pop(value.trim()),
              ),
            ],
          ),
        ),
        actions: [
          if (current.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(''),
              child: Text(l10n.noteIconClear),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(l10n.noteIconApply),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      controller.dispose,
    );
    if (result == null || !mounted) return;
    await widget.controller.setNoteIcon(note.relativePath, result);
  }

  Future<void> _extractSelectionToNote() async {
    final l10n = AppLocalizations.of(context)!;
    final selection = _activeSelection;
    final text = _activeText;
    if (!widget.controller.isEditing ||
        !selection.isValid ||
        selection.isCollapsed ||
        selection.end <= selection.start ||
        selection.end > text.length) {
      _showComposerNotice(l10n.extractNoSelection);
      return;
    }
    final selected = text.substring(selection.start, selection.end);
    await _extractSelectionFlow(
      selected,
      editing: true,
      selectionStart: selection.start,
      selectionEnd: selection.end,
    );
  }

  Future<void> _extractSelectionFlow(
    String selected, {
    required bool editing,
    int? selectionStart,
    int? selectionEnd,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    if (selected.trim().isEmpty) {
      _showComposerNotice(l10n.extractNoSelection);
      return;
    }
    final titleController = TextEditingController(
      text: NoteComposer.suggestTitle(selected),
    );
    final title = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.extractSelectionToNote),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: titleController,
            autofocus: true,
            style: AppTheme.ui(size: AppTokens.textMeta),
            decoration: InputDecoration(labelText: l10n.extractTitle),
            onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(titleController.text),
            child: Text(l10n.extractCreate),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      titleController.dispose,
    );
    if (title == null || title.trim().isEmpty || !mounted) return;
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    final unique = _uniqueNoteTitle(title.trim());
    await _replaceSelection(
      selected: selected,
      replacement: '[[$unique]]',
      editing: editing,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
    await widget.controller.createNote(
      title: unique,
      folder: note.folder,
      initialBody: NoteComposer.extractedNoteBody(unique, selected),
      openDrawer: false,
      select: false,
    );
    if (mounted) _showComposerNotice(l10n.extractSuccess(unique));
  }

  Future<void> _mergeNoteIntoCurrent() async {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final current = controller.selectedNode?.note;
    if (current == null) return;
    final others = controller.snapshot.notes
        .where((note) => note.id != current.id)
        .toList(growable: false);
    if (others.isEmpty) {
      _showComposerNotice(l10n.mergeNoNotes);
      return;
    }
    var query = '';
    var selectedId = others.first.id;
    var deleteSource = false;
    final result = await showDialog<(String, bool)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final filtered = others
              .where((note) {
                final q = query.trim().toLowerCase();
                if (q.isEmpty) return true;
                return note.title.toLowerCase().contains(q) ||
                    note.relativePath.toLowerCase().contains(q);
              })
              .toList(growable: false);
          if (filtered.isNotEmpty &&
              !filtered.any((note) => note.id == selectedId)) {
            selectedId = filtered.first.id;
          }
          return AlertDialog(
            backgroundColor: AppTokens.overlay,
            title: Text(l10n.mergeDialogTitle),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    autofocus: true,
                    onChanged: (value) => setDialogState(() => query = value),
                    style: AppTheme.ui(size: AppTokens.textMeta),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l10n.mergeSelectNote,
                      prefixIcon: const Icon(
                        LucideIcons.search,
                        size: AppTokens.iconXs,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTokens.space2),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final note = filtered[index];
                        final selected = note.id == selectedId;
                        return Material(
                          color: selected
                              ? AppTokens.activeBg
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusSm,
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusSm,
                            ),
                            hoverColor: AppTokens.hoverBg,
                            onTap: () =>
                                setDialogState(() => selectedId = note.id),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppTokens.space2,
                                vertical: AppTokens.space2,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    selected
                                        ? LucideIcons.circleCheck
                                        : LucideIcons.circle,
                                    size: AppTokens.iconSm,
                                    color: selected
                                        ? AppTokens.accentPrimary
                                        : AppTokens.inkMuted,
                                  ),
                                  const SizedBox(width: AppTokens.space2),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          note.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTheme.ui(
                                            size: AppTokens.textMeta,
                                            weight: selected
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                        Text(
                                          note.relativePath,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTheme.ui(
                                            size: AppTokens.textKicker,
                                            color: AppTokens.inkMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (!controller.snapshot.isSample)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: deleteSource,
                      onChanged: (value) =>
                          setDialogState(() => deleteSource = value ?? false),
                      title: Text(
                        l10n.mergeDeleteSource,
                        style: AppTheme.ui(size: AppTokens.textMeta),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop((selectedId, deleteSource)),
                child: Text(l10n.mergeAction),
              ),
            ],
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    final source = others.where((note) => note.id == result.$1).firstOrNull;
    if (source == null) return;
    if (_hasUnsavedChanges) {
      await _saveEdit(exitEditMode: false);
    }
    final latest =
        controller.snapshot.notes
            .where((note) => note.id == current.id)
            .firstOrNull ??
        current;
    final merged = NoteComposer.mergeContent(
      latest.rawContent,
      source.title,
      source.body,
    );
    await controller.saveNoteById(latest.id, merged, exitEditMode: false);
    if (result.$2 && !controller.snapshot.isSample) {
      await controller.trashEntry(source.relativePath);
    }
    if (controller.isEditing) controller.setEditing(false);
    _showComposerNotice(l10n.mergeSuccess(source.title));
  }

  Future<void> openSplitNoteDialog() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    if (controller.isEditing && _hasUnsavedChanges) {
      await _saveEdit(exitEditMode: false);
    }
    if (!mounted) return;
    final note = controller.selectedNode?.note;
    if (note == null) return;
    final (_, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
    final lines = body.split('\n');
    final targets = <({String label, int line})>[];
    if (controller.isEditing) {
      final text = _activeText;
      final selection = _activeSelection;
      final offset = selection.isValid
          ? selection.extentOffset.clamp(0, text.length)
          : text.length;
      final line = '\n'.allMatches(text.substring(0, offset)).length;
      if (line > 0 && line < lines.length) {
        targets.add((label: l10n.splitAtCursor, line: line));
      }
    }
    final headingRe = RegExp(r'^\s{0,3}#{1,6}\s+(.+?)\s*#*\s*$');
    var inFence = false;
    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trimLeft();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inFence = !inFence;
        continue;
      }
      if (inFence) continue;
      final match = headingRe.firstMatch(lines[i]);
      if (match != null && i > 0) {
        targets.add((label: match.group(1)!.trim(), line: i));
      }
    }
    if (targets.isEmpty) {
      _showComposerNotice(l10n.splitNoTargets);
      return;
    }
    final chosen = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.splitNoteTitle),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.splitAtHeadingHint,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final target in targets)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          target.label == l10n.splitAtCursor
                              ? LucideIcons.textCursorInput
                              : LucideIcons.heading,
                          size: AppTokens.iconSm,
                          color: AppTokens.inkSecondary,
                        ),
                        title: Text(
                          target.label,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                        ),
                        onTap: () => Navigator.of(dialogContext).pop(target.line),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    final unique = await controller.splitNoteAtLine(note.id, chosen);
    if (!mounted) return;
    if (unique == null) {
      _showComposerNotice(l10n.splitEmptyAfter);
      return;
    }
    _showComposerNotice(l10n.splitSuccess(unique));
  }

  void openSlides() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final node = controller.selectedNode;
    final note = node?.note;
    if (node == null || note == null) return;
    final (_, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
    final slides = NoteComposer.slides(body);
    if (slides.isEmpty) {
      _showComposerNotice(l10n.slidesNoSlides);
      return;
    }
    var index = 0;
    showDialog<void>(
      context: context,
      barrierColor: AppTokens.scrimColor,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          void go(int next) {
            if (next < 0 || next >= slides.length) return;
            setDialogState(() => index = next);
          }

          final prepared = _prepareMarkdownForReading(
            slides[index],
            controller.snapshot.rootPath,
          );
          return Dialog.fullscreen(
            key: const ValueKey<String>('slides-dialog'),
            backgroundColor: AppTokens.canvas,
            child: Focus(
              autofocus: true,
              onKeyEvent: (focusNode, event) {
                if (event is! KeyDownEvent) return KeyEventResult.ignored;
                final key = event.logicalKey;
                if (key == LogicalKeyboardKey.arrowRight ||
                    key == LogicalKeyboardKey.arrowDown ||
                    key == LogicalKeyboardKey.space) {
                  go(index + 1);
                  return KeyEventResult.handled;
                }
                if (key == LogicalKeyboardKey.arrowLeft ||
                    key == LogicalKeyboardKey.arrowUp) {
                  go(index - 1);
                  return KeyEventResult.handled;
                }
                if (key == LogicalKeyboardKey.escape) {
                  Navigator.of(dialogContext).pop();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: SafeArea(
                child: Column(
                  children: [
                    Container(
                      height: AppTokens.modalHeaderHeight,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTokens.surface,
                        border: Border(
                          bottom: BorderSide(
                            color: AppTokens.borderSubtle,
                            width: 0.75,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.presentation,
                            size: AppTokens.iconSm,
                            color: AppTokens.inkSecondary,
                          ),
                          const SizedBox(width: AppTokens.space2),
                          Expanded(
                            child: Text(
                              '${note.title} · ${l10n.slidesTitle}',
                              style: AppTheme.ui(
                                size: AppTokens.textSection,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            l10n.slidesCounter(index + 1, slides.length),
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                              tabular: true,
                            ),
                          ),
                          const SizedBox(width: AppTokens.space2),
                          IconButton(
                            tooltip: l10n.close,
                            iconSize: AppTokens.iconSm,
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            icon: Icon(
                              LucideIcons.x,
                              color: AppTokens.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 900),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(AppTokens.space6),
                            child: SizedBox(
                              width: double.infinity,
                              child: _buildPreparedMarkdownBody(
                                node,
                                controller,
                                l10n,
                                prepared,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space4,
                        vertical: AppTokens.space2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTokens.surface,
                        border: Border(
                          top: BorderSide(
                            color: AppTokens.borderSubtle,
                            width: 0.75,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TextButton.icon(
                            key: const ValueKey<String>('slides-prev'),
                            onPressed: index > 0 ? () => go(index - 1) : null,
                            icon: const Icon(
                              LucideIcons.chevronLeft,
                              size: AppTokens.iconSm,
                            ),
                            label: Text(l10n.slidesPrev),
                          ),
                          const SizedBox(width: AppTokens.space4),
                          TextButton.icon(
                            key: const ValueKey<String>('slides-next'),
                            onPressed: index < slides.length - 1
                                ? () => go(index + 1)
                                : null,
                            icon: const Icon(
                              LucideIcons.chevronRight,
                              size: AppTokens.iconSm,
                            ),
                            label: Text(l10n.slidesNext),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _applySpellReplacement(
    String misspelled,
    String replacement,
  ) async {
    final service = LocalSpellCheckService.instance;
    final text = _activeText;
    final issues = await service.checkText(text);
    final issue = issues
        .where(
          (item) =>
              item.word.toLowerCase() == misspelled.toLowerCase() ||
              (item.end <= text.length &&
                  text.substring(item.start, item.end).toLowerCase() ==
                      misspelled.toLowerCase()),
        )
        .firstOrNull;
    if (issue == null || issue.end > text.length) return;
    final updated = text.replaceRange(issue.start, issue.end, replacement);
    _lastObservedText = updated;
    _setActiveValue(
      updated,
      TextSelection.collapsed(offset: issue.start + replacement.length),
    );
    _hasUnsavedChanges = true;
    if (mounted) setState(() {});
  }

  Future<void> _openSpellcheck() async {
    final l10n = AppLocalizations.of(context)!;
    final service = LocalSpellCheckService.instance;
    final text = widget.controller.isEditing
        ? _activeText
        : (widget.controller.selectedNode?.note?.body ?? _activeText);
    final issues = await service.checkText(text);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.spellcheckCommand),
        content: SizedBox(
          width: 440,
          height: 360,
          child: issues.isEmpty
              ? Center(
                  child: Text(
                    l10n.spellcheckEmpty,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                )
              : ListView.separated(
                  itemCount: issues.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: AppTokens.borderSubtle),
                  itemBuilder: (context, index) {
                    final issue = issues[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppTokens.space2,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            issue.word,
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: FontWeight.w600,
                              color: AppTokens.signalRec,
                            ),
                          ),
                          const SizedBox(height: AppTokens.space1),
                          if (issue.suggestions.isEmpty)
                            Text(
                              l10n.spellcheckNoSuggestions,
                              style: AppTheme.ui(
                                size: AppTokens.textKicker,
                                color: AppTokens.inkMuted,
                              ),
                            )
                          else
                            Wrap(
                              spacing: AppTokens.space1,
                              runSpacing: AppTokens.space1,
                              children: [
                                for (final suggestion in issue.suggestions)
                                  ActionChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      suggestion,
                                      style: AppTheme.ui(
                                        size: AppTokens.textKicker,
                                      ),
                                    ),
                                    onPressed: widget.controller.isEditing
                                        ? () async {
                                            await _applySpellReplacement(
                                              issue.word,
                                              suggestion,
                                            );
                                            if (dialogContext.mounted) {
                                              Navigator.of(dialogContext).pop();
                                            }
                                          }
                                        : null,
                                  ),
                                Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () async {
                                await widget.controller
                                    .addSpellcheckPersonalWord(issue.word);
                                if (dialogContext.mounted) {
                                  Navigator.of(dialogContext).pop();
                                }
                              },
                              child: Text(l10n.spellcheckAddToDictionary),
                            ),
                          ),
                        ],
                            ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () async {
                                await widget.controller
                                    .addSpellcheckPersonalWord(issue.word);
                                if (dialogContext.mounted) {
                                  Navigator.of(dialogContext).pop();
                                }
                              },
                              child: Text(l10n.spellcheckAddToDictionary),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
  }

  Future<String?> _chooseExportPath({
    required String suggestedName,
    required String extension,
    required String label,
  }) async {
    try {
      final location = await getSaveLocation(
        suggestedName: suggestedName,
        acceptedTypeGroups: [
          XTypeGroup(label: label, extensions: [extension]),
        ],
      );
      if (location == null) return null;
      final path = location.path;
      return path.toLowerCase().endsWith('.$extension')
          ? path
          : '$path.$extension';
    } catch (_) {
      final root = widget.controller.snapshot.rootPath;
      final base = root.trim().isEmpty ? Directory.systemTemp.path : root;
      final dir = Directory(p.join(base, 'Exports'));
      try {
        dir.createSync(recursive: true);
        return p.join(dir.path, '$suggestedName.$extension');
      } catch (_) {
        return null;
      }
    }
  }

  void _exportNotice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(message, style: AppTheme.ui(size: AppTokens.textMeta)),
      ),
    );
  }

  Future<void> _exportHtml() async {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    final safe = NoteExporter.sanitizeFileName(note.title);
    final path = await _chooseExportPath(
      suggestedName: safe,
      extension: 'html',
      label: 'HTML',
    );
    if (path == null) return;
    try {
      await NoteExporter.writeHtml(
        note,
        vaultRoot: widget.controller.snapshot.rootPath,
        destinationPath: path,
      );
      _exportNotice(l10n.exportSuccess(p.basename(path)));
    } catch (err) {
      _exportNotice('${l10n.errorTitle}: $err');
    }
  }

  Future<void> _exportPdf() async {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    final safe = NoteExporter.sanitizeFileName(note.title);
    final path = await _chooseExportPath(
      suggestedName: safe,
      extension: 'pdf',
      label: 'PDF',
    );
    if (path == null) return;
    try {
      await NoteExporter.writePdf(
        note,
        vaultRoot: widget.controller.snapshot.rootPath,
        destinationPath: path,
      );
      _exportNotice(l10n.exportSuccess(p.basename(path)));
    } catch (err) {
      _exportNotice('${l10n.errorTitle}: $err');
    }
  }

  Future<void> _printNote() async {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    try {
      final bytes = await NoteExporter.buildPdfBytes(
        note,
        vaultRoot: widget.controller.snapshot.rootPath,
      );
      await Printing.layoutPdf(
        name: NoteExporter.sanitizeFileName(note.title),
        onLayout: (_) async => bytes,
      );
    } catch (err) {
      _exportNotice('${l10n.errorTitle}: $err');
    }
  }

  Future<void> _exportMermaidBytes(
    String extension,
    String label,
    List<int> bytes,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.selectedNode?.note;
    final stem = NoteExporter.sanitizeFileName(note?.title ?? 'Diagram');
    final path = await _chooseExportPath(
      suggestedName: '$stem - Mermaid',
      extension: extension,
      label: label,
    );
    if (path == null) return;
    try {
      await File(path).writeAsBytes(bytes, flush: true);
      _exportNotice(l10n.mermaidExported(p.basename(path)));
    } catch (_) {
      _exportNotice(l10n.mermaidExportFailed);
    }
  }

  Future<void> _exportMermaidToSketch(String source) async {
    final l10n = AppLocalizations.of(context)!;
    final root = widget.controller.snapshot.rootPath;
    if (root.trim().isEmpty || widget.controller.snapshot.isSample) {
      _exportNotice(l10n.mermaidExportFailed);
      return;
    }
    try {
      final scene = mermaidToSketchScene(
        source,
        theme: mermaidThemeForPalette(AppTokens.palette),
      );
      if (scene == null) {
        _exportNotice(l10n.mermaidExportFailed);
        return;
      }
      final note = widget.controller.selectedNode?.note;
      final stem = NoteExporter.sanitizeFileName(note?.title ?? 'Diagram');
      var folder = root;
      final rel = note?.relativePath;
      if (rel != null && p.dirname(rel) != '.') {
        folder = p.join(root, p.dirname(rel));
      }
      var file = File(p.join(folder, '$stem - Mermaid.excalidraw'));
      var counter = 2;
      while (file.existsSync()) {
        file = File(p.join(folder, '$stem - Mermaid $counter.excalidraw'));
        counter++;
      }
      await scene.saveFile(file);
      _exportNotice(l10n.mermaidExported(p.basename(file.path)));
      await widget.controller.reloadCurrentVault();
    } catch (_) {
      _exportNotice(l10n.mermaidExportFailed);
    }
  }

  Future<void> _lockCurrentNote() async {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.selectedNode?.note;
    if (note == null || widget.controller.snapshot.isSample) return;
    if (NoteLockService.isLocked(note.rawContent)) return;
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? error;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: AppTokens.overlay,
          title: Text(l10n.lockNoteTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: passCtrl,
                autofocus: true,
                obscureText: true,
                decoration: InputDecoration(labelText: l10n.lockPassword),
              ),
              const SizedBox(height: AppTokens.space2),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: l10n.lockConfirmPassword,
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () {
                if (passCtrl.text.isEmpty ||
                    passCtrl.text != confirmCtrl.text) {
                  setDialogState(() => error = l10n.lockPasswordMismatch);
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
              child: Text(l10n.lockLockButton),
            ),
          ],
        ),
      ),
    );
    final password = passCtrl.text;
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      passCtrl.dispose();
      confirmCtrl.dispose();
    });
    if (confirmed != true || !mounted) return;
    final ok = await widget.controller.lockNote(note.id, password);
    if (!mounted) return;
    _showComposerNotice(ok ? l10n.lockLockedDone : l10n.lockFailed);
  }

  Future<void> _removeNoteLock() async {
    final l10n = AppLocalizations.of(context)!;
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    final ok = await widget.controller.removeNoteLock(note.id);
    if (!mounted) return;
    _showComposerNotice(ok ? l10n.lockRemoved : l10n.lockFailed);
  }

  Future<void> _openTableTools() async {
    final l10n = AppLocalizations.of(context)!;
    if (!widget.controller.isEditing || _tableAtSelection() == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            l10n.tableToolsNotInTable,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final text = _activeText;
          final selection = _activeSelection;
          final offset = selection.isValid
              ? selection.extentOffset.clamp(0, text.length)
              : text.length;
          final table =
              MarkdownTableEditor.parseAt(text, offset) ?? _tableAtSelection();
          if (table == null) {
            return AlertDialog(
              backgroundColor: AppTokens.overlay,
              content: Text(l10n.tableToolsNotInTable),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.close),
                ),
              ],
            );
          }
          final cell = _tableCellFor(text, table, offset);
          void apply(MarkdownTableEditor Function(MarkdownTableEditor) fn) {
            _applyTableTransform(fn);
            setDialogState(() {});
          }

          final alignment = table.alignments[cell.col];
          Widget alignButton(
            String label,
            MarkdownTableAlignment value,
            IconData icon,
          ) {
            final selected = alignment == value;
            return OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                backgroundColor: selected ? AppTokens.activeBg : null,
                foregroundColor: selected
                    ? AppTokens.accentPrimary
                    : AppTokens.inkSecondary,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: AppTokens.space2,
                ),
              ),
              onPressed: () => apply((t) => t.setAlignment(cell.col, value)),
              icon: Icon(icon, size: AppTokens.iconXs),
              label: Text(
                label,
                style: AppTheme.ui(size: AppTokens.textKicker),
              ),
            );
          }

          return AlertDialog(
            backgroundColor: AppTokens.overlay,
            title: Text(
              l10n.tableTools,
              style: AppTheme.heading(size: AppTokens.textSection),
            ),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.tableToolsSummary(
                        table.rows.length + 1,
                        table.columnCount,
                      ),
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                        tabular: true,
                      ),
                    ),
                    const SizedBox(height: AppTokens.space3),
                    Text(
                      l10n.tableColumnAlignment,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        weight: FontWeight.w600,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                    const SizedBox(height: AppTokens.space2),
                    Wrap(
                      spacing: AppTokens.space2,
                      runSpacing: AppTokens.space2,
                      children: [
                        alignButton(
                          l10n.tableAlignLeft,
                          MarkdownTableAlignment.left,
                          LucideIcons.alignLeft,
                        ),
                        alignButton(
                          l10n.tableAlignCenter,
                          MarkdownTableAlignment.center,
                          LucideIcons.alignCenter,
                        ),
                        alignButton(
                          l10n.tableAlignRight,
                          MarkdownTableAlignment.right,
                          LucideIcons.alignRight,
                        ),
                        alignButton(
                          l10n.tableAlignNone,
                          MarkdownTableAlignment.none,
                          LucideIcons.minus,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTokens.space4),
                    Wrap(
                      spacing: AppTokens.space2,
                      runSpacing: AppTokens.space2,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => apply(
                            (t) => t.insertRow(cell.row < 0 ? 0 : cell.row + 1),
                          ),
                          icon: const Icon(
                            LucideIcons.plus,
                            size: AppTokens.iconXs,
                          ),
                          label: Text(l10n.tableInsertRowBelow),
                        ),
                        OutlinedButton.icon(
                          onPressed: cell.row < 0
                              ? null
                              : () => apply((t) => t.deleteRow(cell.row)),
                          icon: const Icon(
                            LucideIcons.trash2,
                            size: AppTokens.iconXs,
                          ),
                          label: Text(l10n.tableDeleteRow),
                        ),
                        OutlinedButton.icon(
                          onPressed: () =>
                              apply((t) => t.insertColumn(cell.col + 1)),
                          icon: const Icon(
                            LucideIcons.plus,
                            size: AppTokens.iconXs,
                          ),
                          label: Text(l10n.tableInsertColumnRight),
                        ),
                        OutlinedButton.icon(
                          onPressed: table.columnCount <= 1
                              ? null
                              : () => apply((t) => t.deleteColumn(cell.col)),
                          icon: const Icon(
                            LucideIcons.trash2,
                            size: AppTokens.iconXs,
                          ),
                          label: Text(l10n.tableDeleteColumn),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.close),
              ),
            ],
          );
        },
      ),
    );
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
    final end =
        (cursor + 2 <= text.length &&
            text.substring(cursor, cursor + 2) == ']]')
        ? cursor + 2
        : cursor;
    final replacement = '[[${target.insert}]]';
    final updated = text.replaceRange(start, end, replacement);
    final nextCursor = start + replacement.length;
    setState(() {
      _wikilinkStartOffset = null;
      _wikilinkQuery = '';
      _activeSuggestionIndex = 0;
    });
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

  bool get isLiveMode => _liveMode;
  bool get isRawFrontmatterShown => _showRawFrontmatter;
  bool get isFindOpen => _isFindOpen;

  void toolbarOpenFind() => setState(() => _isFindOpen = true);

  void toggleFind() => setState(() => _isFindOpen = !_isFindOpen);

  Future<void> openHistory() => _openHistory();

  void toggleRawFrontmatter() => _toggleRawFrontmatter();

  Future<void> pickAndInsertImage() => _pickAndInsertImage();

  void dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  bool get canUndo =>
      _liveMode ? _liveController.canUndo : _sourceUndoController.value.canUndo;

  bool get canRedo =>
      _liveMode ? _liveController.canRedo : _sourceUndoController.value.canRedo;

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

  void toolbarInsertSnippet(String snippet, int cursorOffsetFromEnd) =>
      _insertSnippet(snippet, cursorOffsetFromEnd: cursorOffsetFromEnd);

  /// Toggles a line-start Markdown block prefix (e.g. `# `, `- [ ] `, `> `)
  /// at the start of the active line without losing cursor position.
  void toolbarToggleLinePrefix(String prefix) {
    final text = _activeText;
    final sel = _activeSelection;
    final offset = (sel.isValid ? sel.extentOffset : text.length).clamp(
      0,
      text.length,
    );
    final lineStart = offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;
    final rest = text.substring(lineStart);
    if (rest.startsWith(prefix)) {
      final next = text.replaceRange(lineStart, lineStart + prefix.length, '');
      final nextOffset = (offset - prefix.length).clamp(lineStart, next.length);
      _setActiveValue(next, TextSelection.collapsed(offset: nextOffset));
    } else {
      final next = text.replaceRange(lineStart, lineStart, prefix);
      final nextOffset = (offset + prefix.length).clamp(0, next.length);
      _setActiveValue(next, TextSelection.collapsed(offset: nextOffset));
    }
  }

  /// Opens a calm, unified Insert bottom sheet (module media contributions,
  /// image attach, wikilink, typed relations, table, math, callout).
  Future<void> showInsertSheet(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final isRealVault = !widget.controller.snapshot.isSample;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTokens.overlay,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTokens.radiusLg),
        ),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.space4,
              0,
              AppTokens.space4,
              AppTokens.space4,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isRealVault && widget.editorToolbarItems.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppTokens.space2),
                    child: Wrap(
                      spacing: AppTokens.space2,
                      runSpacing: AppTokens.space2,
                      children: [
                        for (final item in widget.editorToolbarItems)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.space2,
                              vertical: AppTokens.space1,
                            ),
                            decoration: BoxDecoration(
                              color: AppTokens.surface,
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusSm,
                              ),
                            ),
                            child: item.builder(
                              sheetCtx,
                              l10n,
                              (snippet) async {
                                Navigator.of(sheetCtx).pop();
                                _insertSnippetAndSave(snippet);
                              },
                              (path) async {
                                Navigator.of(sheetCtx).pop();
                                return insertImageFromPath(path);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (isRealVault)
                  _insertSheetTile(
                    icon: LucideIcons.imagePlus,
                    label: l10n.mobileAttachImage,
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      unawaited(_pickAndInsertImage());
                    },
                  ),
                _insertSheetTile(
                  icon: LucideIcons.link2,
                  label: l10n.quickLinkButton,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet('[[');
                  },
                ),
                _insertSheetTile(
                  icon: LucideIcons.gitBranch,
                  label: '${l10n.relBasis} (basis:: [[]])',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet('basis:: [[');
                  },
                ),
                _insertSheetTile(
                  icon: LucideIcons.alertTriangle,
                  label: '${l10n.relException} (exception:: [[]])',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet('exception:: [[');
                  },
                ),
                _insertSheetTile(
                  icon: LucideIcons.table,
                  label: l10n.slashTable,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet(
                      '| Col 1 | Col 2 |\n| --- | --- |\n|  |  |\n',
                    );
                  },
                ),
                _insertSheetTile(
                  icon: LucideIcons.sigma,
                  label: l10n.mobileMathBlock,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet('\$\$\n\n\$\$', cursorOffsetFromEnd: 3);
                  },
                ),
                _insertSheetTile(
                  icon: LucideIcons.messageSquareText,
                  label: l10n.slashCallout,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet('> [!note] ');
                  },
                ),
                _insertSheetTile(
                  icon: LucideIcons.waypoints,
                  label: l10n.slashMermaid,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _insertSnippet(
                      '```mermaid\nflowchart LR\n  A[Start] --> B[End]\n```',
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _insertSheetTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      ),
      leading: Icon(
        icon,
        size: AppTokens.iconSm,
        color: AppTokens.inkSecondary,
      ),
      title: Text(label, style: AppTheme.ui(size: AppTokens.textBody)),
      onTap: onTap,
    );
  }

  void toolbarWrapSelection(String prefix, [String? suffix]) {
    final endToken = suffix ?? prefix;
    final text = _activeText;
    final sel = _activeSelection;
    if (!sel.isValid) {
      final inserted = '$prefix$endToken';
      _setActiveValue(
        '$text$inserted',
        TextSelection.collapsed(offset: text.length + prefix.length),
      );
      return;
    }
    final start = sel.start.clamp(0, text.length);
    final end = sel.end.clamp(start, text.length);
    final selected = text.substring(start, end);
    if (selected.isEmpty) {
      final inserted = '$prefix$endToken';
      final next = text.replaceRange(start, end, inserted);
      _setActiveValue(
        next,
        TextSelection.collapsed(offset: start + prefix.length),
      );
      return;
    }
    if (selected.startsWith(prefix) &&
        selected.endsWith(endToken) &&
        selected.length >= prefix.length + endToken.length) {
      final unwrapped = selected.substring(
        prefix.length,
        selected.length - endToken.length,
      );
      final next = text.replaceRange(start, end, unwrapped);
      _setActiveValue(
        next,
        TextSelection(
          baseOffset: start,
          extentOffset: start + unwrapped.length,
        ),
      );
      return;
    }
    final wrapped = '$prefix$selected$endToken';
    final next = text.replaceRange(start, end, wrapped);
    _setActiveValue(
      next,
      TextSelection(
        baseOffset: start + prefix.length,
        extentOffset: start + prefix.length + selected.length,
      ),
    );
  }

  void toolbarMoveCursor({int charDelta = 0, int lineDelta = 0}) {
    final text = _activeText;
    final sel = _activeSelection;
    var offset = (sel.isValid ? sel.extentOffset : text.length).clamp(
      0,
      text.length,
    );
    if (charDelta != 0) {
      offset = (offset + charDelta).clamp(0, text.length);
    } else if (lineDelta != 0) {
      final before = text.substring(0, offset);
      final lineStart = before.lastIndexOf('\n') + 1;
      final col = offset - lineStart;
      if (lineDelta < 0) {
        if (lineStart > 0) {
          final prevEnd = lineStart - 1;
          final prevStart = prevEnd == 0
              ? 0
              : text.lastIndexOf('\n', prevEnd - 1) + 1;
          offset = (prevStart + col).clamp(prevStart, prevEnd);
        }
      } else {
        final nextNewline = text.indexOf('\n', offset);
        if (nextNewline != -1) {
          final nextStart = nextNewline + 1;
          final nextEndRaw = text.indexOf('\n', nextStart);
          final nextEnd = nextEndRaw == -1 ? text.length : nextEndRaw;
          offset = (nextStart + col).clamp(nextStart, nextEnd);
        }
      }
    }
    _setActiveValue(text, TextSelection.collapsed(offset: offset));
  }

  void toolbarIndentLine(int delta) {
    final text = _activeText;
    final sel = _activeSelection;
    final offset = (sel.isValid ? sel.extentOffset : text.length).clamp(
      0,
      text.length,
    );
    final lineStart = offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;
    if (delta > 0) {
      final next =
          '${text.substring(0, lineStart)}  ${text.substring(lineStart)}';
      _setActiveValue(next, TextSelection.collapsed(offset: offset + 2));
    } else {
      final rest = text.substring(lineStart);
      final removeLen = rest.startsWith('  ')
          ? 2
          : (rest.startsWith('\t') || rest.startsWith(' '))
          ? 1
          : 0;
      if (removeLen > 0) {
        final next =
            '${text.substring(0, lineStart)}${text.substring(lineStart + removeLen)}';
        _setActiveValue(
          next,
          TextSelection.collapsed(
            offset: (offset - removeLen).clamp(lineStart, next.length),
          ),
        );
      }
    }
  }

  void _applySlashCommand(String snippet, {int cursorBack = 0}) {
    final start = _slashStartOffset;
    final sel = _activeSelection;
    if (start == null || !sel.isValid) return;
    final text = _activeText;
    final cursor = sel.baseOffset.clamp(start, text.length);
    final updated = text.replaceRange(start, cursor, snippet);
    final nextCursor = (start + snippet.length - cursorBack).clamp(
      start,
      updated.length,
    );
    setState(() {
      _slashStartOffset = null;
      _slashQuery = '';
      _activeSlashIndex = 0;
    });
    _setActiveValue(updated, TextSelection.collapsed(offset: nextCursor));
  }

  Widget _buildLiveMermaidPreview(
    BuildContext context,
    String language,
    String source,
    VoidCallback revealSource,
  ) {
    return MermaidDiagramCard(
      key: ValueKey<String>('live-mermaid-${source.hashCode}'),
      source: source,
      l10n: AppLocalizations.of(context)!,
      onEditSource: revealSource,
    );
  }

  List<({String label, String snippet, String keywords, int cursorBack})>
  _slashCommands(AppLocalizations l10n) {
    final all =
        <({String label, String snippet, String keywords, int cursorBack})>[
          (
            label: l10n.slashHeading1,
            snippet: '# ',
            keywords: 'h1 heading1 title',
            cursorBack: 0,
          ),
          (
            label: l10n.slashHeading2,
            snippet: '## ',
            keywords: 'h2 heading2',
            cursorBack: 0,
          ),
          (
            label: l10n.slashBulletList,
            snippet: '- ',
            keywords: 'bullet list ul',
            cursorBack: 0,
          ),
          (
            label: l10n.slashNumberedList,
            snippet: '1. ',
            keywords: 'number ordered ol',
            cursorBack: 0,
          ),
          (
            label: l10n.slashTaskList,
            snippet: '- [ ] ',
            keywords: 'todo task checkbox check',
            cursorBack: 0,
          ),
          (
            label: l10n.slashQuote,
            snippet: '> ',
            keywords: 'quote blockquote',
            cursorBack: 0,
          ),
          (
            label: l10n.slashCallout,
            snippet: '> [!note] ',
            keywords: 'callout note info tip',
            cursorBack: 0,
          ),
          (
            label: l10n.slashCodeBlock,
            snippet: '```\n\n```',
            keywords: 'code fence snippet',
            cursorBack: 4,
          ),
          (
            label: l10n.slashMermaid,
            snippet: '```mermaid\nflowchart LR\n  A[Start] --> B[End]\n```',
            keywords: 'mermaid diagram flowchart akış diyagramı',
            cursorBack: 0,
          ),
          (
            label: l10n.slashTable,
            snippet: '| A | B |\n| --- | --- |\n|  |  |',
            keywords: 'table grid',
            cursorBack: 0,
          ),
          (
            label: l10n.slashDivider,
            snippet: '---\n',
            keywords: 'divider hr line rule',
            cursorBack: 0,
          ),
          (
            label: l10n.slashInternalLink,
            snippet: '[[',
            keywords: 'link wikilink note',
            cursorBack: 0,
          ),
        ];
    final q = _slashQuery.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all
        .where(
          (item) =>
              item.label.toLowerCase().contains(q) || item.keywords.contains(q),
        )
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
      _loadBothControllers(
        nextText,
        selection: const TextSelection.collapsed(offset: 0),
      );
    });
  }

  Future<void> _saveEdit({bool exitEditMode = true}) async {
    if (_isSaving) return;
    _autoSaveTimer?.cancel();
    final savedRevision = _editRevision;
    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    try {
      await widget.controller.saveSelectedNote(
        _composeFullDocument(),
        exitEditMode: exitEditMode,
      );
      if (mounted && _editRevision == savedRevision) {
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
      if (mounted) {
        setState(() => _isSaving = false);
        if (_editRevision != savedRevision &&
            _hasUnsavedChanges &&
            !exitEditMode) {
          unawaited(_saveEdit(exitEditMode: false));
        }
      }
    }
  }

  int _countFindMatches(String query) {
    if (query.isEmpty) return 0;
    final lowerText = _activeText.toLowerCase();
    final lowerQuery = query.toLowerCase();
    var count = 0;
    var index = 0;
    while (true) {
      final hit = lowerText.indexOf(lowerQuery, index);
      if (hit == -1) break;
      count++;
      index = hit + lowerQuery.length;
    }
    return count;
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
    _editorFocusNode.requestFocus();
  }

  void _findPrev() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final text = _activeText;
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final selection = _activeSelection;
    final searchBefore = selection.isValid
        ? (selection.start - 1).clamp(0, text.length)
        : text.length;
    var index = searchBefore > 0
        ? lowerText.lastIndexOf(lowerQuery, searchBefore)
        : -1;
    if (index == -1) {
      index = lowerText.lastIndexOf(lowerQuery);
    }
    if (index == -1) return;
    _setActiveValue(
      text,
      TextSelection(baseOffset: index, extentOffset: index + query.length),
    );
    _editorFocusNode.requestFocus();
  }

  void _replaceOne() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final selection = _activeSelection;
    final text = _activeText;
    if (selection.isValid &&
        !selection.isCollapsed &&
        selection.end <= text.length &&
        text.substring(selection.start, selection.end).toLowerCase() ==
            query.toLowerCase()) {
      _setActiveValue(
        text.replaceRange(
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
    final restored = await showDialog<bool>(
      context: context,
      builder: (context) =>
          VersionHistoryDialog(controller: controller, entries: entries),
    );
    if (restored == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            l10n.historyRestored,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
      );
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
      final fullTarget = parts.first.trim();
      final baseTarget = fullTarget.split('#').first.trim();
      final display = parts.length > 1 ? parts[1].trim() : fullTarget;
      final encoded = Uri.encodeComponent(
        fullTarget.contains('#') ? fullTarget : baseTarget,
      );
      return '[$display](locus://note/$encoded)';
    });

    // Convert standalone [mm:ss] or [hh:mm:ss] tokens into clickable media
    // seek links (skipping markdown links `[text](url)` and footnotes `[^1]`).
    processed = processed.replaceAllMapped(
      RegExp(r'(?<!\!)\[(\d{1,2}:\d{2}(?::\d{2})?)\](?!\()'),
      (match) {
        final raw = match.group(1)!;
        final sec = MediaService.parseTimestampSeconds(raw);
        if (sec == null) return match.group(0)!;
        return '[$raw](locus://timestamp/$sec)';
      },
    );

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

  String? _selectedTextForDictionary() {
    if (!widget.controller.isEditing) return null;
    final text = _activeText;
    final selection = _activeSelection;
    if (!selection.isValid || selection.isCollapsed) return null;
    final start = selection.start.clamp(0, text.length);
    final end = selection.end.clamp(0, text.length);
    if (end <= start) return null;
    final selected = text.substring(start, end).trim();
    return selected.isEmpty ? null : selected;
  }

  Future<void> _handleDictionaryCommand() async {
    final selected = _selectedTextForDictionary();
    if (selected != null) {
      await _lookupDictionary(selected);
      return;
    }
    _openDictionarySearch();
  }

  void _openDictionarySearch() {
    setState(() {
      _dictionaryOpen = true;
      _dictionarySearchMode = true;
      _dictionaryResult = null;
      _dictionaryAnchor = null;
      _dictionarySearchController.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _dictionaryOpen && _dictionarySearchMode) {
        _dictionarySearchFocus.requestFocus();
      }
    });
  }

  Offset? _toDictionaryLocal(Offset? global) {
    if (global == null) return null;
    final render = _dictionaryStackKey.currentContext?.findRenderObject();
    if (render is! RenderBox || !render.hasSize) return null;
    return render.globalToLocal(global);
  }

  Future<void> _lookupDictionary(
    String rawText, {
    Offset? globalAnchor,
    bool keepSearchField = false,
  }) async {
    final query = rawText.trim();
    if (query.isEmpty) {
      if (keepSearchField) {
        setState(() {
          _dictionaryOpen = true;
          _dictionarySearchMode = true;
          _dictionaryResult = null;
        });
      }
      return;
    }
    final requestId = ++_dictionaryRequestId;
    setState(() {
      _dictionaryOpen = true;
      _dictionarySearchMode = keepSearchField;
      _dictionaryResult = null;
      if (globalAnchor != null) {
        _dictionaryAnchor = _toDictionaryLocal(globalAnchor);
      } else if (!keepSearchField) {
        _dictionaryAnchor = null;
      }
    });
    final result = await DictionaryService.instance.lookup(query);
    if (!mounted || requestId != _dictionaryRequestId) return;
    setState(() {
      _dictionaryResult = result;
    });
  }

  void _closeDictionaryLookup() {
    if (!_dictionaryOpen) return;
    _dictionaryRequestId++;
    setState(() {
      _dictionaryOpen = false;
      _dictionarySearchMode = false;
      _dictionaryResult = null;
      _dictionaryAnchor = null;
    });
  }

  Offset? _selectionAnchor(
    EditableTextState editable,
    TextSelection selection,
  ) {
    try {
      final boxes = editable.renderEditable.getBoxesForSelection(selection);
      if (boxes.isNotEmpty) {
        final box = boxes.first;
        return editable.renderEditable.localToGlobal(
          Offset(box.left, box.bottom),
        );
      }
    } catch (_) {
      // Fall through to a coarse caret anchor below.
    }
    try {
      final caret = editable.renderEditable.getLocalRectForCaret(
        selection.extent,
      );
      return editable.renderEditable.localToGlobal(caret.bottomLeft);
    } catch (_) {
      return null;
    }
  }

  List<ContextMenuButtonItem> _dictionaryContextMenuItems(
    BuildContext context,
    EditableTextState editable,
  ) {
    final selection = editable.textEditingValue.selection;
    if (!selection.isValid || selection.isCollapsed) {
      return const <ContextMenuButtonItem>[];
    }
    final text = selection.textInside(editable.textEditingValue.text).trim();
    if (text.isEmpty) return const <ContextMenuButtonItem>[];
    final l10n = AppLocalizations.of(context)!;
    final anchor = _selectionAnchor(editable, selection);
    return <ContextMenuButtonItem>[
      ContextMenuButtonItem(
        label: l10n.dictionaryLookupAction,
        onPressed: () {
          editable.hideToolbar();
          unawaited(_lookupDictionary(text, globalAnchor: anchor));
        },
      ),
    ];
  }

  Widget _buildSourceContextMenu(
    BuildContext context,
    EditableTextState editable,
  ) => _buildSelectionContextMenu(context, editable, editing: true);

  Widget _buildSelectionContextMenu(
    BuildContext context,
    EditableTextState editable, {
    required bool editing,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final value = editable.textEditingValue;
    final selection = value.selection;
    final selected = selection.isValid &&
            !selection.isCollapsed &&
            selection.end <= value.text.length
        ? value.text.substring(selection.start, selection.end)
        : '';
    final clean = selected.trim();
    final entries = <_SelectionMenuItem>[];
    for (final item in editable.contextMenuButtonItems) {
      final label = item.label;
      final action = item.onPressed;
      if (label == null || label.trim().isEmpty || action == null) continue;
      entries.add(_SelectionMenuItem(label: label, onSelected: action));
    }
    final int? start = editing && selection.isValid ? selection.start : null;
    final int? end = editing && selection.isValid ? selection.end : null;
    if (editing) {
      entries.add(
        _SelectionMenuItem(
          label: l10n.selectionPastePlain,
          icon: LucideIcons.clipboardPaste,
          onSelected: () => unawaited(
            _pastePlainFromClipboard(
              selected,
              selectionStart: start,
              selectionEnd: end,
            ),
          ),
        ),
      );
    }
    if (clean.isNotEmpty) {
      final dictionaryAnchor = _selectionAnchor(editable, selection);
      final suggestions = _suggestLinkedNotes(clean);
      entries.addAll(<_SelectionMenuItem>[
        _SelectionMenuItem(
          label: l10n.dictionaryLookupAction,
          icon: LucideIcons.bookOpen,
          onSelected: () => unawaited(
            _lookupDictionary(clean, globalAnchor: dictionaryAnchor),
          ),
        ),
        _SelectionMenuItem(
          label: l10n.selectionAddLink,
          icon: LucideIcons.link,
          onSelected: () => unawaited(
            _addWikilinkFromSelection(
              selected,
              editing: editing,
              selectionStart: start,
              selectionEnd: end,
            ),
          ),
        ),
        if (suggestions.isNotEmpty)
          _SelectionMenuItem(
            label: l10n.selectionSuggestLinked,
            icon: LucideIcons.sparkles,
            onSelected: () => unawaited(
              _suggestLinkedNoteForSelection(
                selected,
                editing: editing,
                selectionStart: start,
                selectionEnd: end,
              ),
            ),
          ),
        _SelectionMenuItem(
          label: l10n.selectionAddExternalLink,
          icon: LucideIcons.externalLink,
          onSelected: () => unawaited(
            _addExternalLinkFromSelection(
              selected,
              editing: editing,
              selectionStart: start,
              selectionEnd: end,
            ),
          ),
        ),
        _SelectionMenuItem(
          label: l10n.selectionSearchVault,
          icon: LucideIcons.search,
          onSelected: () =>
              widget.controller.openSearchOverlay(query: clean),
        ),
        _SelectionMenuItem(
          label: l10n.extractSelectionToNote,
          icon: LucideIcons.filePlus,
          onSelected: () => unawaited(
            _extractSelectionFlow(
              selected,
              editing: editing,
              selectionStart: start,
              selectionEnd: end,
            ),
          ),
        ),
        _SelectionMenuItem(
          label: l10n.selectionHeadingMenu,
          icon: LucideIcons.heading,
          children: [
            _SelectionMenuItem(
              label: l10n.selectionHeadingNormal,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _transformSelectionLines(
                    s,
                    (line, _) => line.replaceFirst(
                      RegExp(r'^#{1,6}\s+'),
                      '',
                    ),
                  ),
                ),
              ),
            ),
            for (final (label, prefix) in <(String, String)>[
              (l10n.mobileH1, '# '),
              (l10n.mobileH2, '## '),
              (l10n.mobileH3, '### '),
            ])
              _SelectionMenuItem(
                label: label,
                onSelected: () => unawaited(
                  _applySelectionTextTransform(
                    selected,
                    editing: editing,
                    selectionStart: start,
                    selectionEnd: end,
                    transform: (s) => _transformSelectionLines(
                      s,
                      (line, _) =>
                          '$prefix${line.replaceFirst(RegExp(r'^#{1,6}\s+'), '')}',
                    ),
                  ),
                ),
              ),
          ],
        ),
        _SelectionMenuItem(
          label: l10n.selectionFormatMenu,
          icon: LucideIcons.bold,
          children: [
            _SelectionMenuItem(
              label: l10n.selectionFormatBold,
              icon: LucideIcons.bold,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _wrapSelectionText(s, '**'),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatItalic,
              icon: LucideIcons.italic,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _wrapSelectionText(s, '*'),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatStrike,
              icon: LucideIcons.strikethrough,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _wrapSelectionText(s, '~~'),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatCode,
              icon: LucideIcons.code,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _wrapSelectionText(s, '`'),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatQuote,
              icon: LucideIcons.textQuote,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _transformSelectionLines(
                    s,
                    (line, _) =>
                        line.startsWith('> ') ? line.substring(2) : '> $line',
                  ),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatBulletList,
              icon: LucideIcons.list,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _prefixSelectionLines(s, '- '),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatNumberedList,
              icon: LucideIcons.listOrdered,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _transformSelectionLines(
                    s,
                    (line, i) => '${i + 1}. '
                        '${line.replaceFirst(RegExp(r'^(\d+\.\s+|[-*+]\s+\[[ xX]\]\s+|[-*+]\s+)'), '')}',
                  ),
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionFormatTaskList,
              icon: LucideIcons.listChecks,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => _prefixSelectionLines(s, '- [ ] '),
                ),
              ),
            ),
          ],
        ),
        _SelectionMenuItem(
          label: l10n.selectionInsertMenu,
          icon: LucideIcons.plus,
          children: [
            _SelectionMenuItem(
              label: l10n.selectionInsertCallout,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) =>
                      '> [!note]\n${_transformSelectionLines(s, (line, _) => '> $line')}',
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionInsertMath,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => '\$\$\n$s\n\$\$',
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionInsertTable,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => '| ${s.replaceAll('\n', ' ')} |\n| --- |',
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionInsertCodeBlock,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => '```\n$s\n```',
                ),
              ),
            ),
            _SelectionMenuItem(
              label: l10n.selectionInsertDivider,
              onSelected: () => unawaited(
                _applySelectionTextTransform(
                  selected,
                  editing: editing,
                  selectionStart: start,
                  selectionEnd: end,
                  transform: (s) => '$s\n\n---',
                ),
              ),
            ),
          ],
        ),
      ]);
    }
    return _SelectionMenuOverlay(
      anchor: editable.contextMenuAnchors.primaryAnchor,
      entries: entries,
      onDismiss: editable.hideToolbar,
    );
  }

  String _transformSelectionLines(
    String source,
    String Function(String line, int index) transform,
  ) {
    final lines = source.split('\n');
    return [
      for (var i = 0; i < lines.length; i++) transform(lines[i], i),
    ].join('\n');
  }

  String _prefixSelectionLines(String source, String prefix) {
    return _transformSelectionLines(
      source,
      (line, _) => line.trim().isEmpty ? line : '$prefix$line',
    );
  }

  String _wrapSelectionText(String source, String token) {
    if (source.startsWith(token) &&
        source.endsWith(token) &&
        source.length >= token.length * 2) {
      return source.substring(token.length, source.length - token.length);
    }
    return '$token$source$token';
  }

  List<NoteDocument> _suggestLinkedNotes(String selected) {
    final q = selected.toLowerCase();
    final words = q
        .split(RegExp(r'\s+'))
        .where((word) => word.length >= 3)
        .toList(growable: false);
    final currentPath = widget.controller.selectedNode?.note?.relativePath;
    final scored = <({NoteDocument note, int score})>[];
    for (final note in widget.controller.snapshot.notes) {
      if (note.relativePath == currentPath) continue;
      final title = note.title.toLowerCase();
      var score = 0;
      if (title == q) score += 100;
      if (title.contains(q) || q.contains(title)) score += 40;
      for (final alias in note.aliases) {
        final a = alias.toLowerCase();
        if (a == q) score += 80;
        if (a.contains(q) || q.contains(a)) score += 25;
      }
      for (final word in words) {
        if (title.contains(word)) score += 10;
        if (note.tags.any((tag) => tag.toLowerCase() == word)) score += 6;
        if (note.body.toLowerCase().contains(word)) score += 2;
      }
      if (score > 0) scored.add((note: note, score: score));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(5).map((entry) => entry.note).toList(growable: false);
  }

  Future<void> _applySelectionTextTransform(
    String selected, {
    required bool editing,
    required int? selectionStart,
    required int? selectionEnd,
    required String Function(String selected) transform,
  }) {
    final replacement = transform(selected);
    return _replaceSelection(
      selected: selected,
      replacement: replacement,
      editing: editing,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
  }

  Future<void> _replaceSelection({
    required String selected,
    required String replacement,
    required bool editing,
    required int? selectionStart,
    required int? selectionEnd,
  }) async {
    if (editing && widget.controller.isEditing) {
      final text = _activeText;
      var start = selectionStart;
      var end = selectionEnd;
      if (start == null ||
          end == null ||
          start < 0 ||
          end > text.length ||
          start > end ||
          text.substring(start, end) != selected) {
        final found = selected.isEmpty ? -1 : text.indexOf(selected);
        if (found == -1) {
          if (mounted) {
            _showComposerNotice(
              AppLocalizations.of(context)!.selectionSourceNotFound,
            );
          }
          return;
        }
        start = found;
        end = found + selected.length;
      }
      final updated = text.replaceRange(start, end, replacement);
      _lastObservedText = updated;
      _setActiveValue(
        updated,
        TextSelection.collapsed(offset: start + replacement.length),
      );
      if (mounted) setState(() {});
      await _saveEdit(exitEditMode: false);
      return;
    }
    final note = widget.controller.selectedNode?.note;
    if (note == null) return;
    final raw = note.rawContent;
    var needle = selected;
    var index = needle.isEmpty ? -1 : raw.indexOf(needle);
    if (index == -1) {
      needle = selected.trim();
      index = needle.isEmpty ? -1 : raw.indexOf(needle);
    }
    if (index == -1) {
      if (mounted) {
        _showComposerNotice(
          AppLocalizations.of(context)!.selectionSourceNotFound,
        );
      }
      return;
    }
    final updated = raw.replaceRange(index, index + needle.length, replacement);
    await widget.controller.saveSelectedNote(updated, exitEditMode: false);
  }

  Future<void> _pastePlainFromClipboard(
    String selected, {
    int? selectionStart,
    int? selectionEnd,
  }) async {
    if (!widget.controller.isEditing) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;
    await _replaceSelection(
      selected: selected,
      replacement: text,
      editing: true,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
  }

  Future<String?> _promptSelectionText({
    required String title,
    required String label,
    required String initial,
  }) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          title,
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: controller,
            autofocus: true,
            style: AppTheme.ui(size: AppTokens.textMeta),
            decoration: InputDecoration(labelText: label),
            onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text),
            child: Text(AppLocalizations.of(context)!.confirmLabel),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      controller.dispose,
    );
    if (result == null || result.trim().isEmpty) return null;
    return result.trim();
  }

  Future<void> _addWikilinkFromSelection(
    String selected, {
    required bool editing,
    required int? selectionStart,
    required int? selectionEnd,
  }) async {
    final clean = selected.trim();
    if (clean.isEmpty) return;
    final name = await _promptSelectionText(
      title: AppLocalizations.of(context)!.linkNoteDialogTitle,
      label: AppLocalizations.of(context)!.linkNoteDialogLabel,
      initial: clean.replaceAll(RegExp(r'\s+'), ' '),
    );
    if (name == null || !mounted) return;
    final controller = widget.controller;
    final existing = controller.snapshot.notes
        .where(
          (note) =>
              note.title.toLowerCase() == name.toLowerCase() ||
              note.relativePath.toLowerCase() == name.toLowerCase() ||
              note.relativePath
                      .toLowerCase() ==
                  '${name.toLowerCase()}.md' ||
              note.aliases.any(
                (alias) => alias.toLowerCase() == name.toLowerCase(),
              ),
        )
        .firstOrNull;
    final linkTitle = existing?.title ?? name;
    final replacement = linkTitle.toLowerCase() == clean.toLowerCase()
        ? '[[$linkTitle]]'
        : '[[$linkTitle|$clean]]';
    await _replaceSelection(
      selected: selected,
      replacement: replacement,
      editing: editing,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
    if (existing == null) {
      try {
        await controller.createNote(
          title: name,
          initialBody: '# $name\n\n',
          openDrawer: false,
          select: false,
        );
      } catch (_) {
        // The link remains valid even if the note file could not be created.
      }
    }
  }

  Future<void> _addExternalLinkFromSelection(
    String selected, {
    required bool editing,
    required int? selectionStart,
    required int? selectionEnd,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final clean = selected.trim();
    if (clean.isEmpty) return;
    final urlController = TextEditingController();
    final labelController = TextEditingController(text: clean);
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          l10n.externalLinkDialogTitle,
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: urlController,
                autofocus: true,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(labelText: l10n.externalLinkUrlLabel),
              ),
              const SizedBox(height: AppTokens.space2),
              TextField(
                controller: labelController,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(labelText: l10n.externalLinkTextLabel),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () {
              final url = urlController.text.trim();
              if (url.isEmpty) return;
              Navigator.of(dialogContext).pop((url, labelController.text.trim()));
            },
            child: Text(l10n.confirmLabel),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      urlController.dispose,
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      labelController.dispose,
    );
    if (result == null || !mounted) return;
    final url = result.$1;
    final label = result.$2.isEmpty ? clean : result.$2;
    final destination = url.contains('://') ? url : 'https://$url';
    await _replaceSelection(
      selected: selected,
      replacement: '[$label]($destination)',
      editing: editing,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
  }

  Future<void> _suggestLinkedNoteForSelection(
    String selected, {
    required bool editing,
    required int? selectionStart,
    required int? selectionEnd,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final suggestions = _suggestLinkedNotes(selected.trim());
    if (suggestions.isEmpty) {
      _showComposerNotice(l10n.linkedNoteNoSuggestions);
      return;
    }
    final choice = await showDialog<NoteDocument>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          l10n.linkedNoteSuggestionsTitle,
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        children: [
          for (final note in suggestions)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(note),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.fileText,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Expanded(
                    child: Text(
                      note.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(size: AppTokens.textMeta),
                    ),
                  ),
                  if (note.folder.isNotEmpty)
                    Text(
                      note.folder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final clean = selected.trim();
    final replacement = choice.title.toLowerCase() == clean.toLowerCase()
        ? '[[${choice.title}]]'
        : '[[${choice.title}|$clean]]';
    await _replaceSelection(
      selected: selected,
      replacement: replacement,
      editing: editing,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
  }

  Widget _buildDictionarySearchField(AppLocalizations l10n) {
    return TextField(
      controller: _dictionarySearchController,
      focusNode: _dictionarySearchFocus,
      autofocus: true,
      textInputAction: TextInputAction.search,
      style: AppTheme.ui(size: AppTokens.textBody, color: AppTokens.inkPrimary),
      decoration: InputDecoration(
        hintText: l10n.dictionarySearchHint,
        hintStyle: AppTheme.ui(
          size: AppTokens.textBody,
          color: AppTokens.inkMuted,
        ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: AppTokens.space2,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide(color: AppTokens.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide(color: AppTokens.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide(color: AppTokens.accentPrimary, width: 1.5),
        ),
      ),
      onSubmitted: (value) =>
          unawaited(_lookupDictionary(value, keepSearchField: true)),
    );
  }

  Widget _buildDictionaryLayer(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final reducedMotion =
        widget.controller.reducedMotion ||
        MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final double cardWidth = math.min<double>(
          DictionaryLookupCard.width,
          math.max(240.0, maxWidth - AppTokens.space6),
        );
        final anchor =
            _dictionaryAnchor ??
            Offset(maxWidth - AppTokens.space6, AppTokens.topBarHeight + 32);
        final double maxCardHeight = math.min(
          420.0,
          math.max(160.0, constraints.maxHeight - AppTokens.space6),
        );
        final double left = (anchor.dx - 24)
            .clamp(
              AppTokens.space3,
              math
                  .max(
                    AppTokens.space3,
                    maxWidth - cardWidth - AppTokens.space3,
                  )
                  .toDouble(),
            )
            .toDouble();
        final belowTop = anchor.dy + AppTokens.space2;
        final belowSpace = constraints.maxHeight - belowTop - AppTokens.space3;
        final aboveSpace = anchor.dy - AppTokens.space3 - AppTokens.space2;
        final placeBelow = belowSpace >= 180 || belowSpace >= aboveSpace;
        final double? top = placeBelow ? belowTop : null;
        final double? bottom = placeBelow
            ? null
            : constraints.maxHeight - anchor.dy + AppTokens.space2;
        final double available = math.max(
          120.0,
          placeBelow ? belowSpace : aboveSpace,
        );
        final card = DictionaryLookupCard(
          key: ValueKey<String>('dictionary-card-$_dictionaryRequestId'),
          result: _dictionaryResult,
          searchField: _dictionarySearchMode
              ? _buildDictionarySearchField(l10n)
              : null,
          onClose: _closeDictionaryLookup,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _closeDictionaryLookup,
                child: const SizedBox.expand(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              bottom: bottom,
              width: cardWidth,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: math.min<double>(maxCardHeight, available),
                ),
                child: TweenAnimationBuilder<double>(
                  key: ValueKey<String>(
                    'dictionary-anim-$_dictionaryRequestId',
                  ),
                  tween: Tween<double>(begin: 0, end: 1),
                  duration: reducedMotion
                      ? Duration.zero
                      : AppTokens.motionMicro,
                  curve: AppTokens.curveStandard,
                  builder: (context, t, child) => Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0, (1 - t) * 4),
                      child: child,
                    ),
                  ),
                  child: card,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  double _paperHorizontalPadding(BuildContext context) {
    final touch = isTouchLayout(context);
    final isFullTab = !widget.isBottomSheet && widget.width == double.infinity;
    if (isFullTab) {
      return touch ? AppTokens.space5 : AppTokens.space8;
    }
    return widget.hideChromeHeader || touch
        ? AppTokens.space5
        : AppTokens.space4;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final node = controller.selectedNode;
    final isFullTab = !widget.isBottomSheet && widget.width == double.infinity;
    // Keyed subtrees replace the previous editor/reader instance immediately on
    // note or mode changes; no outgoing subtree is kept alive by a switcher.
    final titleOwner =
        node != null && node.note != null && controller.isEditing
        ? '${node.id}:edit'
        : null;
    if (titleOwner != _titleBlockOwner) {
      _titleBlockOwner = titleOwner;
      if (titleOwner != null) _titleBlockKey = GlobalKey();
    }

    if (node != null &&
        !_inlineTitleFocusNode.hasFocus &&
        _inlineTitleController.text != node.label) {
      _inlineTitleController.text = node.label;
    }

    final showViewHeader = isFullTab && !widget.hideChromeHeader;
    final viewHeader = showViewHeader && node != null
        ? _buildViewHeader(node, controller)
        : null;
    Widget content = node == null
        ? _buildEmptySelection()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!showViewHeader && !widget.hideChromeHeader) ...[
                _buildHeader(node, controller, isFullTab: isFullTab),
                if (!isFullTab)
                  Divider(height: 1, color: AppTokens.borderSubtle),
              ],
              Expanded(
                child:
                    node.note != null &&
                        NoteLockService.isLocked(node.note!.rawContent)
                    ? KeyedSubtree(
                        key: ValueKey<String>('lock-${node.id}'),
                        child: _LockedNoteGate(
                          controller: controller,
                          noteId: node.note!.id,
                          title: node.note!.title,
                        ),
                      )
                    : controller.isEditing && node.note != null
                    ? KeyedSubtree(
                        key: ValueKey<String>('edit-${node.id}'),
                        child: _buildEditor(),
                      )
                    : KeyedSubtree(
                        key: ValueKey<String>('read-${node.id}'),
                        child: _buildReader(node, controller),
                      ),
              ),
            ],
          );

    final Widget body;
    if (isFullTab) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (viewHeader != null) viewHeader,
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: content,
              ),
            ),
          ),
        ],
      );
    } else {
      body = content;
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
            ? Border.all(color: AppTokens.borderSubtle, width: 1)
            : isFullTab
            ? null
            : Border(
                left: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
              ),
      ),
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          if (_dictionaryOpen)
            const SingleActivator(LogicalKeyboardKey.escape):
                _closeDictionaryLookup,
        },
        child: Stack(
          key: _dictionaryStackKey,
          children: [
            Column(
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
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusFull,
                        ),
                      ),
                    ),
                  ),
                Expanded(child: body),
              ],
            ),
            if (_dictionaryOpen)
              Positioned.fill(child: _buildDictionaryLayer(context)),
          ],
        ),
      ),
    );
  }

  /// Obsidian-style borderless inline H1 document title (editable to rename
  /// the note file on real vaults) with its tag strip underneath.
  Widget _buildDocumentTitleBlock(
    GraphNode node,
    WorkspaceController controller, {
    bool showTags = true,
  }) {
    final hidden = controller.isNodeLabelHidden(node.id);
    final canRename =
        !hidden &&
        node.note != null &&
        !node.isGhost &&
        !controller.snapshot.isSample;
    final isPhone = widget.hideChromeHeader;
    final titleStyle = AppTheme.heading(
      size: isPhone ? 28 : AppTokens.textDocumentTitle,
    ).copyWith(height: 1.24);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        canRename
            ? Focus(
                onFocusChange: (focused) {
                  if (!focused) {
                    unawaited(_commitInlineTitleRename(node));
                  }
                },
                child: TextField(
                  controller: _inlineTitleController,
                  focusNode: _inlineTitleFocusNode,
                  style: titleStyle,
                  maxLines: 2,
                  minLines: 1,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _commitInlineTitleRename(node),
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                  ),
                ),
              )
            : Text(
                hidden ? '••••••' : node.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: titleStyle,
              ),
        if (showTags && node.tags.isNotEmpty) ...[
          const SizedBox(height: AppTokens.space2),
          Wrap(
            spacing: AppTokens.space1,
            runSpacing: AppTokens.space1,
            children: [
              for (final tag in node.tags)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTokens.elevated.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                  ),
                  child: Text(
                    '#$tag',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  void _maybeScheduleTitleMeasure(BuildContext context, GraphNode node) {
    final width = MediaQuery.sizeOf(context).width.toStringAsFixed(1);
    final scale = MediaQuery.textScalerOf(context).scale(1).toStringAsFixed(2);
    final signature =
        '${node.id}|${node.label}|${node.tags.join(',')}|$width|$scale';
    if (_lastTitleMeasureSignature == signature) return;
    _lastTitleMeasureSignature = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final render = _titleBlockKey.currentContext?.findRenderObject();
      if (render is! RenderBox || !render.hasSize) return;
      final height = render.size.height;
      if (height <= 0 || (height - _titleBlockHeight).abs() <= 0.5) return;
      setState(() => _titleBlockHeight = height);
    });
  }

  /// Fixed 36px Obsidian-style View Header: back/forward + clickable breadcrumb
  /// + calm reading/edit toggle and overflow menu.
  Widget _buildViewHeader(GraphNode node, WorkspaceController controller) {
    final l10n = AppLocalizations.of(context)!;
    final hidden = controller.isNodeLabelHidden(node.id);
    final displayTitle = hidden ? '••••••' : node.label;
    final folder = node.note?.folder ?? '';
    final crumbs = <String>[
      if (folder.trim().isNotEmpty)
        ...folder.split('/').where((part) => part.isNotEmpty),
      displayTitle,
    ];

    Widget navButton({
      required IconData icon,
      required String tooltip,
      required VoidCallback? onTap,
    }) {
      return Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          child: SizedBox(
            width: 26,
            height: 26,
            child: Icon(
              icon,
              size: AppTokens.iconXs,
              color: onTap == null
                  ? AppTokens.inkMuted.withValues(alpha: 0.35)
                  : AppTokens.inkSecondary,
            ),
          ),
        ),
      );
    }

    final modeTooltip = controller.isEditing ? l10n.statusReading : l10n.edit;
    final modeIcon = controller.isEditing
        ? LucideIcons.bookOpen
        : LucideIcons.pencil;
    return Container(
      key: const ValueKey('note-view-header'),
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      decoration: BoxDecoration(
        color: AppTokens.canvas,
        border: Border(
          bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
        ),
      ),
      child: Row(
        children: [
          navButton(
            icon: LucideIcons.arrowLeft,
            tooltip: l10n.mobileBack,
            onTap: widget.onNavigateBack,
          ),
          const SizedBox(width: 2),
          navButton(
            icon: LucideIcons.arrowRight,
            tooltip: l10n.mobileForward,
            onTap: widget.onNavigateForward,
          ),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: Tooltip(
              message: displayTitle,
              child: InkWell(
                onTap: widget.onRevealInExplorer,
                borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                hoverColor: AppTokens.hoverBg,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Text(
                    crumbs.join(' / '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w500,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppTokens.space2),
          Stack(
            clipBehavior: Clip.none,
            children: [
              Tooltip(
                message: modeTooltip,
                child: InkWell(
                  onTap: _isSaving
                      ? null
                      : () {
                          if (controller.isEditing) {
                            unawaited(_saveEdit(exitEditMode: true));
                          } else {
                            _enterEditMode(node);
                          }
                        },
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  hoverColor: AppTokens.hoverBg,
                  child: SizedBox(
                    width: 30,
                    height: 30,
                    child: Icon(
                      modeIcon,
                      size: AppTokens.iconSm,
                      color: controller.isEditing
                          ? AppTokens.accentPrimary
                          : AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ),
              if (_hasUnsavedChanges)
                Positioned(
                  right: 5,
                  top: 5,
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppTokens.accentPrimary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 2),
          PopupMenuButton<String>(
            tooltip: l10n.mobileMore,
            padding: EdgeInsets.zero,
            iconSize: AppTokens.iconSm,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            style: IconButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              hoverColor: AppTokens.hoverBg,
            ),
            onSelected: (action) {
              switch (action) {
                case 'focus':
                  controller.focusNodeInLens(node.id);
                case 'bookmark':
                  controller.toggleBookmark();
                case 'stats':
                  unawaited(
                    showNoteStatsDialog(
                      context: context,
                      controller: controller,
                      node: node,
                      l10n: l10n,
                    ),
                  );
                case 'changeIcon':
                  unawaited(_showNoteIconPicker(node));
                case 'copyRelative':
                  if (node.note != null) {
                    unawaited(_copyNoteText(node.note!.relativePath));
                  }
                case 'copyAbsolute':
                  if (node.note != null) {
                    unawaited(_copyNoteText(node.note!.absolutePath));
                  }
                case 'copyUrl':
                  if (node.note != null) {
                    unawaited(
                      _copyNoteText(
                        'locus://open?vault=${Uri.encodeQueryComponent(controller.snapshot.rootPath)}&file=${Uri.encodeQueryComponent(node.note!.relativePath)}',
                      ),
                    );
                  }
                case 'openDefault':
                  if (node.note != null) {
                    unawaited(_openNoteInDefaultApp(node.note!));
                  }
                case 'revealFs':
                  if (node.note != null) {
                    unawaited(_revealNoteInFilesystem(node.note!));
                  }
                case 'showExplorer':
                  widget.onRevealInExplorer?.call();
                case 'localGraph':
                  controller.focusNodeInLens(node.id);
                case 'mode':
                  _setLiveMode(!_liveMode);
                case 'find':
                  setState(() => _isFindOpen = !_isFindOpen);
                case 'insert':
                  unawaited(showInsertSheet(context));
                case 'table':
                  unawaited(_openTableTools());
                case 'yaml':
                  _toggleRawFrontmatter();
                case 'history':
                  unawaited(_openHistory());
                case 'exportHtml':
                  unawaited(_exportHtml());
                case 'exportPdf':
                  unawaited(_exportPdf());
                case 'print':
                  unawaited(_printNote());
                case 'extractSelection':
                  unawaited(_extractSelectionToNote());
                case 'mergeNote':
                  unawaited(_mergeNoteIntoCurrent());
                case 'splitNote':
                  unawaited(openSplitNoteDialog());
                case 'slides':
                  openSlides();
                case 'spellcheck':
                  unawaited(_openSpellcheck());
                case 'focusMode':
                  _toggleFocusMode();
                case 'typewriterMode':
                  _toggleTypewriterMode();
                case 'autoPair':
                  _toggleAutoPair();
                case 'lockNote':
                  unawaited(_lockCurrentNote());
                case 'removeNoteLock':
                  unawaited(_removeNoteLock());
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'focus',
                height: 36,
                child: Text(l10n.focusNoteTooltip),
              ),
              if (node.note != null)
                PopupMenuItem<String>(
                  value: 'bookmark',
                  height: 36,
                  child: Text(l10n.toggleBookmarkCommand),
                ),
              if (node.note != null) ...[
                PopupMenuItem<String>(
                  value: 'stats',
                  height: 36,
                  child: Text(l10n.fileStatsTitle),
                ),
                PopupMenuItem<String>(
                  value: 'changeIcon',
                  height: 36,
                  child: Text(l10n.noteMenuChangeIcon),
                ),
                PopupMenuItem<String>(
                  value: 'copyRelative',
                  height: 36,
                  child: Text(l10n.copyRelativePath),
                ),
                PopupMenuItem<String>(
                  value: 'copyAbsolute',
                  height: 36,
                  child: Text(l10n.copyAbsolutePath),
                ),
                PopupMenuItem<String>(
                  value: 'copyUrl',
                  height: 36,
                  child: Text(l10n.copyLocusUrlCommand),
                ),
                PopupMenuItem<String>(
                  value: 'openDefault',
                  height: 36,
                  child: Text(l10n.openInDefaultApp),
                ),
                PopupMenuItem<String>(
                  value: 'revealFs',
                  height: 36,
                  child: Text(l10n.revealInFilesystem),
                ),
                PopupMenuItem<String>(
                  value: 'showExplorer',
                  height: 36,
                  child: Text(l10n.showInExplorer),
                ),
              ],
              PopupMenuItem<String>(
                value: 'localGraph',
                height: 36,
                child: Text(l10n.openInLocalGraph),
              ),
              if (controller.isEditing) ...[
                const PopupMenuDivider(height: 1),
                PopupMenuItem<String>(
                  value: 'mode',
                  height: 36,
                  child: Text(
                    _liveMode ? l10n.editorModeSource : l10n.editorModeLive,
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'focusMode',
                  height: 36,
                  child: Row(
                    children: [
                      if (_focusMode) ...[
                        const Icon(LucideIcons.check, size: AppTokens.iconXs),
                        const SizedBox(width: AppTokens.space2),
                      ],
                      Text(l10n.focusMode),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'typewriterMode',
                  height: 36,
                  child: Row(
                    children: [
                      if (_typewriterMode) ...[
                        const Icon(LucideIcons.check, size: AppTokens.iconXs),
                        const SizedBox(width: AppTokens.space2),
                      ],
                      Text(l10n.typewriterMode),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'autoPair',
                  height: 36,
                  child: Row(
                    children: [
                      if (_autoPairEnabled) ...[
                        const Icon(LucideIcons.check, size: AppTokens.iconXs),
                        const SizedBox(width: AppTokens.space2),
                      ],
                      Text(l10n.autoPair),
                    ],
                  ),
                ),

                PopupMenuItem<String>(
                  value: 'find',
                  height: 36,
                  child: Text(l10n.editorFindHint),
                ),
                PopupMenuItem<String>(
                  value: 'insert',
                  height: 36,
                  child: Text(l10n.mobileInsert),
                ),
                PopupMenuItem<String>(
                  value: 'table',
                  height: 36,
                  child: Text(l10n.tableTools),
                ),
                PopupMenuItem<String>(
                  value: 'extractSelection',
                  height: 36,
                  child: Text(l10n.extractSelectionToNote),
                ),
                PopupMenuItem<String>(
                  value: 'yaml',
                  height: 36,
                  child: Text(l10n.advancedFrontmatterTooltip),
                ),
              ],
              if (node.note != null &&
                  !NoteLockService.isLocked(node.note!.rawContent)) ...[
                const PopupMenuDivider(height: 1),
                PopupMenuItem<String>(
                  value: 'lockNote',
                  height: 36,
                  child: Text(l10n.lockNoteMenu),
                ),
                if (controller.isNoteUnlocked(node.note!.id))
                  PopupMenuItem<String>(
                    value: 'removeNoteLock',
                    height: 36,
                    child: Text(l10n.lockRemoveMenu),
                  ),
              ],
              const PopupMenuDivider(height: 1),
              PopupMenuItem<String>(
                value: 'history',
                height: 36,
                child: Text(l10n.editorHistoryTooltip),
              ),
              PopupMenuItem<String>(
                value: 'mergeNote',
                height: 36,
                child: Text(l10n.mergeNoteCommand),
              ),
              if (node.note != null) ...[
                PopupMenuItem<String>(
                  value: 'splitNote',
                  height: 36,
                  child: Text(l10n.splitNoteCommand),
                ),
                PopupMenuItem<String>(
                  value: 'slides',
                  height: 36,
                  child: Text(l10n.openSlidesCommand),
                ),
              ],
              PopupMenuItem<String>(
                value: 'spellcheck',
                height: 36,
                child: Text(l10n.spellcheckCommand),
              ),
              PopupMenuItem<String>(
                value: 'exportHtml',
                height: 36,
                child: Text(l10n.exportHtml),
              ),
              PopupMenuItem<String>(
                value: 'exportPdf',
                height: 36,
                child: Text(l10n.exportPdf),
              ),
              PopupMenuItem<String>(
                value: 'print',
                height: 36,
                child: Text(l10n.printNote),
              ),
            ],
            icon: Icon(
              LucideIcons.ellipsisVertical,
              size: AppTokens.iconSm,
              color: AppTokens.inkMuted,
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
            Icon(
              LucideIcons.compass,
              size: AppTokens.iconLg,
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

  Widget _headerIconButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onTap,
    required bool touch,
    Color? color,
    bool active = false,
  }) {
    final boxSize = touch ? kMinTouchTarget : 32.0;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? AppTokens.activeBg : Colors.transparent,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          onTap: onTap,
          child: SizedBox(
            width: boxSize,
            height: boxSize,
            child: Center(
              child: Icon(
                icon,
                size: AppTokens.iconSm,
                color:
                    color ??
                    (active ? AppTokens.accentPrimary : AppTokens.inkMuted),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    GraphNode node,
    WorkspaceController controller, {
    bool isFullTab = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final touch = isTouchLayout(context);
    final hidden = controller.isNodeLabelHidden(node.id);
    final displayTitle = hidden ? '••••••' : node.label;
    final canRename =
        isFullTab &&
        !hidden &&
        node.note != null &&
        !node.isGhost &&
        !controller.snapshot.isSample;

    final horizontalPad = _paperHorizontalPadding(context);
    final btnSize = touch ? kMinTouchTarget : 32.0;
    final bookmarked =
        node.note != null && controller.isBookmarked(node.note!.relativePath);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPad,
        isFullTab ? AppTokens.space4 : AppTokens.space3,
        isFullTab ? horizontalPad : AppTokens.space3,
        isFullTab ? AppTokens.space1 : AppTokens.space2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: canRename
                    ? Focus(
                        onFocusChange: (focused) {
                          if (!focused) {
                            unawaited(_commitInlineTitleRename(node));
                          }
                        },
                        child: TextField(
                          controller: _inlineTitleController,
                          focusNode: _inlineTitleFocusNode,
                          style: AppTheme.heading(
                            size: isFullTab
                                ? AppTokens.textDocumentTitle
                                : AppTokens.textPageTitle,
                          ),
                          maxLines: 2,
                          minLines: 1,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _commitInlineTitleRename(node),
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                          ),
                        ),
                      )
                    : Text(
                        displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.heading(
                          size: isFullTab
                              ? AppTokens.textDocumentTitle
                              : AppTokens.textPageTitle,
                        ),
                      ),
              ),
              const SizedBox(width: AppTokens.space2),
              _headerIconButton(
                tooltip: l10n.focusNoteTooltip,
                icon: LucideIcons.focus,
                touch: touch,
                onTap: () => controller.focusNodeInLens(node.id),
              ),
              if (widget.onToggleExpand != null)
                _headerIconButton(
                  tooltip: widget.isExpanded
                      ? l10n.restorePanelTooltip
                      : l10n.expandPanelTooltip,
                  icon: widget.isExpanded
                      ? LucideIcons.minimize2
                      : LucideIcons.maximize2,
                  touch: touch,
                  onTap: widget.onToggleExpand,
                ),
              if (node.note != null) ...[
                _headerIconButton(
                  tooltip: l10n.toggleBookmarkCommand,
                  icon: bookmarked
                      ? LucideIcons.bookmarkCheck
                      : LucideIcons.bookmark,
                  touch: touch,
                  active: bookmarked,
                  onTap: () => controller.toggleBookmark(),
                ),
                const SizedBox(width: AppTokens.space1),
                if (controller.isEditing)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      backgroundColor: AppTokens.accentPrimary,
                      foregroundColor: AppTokens.accentOnPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      minimumSize: Size(0, touch ? kMinTouchTarget : 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      ),
                    ),
                    onPressed: _isSaving ? null : () => _saveEdit(),
                    icon: const Icon(LucideIcons.check, size: AppTokens.iconXs),
                    label: Text(
                      _isSaving ? l10n.savingLabel : l10n.save,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: FontWeight.w600,
                        color: AppTokens.accentOnPrimary,
                      ),
                    ),
                  )
                else
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      backgroundColor: AppTokens.elevated.withValues(
                        alpha: 0.75,
                      ),
                      foregroundColor: AppTokens.inkPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      minimumSize: Size(0, touch ? kMinTouchTarget : 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      ),
                    ),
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
                    icon: const Icon(
                      LucideIcons.pencil,
                      size: AppTokens.iconXs,
                    ),
                    label: Text(
                      l10n.edit,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: FontWeight.w500,
                      ),
                    ),
                  ),
                const SizedBox(width: AppTokens.space1),
                PopupMenuButton<String>(
                  tooltip: l10n.mobileMore,
                  iconSize: AppTokens.iconSm,
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    tapTargetSize: touch
                        ? MaterialTapTargetSize.padded
                        : MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    ),
                    hoverColor: AppTokens.hoverBg,
                  ),
                  constraints: BoxConstraints(
                    minWidth: btnSize,
                    minHeight: btnSize,
                  ),
                  onSelected: (action) {
                    switch (action) {
                      case 'stats':
                        unawaited(
                          showNoteStatsDialog(
                            context: context,
                            controller: controller,
                            node: node,
                            l10n: l10n,
                          ),
                        );
                      case 'changeIcon':
                        unawaited(_showNoteIconPicker(node));
                      case 'copyRelative':
                        if (node.note != null) {
                          unawaited(_copyNoteText(node.note!.relativePath));
                        }
                      case 'copyAbsolute':
                        if (node.note != null) {
                          unawaited(_copyNoteText(node.note!.absolutePath));
                        }
                      case 'copyUrl':
                        if (node.note != null) {
                          unawaited(
                            _copyNoteText(
                              'locus://open?vault=${Uri.encodeQueryComponent(controller.snapshot.rootPath)}&file=${Uri.encodeQueryComponent(node.note!.relativePath)}',
                            ),
                          );
                        }
                      case 'openDefault':
                        if (node.note != null) {
                          unawaited(_openNoteInDefaultApp(node.note!));
                        }
                      case 'revealFs':
                        if (node.note != null) {
                          unawaited(_revealNoteInFilesystem(node.note!));
                        }
                      case 'showExplorer':
                        widget.onRevealInExplorer?.call();
                      case 'localGraph':
                        controller.focusNodeInLens(node.id);
                      case 'mode':
                        _setLiveMode(!_liveMode);
                      case 'find':
                        setState(() => _isFindOpen = !_isFindOpen);
                      case 'insert':
                        unawaited(showInsertSheet(context));
                      case 'table':
                        unawaited(_openTableTools());
                      case 'yaml':
                        _toggleRawFrontmatter();
                      case 'history':
                        unawaited(_openHistory());
                      case 'exportHtml':
                        unawaited(_exportHtml());
                      case 'exportPdf':
                        unawaited(_exportPdf());
                      case 'print':
                        unawaited(_printNote());
                      case 'extractSelection':
                        unawaited(_extractSelectionToNote());
                      case 'mergeNote':
                        unawaited(_mergeNoteIntoCurrent());
                      case 'splitNote':
                        unawaited(openSplitNoteDialog());
                      case 'slides':
                        openSlides();
                      case 'spellcheck':
                        unawaited(_openSpellcheck());
                      case 'focusMode':
                        _toggleFocusMode();
                      case 'typewriterMode':
                        _toggleTypewriterMode();
                      case 'autoPair':
                        _toggleAutoPair();
                      case 'lockNote':
                        unawaited(_lockCurrentNote());
                      case 'removeNoteLock':
                        unawaited(_removeNoteLock());
                    }
                  },
                  itemBuilder: (context) => [
                    if (node.note != null) ...[
                      PopupMenuItem<String>(
                        value: 'stats',
                        height: 36,
                        child: Text(l10n.fileStatsTitle),
                      ),
                      PopupMenuItem<String>(
                        value: 'changeIcon',
                        height: 36,
                        child: Text(l10n.noteMenuChangeIcon),
                      ),
                      PopupMenuItem<String>(
                        value: 'copyRelative',
                        height: 36,
                        child: Text(l10n.copyRelativePath),
                      ),
                      PopupMenuItem<String>(
                        value: 'copyAbsolute',
                        height: 36,
                        child: Text(l10n.copyAbsolutePath),
                      ),
                      PopupMenuItem<String>(
                        value: 'copyUrl',
                        height: 36,
                        child: Text(l10n.copyLocusUrlCommand),
                      ),
                      PopupMenuItem<String>(
                        value: 'openDefault',
                        height: 36,
                        child: Text(l10n.openInDefaultApp),
                      ),
                      PopupMenuItem<String>(
                        value: 'revealFs',
                        height: 36,
                        child: Text(l10n.revealInFilesystem),
                      ),
                      PopupMenuItem<String>(
                        value: 'showExplorer',
                        height: 36,
                        child: Text(l10n.showInExplorer),
                      ),
                      const PopupMenuDivider(height: 1),
                    ],
                    PopupMenuItem<String>(
                      value: 'localGraph',
                      height: 36,
                      child: Text(l10n.openInLocalGraph),
                    ),
                    if (controller.isEditing) ...[
                      PopupMenuItem<String>(
                        value: 'mode',
                        height: 36,
                        child: Text(
                          _liveMode
                              ? l10n.editorModeSource
                              : l10n.editorModeLive,
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'focusMode',
                        height: 36,
                        child: Row(
                          children: [
                            if (_focusMode) ...[
                              const Icon(
                                LucideIcons.check,
                                size: AppTokens.iconXs,
                              ),
                              const SizedBox(width: AppTokens.space2),
                            ],
                            Text(l10n.focusMode),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'typewriterMode',
                        height: 36,
                        child: Row(
                          children: [
                            if (_typewriterMode) ...[
                              const Icon(
                                LucideIcons.check,
                                size: AppTokens.iconXs,
                              ),
                              const SizedBox(width: AppTokens.space2),
                            ],
                            Text(l10n.typewriterMode),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'autoPair',
                        height: 36,
                        child: Row(
                          children: [
                            if (_autoPairEnabled) ...[
                              const Icon(
                                LucideIcons.check,
                                size: AppTokens.iconXs,
                              ),
                              const SizedBox(width: AppTokens.space2),
                            ],
                            Text(l10n.autoPair),
                          ],
                        ),
                      ),

                      PopupMenuItem<String>(
                        value: 'find',
                        height: 36,
                        child: Text(l10n.editorFindHint),
                      ),
                      PopupMenuItem<String>(
                        value: 'insert',
                        height: 36,
                        child: Text(l10n.mobileInsert),
                      ),
                      PopupMenuItem<String>(
                        value: 'table',
                        height: 36,
                        child: Text(l10n.tableTools),
                      ),
                      PopupMenuItem<String>(
                        value: 'extractSelection',
                        height: 36,
                        child: Text(l10n.extractSelectionToNote),
                      ),
                      PopupMenuItem<String>(
                        value: 'yaml',
                        height: 36,
                        child: Text(l10n.advancedFrontmatterTooltip),
                      ),
                      const PopupMenuDivider(height: 1),
                    ],
                    if (node.note != null &&
                        !NoteLockService.isLocked(node.note!.rawContent)) ...[
                      const PopupMenuDivider(height: 1),
                      PopupMenuItem<String>(
                        value: 'lockNote',
                        height: 36,
                        child: Text(l10n.lockNoteMenu),
                      ),
                      if (controller.isNoteUnlocked(node.note!.id))
                        PopupMenuItem<String>(
                          value: 'removeNoteLock',
                          height: 36,
                          child: Text(l10n.lockRemoveMenu),
                        ),
                    ],
                    PopupMenuItem<String>(
                      value: 'history',
                      height: 36,
                      child: Text(l10n.editorHistoryTooltip),
                    ),
                    PopupMenuItem<String>(
                      value: 'mergeNote',
                      height: 36,
                      child: Text(l10n.mergeNoteCommand),
                    ),
                    if (node.note != null) ...[
                      PopupMenuItem<String>(
                        value: 'splitNote',
                        height: 36,
                        child: Text(l10n.splitNoteCommand),
                      ),
                      PopupMenuItem<String>(
                        value: 'slides',
                        height: 36,
                        child: Text(l10n.openSlidesCommand),
                      ),
                    ],
                    PopupMenuItem<String>(
                      value: 'spellcheck',
                      height: 36,
                      child: Text(l10n.spellcheckCommand),
                    ),
                    PopupMenuItem<String>(
                      value: 'exportHtml',
                      height: 36,
                      child: Text(l10n.exportHtml),
                    ),
                    PopupMenuItem<String>(
                      value: 'exportPdf',
                      height: 36,
                      child: Text(l10n.exportPdf),
                    ),
                    PopupMenuItem<String>(
                      value: 'print',
                      height: 36,
                      child: Text(l10n.printNote),
                    ),
                  ],
                  icon: Icon(
                    LucideIcons.ellipsisVertical,
                    size: AppTokens.iconSm,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ],
              _headerIconButton(
                tooltip: l10n.close,
                icon: LucideIcons.x,
                touch: touch,
                onTap: controller.toggleDrawer,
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
                        horizontal: AppTokens.space2,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTokens.elevated.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusFull,
                        ),
                      ),
                      child: Text(
                        '#$tag',
                        style: AppTheme.ui(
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
        : const <
            ({String label, String snippet, String keywords, int cursorBack})
          >[];
    final clampedSlash = slashCommands.isEmpty
        ? 0
        : _activeSlashIndex.clamp(0, slashCommands.length - 1);

    final clampedIndex = suggestions.isEmpty
        ? 0
        : _activeSuggestionIndex.clamp(0, suggestions.length - 1);

    final isMobilePaper = widget.hideChromeHeader;
    final editorFontSize = isMobilePaper
        ? AppTokens.textEditorMobile
        : AppTokens.textEditorDesktop;
    final horizontalPad = _paperHorizontalPadding(context);
    final isFullTab = !widget.isBottomSheet && widget.width == double.infinity;
    final node = widget.controller.selectedNode;
    final bodyHasH1 = _documentBodyStartsWithH1(node?.note);
    final showTitle = isFullTab && node != null && !(isMobilePaper && bodyHasH1);
    if (showTitle) _maybeScheduleTitleMeasure(context, node);
    final titleReserve = showTitle
        ? (_titleBlockHeight > 0 ? _titleBlockHeight : 80.0) + AppTokens.space3
        : AppTokens.space3;
    // LiveMarkdownEditor wraps `padding` OUTSIDE its scroll view, so keep the
    // outer padding horizontal-only and put vertical breathing room inside the
    // scrollable content padding (fixes the old 96px bottom clip).
    final editorPadding = EdgeInsets.symmetric(horizontal: horizontalPad);
    final bottomBreathing = isMobilePaper ? 48.0 : 120.0;
    final editorContentPadding = EdgeInsets.fromLTRB(
      0,
      AppTokens.space2 + titleReserve,
      0,
      bottomBreathing,
    );
    final sourceContentPadding = EdgeInsets.fromLTRB(
      horizontalPad,
      AppTokens.space2 + titleReserve,
      horizontalPad,
      bottomBreathing,
    );
    final touch = isTouchLayout(context);
    final findBtnSize = touch ? kMinTouchTarget : 32.0;
    final matchCount = _isFindOpen
        ? _countFindMatches(_findController.text)
        : 0;
    final tableAtCaret = widget.controller.isEditing
        ? MarkdownTableEditor.parseAt(
            _activeText,
            _activeSelection.isValid
                ? _activeSelection.extentOffset.clamp(0, _activeText.length)
                : _activeText.length,
          )
        : null;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            _saveEdit(exitEditMode: false),
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () =>
            _saveEdit(exitEditMode: false),
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
            toolbarWrapSelection('**'),
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () =>
            toolbarWrapSelection('**'),
        const SingleActivator(LogicalKeyboardKey.keyI, control: true): () =>
            toolbarWrapSelection('*'),
        const SingleActivator(LogicalKeyboardKey.keyI, meta: true): () =>
            toolbarWrapSelection('*'),
        const SingleActivator(
          LogicalKeyboardKey.keyH,
          control: true,
          shift: true,
        ): () =>
            toolbarWrapSelection('=='),
        const SingleActivator(
          LogicalKeyboardKey.keyX,
          control: true,
          shift: true,
        ): () =>
            toolbarWrapSelection('~~'),
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
            setState(() => _isFindOpen = !_isFindOpen),
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () =>
            setState(() => _isFindOpen = !_isFindOpen),
        const SingleActivator(
          LogicalKeyboardKey.keyV,
          control: true,
          shift: true,
        ): () =>
            unawaited(pasteImageFromClipboard()),
        const SingleActivator(
          LogicalKeyboardKey.keyV,
          meta: true,
          shift: true,
        ): () =>
            unawaited(pasteImageFromClipboard()),
        if (suggestions.isNotEmpty) ...{
          const SingleActivator(LogicalKeyboardKey.tab): () {
            _applyWikilinkSuggestion(suggestions[clampedIndex]);
          },
          const SingleActivator(LogicalKeyboardKey.enter): () {
            _applyWikilinkSuggestion(suggestions[clampedIndex]);
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            setState(() {
              _wikilinkStartOffset = null;
              _wikilinkQuery = '';
              _activeSuggestionIndex = 0;
            });
          },
          const SingleActivator(LogicalKeyboardKey.arrowDown): () {
            setState(() {
              _activeSuggestionIndex = (clampedIndex + 1) % suggestions.length;
            });
          },
          const SingleActivator(LogicalKeyboardKey.arrowUp): () {
            setState(() {
              _activeSuggestionIndex =
                  (clampedIndex - 1 + suggestions.length) % suggestions.length;
            });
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
        } else if (slashCommands.isNotEmpty) ...{
          const SingleActivator(LogicalKeyboardKey.tab): () {
            final cmd = slashCommands[clampedSlash];
            _applySlashCommand(cmd.snippet, cursorBack: cmd.cursorBack);
          },
          const SingleActivator(LogicalKeyboardKey.enter): () {
            final cmd = slashCommands[clampedSlash];
            _applySlashCommand(cmd.snippet, cursorBack: cmd.cursorBack);
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            setState(() {
              _slashStartOffset = null;
              _slashQuery = '';
              _activeSlashIndex = 0;
            });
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
        } else if (_isFindOpen) ...{
          const SingleActivator(LogicalKeyboardKey.escape): () {
            setState(() => _isFindOpen = false);
            _editorFocusNode.requestFocus();
          },
        } else if (tableAtCaret != null) ...{
          const SingleActivator(LogicalKeyboardKey.tab): () =>
              _handleTableTab(reverse: false),
          const SingleActivator(LogicalKeyboardKey.tab, shift: true): () =>
              _handleTableTab(reverse: true),
        },
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_saveError != null)
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPad,
                vertical: AppTokens.space1 + 2,
              ),
              color: AppTokens.signalRec.withValues(alpha: 0.12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _saveError!,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.signalRec,
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    hoverColor: AppTokens.hoverBg,
                    onTap: () => setState(() => _saveError = null),
                    child: Padding(
                      padding: const EdgeInsets.all(AppTokens.space1),
                      child: Icon(
                        LucideIcons.x,
                        size: AppTokens.iconXs,
                        color: AppTokens.signalRec,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_isFindOpen)
            Container(
              margin: EdgeInsets.fromLTRB(
                horizontalPad,
                AppTokens.space2,
                horizontalPad,
                AppTokens.space1,
              ),
              padding: const EdgeInsets.all(AppTokens.space3),
              decoration: BoxDecoration(
                color: AppTokens.overlay,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                border: Border.all(color: AppTokens.borderSubtle, width: 1),
                boxShadow: AppTheme.floatingShadow(),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _findController,
                          autofocus: true,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                          decoration: InputDecoration(
                            hintText: l10n.editorFindHint,
                            isDense: true,
                            suffixText: _findController.text.isEmpty
                                ? null
                                : '$matchCount',
                            suffixStyle: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                              tabular: true,
                            ),
                          ),
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => _findNext(),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space1),
                      IconButton(
                        tooltip: l10n.mobileBack,
                        iconSize: AppTokens.iconSm,
                        padding: EdgeInsets.zero,
                        style: IconButton.styleFrom(
                          tapTargetSize: touch
                              ? MaterialTapTargetSize.padded
                              : MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusSm,
                            ),
                          ),
                          hoverColor: AppTokens.hoverBg,
                        ),
                        constraints: BoxConstraints(
                          minWidth: findBtnSize,
                          minHeight: findBtnSize,
                        ),
                        onPressed: _findPrev,
                        icon: const Icon(LucideIcons.chevronUp),
                      ),
                      IconButton(
                        tooltip: l10n.editorFindNext,
                        iconSize: AppTokens.iconSm,
                        padding: EdgeInsets.zero,
                        style: IconButton.styleFrom(
                          tapTargetSize: touch
                              ? MaterialTapTargetSize.padded
                              : MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusSm,
                            ),
                          ),
                          hoverColor: AppTokens.hoverBg,
                        ),
                        constraints: BoxConstraints(
                          minWidth: findBtnSize,
                          minHeight: findBtnSize,
                        ),
                        onPressed: _findNext,
                        icon: const Icon(LucideIcons.chevronDown),
                      ),
                      IconButton(
                        tooltip: l10n.close,
                        iconSize: AppTokens.iconSm,
                        padding: EdgeInsets.zero,
                        style: IconButton.styleFrom(
                          tapTargetSize: touch
                              ? MaterialTapTargetSize.padded
                              : MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusSm,
                            ),
                          ),
                          hoverColor: AppTokens.hoverBg,
                        ),
                        constraints: BoxConstraints(
                          minWidth: findBtnSize,
                          minHeight: findBtnSize,
                        ),
                        onPressed: () {
                          setState(() => _isFindOpen = false);
                          _editorFocusNode.requestFocus();
                        },
                        icon: const Icon(LucideIcons.x),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.space2),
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
                          onSubmitted: (_) => _replaceOne(),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space1),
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

          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: DragTarget<NoteDocument>(
                    onWillAcceptWithDetails: (_) => true,
                    onAcceptWithDetails: (details) => _onDropNote(details.data),
                    builder: (context, candidates, rejected) {
                      return Container(
                        color: candidates.isNotEmpty
                            ? AppTokens.activeBg
                            : Colors.transparent,
                        child: NotificationListener<ScrollNotification>(
                          onNotification: (notification) {
                            if (notification.metrics.axis == Axis.vertical) {
                              _editorScrollNotifier.value =
                                  notification.metrics.pixels;
                            }
                            return false;
                          },
                          child: Stack(
                            clipBehavior: Clip.hardEdge,
                            children: [
                              Positioned.fill(
                                child: _liveMode
                                    ? LiveMarkdownEditor(
                                        controller: _liveController,
                                        padding: editorPadding,
                                        autofocus: true,
                                        codeFencePreviewBuilder:
                                            _buildLiveMermaidPreview,
                                        codeFencePreviewLanguages:
                                            const <String>{'mermaid'},
                                        spellCheckConfiguration:
                                            widget.controller.spellcheckEnabled
                                            ? SpellCheckConfiguration(
                                                spellCheckService:
                                                    LocalSpellCheckService
                                                        .instance,
                                                misspelledTextStyle:
                                                    AppTheme.ui(
                                                      size: editorFontSize,
                                                      color:
                                                          AppTokens.inkPrimary,
                                                      height: AppTokens
                                                          .editorLineHeight,
                                                    ).copyWith(
                                                      decoration: TextDecoration
                                                          .underline,
                                                      decorationStyle:
                                                          TextDecorationStyle
                                                              .wavy,
                                                      decorationColor: AppTokens
                                                          .signalRec
                                                          .withValues(
                                                            alpha: 0.7,
                                                          ),
                                                    ),
                                              )
                                            : null,
                                        contextMenuItemsBuilder:
                                            _dictionaryContextMenuItems,
                                        contextMenuBuilder: (context, editable) =>
                                            _buildSelectionContextMenu(
                                              context,
                                              editable,
                                              editing: true,
                                            ),
                                        videoBuilder:
                                            (context, destination, alt) {
                                              final notePath =
                                                  widget
                                                      .controller
                                                      .selectedNode
                                                      ?.note
                                                      ?.absolutePath ??
                                                  '';
                                              final file = _resolveLocalImage(
                                                destination,
                                                widget
                                                    .controller
                                                    .snapshot
                                                    .rootPath,
                                                notePath,
                                              );
                                              if (file == null) {
                                                return Text(
                                                  destination,
                                                  style: AppTheme.ui(
                                                    size: AppTokens.textKicker,
                                                    color: AppTokens.inkMuted,
                                                  ),
                                                );
                                              }
                                              return ExternalVideoCard(
                                                absolutePath: file.path,
                                              );
                                            },
                                        mathBuilder:
                                            (context, expression, style) =>
                                                LatexMath(
                                                  expression: expression,
                                                  inline: true,
                                                  style: style,
                                                ),
                                        editorDecoration: InputDecoration(
                                          hintText: l10n.editorEmptyHint,
                                          contentPadding: editorContentPadding,
                                          hintStyle: AppTheme.ui(
                                            size: editorFontSize,
                                            color: AppTokens.inkMuted,
                                            height: AppTokens.editorLineHeight,
                                          ),
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          filled: false,
                                        ),
                                        onLinkTap: (destination, label) {
                                          if (destination.startsWith(
                                                'http://',
                                              ) ||
                                              destination.startsWith(
                                                'https://',
                                              )) {
                                            unawaited(
                                              _openExternalUrl(destination),
                                            );
                                          } else if (destination.isNotEmpty) {
                                            widget.controller
                                                .navigateToWikilink(
                                                  destination,
                                                );
                                          }
                                        },
                                        onWikiLinkTap: (target, alias) {
                                          final baseTarget = target
                                              .split('#')
                                              .first
                                              .trim();
                                          if (FileViewerRegistry.instance
                                                  .canOpen(baseTarget) ||
                                              target.contains('#')) {
                                            unawaited(
                                              widget.controller.openNoteByPath(
                                                target,
                                              ),
                                            );
                                          } else {
                                            widget.controller
                                                .navigateToWikilink(baseTarget);
                                          }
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
                                          if (file != null)
                                            return FileImage(file);
                                          return defaultLiveMarkdownImageResolver(
                                            destination,
                                          );
                                        },
                                        theme: LiveMarkdownThemeData(
                                          bodyStyle: AppTheme.ui(
                                            size: editorFontSize,
                                            color: AppTokens.inkPrimary,
                                            height: AppTokens.editorLineHeight,
                                          ),
                                          h1Style: AppTheme.heading(size: 26),
                                          h2Style: AppTheme.heading(size: 21),
                                          h3Style: AppTheme.heading(size: 17.5),
                                          h4Style: AppTheme.ui(
                                            size: 15.5,
                                            weight: FontWeight.w700,
                                            color: AppTokens.inkPrimary,
                                          ),
                                          h5Style: AppTheme.ui(
                                            size: 14.5,
                                            weight: FontWeight.w600,
                                            color: AppTokens.inkPrimary,
                                          ),
                                          h6Style: AppTheme.ui(
                                            size: 13.5,
                                            weight: FontWeight.w600,
                                            color: AppTokens.inkSecondary,
                                          ),
                                          linkStyle:
                                              AppTheme.ui(
                                                size: editorFontSize,
                                                color: AppTokens.accentPrimary,
                                                height:
                                                    AppTokens.editorLineHeight,
                                              ).copyWith(
                                                decoration:
                                                    TextDecoration.underline,
                                                decorationColor: AppTokens
                                                    .accentPrimary
                                                    .withValues(alpha: 0.45),
                                              ),
                                          codeStyle:
                                              AppTheme.mono(
                                                size: AppTokens.textMeta + 1,
                                                color: AppTokens.inkPrimary,
                                              ).copyWith(
                                                backgroundColor:
                                                    AppTokens.codeBg,
                                              ),
                                          codeBlockDecoration: BoxDecoration(
                                            color: AppTokens.codeBg,
                                            borderRadius: BorderRadius.circular(
                                              AppTokens.radiusMd,
                                            ),
                                            border: Border.all(
                                              color: AppTokens.borderSubtle,
                                              width: 1,
                                            ),
                                          ),
                                          appearance: LiveMarkdownAppearance(
                                            syntaxColor: AppTokens.inkMuted,
                                            highlightColor:
                                                AppTokens.highlightBg,
                                            quoteColor: AppTokens.borderStrong,
                                            taskColor: AppTokens.accentPrimary,
                                            calloutAccentColor:
                                                AppTokens.accentPrimary,
                                            calloutBackgroundColor:
                                                AppTokens.surface,
                                            calloutBorderRadius:
                                                const BorderRadius.all(
                                                  Radius.circular(
                                                    AppTokens.radiusMd,
                                                  ),
                                                ),
                                          ),
                                        ),
                                      )
                                    : TextField(
                                        controller: _editorController,
                                        contextMenuBuilder:
                                            _buildSourceContextMenu,
                                        scrollController:
                                            _editorScrollController,
                                        focusNode: _editorFocusNode,
                                        undoController: _sourceUndoController,
                                        inputFormatters: <TextInputFormatter>[
                                          AutoPairFormatter(
                                            enabled: _autoPairEnabled,
                                          ),
                                        ],
                                        maxLines: null,
                                        expands: true,
                                        textAlignVertical:
                                            TextAlignVertical.top,
                                        spellCheckConfiguration:
                                            widget.controller.spellcheckEnabled
                                            ? SpellCheckConfiguration(
                                                spellCheckService:
                                                    LocalSpellCheckService
                                                        .instance,
                                                misspelledTextStyle:
                                                    AppTheme.ui(
                                                      size: editorFontSize,
                                                      color:
                                                          AppTokens.inkPrimary,
                                                      height: AppTokens
                                                          .editorLineHeight,
                                                    ).copyWith(
                                                      decoration: TextDecoration
                                                          .underline,
                                                      decorationStyle:
                                                          TextDecorationStyle
                                                              .wavy,
                                                      decorationColor: AppTokens
                                                          .signalRec
                                                          .withValues(
                                                            alpha: 0.7,
                                                          ),
                                                    ),
                                              )
                                            : null,
                                        style: AppTheme.ui(
                                          size: editorFontSize,
                                          color: AppTokens.inkPrimary,
                                          height: AppTokens.editorLineHeight,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: l10n.editorEmptyHint,
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          fillColor: Colors.transparent,
                                          filled: false,
                                          contentPadding: sourceContentPadding,
                                        ),
                                      ),
                              ),
                              if (showTitle)
                                Positioned(
                                  key: const ValueKey('note-editor-title'),
                                  left: horizontalPad,
                                  right: horizontalPad,
                                  top: AppTokens.space2,
                                  child: AnimatedBuilder(
                                    animation: _editorScrollNotifier,
                                    builder: (context, child) {
                                      return Transform.translate(
                                        offset: Offset(
                                          0,
                                          -_editorScrollNotifier.value,
                                        ),
                                        child: child,
                                      );
                                    },
                                    child: KeyedSubtree(
                                      key: _titleBlockKey,
                                      child: _buildDocumentTitleBlock(
                                        node,
                                        widget.controller,
                                        showTags: !isMobilePaper,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Floating non-jumping `[[` wikilink autocomplete popover
                if (suggestions.isNotEmpty)
                  Positioned(
                    left: horizontalPad,
                    right: horizontalPad,
                    top: AppTokens.space1,
                    child: Material(
                      color: Colors.transparent,
                      child: Container(
                        constraints: const BoxConstraints(maxHeight: 220),
                        decoration: BoxDecoration(
                          color: AppTokens.overlay,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusMd,
                          ),
                          border: Border.all(
                            color: AppTokens.borderSubtle,
                            width: 1,
                          ),
                          boxShadow: AppTheme.floatingShadow(),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                              child: Text(
                                'Link →',
                                style: AppTheme.ui(
                                  size: AppTokens.textKicker,
                                  weight: FontWeight.w600,
                                  color: AppTokens.inkMuted,
                                ),
                              ),
                            ),
                            Divider(height: 1, color: AppTokens.borderSubtle),
                            Flexible(
                              child: ListView.builder(
                                shrinkWrap: true,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppTokens.space1,
                                  vertical: AppTokens.space1,
                                ),
                                itemCount: suggestions.length,
                                itemBuilder: (context, i) {
                                  final active = i == clampedIndex;
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(
                                      AppTokens.radiusSm,
                                    ),
                                    onTap: () => _applyWikilinkSuggestion(
                                      suggestions[i],
                                    ),
                                    hoverColor: AppTokens.hoverBg,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: active
                                            ? AppTokens.activeBg
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(
                                          AppTokens.radiusSm,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            LucideIcons.fileText,
                                            size: AppTokens.iconXs,
                                            color: active
                                                ? AppTokens.accentPrimary
                                                : AppTokens.inkMuted,
                                          ),
                                          const SizedBox(
                                            width: AppTokens.space2,
                                          ),
                                          Expanded(
                                            child: Text(
                                              suggestions[i].label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTheme.ui(
                                                size: AppTokens.textMeta,
                                                weight: active
                                                    ? FontWeight.w600
                                                    : FontWeight.w400,
                                                color: active
                                                    ? AppTokens.inkPrimary
                                                    : AppTokens.inkSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Floating non-jumping `/` slash command popover
                if (suggestions.isEmpty && slashCommands.isNotEmpty)
                  Positioned(
                    left: horizontalPad,
                    right: horizontalPad,
                    top: AppTokens.space1,
                    child: Material(
                      color: Colors.transparent,
                      child: Container(
                        constraints: const BoxConstraints(maxHeight: 240),
                        decoration: BoxDecoration(
                          color: AppTokens.overlay,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusMd,
                          ),
                          border: Border.all(
                            color: AppTokens.borderSubtle,
                            width: 1,
                          ),
                          boxShadow: AppTheme.floatingShadow(),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListView.builder(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppTokens.space1,
                            vertical: AppTokens.space1,
                          ),
                          itemCount: slashCommands.length,
                          itemBuilder: (context, i) {
                            final cmd = slashCommands[i];
                            final active = i == clampedSlash;
                            return InkWell(
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusSm,
                              ),
                              onTap: () => _applySlashCommand(
                                cmd.snippet,
                                cursorBack: cmd.cursorBack,
                              ),
                              hoverColor: AppTokens.hoverBg,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: active
                                      ? AppTokens.activeBg
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(
                                    AppTokens.radiusSm,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      '/',
                                      style: AppTheme.mono(
                                        size: AppTokens.textMeta,
                                        color: active
                                            ? AppTokens.accentPrimary
                                            : AppTokens.inkMuted,
                                      ),
                                    ),
                                    const SizedBox(width: AppTokens.space2),
                                    Expanded(
                                      child: Text(
                                        cmd.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTheme.ui(
                                          size: AppTokens.textMeta,
                                          weight: active
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                          color: active
                                              ? AppTokens.inkPrimary
                                              : AppTokens.inkSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _updateState(VoidCallback fn) => setState(fn);
}

class _LockedNoteGate extends StatefulWidget {
  const _LockedNoteGate({
    required this.controller,
    required this.noteId,
    required this.title,
  });

  final WorkspaceController controller;
  final String noteId;
  final String title;

  @override
  State<_LockedNoteGate> createState() => _LockedNoteGateState();
}

class _LockedNoteGateState extends State<_LockedNoteGate> {
  final TextEditingController _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final l10n = AppLocalizations.of(context)!;
    if (_password.text.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.unlockNote(widget.noteId, _password.text);
      if (!mounted) return;
      setState(() => _busy = false);
    } on NoteLockException catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.wrongPassword ? l10n.lockWrongPassword : l10n.lockFailed;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = l10n.lockFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.lock,
                size: AppTokens.iconLg,
                color: AppTokens.inkMuted,
              ),
              const SizedBox(height: AppTokens.space3),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: AppTheme.ui(
                  size: AppTokens.textSection,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppTokens.space1),
              Text(
                l10n.lockNoteLockedHint,
                textAlign: TextAlign.center,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space4),
              TextField(
                controller: _password,
                autofocus: true,
                obscureText: true,
                onSubmitted: (_) => unawaited(_unlock()),
                decoration: InputDecoration(
                  labelText: l10n.lockPassword,
                  errorText: _error,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => unawaited(_unlock()),
                  icon: const Icon(
                    LucideIcons.lockOpen,
                    size: AppTokens.iconSm,
                  ),
                  label: Text(l10n.lockUnlock),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
