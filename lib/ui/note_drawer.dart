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
import 'locus_ui.dart';
import 'version_history_dialog.dart';
import 'file_viewers.dart';
import 'latex_math.dart';
import 'media_player_view.dart';
import 'mermaid_diagram.dart';
import 'plugin_manager.dart';
import 'note_conflict_dialog.dart';
import 'note_stats_dialog.dart';
import 'workspace/note_properties.dart';
import 'markdown_editing_controller.dart';
import 'responsive_utils.dart';

part 'note_drawer_blocks.dart';
part 'note_drawer_reader.dart';
part 'note_drawer_actions.dart';
part 'note_drawer_toolbar.dart';
part 'note_drawer_selection_dictionary.dart';
part 'note_drawer_header.dart';
part 'note_drawer_editor.dart';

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

class NoteDrawerState extends State<NoteDrawer> with WidgetsBindingObserver {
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

  /// Notes at or above this character count automatically open in Source mode
  /// to avoid full-document live Markdown layout jank, with a one-tap opt-in.
  static const int largeNoteLivePreviewThreshold = 25000;

  bool _wasEditing = false;
  bool _liveMode = true;
  bool _largeNoteSourceFallback = false;
  bool _largeNoteLiveOverride = false;
  bool _largeNoteBannerDismissed = false;
  late bool _lastDefaultLivePreview;
  int? _slashStartOffset;
  String _slashQuery = '';
  int _activeSlashIndex = 0;
  bool _isSaving = false;
  bool _isConflictDialogOpen = false;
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
    WidgetsBinding.instance.addObserver(this);
    _sourceUndoController = UndoHistoryController();
    _liveController = LiveMarkdownController();
    _lastDefaultLivePreview = widget.controller.defaultLivePreview;
    _liveMode = _lastDefaultLivePreview;
    _editorController.addListener(_onSourceControllerChanged);
    _editorScrollController.addListener(_onActivePaneScrolled);
    _readerScrollController.addListener(_onActivePaneScrolled);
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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      flushPendingChanges();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTabViewState(_loadedTabKey);
    _flushPendingChanges();
    widget.controller.clearLiveNoteDraft(_loadedNoteId);
    _editorController.removeListener(_onSourceControllerChanged);
    _editorScrollController.removeListener(_onActivePaneScrolled);
    _readerScrollController.removeListener(_onActivePaneScrolled);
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
      _autoSaveTimer?.cancel();
      _autoSaveTimer = null;
      final future = _saveEdit(exitEditMode: false);
      _pendingFlush = future;
      unawaited(future);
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
      final skipLiveSync =
          !_liveMode && nextText.length >= largeNoteLivePreviewThreshold;
      if (!skipLiveSync &&
          (_liveController.text != nextText ||
              _liveController.selection != targetSelection)) {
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
    setState(() {
      _liveMode = nextLiveMode;
      if (nextLiveMode && currentText.length >= largeNoteLivePreviewThreshold) {
        _largeNoteLiveOverride = true;
        _largeNoteSourceFallback = false;
      }
    });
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
        _largeNoteSourceFallback = false;
        _largeNoteLiveOverride = false;
        _largeNoteBannerDismissed = false;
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
      } else if (noteChanged) {
        _liveMode = widget.controller.defaultLivePreview;
      }
      final (fm, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
      _preservedFrontmatter = fm;
      final nextText = _showRawFrontmatter ? note.rawContent : body;
      final isLargeNote = nextText.length >= largeNoteLivePreviewThreshold;
      if (isLargeNote && _liveMode && !_largeNoteLiveOverride) {
        _liveMode = false;
        _largeNoteSourceFallback = true;
      } else if (!isLargeNote) {
        _largeNoteSourceFallback = false;
      }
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

  void _onActivePaneScrolled() {
    final note = widget.controller.selectedNode?.note;
    if (note == null || !widget.controller.splitScrollSyncEnabled) return;
    final ctrl = widget.controller.isEditing
        ? _editorScrollController
        : _readerScrollController;
    if (!ctrl.hasClients) return;
    final max = ctrl.position.maxScrollExtent;
    final fraction = max <= 0 ? 0.0 : (ctrl.offset / max).clamp(0.0, 1.0);
    widget.controller.publishSplitScrollFraction(note.relativePath, fraction);
  }

  void _onEditorChanged() {
    if (_isSyncingControllers || !widget.controller.isEditing) return;
    final activeNote = widget.controller.selectedNode?.note;
    if (activeNote != null) {
      widget.controller.publishLiveNoteDraft(
        activeNote.id,
        activeNote.relativePath,
        _composeFullDocument(),
      );
    }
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
    final titleOwner = node != null && node.note != null && controller.isEditing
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

  void _updateState(VoidCallback fn) => setState(fn);
}
