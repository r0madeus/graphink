import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../core/bridge/generated/api/graph_api.dart' as graph_bridge;
import '../core/bridge/generated/api/note_api.dart' as note_bridge;
import '../core/bridge/generated/api/plugin_api.dart' as plugin_bridge;
import '../core/bridge/generated/api/vault_api.dart' as vault_bridge;
import '../core/deep_link_service.dart';
import '../core/file_viewer_registry.dart';
import '../core/home_model.dart';
import '../core/insights_store.dart';
import '../core/locus_core.dart';
import '../core/note_composer.dart';
import '../core/note_lock_service.dart';
import '../core/spellcheck_service.dart';
import '../core/vault_state_store.dart';
import '../core/workspace_layout.dart';
import '../graph/graph_builder.dart';
import '../graph/graph_models.dart';
import '../theme/app_tokens.dart';
import '../theme/locus_palette.dart';
import '../theme/theme_store.dart';
import '../vault/layout_store.dart';
import '../vault/markdown_parser.dart';
import '../vault/models.dart';
import '../core/vault_attachment_health.dart';
import '../vault/note_editor_ops.dart';
import '../vault/sample_vault.dart';
import '../vault/vault_preferences.dart';
import '../vault/vault_scanner.dart';

part 'workspace_controller_vault.dart';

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
  globalReplace,
  reminders,
  onboarding,
}

enum OcclusionMode { off, nodeLabels, relationLabels, both }

enum TrashBehavior { vaultTrash, systemTrash, permanent }

/// Central workspace state coordinating the local Markdown vault, indexed
/// concept graph, view mode, filters, recall occlusion, and note drawer.
class WorkspaceController extends ChangeNotifier {
  WorkspaceController({
    this.scanner = const VaultScanner(),
    this.builder = const GraphBuilder(),
    this.preferences = const VaultPreferences(),
    this.layoutStore = const VaultLayoutStore(),
    this.themeStore = const ThemeStore(),
    this.insightsDeviceIdOverride,
  }) {
    loadSampleVault();
  }

  final VaultScanner scanner;
  final GraphBuilder builder;
  final VaultPreferences preferences;
  final VaultLayoutStore layoutStore;
  final ThemeStore themeStore;
  final String? insightsDeviceIdOverride;
  static int _graphSessionCounter = 0;
  final String _graphSessionKey = 'graph-${_graphSessionCounter++}';
  final VaultStateStore stateStore = const VaultStateStore();
  final Map<String, GraphEdge> _graphEdgesById = <String, GraphEdge>{};
  final WorkspaceLayout _workspaceLayout = WorkspaceLayout.empty();
  final Set<String> _bookmarks = <String>{};
  final Map<String, String> _noteIcons = <String, String>{};
  final List<String> _searchHistory = <String>[];
  final List<String> _savedSearches = <String>[];
  final List<String> _recentCommandIds = <String>[];
  final Set<String> _pinnedCommandIds = <String>{};
  final List<String> _recentNotePaths = <String>[];
  final Map<String, String> _unlockedNotePasswords = <String, String>{};
  final Map<String, String> _lockedDiskRaw = <String, String>{};
  HomeLayout _homeLayout = HomeLayout.defaultLayout();
  InsightsStore? _insights;
  bool _openHomeOnStartup = false;
  bool _homeForNewTab = false;
  bool _pendingVaultHealthRequest = false;
  String? _pendingRssItemId;
  String? _rssInitialItemId;
  int _rssOpenNonce = 0;
  WorkspaceOverlay _overlay = WorkspaceOverlay.none;
  final ValueNotifier<WorkspaceOverlay> _overlayNotifier =
      ValueNotifier<WorkspaceOverlay>(WorkspaceOverlay.none);
  final ValueNotifier<({double fontScale, bool reducedMotion})>
  _displayNotifier = ValueNotifier<({double fontScale, bool reducedMotion})>((
    fontScale: 1.0,
    reducedMotion: false,
  ));
  final ValueNotifier<int> _statusBarNotifier = ValueNotifier<int>(0);
  final ValueNotifier<int> _shellContentNotifier = ValueNotifier<int>(0);

  /// Fires only when [overlay] changes, allowing overlay layers to rebuild
  /// without triggering a full [WorkspaceShell] layout pass.
  ValueListenable<WorkspaceOverlay> get overlayListenable => _overlayNotifier;

  /// Fires only when [fontScale] or [reducedMotion] changes.
  ValueListenable<({double fontScale, bool reducedMotion})>
  get displayListenable => _displayNotifier;

  /// Fires on non-overlay mutations that can affect status bar metrics.
  ValueListenable<int> get statusBarListenable => _statusBarNotifier;

