import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../core/bridge/generated/api/note_api.dart' as note_bridge;
import '../core/bridge/generated/api/plugin_api.dart' as plugin_bridge;
import '../core/bridge/generated/api/vault_api.dart' as vault_bridge;
import '../core/graphink_core.dart';
import '../core/vault_state_store.dart';
import '../core/workspace_layout.dart';
import '../graph/graph_builder.dart';
import '../graph/graph_models.dart';
import '../theme/app_tokens.dart';
import '../theme/graphink_palette.dart';
import '../theme/theme_store.dart';
import '../vault/layout_store.dart';
import '../vault/markdown_parser.dart';
import '../vault/models.dart';
import '../vault/note_editor_ops.dart';
import '../vault/sample_vault.dart';
import '../vault/vault_preferences.dart';
import '../vault/vault_scanner.dart';

/// Primary visualization mode for the concept graph canvas.
enum GraphViewMode { network, lens }

/// Overlay/modal currently shown above the graph canvas.
enum WorkspaceOverlay {
  none,
  quickSwitcher,
  commandPalette,
  globalSearch,
  contextPanel,
  settings,
  templates,
  bookmarks,
  workspace,
  plugins,
  relationQuery,
  vaultManager,
}

enum OcclusionMode { off, nodeLabels, relationLabels, both }

enum TrashBehavior { vaultTrash, permanent }

/// Central workspace state coordinating the local Markdown vault, indexed
/// concept graph, view mode, filters, recall occlusion, and note drawer.
class WorkspaceController extends ChangeNotifier {
  WorkspaceController({
    this.scanner = const VaultScanner(),
    this.builder = const GraphBuilder(),
    this.preferences = const VaultPreferences(),
    this.layoutStore = const VaultLayoutStore(),
    this.themeStore = const ThemeStore(),
  }) {
    loadSampleVault();
  }

  final VaultScanner scanner;
  final GraphBuilder builder;
  final VaultPreferences preferences;
  final VaultLayoutStore layoutStore;
  final ThemeStore themeStore;
  final VaultStateStore stateStore = const VaultStateStore();
  final WorkspaceLayout _workspaceLayout = WorkspaceLayout.empty();
  final Set<String> _bookmarks = <String>{};
  final List<String> _searchHistory = <String>[];
  final List<String> _savedSearches = <String>[];
  final List<String> _recentCommandIds = <String>[];
  final Set<String> _pinnedCommandIds = <String>{};
  final List<String> _recentNotePaths = <String>[];
  WorkspaceOverlay _overlay = WorkspaceOverlay.none;
  bool _isSidebarOpen = false;
  double _fontScale = 1.0;
  bool _reducedMotion = false;
  TrashBehavior _trashBehavior = TrashBehavior.vaultTrash;
  bool _confirmDelete = true;
  bool _defaultLivePreview = true;
  String _dailyFolder = 'Günlük';
  String _templatesFolder = 'Templates';
  List<String> _trashEntries = const <String>[];
  List<String> _vaultFolders = const <String>[];
  String? _pendingSearchQuery;

  StreamSubscription<Set<String>>? _watchSub;
  bool _suppressNextWatch = false;

  VaultSnapshot _snapshot = VaultSnapshot(
    rootPath: '',
    name: '',
    notes: const <NoteDocument>[],
    scannedAt: DateTime.fromMillisecondsSinceEpoch(0),
  );
  GraphIndex _graph = GraphIndex.empty;

  bool _isLoading = false;
  String? _errorMessage;
  GraphViewMode _viewMode = GraphViewMode.network;
  String? _selectedNodeId;
  final Set<String> _activeRelationTypes = <String>{};
  String? _activeTag;
  String? _activeFolder;
  final Set<String> _excludedFolders = <String>{};
  final Map<String, Offset> _pinnedPositions = <String, Offset>{};
  List<String> _recentVaultPaths = const <String>[];
  bool _showUntypedLinks = true;
  OcclusionMode _occlusionMode = OcclusionMode.off;
  final Set<String> _revealedNodeIds = <String>{};
  final Set<String> _revealedEdgeIds = <String>{};
  String _searchQuery = '';
  bool _isDrawerOpen = false;
  bool _isEditing = false;
  int _fitRequestCount = 0;
  int _autoArrangeRequestCount = 0;
  int _lensDepth = 1;
  bool _isLinkMode = false;
  Locale? _locale;
  String _themeId = GraphinkPalette.neomodernDark.id;
  List<GraphinkPalette> _customThemes = const <GraphinkPalette>[];

  VaultSnapshot get snapshot => _snapshot;
  GraphIndex get graph => _graph;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  GraphViewMode get viewMode => _viewMode;
  String? get selectedNodeId => _selectedNodeId;
  Set<String> get activeRelationTypes =>
      Set<String>.unmodifiable(_activeRelationTypes);
  String? get activeTag => _activeTag;
  String? get activeFolder => _activeFolder;
  Set<String> get excludedFolders => Set<String>.unmodifiable(_excludedFolders);
  Map<String, Offset> get pinnedPositions =>
      Map<String, Offset>.unmodifiable(_pinnedPositions);
  List<String> get availableFolders => _snapshot.folders;
  List<String> get recentVaultPaths =>
      List<String>.unmodifiable(_recentVaultPaths);
  bool get showUntypedLinks => _showUntypedLinks;
  OcclusionMode get occlusionMode => _occlusionMode;
  Set<String> get revealedNodeIds => Set<String>.unmodifiable(_revealedNodeIds);
  Set<String> get revealedEdgeIds => Set<String>.unmodifiable(_revealedEdgeIds);
  String get searchQuery => _searchQuery;
  bool get isDrawerOpen => _isDrawerOpen;
  bool get isEditing => _isEditing;
  int get fitRequestCount => _fitRequestCount;
  int get autoArrangeRequestCount => _autoArrangeRequestCount;
  int get lensDepth => _lensDepth;
  bool get isLinkMode => _isLinkMode;
  Locale? get locale => _locale;
  String get themeId => _themeId;
  List<GraphinkPalette> get customThemes =>
      List<GraphinkPalette>.unmodifiable(_customThemes);
  List<GraphinkPalette> get availableThemes =>
      List<GraphinkPalette>.unmodifiable(<GraphinkPalette>[
        ...GraphinkPalette.builtIns,
        ..._customThemes,
      ]);

  String? takePendingSearchQuery() {
    final query = _pendingSearchQuery;
    _pendingSearchQuery = null;
    return query;
  }

  void openSearchOverlay({String? query}) {
    _pendingSearchQuery = query;
    _overlay = WorkspaceOverlay.globalSearch;
    notifyListeners();
  }

  /// Handles `graphink://open`, `graphink://search` and `graphink://new`.
  Future<void> handleDeepLink(Uri uri) async {
    if (uri.scheme.toLowerCase() != 'graphink') return;
    final action = uri.host.isNotEmpty
        ? uri.host.toLowerCase()
        : (uri.pathSegments.isNotEmpty
              ? uri.pathSegments.first.toLowerCase()
              : '');
    final params = uri.queryParameters;
    switch (action) {
      case 'open':
        final vault = params['vault']?.trim();
        if (vault != null && vault.isNotEmpty) {
          final currentMatch =
              vault == _snapshot.rootPath ||
              vault == _snapshot.name ||
              p.basename(vault) == _snapshot.name;
          if (!currentMatch) {
            String? target;
            if (Directory(vault).existsSync()) {
              target = vault;
            } else {
              for (final recent in _recentVaultPaths) {
                if (recent == vault || p.basename(recent) == vault) {
                  target = recent;
                  break;
                }
              }
            }
            if (target != null) {
              await openVaultDirectory(target);
            }
          }
        }
        final file = params['file']?.trim();
        if (file != null && file.isNotEmpty) {
          await openNoteByPath(file);
        }
      case 'search':
        final query = params['query'] ?? params['q'] ?? '';
        openSearchOverlay(query: query);
      case 'new':
        final title = (params['title'] ?? params['name'] ?? '').trim();
        if (title.isEmpty) return;
        final folder = params['folder'] ?? defaultNewNoteFolder;
        final content = params['content'] ?? '';
        closeOverlay();
        await createNote(
          title: title,
          folder: folder,
          initialBody: content.isNotEmpty ? content : '# $title\n\n',
        );
    }
  }