  /// Fires on non-overlay workspace mutations (excludes pure overlay toggles).
  ValueListenable<int> get shellContentListenable => _shellContentNotifier;
  bool _isSidebarOpen = false;
  double _fontScale = 1.0;
  bool _reducedMotion = false;
  bool _systemReducedMotion = false;
  TrashBehavior _trashBehavior = TrashBehavior.vaultTrash;
  bool _confirmDelete = true;
  bool _defaultLivePreview = true;
  bool _defaultEditMode = true;
  bool _spellcheckEnabled = true;
  Set<String> _spellcheckLanguages = <String>{'tr_TR', 'en_US'};
  bool _pluginSafeMode = false;
  bool _pluginAutoUpdateCheck = false;
  List<String> _suspendedPluginIds = const <String>[];
  bool _graphAmbientMotion = false;
  bool _inlineBacklinks = true;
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
  String _themeId = LocusPalette.defaultDark.id;
  List<LocusPalette> _customThemes = const <LocusPalette>[];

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
  List<LocusPalette> get customThemes =>
      List<LocusPalette>.unmodifiable(_customThemes);
  List<LocusPalette> get availableThemes => List<LocusPalette>.unmodifiable(
    <LocusPalette>[...LocusPalette.builtIns, ..._customThemes],
  );

  String? takePendingSearchQuery() {
    final query = _pendingSearchQuery;
    _pendingSearchQuery = null;
    return query;
  }

  void openSearchOverlay({String? query}) {
    _pendingSearchQuery = query;
    _overlay = WorkspaceOverlay.globalSearch;
    _notifyOverlayOnly();
  }

  /// Handles `locus://open`, `locus://search` and `locus://new` (plus
  /// legacy `graphink://` links from older shares/shortcuts).
  Future<void> handleDeepLink(Uri uri) async {
    if (!DeepLinkService.isSupportedScheme(uri.scheme)) return;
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
      case 'daily':
        closeOverlay();
        await openOrCreateDailyNote();
      case 'capture':
        closeOverlay();
        final capturedText = (params['text'] ?? params['content'] ?? '').trim();
        final capturedTitle = (params['title'] ?? '').trim();
        if (capturedTitle.isNotEmpty) {
          await createNote(
            title: capturedTitle,
            folder: params['folder'] ?? defaultNewNoteFolder,
            initialBody: '# $capturedTitle\n\n$capturedText\n',
          );
        } else {
          await openOrCreateDailyNote();
          if (capturedText.isNotEmpty && selectedNode?.note != null) {
            final now = DateTime.now();
            final hh = now.hour.toString().padLeft(2, '0');
            final mm = now.minute.toString().padLeft(2, '0');
            final existing = selectedNode!.note!.rawContent;
            final suffix = '\n- [$hh:$mm] $capturedText\n';
            await saveSelectedNote(
              existing.endsWith('\n')
                  ? '$existing$suffix'
                  : '$existing\n$suffix',
              exitEditMode: false,
            );
          }
        }
    }
  }

  /// Opens today's daily note (`$_dailyFolder/YYYY-MM-DD.md`), creating it if
  /// it does not exist yet.
  Future<void> openOrCreateDailyNote() async {
    await openOrCreateDailyNoteForDate(DateTime.now());
  }

  /// Opens or creates the daily note for an arbitrary [date] and returns its
  /// note id (or `null` when creation failed).
  Future<String?> openOrCreateDailyNoteForDate(
    DateTime date, {
    bool openDrawer = true,
  }) async {
    final dateStr =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final folder = _dailyFolder.trim();
    final relPath = folder.isEmpty ? '$dateStr.md' : '$folder/$dateStr.md';
    final existing = _snapshot.notes
        .where((n) => n.relativePath == relPath)
        .firstOrNull;
    if (existing != null) {
      if (openDrawer) {
        await openNoteByPath(relPath, openDrawer: true);
      }
      return existing.id;
    }
    return createNote(
      title: dateStr,
      folder: folder,
      initialBody: '# $dateStr\n\n',
      openDrawer: openDrawer,
    );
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
  bool get reducedMotion => _reducedMotion || _systemReducedMotion;
  bool get graphAmbientMotion => _graphAmbientMotion;
  bool get inlineBacklinks => _inlineBacklinks;

  /// Mirrors the platform/OS "disable animations" accessibility setting
  /// without persisting it as a user preference.
  void syncSystemReducedMotion(bool value) {
    if (_systemReducedMotion == value) return;
    _systemReducedMotion = value;
    notifyListeners();
  }

  TrashBehavior get trashBehavior => _trashBehavior;
  bool get confirmDelete => _confirmDelete;
  bool get defaultLivePreview => _defaultLivePreview;
  bool get defaultEditMode => _defaultEditMode;
  bool get spellcheckEnabled => _spellcheckEnabled;
  Set<String> get spellcheckLanguages =>
      Set<String>.unmodifiable(_spellcheckLanguages);
  String get dailyFolder => _dailyFolder;
  String get templatesFolder => _templatesFolder;
  bool get openHomeOnStartup => _openHomeOnStartup;
  bool get homeForNewTab => _homeForNewTab;
  HomeLayout get homeLayout => _homeLayout;
  InsightsStore get insights => _insights ??= InsightsStore(
    vaultRoot: '',
    deviceId: insightsDeviceIdOverride ?? 'sample',
  );
  bool get pendingVaultHealthRequest => _pendingVaultHealthRequest;
  String? get pendingRssItemId => _pendingRssItemId;
  String? get rssInitialItemId => _rssInitialItemId;
  int get rssOpenNonce => _rssOpenNonce;
  List<String> get trashEntries => List<String>.unmodifiable(_trashEntries);
  List<String> get vaultFolders => List<String>.unmodifiable(_vaultFolders);

  Future<void> updateHomeLayout(
    HomeLayout layout, {
    bool persist = true,
  }) async {
    _homeLayout = layout;
    _notify();
    if (persist && !_snapshot.isSample && _snapshot.rootPath.isNotEmpty) {
      await stateStore.saveString(
        _snapshot.rootPath,
        'home.json',
        '${layout.encode()}\n',
      );
    }
  }

  Future<void> resetHomeLayout() async {
    await updateHomeLayout(HomeLayout.defaultLayout());
  }

  Future<void> _loadHomeState(String rootPath) async {
    final raw = await stateStore.loadString(rootPath, 'home.json');
    _homeLayout = HomeLayout.decode(raw);
    await _insights?.flush();
    _insights?.dispose();
    final deviceId =
        insightsDeviceIdOverride ??
        await preferences.loadOrCreateInsightsDeviceId();
    final store = InsightsStore(vaultRoot: rootPath, deviceId: deviceId);
    await store.load();
    _insights = store;
  }

  void requestOpenRssItem(String itemId) {
    final clean = itemId.trim();
    if (clean.isEmpty) return;
    _pendingRssItemId = clean;
    _rssInitialItemId = clean;
    _rssOpenNonce += 1;
    _notify();
  }

  void clearPendingRssItemOpen() {
    _pendingRssItemId = null;
  }

  void clearRssInitialItem() {
    _pendingRssItemId = null;
    _rssInitialItemId = null;
    _rssOpenNonce += 1;
    _notify();
  }

  void openVaultHealthCenter() {
    _pendingVaultHealthRequest = true;
    _overlay = WorkspaceOverlay.vaultManager;
    _notifyOverlayOnly();
  }

  bool consumePendingVaultHealthRequest() {
    final pending = _pendingVaultHealthRequest;
    _pendingVaultHealthRequest = false;
    return pending;
  }

  void setOverlay(WorkspaceOverlay overlay) {
    if (_overlay == overlay) return;
    _overlay = overlay;
    _notifyOverlayOnly();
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

  /// Note-level custom emoji/icon: `.locus/note-icons.json` override first,
  /// then YAML frontmatter `icon:` fallback.
  String? noteIconFor(String? relativePath) {
    if (relativePath == null || relativePath.trim().isEmpty) return null;
    final path = relativePath.replaceAll('\\', '/');
    final stored = _noteIcons[path]?.trim();
    if (stored != null && stored.isNotEmpty) return stored;
    final note = _snapshot.notes
        .where((item) => item.relativePath == path)
        .firstOrNull;
    final frontmatterIcon = note?.frontmatter['icon'];
    if (frontmatterIcon is String && frontmatterIcon.trim().isNotEmpty) {
      return frontmatterIcon.trim();
    }
    return null;
  }

  Future<void> setNoteIcon(String relativePath, String? icon) async {
    final path = relativePath.replaceAll('\\', '/');
    final cleaned = icon?.trim() ?? '';
    if (cleaned.isEmpty) {
      if (_noteIcons.remove(path) == null) return;
    } else {
      if (_noteIcons[path] == cleaned) return;
      _noteIcons[path] = cleaned;
    }
    notifyListeners();
    await _saveNoteIcons();
  }

  Future<void> _saveNoteIcons() async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return;
    await stateStore.saveMap(
      _snapshot.rootPath,
      'note-icons.json',
      <String, dynamic>{'icons': Map<String, String>.of(_noteIcons)},
    );
  }

  Future<void> addBookmark(String path) async {
    final target = path.trim();
    if (target.isEmpty || !_bookmarks.add(target)) return;
    notifyListeners();
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return;
    await stateStore.saveMap(
      _snapshot.rootPath,
      'bookmarks.json',
      <String, dynamic>{'paths': _bookmarks.toList()..sort()},
    );
  }

  Future<void> _renameNoteIcons(
    String oldRelativePath,
    String newRelativePath,
  ) async {
    final oldPath = oldRelativePath.replaceAll('\\', '/');
    final newPath = newRelativePath.replaceAll('\\', '/');
    var changed = false;
    final next = <String, String>{};
    for (final entry in _noteIcons.entries) {
      if (entry.key == oldPath) {
        next[newPath] = entry.value;
        changed = true;
      } else if (entry.key.startsWith('$oldPath/')) {
        next['$newPath/${entry.key.substring(oldPath.length + 1)}'] =
            entry.value;
        changed = true;
      } else {
        next[entry.key] = entry.value;
      }
    }
    if (!changed) return;
    _noteIcons
      ..clear()
      ..addAll(next);
    await _saveNoteIcons();
  }

  Future<void> _removeNoteIconsUnder(String relativePath) async {
    final path = relativePath.replaceAll('\\', '/');
    final removed = _noteIcons.keys
        .where((key) => key == path || key.startsWith('$path/'))
        .toList(growable: false);
    if (removed.isEmpty) return;
    for (final key in removed) {
      _noteIcons.remove(key);
    }
    await _saveNoteIcons();
  }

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
        'defaultEditMode': _defaultEditMode,
        'spellcheckEnabled': _spellcheckEnabled,
        'spellcheckLanguages': _spellcheckLanguages.toList()..sort(),
        'openHomeOnStartup': _openHomeOnStartup,
        'homeForNewTab': _homeForNewTab,
        'pluginAutoUpdateCheck': _pluginAutoUpdateCheck,
        'pluginSafeMode': _pluginSafeMode,
        'suspendedPluginIds': _suspendedPluginIds,
        'graphAmbientMotion': _graphAmbientMotion,
        'inlineBacklinks': _inlineBacklinks,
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

  Future<void> setGraphAmbientMotion(bool value) async {
    if (_graphAmbientMotion == value) return;
    _graphAmbientMotion = value;
    notifyListeners();
    await _saveUiSettings();
  }

  Future<void> setInlineBacklinks(bool value) async {
    if (_inlineBacklinks == value) return;
    _inlineBacklinks = value;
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

  Future<void> setDefaultEditMode(bool value) async {
    if (_defaultEditMode == value) return;
    _defaultEditMode = value;
    notifyListeners();
    await _saveUiSettings();
  }

  Future<void> setSpellcheckEnabled(bool value) async {
    if (_spellcheckEnabled == value) return;
    _spellcheckEnabled = value;
    notifyListeners();
    await _saveUiSettings();
  }

  Future<void> setSpellcheckLanguages(Iterable<String> languages) async {
    final next = languages
        .where(LocalSpellCheckService.supportedLanguages.contains)
        .toSet();
    if (next.isEmpty) return;
    if (next.length == _spellcheckLanguages.length &&
        next.containsAll(_spellcheckLanguages)) {
      return;
    }
    _spellcheckLanguages = next;
    LocalSpellCheckService.instance.setActiveLanguages(_spellcheckLanguages);
    notifyListeners();
    await _saveUiSettings();
  }

  Future<void> addSpellcheckPersonalWord(String word) async {
    final trimmed = word.trim();
    if (trimmed.isEmpty) return;
    LocalSpellCheckService.instance.addPersonalWord(trimmed);
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return;
    final root = _snapshot.rootPath;
    final data = await stateStore.loadMap(root, 'spellcheck.json');
    final rawWords = data['words'];
    final wordsMap = <String, dynamic>{
      if (rawWords is Map)
        for (final entry in rawWords.entries)
          if (entry.key is String) entry.key.toString(): entry.value,
    };
    final lang = RegExp(r'[çğıöşüÇĞİÖŞÜ]').hasMatch(trimmed)
        ? 'tr_TR'
        : 'en_US';
    final existing = wordsMap[lang];
    final list = <String>[
      if (existing is List)
        for (final item in existing)
          if (item is String) item,
    ];
    if (!list.any(
      (item) => _normalizeSpellWord(item) == _normalizeSpellWord(trimmed),
    )) {
      list.add(trimmed);
    }
    wordsMap[lang] = list;
    data['version'] = 1;
    data['words'] = wordsMap;
    await stateStore.saveMap(root, 'spellcheck.json', data);
  }

  static String _normalizeSpellWord(String raw) =>
      raw.trim().replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  Future<void> _loadSpellcheckState(String rootPath) async {
    LocalSpellCheckService.instance.setActiveLanguages(_spellcheckLanguages);
    final data = await stateStore.loadMap(rootPath, 'spellcheck.json');
    final rawWords = data['words'];
    final words = <String>{};
    void collect(dynamic value) {
      if (value is List) {
        for (final item in value) {
          if (item is String && item.trim().isNotEmpty) {
            words.add(item.trim());
          }
        }
      }
    }

    if (rawWords is List) {
      collect(rawWords);
    } else if (rawWords is Map) {
      for (final value in rawWords.values) {
        collect(value);
      }
    }
    LocalSpellCheckService.instance.replacePersonalWords(words);
  }

  Future<void> setOpenHomeOnStartup(bool value) async {
    if (_openHomeOnStartup == value) return;
    _openHomeOnStartup = value;
    notifyListeners();
    await _saveUiSettings();
  }

  Future<void> setHomeForNewTab(bool value) async {
    if (_homeForNewTab == value) return;
    _homeForNewTab = value;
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
    await _loadHomeState(rootPath);
    final settings = await stateStore.loadMap(rootPath, 'settings.json');
    _fontScale =
        (settings['fontScale'] as num?)?.toDouble().clamp(0.85, 1.35) ?? 1.0;
    _reducedMotion = settings['reducedMotion'] == true;
    _trashBehavior = switch (settings['trashBehavior']) {
      'permanent' => TrashBehavior.permanent,
      'systemTrash' => TrashBehavior.systemTrash,
      _ => TrashBehavior.vaultTrash,
    };
    _confirmDelete = settings['confirmDelete'] != false;
    _defaultLivePreview = settings['defaultLivePreview'] != false;
    _defaultEditMode = settings['defaultEditMode'] != false;
    _spellcheckEnabled = settings['spellcheckEnabled'] != false;
    final storedSpellLanguages = settings['spellcheckLanguages'];
    if (storedSpellLanguages is List) {
      final parsed = storedSpellLanguages
          .whereType<String>()
          .where(LocalSpellCheckService.supportedLanguages.contains)
          .toSet();
      if (parsed.isNotEmpty) _spellcheckLanguages = parsed;
    }
    await _loadSpellcheckState(rootPath);
    _openHomeOnStartup = settings['openHomeOnStartup'] == true;
    _homeForNewTab = settings['homeForNewTab'] == true;
    _pluginAutoUpdateCheck = settings['pluginAutoUpdateCheck'] == true;
    _pluginSafeMode = settings['pluginSafeMode'] == true;
    _graphAmbientMotion = settings['graphAmbientMotion'] == true;
    _inlineBacklinks = settings['inlineBacklinks'] != false;
    _suspendedPluginIds =
        (settings['suspendedPluginIds'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<String>()
            .toList(growable: false);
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
    final iconData = await stateStore.loadMap(rootPath, 'note-icons.json');
    _noteIcons.clear();
    final rawIcons = iconData['icons'];
    if (rawIcons is Map) {
      for (final entry in rawIcons.entries) {
        if (entry.key is String && entry.value is String) {
          _noteIcons[entry.key as String] = entry.value as String;
        }
      }
    }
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
  String? _pendingFileOpenPath;
  String? _pendingFileOpenFragment;
  int _fileOpenNonce = 0;

  int? get pendingJumpLine => _pendingJumpLine;
  String? get pendingJumpHeading => _pendingJumpHeading;
  int get jumpRequestNonce => _jumpRequestNonce;
  String? get pendingFileOpenPath => _pendingFileOpenPath;
  String? get pendingFileOpenFragment => _pendingFileOpenFragment;
  int get fileOpenNonce => _fileOpenNonce;

  /// Requests that the workspace shell open a non-Markdown vault file (such as
  /// `.pdf`) in its registered [FileViewerRegistry] tab.
  void requestOpenFile(String relativePath, {String? fragment}) {
    final clean = relativePath.trim().replaceAll('\\', '/');
    if (clean.isEmpty) return;
    _pendingFileOpenPath = clean;
    _pendingFileOpenFragment = fragment?.trim();
    _fileOpenNonce += 1;
    notifyListeners();
  }

  void clearPendingFileOpen() {
    _pendingFileOpenPath = null;
    _pendingFileOpenFragment = null;
  }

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
  /// a 1-based [line] or [heading] (also supports `Path#Heading` and
  /// `File.pdf#page=14` syntax).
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
    if (FileViewerRegistry.instance.canOpen(normalized)) {
      requestOpenFile(normalized, fragment: targetHeading);
      return;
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
    await _renameNoteIcons(oldRelativePath, newRelativePath);
    await reloadCurrentVault();
    await openNoteByPath(newRelativePath, openDrawer: true);
  }

  Future<String?> trashEntry(String relativePath) async {
    final trashPath = await scanner.moveToTrash(
      _snapshot.rootPath,
      relativePath,
    );
    await _removeNoteIconsUnder(relativePath);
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
    if (_trashBehavior == TrashBehavior.systemTrash) {
      final moved = await _moveToSystemTrash(relativePath);
      if (moved) {
        await _removeNoteIconsUnder(relativePath);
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
      return trashEntry(relativePath);
    }
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return null;
    await scanner.deletePermanently(_snapshot.rootPath, relativePath);
    await _removeNoteIconsUnder(relativePath);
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

  /// Deletes a note and optionally moves the attachments exclusively linked
  /// from it to the vault trash (shared attachments are kept).
  Future<void> deleteNoteEntry(
    String relativePath, {
    bool includeLinkedAttachments = false,
  }) async {
    final note = includeLinkedAttachments
        ? _snapshot.notes
              .where((n) => n.relativePath == relativePath)
              .firstOrNull
        : null;
    final attachments = note == null
        ? const <String>[]
        : VaultAttachmentHealth.attachmentsOnlyUsedByNote(
            note: note,
            notes: _snapshot.notes,
          );
    await deleteEntry(relativePath);
    for (final attachment in attachments) {
      try {
        await trashEntry(attachment);
      } catch (_) {
        // Attachment cleanup must not undo the note deletion.
      }
    }
  }

  Future<bool> _moveToSystemTrash(String relativePath) async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return false;
    final abs = p.join(_snapshot.rootPath, relativePath);
    final entityType = FileSystemEntity.typeSync(abs);
    if (entityType == FileSystemEntityType.notFound) return false;
    final home = Platform.environment['HOME'];
    if (Platform.isLinux && home != null && home.isNotEmpty) {
      try {
        final trashRoot =
            Platform.environment['XDG_DATA_HOME'] != null &&
                Platform.environment['XDG_DATA_HOME']!.isNotEmpty
            ? p.join(Platform.environment['XDG_DATA_HOME']!, 'Trash')
            : p.join(home, '.local', 'share', 'Trash');
        final filesDir = Directory(p.join(trashRoot, 'files'))
          ..createSync(recursive: true);
        final infoDir = Directory(p.join(trashRoot, 'info'))
          ..createSync(recursive: true);
        final base = p.basename(abs);
        var name = base;
        var counter = 1;
        while (FileSystemEntity.typeSync(p.join(filesDir.path, name)) !=
            FileSystemEntityType.notFound) {
          name =
              '${p.basenameWithoutExtension(base)}_$counter${p.extension(base)}';
          counter += 1;
        }
        final target = p.join(filesDir.path, name);
        final now = DateTime.now().toIso8601String().split('.').first;
        File(p.join(infoDir.path, '$name.trashinfo')).writeAsStringSync(
          '[Trash Info]\nPath=${Uri.encodeFull(abs)}\nDeletionDate=$now\n',
        );
        if (entityType == FileSystemEntityType.directory) {
          Directory(abs).renameSync(target);
        } else {
          File(abs).renameSync(target);
        }
        return true;
      } catch (_) {
        return false;
      }
    }
    return false;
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

  Future<String?> readHistoryVersion(String snapshotId) async {
    final note = selectedNode?.note;
    if (note == null || note.isInMemory || _snapshot.rootPath.isEmpty) {
      return null;
    }
    return scanner.readRecovery(
      _snapshot.rootPath,
      note.relativePath,
      snapshotId,
    );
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

  /// Applies a batch of vault-wide content updates (find & replace / tag
  /// rename) through the normal atomic save path, preserving recovery history.
  Future<int> applyVaultReplacements(Map<String, String> updates) async {
    var applied = 0;
    for (final entry in updates.entries) {
      await saveNoteById(entry.key, entry.value, exitEditMode: false);
      applied++;
    }
    return applied;
  }

  Future<String?> _vaultIdForQueries() async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return null;
    final core = await LocusCore.ensureInitialized();
    return core.ensureVaultId(_snapshot.rootPath);
  }

  /// Public vault id for integrations (MCP bridge, plugins) when a real vault
  /// is open; null for the sample vault or before a vault is loaded.
  Future<String?> currentVaultId() => _vaultIdForQueries();

  String? _pendingSettingsCategory;

  String? takePendingSettingsCategory() {
    final category = _pendingSettingsCategory;
    _pendingSettingsCategory = null;
    return category;
  }

  void openSettings({String? category}) {
    _pendingSettingsCategory = category;
    openOverlay(WorkspaceOverlay.settings);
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
    final core = await LocusCore.ensureInitialized();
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
    final core = await LocusCore.ensureInitialized();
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
    final core = await LocusCore.ensureInitialized();
    return core.backlinks(vaultId, relativePath);
  }

  Future<List<note_bridge.OutgoingLinkEntry>> outgoingLinksFor(
    String relativePath,
  ) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <note_bridge.OutgoingLinkEntry>[];
    final core = await LocusCore.ensureInitialized();
    return core.outgoingLinks(vaultId, relativePath);
  }

  Future<List<note_bridge.UnlinkedMentionEntry>> unlinkedMentionsFor(
    String relativePath,
  ) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <note_bridge.UnlinkedMentionEntry>[];
    final core = await LocusCore.ensureInitialized();
    return core.unlinkedMentions(vaultId, relativePath);
  }

  Future<List<note_bridge.OutlineEntry>> outlineFor(String relativePath) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <note_bridge.OutlineEntry>[];
    final core = await LocusCore.ensureInitialized();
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
    final core = await LocusCore.ensureInitialized();
    return core.tagsWithCounts(vaultId);
  }

  Future<List<plugin_bridge.PluginInfo>> listPlugins() async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <plugin_bridge.PluginInfo>[];
    final core = await LocusCore.ensureInitialized();
    return core.listPlugins(vaultId);
  }

  Future<List<plugin_bridge.PluginInfo>> reloadPlugins() async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <plugin_bridge.PluginInfo>[];
    final core = await LocusCore.ensureInitialized();
    return core.reloadPlugins(vaultId);
  }

  Future<plugin_bridge.PluginInfo?> setPluginEnabled(
    String pluginId,
    bool enabled, {
    List<String>? permissions,
  }) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return null;
    final core = await LocusCore.ensureInitialized();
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
    final core = await LocusCore.ensureInitialized();
    return core.invokePluginCommand(vaultId, pluginId, commandId);
  }

  Future<void> pluginUiEvent(
    String pluginId,
    String viewId,
    String eventJson,
  ) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return;
    final core = await LocusCore.ensureInitialized();
    await core.pluginUiEvent(vaultId, pluginId, viewId, eventJson);
  }

  Future<String> pluginGetData(String pluginId) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return '{}';
    final core = await LocusCore.ensureInitialized();
    return core.pluginGetData(vaultId, pluginId);
  }

  Future<void> pluginSaveData(String pluginId, String dataJson) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return;
    final core = await LocusCore.ensureInitialized();
    await core.pluginSaveData(vaultId, pluginId, dataJson);
  }

  Future<List<plugin_bridge.PluginEvent>> pluginDrainEvents() async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <plugin_bridge.PluginEvent>[];
    final core = await LocusCore.ensureInitialized();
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
    final core = await LocusCore.ensureInitialized();
    await core.pluginDispatchEvent(vaultId, eventName, jsonEncode(payload));
  }

  Future<plugin_bridge.PluginCodeBlockResult?> pluginRenderCodeBlock(
    String language,
    String source, {
    Map<String, dynamic> context = const <String, dynamic>{},
  }) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return null;
    final core = await LocusCore.ensureInitialized();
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
    final core = await LocusCore.ensureInitialized();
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
    final core = await LocusCore.ensureInitialized();
    return core.pluginInstallFromDir(vaultId, sourceDir);
  }

  Future<List<plugin_bridge.PluginInfo>> pluginUninstall(
    String pluginId,
  ) async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <plugin_bridge.PluginInfo>[];
    final core = await LocusCore.ensureInitialized();
    return core.pluginUninstall(vaultId, pluginId);
  }

  bool get pluginSafeMode => _pluginSafeMode;
  bool get pluginAutoUpdateCheck => _pluginAutoUpdateCheck;
  List<String> get suspendedPluginIds =>
      List<String>.unmodifiable(_suspendedPluginIds);

  Future<void> setPluginAutoUpdateCheck(bool value) async {
    if (_pluginAutoUpdateCheck == value) return;
    _pluginAutoUpdateCheck = value;
    notifyListeners();
    await _saveUiSettings();
  }

  /// Disables every enabled QuickJS plugin and remembers them so they can be
  /// restored when safe mode is turned off again.
  Future<void> setPluginSafeMode(bool value) async {
    if (_pluginSafeMode == value) return;
    if (value) {
      final plugins = await listPlugins();
      final enabled = plugins.where((plugin) => plugin.enabled).toList();
      _suspendedPluginIds = enabled.map((plugin) => plugin.id).toList();
      for (final plugin in enabled) {
        try {
          await setPluginEnabled(plugin.id, false);
        } catch (_) {
          // Keep disabling the remaining plugins even if one is broken.
        }
      }
      _pluginSafeMode = true;
    } else {
      _pluginSafeMode = false;
      final plugins = await listPlugins();
      final byId = <String, plugin_bridge.PluginInfo>{
        for (final plugin in plugins) plugin.id: plugin,
      };
      final restore = List<String>.of(_suspendedPluginIds);
      _suspendedPluginIds = const <String>[];
      for (final id in restore) {
        final plugin = byId[id];
        if (plugin == null) continue;
        try {
          await setPluginEnabled(id, true, permissions: plugin.permissions);
        } catch (_) {
          // A plugin that cannot load again stays disabled with its error.
        }
      }
    }
    notifyListeners();
    await _saveUiSettings();
  }

  /// Splits the note with [noteId] at the zero-based body [splitLine],
  /// keeps the first half in place and creates a new note with the second.
  /// Returns the created note title, or null when the split is invalid.
  Future<String?> splitNoteAtLine(String noteId, int splitLine) async {
    final note = _snapshot.notes.where((n) => n.id == noteId).firstOrNull;
    if (note == null) return null;
    final split = NoteComposer.splitContent(note.rawContent, splitLine);
    if (split == null) return null;
    final existing = _snapshot.notes.map((n) => n.title.toLowerCase()).toSet();
    var unique = split.suggestedTitle.trim();
    if (unique.isEmpty) unique = 'Part 2';
    if (existing.contains(unique.toLowerCase())) {
      final base = unique;
      var counter = 2;
      while (existing.contains('$base $counter'.toLowerCase())) {
        counter++;
      }
      unique = '$base $counter';
    }
    await saveNoteById(note.id, split.before, exitEditMode: false);
    await createNote(
      title: unique,
      folder: note.folder,
      initialBody: split.after,
      openDrawer: false,
      select: false,
    );
    return unique;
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
    await saveSelectedNote(updated, exitEditMode: false);
  }

  Future<void> removeSelectedNoteProperty(String key) async {
    final note = selectedNode?.note;
    if (note == null) return;
    final updated = NoteEditorOps.removeFrontmatterProperty(
      rawContent: note.rawContent,
      key: key,
    );
    if (updated == note.rawContent) return;
    await saveSelectedNote(updated, exitEditMode: false);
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

  /// Resolves the active [LocusPalette] for the given [platformBrightness].
  LocusPalette resolvePalette(Brightness platformBrightness) {
    if (_themeId == LocusPalette.systemThemeId) {
      return platformBrightness == Brightness.light
          ? LocusPalette.paperLight
          : LocusPalette.defaultDark;
    }
    for (final palette in availableThemes) {
      if (palette.id == _themeId) return palette;
    }
    return LocusPalette.defaultDark;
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

  /// Reloads custom `.json` themes from `<vault>/.locus/themes/`.
  Future<void> reloadCustomThemes() async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) {
      if (_customThemes.isNotEmpty) {
        _customThemes = const <LocusPalette>[];
        notifyListeners();
      }
      return;
    }
    _customThemes = await themeStore.listCustomThemes(_snapshot.rootPath);
    notifyListeners();
  }

  /// Imports a custom `.json` theme file into the open vault and activates it.
  Future<LocusPalette?> importThemeFile(String sourcePath) async {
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

  /// Deletes a custom theme from the open vault, falling back to Calm Paper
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
      _themeId = LocusPalette.defaultDark.id;
      AppTokens.setPalette(LocusPalette.defaultDark);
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
    _noteIcons.clear();
    _overlay = WorkspaceOverlay.none;
    _isSidebarOpen = false;
    _vaultFolders = const <String>[];
    _customThemes = const <LocusPalette>[];
    _workspaceLayout.root = WorkspaceLayout.empty().root;
    _homeLayout = HomeLayout.defaultLayout();
    _spellcheckEnabled = true;
    _spellcheckLanguages = <String>{'tr_TR', 'en_US'};
    LocalSpellCheckService.instance
      ..setActiveLanguages(_spellcheckLanguages)
      ..replacePersonalWords(const <String>[]);
    _pendingVaultHealthRequest = false;
    _pendingRssItemId = null;
    _rssInitialItemId = null;
    _insights?.dispose();
    _insights = InsightsStore(
      vaultRoot: '',
      deviceId: insightsDeviceIdOverride ?? 'sample',
    );
    _applySnapshot(SampleVault.build());
    _notify();
  }

  void _recordInsightDelta({
    int created = 0,
    int edited = 0,
    int opened = 0,
    int wordsAdded = 0,
    int wordsDeleted = 0,
    int links = 0,
    int tasksDone = 0,
    String? relationType,
  }) {
    final store = _insights;
    if (store == null) return;
    if (created == 0 &&
        edited == 0 &&
        opened == 0 &&
        wordsAdded == 0 &&
        wordsDeleted == 0 &&
        links == 0 &&
        tasksDone == 0 &&
        relationType == null) {
      return;
    }
    unawaited(
      store.record(
        created: created,
        edited: edited,
        opened: opened,
        wordsAdded: wordsAdded,
        wordsDeleted: wordsDeleted,
        links: links,
        tasksDone: tasksDone,
        relationType: relationType,
      ),
    );
  }

  bool _disposed = false;

  void _notifyOverlayOnly() {
    if (_disposed) return;
    _overlayNotifier.value = _overlay;
    super.notifyListeners();
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    _overlayNotifier.value = _overlay;
    _displayNotifier.value = (
      fontScale: _fontScale,
      reducedMotion: reducedMotion,
    );
    _statusBarNotifier.value += 1;
    _shellContentNotifier.value += 1;
    super.notifyListeners();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _watchSub?.cancel();
    if (LocusCore.isInitialized) {
      try {
        graph_bridge.graphSessionRemove(key: _graphSessionKey);
      } catch (_) {}
    }
    final insightsStore = _insights;
    _insights = null;
    // Do not start async file writes from dispose(): callers may delete their
    // temporary vault immediately afterwards. Vault switches flush explicitly.
    insightsStore?.dispose();
    _overlayNotifier.dispose();
    _displayNotifier.dispose();
    _statusBarNotifier.dispose();
    _shellContentNotifier.dispose();
    super.dispose();
  }
}