  WorkspaceOverlay get overlay => _overlay;
  bool get isSidebarOpen => _isSidebarOpen;
  WorkspaceLayout get workspaceLayout => _workspaceLayout;
  Set<String> get bookmarks => Set<String>.unmodifiable(_bookmarks);
  List<String> get bookmarkPaths => _bookmarks.toList(growable: false)..sort();
  List<String> get searchHistory => List<String>.unmodifiable(_searchHistory);
  List<String> get savedSearches => List<String>.unmodifiable(_savedSearches);
  List<String> get recentCommandIds =>
      List<String>.unmodifiable(_recentCommandIds);
  List<String> get pinnedCommandIds =>
      List<String>.unmodifiable(_pinnedCommandIds);
  bool isCommandPinned(String id) => _pinnedCommandIds.contains(id);
  List<String> get recentNotePaths =>
      List<String>.unmodifiable(_recentNotePaths);
  double get fontScale => _fontScale;
  bool get reducedMotion => _reducedMotion;
  TrashBehavior get trashBehavior => _trashBehavior;
  bool get confirmDelete => _confirmDelete;
  bool get defaultLivePreview => _defaultLivePreview;
  String get dailyFolder => _dailyFolder;
  String get templatesFolder => _templatesFolder;
  List<String> get trashEntries => List<String>.unmodifiable(_trashEntries);
  List<String> get vaultFolders => List<String>.unmodifiable(_vaultFolders);

  void setOverlay(WorkspaceOverlay overlay) {
    if (_overlay == overlay) return;
    _overlay = overlay;
    notifyListeners();
  }

  void openOverlay(WorkspaceOverlay overlay) => setOverlay(overlay);
  void closeOverlay() => setOverlay(WorkspaceOverlay.none);

  void setSidebarOpen(bool value) {
    if (_isSidebarOpen == value) return;
    _isSidebarOpen = value;
    notifyListeners();
  }

  void toggleSidebar() => setSidebarOpen(!_isSidebarOpen);

  bool isBookmarked(String path) => _bookmarks.contains(path);

  Future<void> toggleBookmark([String? path]) async {
    final target = path ?? selectedNode?.note?.relativePath;
    if (target == null || target.isEmpty) return;
    final added = _bookmarks.add(target);
    if (!added) _bookmarks.remove(target);
    notifyListeners();
    await stateStore.saveMap(
      _snapshot.rootPath,
      'bookmarks.json',
      <String, dynamic>{'paths': _bookmarks.toList()..sort()},
    );
  }

  Future<void> addSearchHistory(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    _searchHistory.remove(trimmed);
    _searchHistory.insert(0, trimmed);
    if (_searchHistory.length > 20) {
      _searchHistory.removeRange(20, _searchHistory.length);
    }
    notifyListeners();
    await stateStore.saveMap(
      _snapshot.rootPath,
      'search.json',
      <String, dynamic>{'history': _searchHistory, 'saved': _savedSearches},
    );
  }

  Future<void> clearSearchHistory() async {
    _searchHistory.clear();
    notifyListeners();
    await stateStore.saveMap(
      _snapshot.rootPath,
      'search.json',
      <String, dynamic>{'history': <String>[], 'saved': _savedSearches},
    );
  }

  Future<void> saveSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    _savedSearches.remove(trimmed);
    _savedSearches.insert(0, trimmed);
    if (_savedSearches.length > 20) {
      _savedSearches.removeRange(20, _savedSearches.length);
    }
    notifyListeners();
    await stateStore.saveMap(
      _snapshot.rootPath,
      'search.json',
      <String, dynamic>{'history': _searchHistory, 'saved': _savedSearches},
    );
  }

  Future<void> removeSavedSearch(String query) async {
    _savedSearches.remove(query);
    notifyListeners();
    await stateStore.saveMap(
      _snapshot.rootPath,
      'search.json',
      <String, dynamic>{'history': _searchHistory, 'saved': _savedSearches},
    );
  }

  Future<void> _saveCommands() async {
    await stateStore.saveMap(
      _snapshot.rootPath,
      'commands.json',
      <String, dynamic>{
        'pinned': _pinnedCommandIds.toList()..sort(),
        'recent': _recentCommandIds,
      },
    );
  }

  Future<void> togglePinnedCommand(String id) async {
    if (!_pinnedCommandIds.remove(id)) {
      _pinnedCommandIds.add(id);
    }
    notifyListeners();
    await _saveCommands();
  }

  Future<void> rememberCommand(String id) async {
    _recentCommandIds.remove(id);
    _recentCommandIds.insert(0, id);
    if (_recentCommandIds.length > 10) {
      _recentCommandIds.removeRange(10, _recentCommandIds.length);
    }
    await _saveCommands();
  }

  Future<void> _saveUiSettings() async {
    await stateStore.saveMap(
      _snapshot.rootPath,
      'settings.json',
      <String, dynamic>{
        'fontScale': _fontScale,
        'reducedMotion': _reducedMotion,
        'dailyFolder': _dailyFolder,
        'templatesFolder': _templatesFolder,
        'trashBehavior': _trashBehavior.name,
        'confirmDelete': _confirmDelete,
        'defaultLivePreview': _defaultLivePreview,
      },
    );
  }

  Future<void> setFontScale(double value) async {
    final clamped = value.clamp(0.85, 1.35);
    if (_fontScale == clamped) return;
    _fontScale = clamped;
    notifyListeners();
    await _saveUiSettings();
  }

  Future<void> setReducedMotion(bool value) async {
    if (_reducedMotion == value) return;
    _reducedMotion = value;
    notifyListeners();
    await _saveUiSettings();
  }

  Future<void> setDailyFolder(String folder) async {
    final cleaned = folder
        .trim()
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'^/+|/+$'), '');
    if (_dailyFolder == cleaned) return;
    _dailyFolder = cleaned;
    notifyListeners();
    await _saveUiSettings();
  }

  Future<void> setTrashBehavior(TrashBehavior value) async {
    if (_trashBehavior == value) return;
    _trashBehavior = value;
    notifyListeners();
    await _saveUiSettings();
  }

  Future<void> setConfirmDelete(bool value) async {
    if (_confirmDelete == value) return;
    _confirmDelete = value;
    notifyListeners();
    await _saveUiSettings();
  }

  Future<void> setDefaultLivePreview(bool value) async {
    if (_defaultLivePreview == value) return;
    _defaultLivePreview = value;
    notifyListeners();
    await _saveUiSettings();
  }

  Future<void> setTemplatesFolder(String folder) async {
    final cleaned = folder
        .trim()
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'^/+|/+$'), '');
    if (_templatesFolder == cleaned) return;
    _templatesFolder = cleaned;
    notifyListeners();
    await _saveUiSettings();
  }

  Future<void> _loadVaultUiState(String rootPath) async {
    final settings = await stateStore.loadMap(rootPath, 'settings.json');
    _fontScale =
        (settings['fontScale'] as num?)?.toDouble().clamp(0.85, 1.35) ?? 1.0;
    _reducedMotion = settings['reducedMotion'] == true;
    _trashBehavior = settings['trashBehavior'] == 'permanent'
        ? TrashBehavior.permanent
        : TrashBehavior.vaultTrash;
    _confirmDelete = settings['confirmDelete'] != false;
    _defaultLivePreview = settings['defaultLivePreview'] != false;
    final daily = settings['dailyFolder'];
    _dailyFolder = daily is String && daily.trim().isNotEmpty
        ? daily.trim()
        : 'Günlük';
    final templates = settings['templatesFolder'];
    _templatesFolder = templates is String && templates.trim().isNotEmpty
        ? templates.trim()
        : 'Templates';
    final bookmarkData = await stateStore.loadMap(rootPath, 'bookmarks.json');
    _bookmarks
      ..clear()
      ..addAll(
        (bookmarkData['paths'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<String>(),
      );
    final searchData = await stateStore.loadMap(rootPath, 'search.json');
    _searchHistory
      ..clear()
      ..addAll(
        (searchData['history'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<String>(),
      );
    _savedSearches
      ..clear()
      ..addAll(
        (searchData['saved'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<String>(),
      );
    final commandData = await stateStore.loadMap(rootPath, 'commands.json');
    _pinnedCommandIds
      ..clear()
      ..addAll(
        (commandData['pinned'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<String>(),
      );
    _recentCommandIds
      ..clear()
      ..addAll(
        (commandData['recent'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<String>(),
      );
    // v2 workspace layout lives in workspace.json and is owned by
    // WorkspaceSession; keep the in-memory legacy tree for old overlay APIs.
    _workspaceLayout.root = WorkspaceLayout.empty().root;
    _trashEntries = const <String>[];
  }

  Future<void> _saveWorkspaceLayout() async {
    // Persisted by WorkspaceSession (v2 workspace.json).
  }

  void _rememberRecentNote(String path) {
    _recentNotePaths.remove(path);
    _recentNotePaths.insert(0, path);
    if (_recentNotePaths.length > 30) {
      _recentNotePaths.removeRange(30, _recentNotePaths.length);
    }
  }

  void _rememberOpenedNote(String path) {
    _rememberRecentNote(path);
    final leaf = _workspaceLayout.firstLeaf;
    final beforeActive = leaf.activePath;
    final beforeLength = leaf.tabs.length;
    _workspaceLayout.openNote(path);
    if (leaf.activePath != beforeActive || leaf.tabs.length != beforeLength) {
      // Selection notifies listeners; v2 persistence is handled by the shell.
    }
  }

  String? _nodeIdForRelativePath(String relativePath) {
    final normalized = relativePath.replaceAll('\\', '/');
    final withoutMd = normalized.toLowerCase().endsWith('.md')
        ? normalized.substring(0, normalized.length - 3)
        : normalized;
    return MarkdownNoteParser.normalizeKey(withoutMd);
  }

  int? _pendingJumpLine;
  String? _pendingJumpHeading;
  int _jumpRequestNonce = 0;

  int? get pendingJumpLine => _pendingJumpLine;
  String? get pendingJumpHeading => _pendingJumpHeading;
  int get jumpRequestNonce => _jumpRequestNonce;

  /// Requests that the active note editor/reader jump to a 1-based line number.
  void requestJumpToLine(int line) {
    if (line <= 0) return;
    _pendingJumpLine = line;
    _pendingJumpHeading = null;
    _jumpRequestNonce += 1;
    notifyListeners();
  }

  /// Requests that the active note editor/reader jump to a heading title.
  void requestJumpToHeading(String heading) {
    final trimmed = heading.trim();
    if (trimmed.isEmpty) return;
    _pendingJumpHeading = trimmed;
    _pendingJumpLine = null;
    _jumpRequestNonce += 1;
    notifyListeners();
  }

  void clearPendingJump() {
    _pendingJumpLine = null;
    _pendingJumpHeading = null;
  }

  /// Selects and opens a note by its vault-relative path, optionally jumping to
  /// a 1-based [line] or [heading] (also supports `Path#Heading` syntax).
  Future<void> openNoteByPath(
    String relativePath, {
    bool openDrawer = true,
    int? line,
    String? heading,
  }) async {
    var normalized = relativePath.replaceAll('\\', '/');
    var targetHeading = heading;
    final hashIdx = normalized.indexOf('#');
    if (hashIdx >= 0) {
      final frag = normalized.substring(hashIdx + 1).trim();
      normalized = normalized.substring(0, hashIdx).trim();
      if ((targetHeading == null || targetHeading.isEmpty) && frag.isNotEmpty) {
        targetHeading = frag;
      }
    }
    var id = _nodeIdForRelativePath(normalized);
    if (id != null && !_graph.nodes.containsKey(id)) {
      if (!_snapshot.isSample) {
        await reloadCurrentVault();
      }
    }
    if (id == null || !_graph.nodes.containsKey(id)) {
      id = _graph.findNodeByQuery(normalized);
    }
    if (id != null) {
      selectNode(id, openDrawer: openDrawer);
      if (line != null && line > 0) {
        requestJumpToLine(line);
      } else if (targetHeading != null && targetHeading.isNotEmpty) {
        requestJumpToHeading(targetHeading);
      }
    }
  }

  void openWorkspaceTab(String relativePath, {String? paneId}) {
    _workspaceLayout.openNote(relativePath, paneId: paneId);
    _rememberRecentNote(relativePath);
    _saveWorkspaceLayout();
    notifyListeners();
  }

  void closeWorkspaceTab(String paneId, String relativePath) {
    _workspaceLayout.closeTab(paneId, relativePath);
    _saveWorkspaceLayout();
    notifyListeners();
  }

  void activateWorkspaceTab(String paneId, String relativePath) {
    _workspaceLayout.openNote(relativePath, paneId: paneId);
    _saveWorkspaceLayout();
    openNoteByPath(relativePath);
  }

  String splitWorkspacePane(String paneId, SplitAxis axis, {String? notePath}) {
    final newPaneId = _workspaceLayout.splitPane(
      paneId,
      axis,
      notePath: notePath,
    );
    _saveWorkspaceLayout();
    notifyListeners();
    return newPaneId;
  }

  Future<void> renameEntry(
    String oldRelativePath,
    String newRelativePath,
  ) async {
    await scanner.renameEntry(
      _snapshot.rootPath,
      oldRelativePath: oldRelativePath,
      newRelativePath: newRelativePath,
    );
    await reloadCurrentVault();
    await openNoteByPath(newRelativePath, openDrawer: true);
  }

  Future<String?> trashEntry(String relativePath) async {
    final trashPath = await scanner.moveToTrash(
      _snapshot.rootPath,
      relativePath,
    );
    if (selectedNode?.note?.relativePath == relativePath) {
      _selectedNodeId = null;
      _isDrawerOpen = false;
      _isEditing = false;
    }
    await reloadCurrentVault();
    return trashPath;
  }

  /// Deletes an entry according to the configured trash behavior.
  /// Returns the trash path, or null for permanent deletion.
  Future<String?> deleteEntry(String relativePath) async {
    if (_trashBehavior == TrashBehavior.vaultTrash) {
      return trashEntry(relativePath);
    }
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return null;
    await scanner.deletePermanently(_snapshot.rootPath, relativePath);
    final selectedPath = selectedNode?.note?.relativePath;
    if (selectedPath != null &&
        (selectedPath == relativePath ||
            selectedPath.startsWith('$relativePath/'))) {
      _selectedNodeId = null;
      _isDrawerOpen = false;
      _isEditing = false;
    }
    await reloadCurrentVault();
    return null;
  }

  Future<void> restoreTrashEntry(String trashPath) async {
    await scanner.restoreFromTrash(_snapshot.rootPath, trashPath);
    await reloadCurrentVault();
  }

  Future<void> createFolder(String relativePath) async {
    await scanner.createFolder(_snapshot.rootPath, relativePath);
    await reloadCurrentVault();
  }

  Future<List<String>> loadTrashEntries() async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) {
      _trashEntries = const <String>[];
      return _trashEntries;
    }
    _trashEntries = await scanner.listTrash(_snapshot.rootPath);
    notifyListeners();
    return _trashEntries;
  }

  Future<List<vault_bridge.RecoveryEntry>> versionHistoryForSelected() async {
    final note = selectedNode?.note;
    if (note == null || note.isInMemory || _snapshot.rootPath.isEmpty) {
      return const <vault_bridge.RecoveryEntry>[];
    }
    return scanner.listRecovery(_snapshot.rootPath, note.relativePath);
  }

  Future<void> restoreHistoryVersion(String snapshotId) async {
    final note = selectedNode?.note;
    if (note == null || note.isInMemory) return;
    await scanner.restoreRecovery(
      _snapshot.rootPath,
      note.relativePath,
      snapshotId,
    );
    await applyIncrementalFileChanges(<String>{note.absolutePath});
    final id = _nodeIdForRelativePath(note.relativePath);
    if (id != null && _graph.nodes.containsKey(id)) {
      _selectedNodeId = id;
    }
    notifyListeners();
  }

  Future<String?> _vaultIdForQueries() async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return null;
    final core = await GraphinkCore.ensureInitialized();
    return core.ensureVaultId(_snapshot.rootPath);
  }

  Future<note_bridge.SearchResults> searchNotes(
    String query, {
    int limit = 50,
    int offset = 0,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const note_bridge.SearchResults(total: 0, hits: [], tookMs: 0);
    }
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) {
      return _localSearchSample(trimmed, limit: limit, offset: offset);
    }
    final core = await GraphinkCore.ensureInitialized();
    return core.searchNotes(vaultId, trimmed, limit: limit, offset: offset);
  }

  note_bridge.SearchResults _localSearchSample(
    String query, {
    int limit = 50,
    int offset = 0,
  }) {
    final q = query.toLowerCase();
    final hits = <note_bridge.SearchHit>[];
    for (final note in _snapshot.notes) {
      if (note.title.toLowerCase().contains(q) ||
          note.body.toLowerCase().contains(q)) {
        final lineText = note.body
            .split('\n')
            .map((line) => line.trim())
            .firstWhere(
              (line) => line.toLowerCase().contains(q),
              orElse: () => note.title,
            );
        hits.add(
          note_bridge.SearchHit(
            path: note.relativePath,
            title: note.title,
            line: 1,
            lineText: lineText,
            spans: const <note_bridge.SearchSpan>[],
            score: 1,
          ),
        );
      }
    }
    final total = hits.length;
    final sliced = hits.skip(offset).take(limit).toList(growable: false);
    return note_bridge.SearchResults(total: total, hits: sliced, tookMs: 0);
  }

  Future<List<note_bridge.QuickSwitchEntry>> quickSwitch(String query) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) {
      final q = query.trim().toLowerCase();
      final entries = _snapshot.notes
          .where(
            (n) =>
                q.isEmpty ||
                n.title.toLowerCase().contains(q) ||
                n.relativePath.toLowerCase().contains(q),
          )
          .map(
            (n) => note_bridge.QuickSwitchEntry(
              path: n.relativePath,
              title: n.title,
              score: 1,
            ),
          )
          .toList(growable: false);
      entries.sort((a, b) => a.title.compareTo(b.title));
      return entries.take(20).toList(growable: false);
    }
    final core = await GraphinkCore.ensureInitialized();
    return core.quickSwitch(
      vaultId,
      query,
      recentPaths: _recentNotePaths,
      limit: 20,
    );
  }

  Future<List<note_bridge.BacklinkEntry>> backlinksFor(
    String relativePath,
  ) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <note_bridge.BacklinkEntry>[];
    final core = await GraphinkCore.ensureInitialized();
    return core.backlinks(vaultId, relativePath);
  }

  Future<List<note_bridge.OutgoingLinkEntry>> outgoingLinksFor(
    String relativePath,
  ) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <note_bridge.OutgoingLinkEntry>[];
    final core = await GraphinkCore.ensureInitialized();
    return core.outgoingLinks(vaultId, relativePath);
  }

  Future<List<note_bridge.UnlinkedMentionEntry>> unlinkedMentionsFor(
    String relativePath,
  ) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <note_bridge.UnlinkedMentionEntry>[];
    final core = await GraphinkCore.ensureInitialized();
    return core.unlinkedMentions(vaultId, relativePath);
  }

  Future<List<note_bridge.OutlineEntry>> outlineFor(String relativePath) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <note_bridge.OutlineEntry>[];
    final core = await GraphinkCore.ensureInitialized();
    return core.noteOutline(vaultId, relativePath);
  }

  Future<List<note_bridge.TagCount>> tagsWithCounts() async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) {
      final counts = <String, int>{};
      for (final note in _snapshot.notes) {
        for (final tag in note.tags) {
          counts[tag] = (counts[tag] ?? 0) + 1;
        }
      }
      final keys = counts.keys.toList()..sort();
      return keys
          .map((tag) => note_bridge.TagCount(tag: tag, count: counts[tag]!))
          .toList(growable: false);
    }
    final core = await GraphinkCore.ensureInitialized();
    return core.tagsWithCounts(vaultId);
  }

  Future<List<plugin_bridge.PluginInfo>> listPlugins() async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <plugin_bridge.PluginInfo>[];
    final core = await GraphinkCore.ensureInitialized();
    return core.listPlugins(vaultId);
  }

  Future<List<plugin_bridge.PluginInfo>> reloadPlugins() async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <plugin_bridge.PluginInfo>[];
    final core = await GraphinkCore.ensureInitialized();
    return core.reloadPlugins(vaultId);
  }

  Future<plugin_bridge.PluginInfo?> setPluginEnabled(
    String pluginId,
    bool enabled, {
    List<String>? permissions,
  }) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return null;
    final core = await GraphinkCore.ensureInitialized();
    return core.setPluginEnabled(
      vaultId,
      pluginId,
      enabled,
      permissions: permissions,
    );
  }

  Future<String> invokePluginCommand(String pluginId, String commandId) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return '{}';
    final core = await GraphinkCore.ensureInitialized();
    return core.invokePluginCommand(vaultId, pluginId, commandId);
  }

  Future<void> pluginUiEvent(
    String pluginId,
    String viewId,
    String eventJson,
  ) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return;
    final core = await GraphinkCore.ensureInitialized();
    await core.pluginUiEvent(vaultId, pluginId, viewId, eventJson);
  }

  Future<String> pluginGetData(String pluginId) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return '{}';
    final core = await GraphinkCore.ensureInitialized();
    return core.pluginGetData(vaultId, pluginId);
  }

  Future<void> pluginSaveData(String pluginId, String dataJson) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return;
    final core = await GraphinkCore.ensureInitialized();
    await core.pluginSaveData(vaultId, pluginId, dataJson);
  }

  Future<List<plugin_bridge.PluginEvent>> pluginDrainEvents() async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <plugin_bridge.PluginEvent>[];
    final core = await GraphinkCore.ensureInitialized();
    return core.pluginDrainEvents(vaultId);
  }

  final Set<String> _pluginCodeBlockLanguages = <String>{};

  Set<String> get pluginCodeBlockLanguages =>
      Set<String>.unmodifiable(_pluginCodeBlockLanguages);

  bool hasPluginCodeBlock(String language) =>
      _pluginCodeBlockLanguages.contains(language.trim().toLowerCase());

  void updatePluginCodeBlockLanguages(Iterable<String> languages) {
    _pluginCodeBlockLanguages
      ..clear()
      ..addAll(languages.map((l) => l.trim().toLowerCase()));
  }

  Future<void> pluginDispatchEvent(
    String eventName,
    Map<String, dynamic> payload,
  ) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return;
    final core = await GraphinkCore.ensureInitialized();
    await core.pluginDispatchEvent(vaultId, eventName, jsonEncode(payload));
  }

  Future<plugin_bridge.PluginCodeBlockResult?> pluginRenderCodeBlock(
    String language,
    String source, {
    Map<String, dynamic> context = const <String, dynamic>{},
  }) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return null;
    final core = await GraphinkCore.ensureInitialized();
    return core.pluginRenderCodeBlock(
      vaultId,
      language,
      source,
      jsonEncode(context),
    );
  }

  Future<void> pluginSetEditorState({
    required String path,
    required String content,
    required int selectionStart,
    required int selectionEnd,
  }) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return;
    final core = await GraphinkCore.ensureInitialized();
    await core.pluginSetEditorState(
      vaultId,
      path,
      content,
      selectionStart,
      selectionEnd,
    );
  }

  Future<plugin_bridge.PluginInfo?> pluginInstallFromDir(
    String sourceDir,
  ) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return null;
    final core = await GraphinkCore.ensureInitialized();
    return core.pluginInstallFromDir(vaultId, sourceDir);
  }

  Future<List<plugin_bridge.PluginInfo>> pluginUninstall(
    String pluginId,
  ) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <plugin_bridge.PluginInfo>[];
    final core = await GraphinkCore.ensureInitialized();
    return core.pluginUninstall(vaultId, pluginId);
  }

  Future<void> setSelectedNoteProperty(String key, Object? value) async {
    final note = selectedNode?.note;
    if (note == null) return;
    final updated = NoteEditorOps.setFrontmatterProperty(
      rawContent: note.rawContent,
      key: key,
      value: value,
    );
    if (updated == note.rawContent) return;
    await saveSelectedNote(updated, exitEditMode: _isEditing);
  }

  Future<void> removeSelectedNoteProperty(String key) async {
    final note = selectedNode?.note;
    if (note == null) return;
    final updated = NoteEditorOps.removeFrontmatterProperty(
      rawContent: note.rawContent,
      key: key,
    );
    if (updated == note.rawContent) return;
    await saveSelectedNote(updated, exitEditMode: _isEditing);
  }

  List<NoteDocument> templateNotes() {
    final folder = _templatesFolder.trim().replaceAll(RegExp(r'^/+|/+$'), '');
    return _snapshot.notes
        .where(
          (note) =>
              folder.isEmpty ||
              note.folder == folder ||
              note.folder.startsWith('$folder/'),
        )
        .toList(growable: false)
      ..sort((a, b) => a.title.compareTo(b.title));
  }

  String renderTemplate(
    String templateContent, {
    required String title,
    DateTime? now,
  }) {
    final date = now ?? DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final dateText = '${date.year}-${two(date.month)}-${two(date.day)}';
    final timeText = '${two(date.hour)}:${two(date.minute)}';
    return templateContent
        .replaceAll('{{title}}', title)
        .replaceAll('{{date}}', dateText)
        .replaceAll('{{time}}', timeText);
  }

  /// Persists a user-dragged or canvas-created node position so spatial memory
  /// stays fixed across reloads and restarts.
  Future<void> pinNodePosition(String nodeId, Offset position) async {
    _pinnedPositions[nodeId] = position;
    if (!_snapshot.isSample && _snapshot.rootPath.isNotEmpty) {
      await layoutStore.savePinnedPositions(
        _snapshot.rootPath,
        _pinnedPositions,
      );
    }
  }

  /// Clears all pinned spatial positions and triggers a fresh one-shot
  /// auto-arrange pass on the canvas.
  Future<void> requestAutoArrange() async {
    _pinnedPositions.clear();
    _autoArrangeRequestCount++;
    notifyListeners();
    if (!_snapshot.isSample && _snapshot.rootPath.isNotEmpty) {
      await layoutStore.savePinnedPositions(
        _snapshot.rootPath,
        _pinnedPositions,
      );
    }
  }

  /// Default folder for newly created notes: active folder filter, or the
  /// selected note's folder, or vault root (`''`).
  String get defaultNewNoteFolder {
    if (_activeFolder != null && _activeFolder!.isNotEmpty) {
      return _activeFolder!;
    }
    return selectedNode?.note?.folder ?? '';
  }

  Future<void> setLocale(Locale? locale) async {
    if (_locale == locale) return;
    _locale = locale;
    notifyListeners();
    await preferences.saveLocaleCode(locale?.languageCode);
  }

  /// Resolves the active [GraphinkPalette] for the given [platformBrightness].
  GraphinkPalette resolvePalette(Brightness platformBrightness) {
    if (_themeId == GraphinkPalette.systemThemeId) {
      return platformBrightness == Brightness.light
          ? GraphinkPalette.paperLight
          : GraphinkPalette.neomodernDark;
    }
    for (final palette in availableThemes) {
      if (palette.id == _themeId) return palette;
    }
    return GraphinkPalette.neomodernDark;
  }

  /// Activates a theme by [themeId] (built-in, custom, or `system`) and
  /// persists the selection.
  Future<void> setThemeId(String themeId) async {
    final normalized = themeId.trim();
    if (normalized.isEmpty || _themeId == normalized) return;
    _themeId = normalized;
    AppTokens.setPalette(resolvePalette(Brightness.dark));
    notifyListeners();
    await preferences.saveThemeId(_themeId);
  }

  /// Reloads custom `.json` themes from `<vault>/.graphink/themes/`.
  Future<void> reloadCustomThemes() async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) {
      if (_customThemes.isNotEmpty) {
        _customThemes = const <GraphinkPalette>[];
        notifyListeners();
      }
      return;
    }
    _customThemes = await themeStore.listCustomThemes(_snapshot.rootPath);
    notifyListeners();
  }

  /// Imports a custom `.json` theme file into the open vault and activates it.
  Future<GraphinkPalette?> importThemeFile(String sourcePath) async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return null;
    final imported = await themeStore.importThemeFile(
      _snapshot.rootPath,
      sourcePath,
    );
    _customThemes = await themeStore.listCustomThemes(_snapshot.rootPath);
    _themeId = imported.id;
    AppTokens.setPalette(imported);
    notifyListeners();
    await preferences.saveThemeId(_themeId);
    return imported;
  }

  /// Deletes a custom theme from the open vault, falling back to Neo-Modern
  /// Dark if it was active.
  Future<bool> deleteCustomTheme(String themeId) async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return false;
    final deleted = await themeStore.deleteCustomTheme(
      _snapshot.rootPath,
      themeId,
    );
    if (!deleted) return false;
    _customThemes = await themeStore.listCustomThemes(_snapshot.rootPath);
    if (_themeId == themeId) {
      _themeId = GraphinkPalette.neomodernDark.id;
      AppTokens.setPalette(GraphinkPalette.neomodernDark);
      await preferences.saveThemeId(_themeId);
    }
    notifyListeners();
    return true;
  }

  void requestFitToView() {
    _fitRequestCount++;
    notifyListeners();
  }

  void toggleLensDepth() {
    _lensDepth = _lensDepth == 1 ? 2 : 1;
    notifyListeners();
  }

  void toggleLinkMode() {
    _isLinkMode = !_isLinkMode;
    notifyListeners();
  }

  void setLinkMode(bool value) {
    if (_isLinkMode == value) return;
    _isLinkMode = value;
    notifyListeners();
  }

  void toggleTagFilter(String tag) {
    _activeTag = _activeTag == tag ? null : tag;
    notifyListeners();
  }

  void clearTagFilter() {
    if (_activeTag == null) return;
    _activeTag = null;
    notifyListeners();
  }

  /// Scopes the graph to a specific relative [folder] prefix (or clears the
  /// scope when tapped again).
  void toggleFolderFilter(String folder) {
    final normalized = folder.replaceAll('\\', '/').trim();
    if (_activeFolder == normalized) {
      _activeFolder = null;
    } else {
      _activeFolder = normalized;
      _excludedFolders.remove(normalized);
    }
    _rebuildGraph();
    notifyListeners();
  }

  void clearFolderFilter() {
    if (_activeFolder == null) return;
    _activeFolder = null;
    _rebuildGraph();
    notifyListeners();
  }

  /// Hides or restores a noisy [folder] (e.g. `Templates`, `receipts`) from
  /// the graph, persisting the choice per vault.
  Future<void> toggleExcludedFolder(String folder) async {
    final normalized = folder.replaceAll('\\', '/').trim();
    if (normalized.isEmpty) return;

    if (!_excludedFolders.remove(normalized)) {
      _excludedFolders.add(normalized);
      if (_activeFolder != null &&
          (_activeFolder == normalized ||
              _activeFolder!.startsWith('$normalized/'))) {
        _activeFolder = null;
      }
    }
    _rebuildGraph();
    notifyListeners();

    if (!_snapshot.isSample && _snapshot.rootPath.isNotEmpty) {
      await preferences.saveExcludedFolders(
        _snapshot.rootPath,
        _excludedFolders,
      );
    }
  }

  Future<void> clearExcludedFolders() async {
    if (_excludedFolders.isEmpty) return;
    _excludedFolders.clear();
    _rebuildGraph();
    notifyListeners();

    if (!_snapshot.isSample && _snapshot.rootPath.isNotEmpty) {
      await preferences.saveExcludedFolders(
        _snapshot.rootPath,
        _excludedFolders,
      );
    }
  }

  GraphNode? get selectedNode =>
      _selectedNodeId == null ? null : _graph.nodes[_selectedNodeId];

  /// Returns node IDs matching the active context tag slice (supporting
  /// hierarchical `#parent/child` prefix matching).
  Set<String> get contextTaggedNodeIds {
    final tag = _activeTag;
    if (tag == null) return const <String>{};
    return _graph.nodes.values
        .where(
          (node) => node.tags.any((t) => t == tag || t.startsWith('$tag/')),
        )
        .map((node) => node.id)
        .toSet();
  }

  /// Returns edges passing the active relation-type, untyped-link, and
  /// optional context-tag slice filters.
  List<GraphEdge> get visibleEdges {
    final taggedIds = contextTaggedNodeIds;
    return _graph.edges
        .where((edge) {
          if (taggedIds.isNotEmpty &&
              !taggedIds.contains(edge.sourceId) &&
              !taggedIds.contains(edge.targetId)) {
            return false;
          }
          if (edge.rawType == null) {
            return _showUntypedLinks && _activeRelationTypes.isEmpty;
          }
          if (_activeRelationTypes.isEmpty) return true;
          return _activeRelationTypes.contains(edge.rawType);
        })
        .toList(growable: false);
  }

  /// Returns node IDs matching the current search query (empty when no query).
  Set<String> get searchMatchedNodeIds {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return const <String>{};
    final matches = <String>{};
    for (final node in _graph.nodes.values) {
      if (node.label.toLowerCase().contains(q) ||
          node.tags.any((t) => t.toLowerCase().contains(q))) {
        matches.add(node.id);
      }
    }
    return matches;
  }

  bool isNodeLabelHidden(String nodeId) {
    final hidesNodes =
        _occlusionMode == OcclusionMode.nodeLabels ||
        _occlusionMode == OcclusionMode.both;
    if (!hidesNodes) return false;
    return !_revealedNodeIds.contains(nodeId);
  }

  bool isEdgeLabelHidden(String edgeId) {
    final hidesRelations =
        _occlusionMode == OcclusionMode.relationLabels ||
        _occlusionMode == OcclusionMode.both;
    if (!hidesRelations) return false;
    return !_revealedEdgeIds.contains(edgeId);
  }

  /// Loads the built-in demo vault so the canvas is immediately populated.
  void loadSampleVault() {
    _watchSub?.cancel();
    _watchSub = null;
    _errorMessage = null;
    _isLoading = false;
    _activeFolder = null;
    _excludedFolders.clear();
    _pinnedPositions.clear();
    _overlay = WorkspaceOverlay.none;
    _isSidebarOpen = false;
    _vaultFolders = const <String>[];
    _customThemes = const <GraphinkPalette>[];
    _workspaceLayout.root = WorkspaceLayout.empty().root;
    _applySnapshot(SampleVault.build());
    notifyListeners();
  }

  /// Scans a local folder on disk (Obsidian-compatible) in a background isolate.
  Future<void> openVaultDirectory(String rootPath) async {
    _isLoading = true;
    _errorMessage = null;
    _isEditing = false;
    notifyListeners();

    try {
      final scanned = await scanner.scan(rootPath);
      _vaultFolders = await scanner.listFolders(rootPath);
      final savedExcluded = await preferences.loadExcludedFolders(rootPath);
      final savedPinned = await layoutStore.loadPinnedPositions(rootPath);
      _activeFolder = null;
      _excludedFolders
        ..clear()
        ..addAll(savedExcluded);
      _pinnedPositions
        ..clear()
        ..addAll(savedPinned);
      await _loadVaultUiState(rootPath);
      _customThemes = await themeStore.listCustomThemes(rootPath);
      _overlay = WorkspaceOverlay.none;
      _applySnapshot(scanned);
      _startWatching(rootPath);
      await preferences.saveLastVaultPath(rootPath);
      _recentVaultPaths = await preferences.loadRecentVaultPaths();
    } catch (err) {
      _errorMessage = 'Failed to open vault: $err';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> removeRecentVault(String path) async {
    final next = _recentVaultPaths.where((item) => item != path).toList();
    _recentVaultPaths = next;
    await preferences.saveRecentVaultPaths(next);
    notifyListeners();
  }

  /// Creates a new empty vault directory and opens it.
  Future<bool> createVault(String parentPath, String name) async {
    final cleanName = name.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    if (cleanName.isEmpty) return false;
    final target = p.join(parentPath.trim(), cleanName);
    final dir = Directory(target);
    if (dir.existsSync()) return false;
    await dir.create(recursive: true);
    await openVaultDirectory(target);
    return true;
  }

  Future<void> _replaceRecentVaultPath(String oldPath, String newPath) async {
    final next = <String>[
      for (final item in _recentVaultPaths)
        if (item == oldPath) newPath else item,
    ];
    if (!next.contains(newPath)) next.insert(0, newPath);
    _recentVaultPaths = next;
    await preferences.saveRecentVaultPaths(next);
  }

  Future<bool> renameVault(String path, String newName) async {
    final cleanName = newName.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    if (cleanName.isEmpty) return false;
    final normalized = p.normalize(path);
    final parent = p.dirname(normalized);
    final target = p.join(parent, cleanName);
    if (p.equals(normalized, target)) return true;
    if (Directory(target).existsSync()) return false;
    final isActive =
        !_snapshot.isSample && p.equals(_snapshot.rootPath, normalized);
    if (isActive) {
      await _watchSub?.cancel();
      _watchSub = null;
      // Let in-flight sidecar writes to the old root finish before moving it.
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    await Directory(normalized).rename(target);
    await _replaceRecentVaultPath(normalized, target);
    if (isActive) {
      await openVaultDirectory(target);
    } else {
      notifyListeners();
    }
    return true;
  }

  Future<bool> moveVault(String path, String newParentPath) async {
    final normalized = p.normalize(path);
    final cleanParent = newParentPath.trim();
    if (cleanParent.isEmpty) return false;
    final parentDir = Directory(cleanParent);
    if (!parentDir.existsSync()) {
      await parentDir.create(recursive: true);
    }
    final target = p.join(cleanParent, p.basename(normalized));
    if (p.equals(normalized, target)) return true;
    if (Directory(target).existsSync()) return false;
    final isActive =
        !_snapshot.isSample && p.equals(_snapshot.rootPath, normalized);
    if (isActive) {
      await _watchSub?.cancel();
      _watchSub = null;
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    await Directory(normalized).rename(target);
    await _replaceRecentVaultPath(normalized, target);
    if (isActive) {
      await openVaultDirectory(target);
    } else {
      notifyListeners();
    }
    return true;
  }

  /// Creates a timestamped copy of [relativePath] in the same folder.
  Future<String?> duplicateNote(String relativePath) async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return null;
    final existing = _snapshot.notes.where(
      (note) => note.relativePath == relativePath,
    );
    if (existing.isEmpty) return null;
    final note = existing.first;
    final folder = note.folder;
    final baseTitle = note.title;
    var index = 1;
    String targetRelative = '';
    while (true) {
      final suffix = index == 1 ? ' copy' : ' copy $index';
      final candidate = '$baseTitle$suffix.md';
      final rel = folder.isEmpty ? candidate : '$folder/$candidate';
      final abs = p.joinAll(<String>[_snapshot.rootPath, ...rel.split('/')]);
      if (!_snapshot.notes.any((n) => n.relativePath == rel) &&
          !File(abs).existsSync()) {
        targetRelative = rel;
        break;
      }
      index += 1;
    }
    await scanner.createNoteFile(
      rootPath: _snapshot.rootPath,
      relativePath: targetRelative,
      content: note.rawContent,
    );
    await reloadCurrentVault();
    await openNoteByPath(targetRelative, openDrawer: true);
    return targetRelative;
  }

  /// Restores the saved locale, theme, recent vaults list, and last opened
  /// local vault directory if it still exists on disk.
  Future<void> restoreLastVault() async {
    final savedLocale = await preferences.loadLocaleCode();
    if (savedLocale != null && savedLocale.isNotEmpty) {
      _locale = Locale(savedLocale);
    }
    final savedThemeId = await preferences.loadThemeId();
    if (savedThemeId != null && savedThemeId.isNotEmpty) {
      _themeId = savedThemeId;
    }
    _recentVaultPaths = await preferences.loadRecentVaultPaths();
    notifyListeners();

    final lastPath = await preferences.loadLastVaultPath();
    if (lastPath == null || lastPath.isEmpty) return;
    if (!Directory(lastPath).existsSync()) return;
    await openVaultDirectory(lastPath);
  }

  /// Re-scans the currently open local vault folder.
  Future<void> reloadCurrentVault() async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return;
    await openVaultDirectory(_snapshot.rootPath);
  }

  void _applySnapshot(VaultSnapshot next) {
    _snapshot = next;
    _rebuildGraph();
  }

  static bool _matchesFolderPrefix(String noteFolder, String prefix) {
    return noteFolder == prefix || noteFolder.startsWith('$prefix/');
  }

  void _rebuildGraph() {
    final notes = _snapshot.notes
        .where((note) {
          final folder = note.folder;
          if (_excludedFolders.isNotEmpty && folder.isNotEmpty) {
            for (final excluded in _excludedFolders) {
              if (_matchesFolderPrefix(folder, excluded)) return false;
            }
          }
          final scope = _activeFolder;
          if (scope != null && scope.isNotEmpty) {
            return _matchesFolderPrefix(folder, scope);
          }
          return true;
        })
        .toList(growable: false);

    final scopedSnapshot = VaultSnapshot(
      rootPath: _snapshot.rootPath,
      name: _snapshot.name,
      notes: notes,
      scannedAt: _snapshot.scannedAt,
      isSample: _snapshot.isSample,
    );

    _graph = builder.build(scopedSnapshot);
    _activeRelationTypes.removeWhere(
      (type) => !_graph.relationTypes.contains(type),
    );
    if (_activeTag != null && !_graph.tags.contains(_activeTag)) {
      _activeTag = null;
    }

    if (_selectedNodeId == null || !_graph.nodes.containsKey(_selectedNodeId)) {
      _selectedNodeId = _pickDefaultFocusNode(_graph);
    }
    _revealedNodeIds.clear();
    _revealedEdgeIds.clear();
  }

  String? _pickDefaultFocusNode(GraphIndex graph) {
    if (graph.nodes.isEmpty) return null;
    GraphNode? best;
    for (final node in graph.nodes.values) {
      if (node.isGhost) continue;
      if (best == null || node.degree > best.degree) {
        best = node;
      }
    }
    return (best ?? graph.nodes.values.first).id;
  }

  void _startWatching(String rootPath) {
    _watchSub?.cancel();
    _watchSub = scanner.watchVaultPaths(rootPath).listen((changedPaths) {
      if (_suppressNextWatch) {
        _suppressNextWatch = false;
        return;
      }
      applyIncrementalFileChanges(changedPaths);
    });
  }

  /// Incrementally re-parses only the changed/created/deleted `.md` files in
  /// [changedPaths] and updates the graph in place without resetting camera or
  /// flashing a loading overlay.
  Future<void> applyIncrementalFileChanges(Set<String> changedPaths) async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return;
    if (changedPaths.isEmpty) return;

    final rootPath = _snapshot.rootPath;
    final notesByPath = <String, NoteDocument>{
      for (final note in _snapshot.notes) p.normalize(note.absolutePath): note,
    };

    var mutated = false;
    for (final rawPath in changedPaths) {
      final normPath = p.normalize(rawPath);
      final reparsed = await scanner.parseSingleFile(
        rootPath: rootPath,
        absolutePath: normPath,
      );
      if (reparsed == null) {
        if (notesByPath.remove(normPath) != null) {
          mutated = true;
        }
      } else {
        notesByPath[normPath] = reparsed;
        mutated = true;
      }
    }

    if (!mutated) return;

    final nextNotes = notesByPath.values.toList(growable: false)
      ..sort((a, b) => a.relativePath.compareTo(b.relativePath));

    _snapshot = VaultSnapshot(
      rootPath: _snapshot.rootPath,
      name: _snapshot.name,
      notes: nextNotes,
      scannedAt: DateTime.now(),
      isSample: false,
    );
    _rebuildGraph();
    notifyListeners();
  }

  void selectNode(String? nodeId, {bool openDrawer = true}) {
    _selectedNodeId = nodeId;
    _isEditing = false;
    if (nodeId != null) {
      final openedNote = _graph.nodes[nodeId]?.note;
      if (openedNote != null && openedNote.relativePath.isNotEmpty) {
        _rememberOpenedNote(openedNote.relativePath);
      }
      if (openDrawer) _isDrawerOpen = true;
      if (_occlusionMode == OcclusionMode.nodeLabels ||
          _occlusionMode == OcclusionMode.both) {
        _revealedNodeIds.add(nodeId);
      }
      if (_occlusionMode == OcclusionMode.relationLabels ||
          _occlusionMode == OcclusionMode.both) {
        for (final edge in _graph.outgoing[nodeId] ?? const <GraphEdge>[]) {
          _revealedEdgeIds.add(edge.id);
        }
        for (final edge in _graph.incoming[nodeId] ?? const <GraphEdge>[]) {
          _revealedEdgeIds.add(edge.id);
        }
      }
    }
    notifyListeners();
  }

  void focusNodeInLens(String nodeId) {
    if (!_graph.nodes.containsKey(nodeId)) return;
    _selectedNodeId = nodeId;
    _viewMode = GraphViewMode.lens;
    _isDrawerOpen = true;
    _isEditing = false;
    notifyListeners();
  }

  void setViewMode(GraphViewMode mode) {
    if (_viewMode == mode) return;
    _viewMode = mode;
    if (mode == GraphViewMode.lens && _selectedNodeId == null) {
      _selectedNodeId = _pickDefaultFocusNode(_graph);
    }
    notifyListeners();
  }

  void toggleRelationType(String type) {
    if (!_activeRelationTypes.remove(type)) {
      _activeRelationTypes.add(type);
    }
    notifyListeners();
  }

  void clearRelationFilters() {
    if (_activeRelationTypes.isEmpty && _showUntypedLinks) return;
    _activeRelationTypes.clear();
    _showUntypedLinks = true;
    notifyListeners();
  }

  void toggleUntypedLinks() {
    _showUntypedLinks = !_showUntypedLinks;
    notifyListeners();
  }

  void setOcclusionMode(OcclusionMode mode) {
    if (_occlusionMode == mode) return;
    _occlusionMode = mode;
    _revealedNodeIds.clear();
    _revealedEdgeIds.clear();
    notifyListeners();
  }

  void cycleOcclusionMode() {
    final values = OcclusionMode.values;
    final next = values[(_occlusionMode.index + 1) % values.length];
    setOcclusionMode(next);
  }

  void revealAll() {
    _revealedNodeIds.addAll(_graph.nodes.keys);
    _revealedEdgeIds.addAll(_graph.edges.map((e) => e.id));
    notifyListeners();
  }

  void resetReveals() {
    _revealedNodeIds.clear();
    _revealedEdgeIds.clear();
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }

  void setDrawerOpen(bool value) {
    if (_isDrawerOpen == value) return;
    _isDrawerOpen = value;
    if (!_isDrawerOpen) _isEditing = false;
    notifyListeners();
  }

  void toggleDrawer() {
    setDrawerOpen(!_isDrawerOpen);
  }

  void setEditing(bool value) {
    if (selectedNode?.note == null) return;
    _isEditing = value;
    notifyListeners();
  }

  void toggleEditing() {
    if (selectedNode?.note == null) return;
    setEditing(!_isEditing);
  }

  /// Navigates to a wikilink target clicked inside the note drawer.
  void navigateToWikilink(String rawTarget) {
    var noteQuery = rawTarget.trim();
    String? headingFrag;
    final hashIdx = noteQuery.indexOf('#');
    if (hashIdx >= 0) {
      headingFrag = noteQuery.substring(hashIdx + 1).trim();
      noteQuery = noteQuery.substring(0, hashIdx).trim();
    }
    if (noteQuery.isNotEmpty) {
      final targetId = _graph.findNodeByQuery(noteQuery);
      if (targetId != null) {
        selectNode(targetId);
      }
    }
    if (headingFrag != null && headingFrag.isNotEmpty) {
      requestJumpToHeading(headingFrag);
    }
  }

  /// Copies a local file (e.g. pasted or picked image) into the vault's
  /// `attachments/` folder and returns its vault-relative path.
  Future<String?> importAttachmentFile(String sourcePath) async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return null;
    final source = File(sourcePath);
    if (!await source.exists()) return null;
    final rawName = p.basename(sourcePath);
    final sanitized = rawName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final ext = p.extension(sanitized);
    final stem = p.basenameWithoutExtension(sanitized);
    final attachmentsDir = Directory(p.join(_snapshot.rootPath, 'attachments'));
    if (!await attachmentsDir.exists()) {
      await attachmentsDir.create(recursive: true);
    }
    var candidate = sanitized.isEmpty ? 'attachment.png' : sanitized;
    var index = 1;
    while (await File(p.join(attachmentsDir.path, candidate)).exists()) {
      candidate = '${stem}_$index$ext';
      index += 1;
    }
    await source.copy(p.join(attachmentsDir.path, candidate));
    return 'attachments/$candidate';
  }

  /// Persists edited Markdown content for the selected note and refreshes the
  /// graph immediately. When [exitEditMode] is false (used by auto-save), the
  /// user remains in edit mode without losing focus.
  Future<void> saveSelectedNote(
    String updatedContent, {
    bool exitEditMode = true,
  }) async {
    final note = selectedNode?.note;
    if (note == null) return;
    await saveNoteById(note.id, updatedContent, exitEditMode: exitEditMode);
  }

  /// Persists edited Markdown content for a specific note [noteId], even if
  /// another note has already become active (e.g. flushing pending autosave on
  /// note switch or editor disposal).
  Future<void> saveNoteById(
    String noteId,
    String updatedContent, {
    bool exitEditMode = false,
  }) async {
    final note = _snapshot.notes.where((n) => n.id == noteId).firstOrNull;
    if (note == null) return;
    if (note.rawContent == updatedContent) {
      if (exitEditMode && _selectedNodeId == noteId && _isEditing) {
        _isEditing = false;
        notifyListeners();
      }
      return;
    }

    _suppressNextWatch = !note.isInMemory;
    final updatedNote = await scanner.saveNote(
      note: note,
      content: updatedContent,
    );

    final nextNotes = _snapshot.notes
        .map((n) => n.id == note.id ? updatedNote : n)
        .toList(growable: false);

    final wasSelected = _selectedNodeId == noteId;
    _applySnapshot(
      VaultSnapshot(
        rootPath: _snapshot.rootPath,
        name: _snapshot.name,
        notes: nextNotes,
        scannedAt: DateTime.now(),
        isSample: _snapshot.isSample,
      ),
    );
    if (wasSelected) {
      _selectedNodeId = updatedNote.id;
      if (exitEditMode) {
        _isEditing = false;
      }
    }
    notifyListeners();
    if (!_snapshot.isSample && _snapshot.rootPath.isNotEmpty) {
      unawaited(
        pluginDispatchEvent('noteSave', <String, dynamic>{
          'path': updatedNote.relativePath,
          'title': updatedNote.title,
        }).catchError((_) {}),
      );
    }
  }

  /// Materializes a ghost node as a real `.md` note in a disk-backed vault.
  Future<void> createNoteForGhost(String ghostId) async {
    final node = _graph.nodes[ghostId];
    if (node == null || !node.isGhost || _snapshot.isSample) return;

    final safeName = node.label.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-').trim();
    if (safeName.isEmpty) return;

    final targetFolder = defaultNewNoteFolder;
    final relativeTarget = targetFolder.isEmpty
        ? '$safeName.md'
        : '$targetFolder/$safeName.md';
    final targetPath = p.joinAll(<String>[
      _snapshot.rootPath,
      ...relativeTarget.split('/'),
    ]);
    final created = await scanner.createNoteFile(
      rootPath: _snapshot.rootPath,
      relativePath: relativeTarget,
      content: '# ${node.label}\n\n',
    );
    if (created) _suppressNextWatch = true;
    await applyIncrementalFileChanges(<String>{targetPath});
    final createdId = _graph.findNodeByQuery(node.label);
    if (createdId != null) {
      selectNode(createdId);
    }
  }

  /// Creates a new concept note (on disk for local vaults, in memory for the
  /// demo vault), optionally pins it at [initialPosition] on the spatial board,
  /// and returns its canonical node ID.
  ///
  /// When [folder] is omitted, defaults to [defaultNewNoteFolder] (active
  /// folder filter or the selected note's folder). Pass `''` to explicitly
  /// place the note at the vault root.
  Future<String?> createNote({
    required String title,
    String? folder,
    String initialBody = '',
    String? summary,
    Offset? initialPosition,
    bool openDrawer = true,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return null;

    final safeName = trimmed.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-').trim();
    if (safeName.isEmpty) return null;

    final cleanFolder = (folder ?? defaultNewNoteFolder)
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'^/+|/+$'), '')
        .trim();

    final cleanSummary = summary?.trim() ?? '';
    final content = initialBody.trim().isNotEmpty
        ? initialBody
        : (cleanSummary.isNotEmpty
              ? '---\ntitle: $trimmed\n---\n# $trimmed\n\n$cleanSummary\n'
              : '---\ntitle: $trimmed\n---\n# $trimmed\n\n');

    final relativePath = cleanFolder.isEmpty
        ? '$safeName.md'
        : '$cleanFolder/$safeName.md';

    if (_snapshot.isSample) {
      final newNote = await scanner.saveNote(
        note: NoteDocument(
          id: MarkdownNoteParser.normalizeKey(
            relativePath.substring(0, relativePath.length - 3),
          ),
          title: trimmed,
          relativePath: relativePath,
          absolutePath: '',
          rawContent: content,
          body: content,
          modifiedAt: DateTime.now(),
        ),
        content: content,
      );

      if (initialPosition != null) {
        _pinnedPositions[newNote.id] = initialPosition;
      }

      final nextNotes = <NoteDocument>[
        ..._snapshot.notes.where((n) => n.id != newNote.id),
        newNote,
      ];
      _applySnapshot(
        VaultSnapshot(
          rootPath: _snapshot.rootPath,
          name: _snapshot.name,
          notes: nextNotes,
          scannedAt: DateTime.now(),
          isSample: true,
        ),
      );
      _selectedNodeId = newNote.id;
      if (openDrawer) {
        _isDrawerOpen = true;
        _isEditing = cleanSummary.isEmpty;
      }
      notifyListeners();
      return newNote.id;
    }

    final targetPath = p.joinAll(<String>[
      _snapshot.rootPath,
      ...relativePath.split('/'),
    ]);
    final created = await scanner.createNoteFile(
      rootPath: _snapshot.rootPath,
      relativePath: relativePath,
      content: content,
    );
    if (created) _suppressNextWatch = true;

    final expectedId = MarkdownNoteParser.normalizeKey(
      relativePath.substring(0, relativePath.length - 3),
    );
    if (initialPosition != null) {
      await pinNodePosition(expectedId, initialPosition);
    }

    await applyIncrementalFileChanges(<String>{targetPath});
    final createdId = _graph.nodes.containsKey(expectedId)
        ? expectedId
        : _graph.findNodeByQuery(trimmed);
    if (createdId != null) {
      if (initialPosition != null && createdId != expectedId) {
        await pinNodePosition(createdId, initialPosition);
      }
      _selectedNodeId = createdId;
      if (openDrawer) {
        _isDrawerOpen = true;
        _isEditing = cleanSummary.isEmpty;
      }
      notifyListeners();
    }
    return createdId;
  }

  /// Adds an Obsidian-safe typed relation to [sourceId] and immediately
  /// persists + re-indexes the graph.
  ///
  /// Plain relations are stored in top-level YAML frontmatter (Obsidian
  /// Properties); qualified relations carrying a [note] use Dataview-compatible
  /// inline syntax (`type:: [[stem]] — note`). Link targets resolve to the
  /// target note's filename stem so Obsidian never sees broken links.
  Future<void> addTypedRelation({
    required String sourceId,
    required String relationType,
    required String targetTitle,
    String? note,
  }) async {
    final node = _graph.nodes[sourceId];
    final targetDoc = node?.note;
    final cleanType = relationType.trim().replaceAll(RegExp(r'\s+'), '_');
    final cleanTarget = targetTitle.trim();
    if (targetDoc == null || cleanType.isEmpty || cleanTarget.isEmpty) return;

    final resolvedTargetId = _graph.findNodeByQuery(cleanTarget);
    final resolvedTargetNode = resolvedTargetId != null
        ? _graph.nodes[resolvedTargetId]
        : null;
    final wikilink = NoteEditorOps.formatWikilinkForTarget(
      targetTitle: cleanTarget,
      targetNode: resolvedTargetNode,
    );

    final updated = NoteEditorOps.addTypedRelation(
      rawContent: targetDoc.rawContent,
      relationType: cleanType,
      wikilink: wikilink,
      note: note,
    );

    _selectedNodeId = sourceId;
    await saveSelectedNote(updated);
  }

  /// Removes an outgoing [edge] safely from its source note (scoped to the
  /// matching YAML property or inline relation without touching unrelated prose)
  /// and immediately persists + re-indexes the graph.
  Future<void> removeRelation(GraphEdge edge) async {
    final sourceNode = _graph.nodes[edge.sourceId];
    final targetNode = _graph.nodes[edge.targetId];
    final note = sourceNode?.note;
    if (note == null) return;

    final targetNamesLower = <String>{
      if (targetNode != null) MarkdownNoteParser.normalizeKey(targetNode.label),
      if (targetNode?.note != null)
        MarkdownNoteParser.normalizeKey(
          p.basenameWithoutExtension(targetNode!.note!.relativePath),
        ),
      if (targetNode?.note != null)
        MarkdownNoteParser.normalizeKey(
          targetNode!.note!.relativePath.endsWith('.md')
              ? targetNode.note!.relativePath.substring(
                  0,
                  targetNode.note!.relativePath.length - 3,
                )
              : targetNode.note!.relativePath,
        ),
      if (targetNode?.note != null)
        ...targetNode!.note!.aliases.map(MarkdownNoteParser.normalizeKey),
    }..removeWhere((s) => s.isEmpty);

    final updated = NoteEditorOps.removeRelation(
      rawContent: note.rawContent,
      relationType: edge.rawType,
      targetNamesLower: targetNamesLower,
    );

    if (updated == note.rawContent) return;
    _selectedNodeId = edge.sourceId;
    await saveSelectedNote(updated, exitEditMode: !_isEditing);
  }

  /// Changes the semantic relation type of an outgoing [edge] in place while
  /// preserving its target filename stem and optional qualification note.
  Future<void> retypeRelation(GraphEdge edge, String newType) async {
    final cleanType = newType.trim().replaceAll(RegExp(r'\s+'), '_');
    if (cleanType.isEmpty || cleanType == edge.rawType) return;

    final targetNode = _graph.nodes[edge.targetId];
    if (targetNode == null) return;

    final targetRef = targetNode.note != null
        ? p.basenameWithoutExtension(targetNode.note!.relativePath)
        : targetNode.label;

    await removeRelation(edge);
    await addTypedRelation(
      sourceId: edge.sourceId,
      relationType: cleanType,
      targetTitle: targetRef,
      note: edge.note,
    );
  }

  @override
  void dispose() {
    _watchSub?.cancel();
    super.dispose();
  }
}
