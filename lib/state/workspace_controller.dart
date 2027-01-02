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

part 'workspace_controller_settings.dart';
part 'workspace_controller_plugins.dart';
part 'workspace_controller_graph.dart';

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

/// Live unsaved draft published by the active editor pane so split-view
/// preview panes displaying the same note update in real time.
class LiveNoteDraft {
  const LiveNoteDraft({
    required this.noteId,
    required this.relativePath,
    required this.rawContent,
  });

  final String noteId;
  final String relativePath;
  final String rawContent;
}

/// Normalized scroll position (0.0..1.0) published by the active pane for
/// linked split-view scroll synchronization.
class SplitScrollPosition {
  const SplitScrollPosition({
    required this.relativePath,
    required this.fraction,
  });

  final String relativePath;
  final double fraction;
}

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
  final ValueNotifier<LiveNoteDraft?> _liveNoteDraftNotifier =
      ValueNotifier<LiveNoteDraft?>(null);
  final ValueNotifier<bool> _splitScrollSyncNotifier = ValueNotifier<bool>(
    true,
  );
  final ValueNotifier<SplitScrollPosition?> _splitScrollPositionNotifier =
      ValueNotifier<SplitScrollPosition?>(null);

  ValueListenable<LiveNoteDraft?> get liveNoteDraftListenable =>
      _liveNoteDraftNotifier;
  ValueListenable<bool> get splitScrollSyncListenable =>
      _splitScrollSyncNotifier;
  ValueListenable<SplitScrollPosition?> get splitScrollPositionListenable =>
      _splitScrollPositionNotifier;

  bool get splitScrollSyncEnabled => _splitScrollSyncNotifier.value;

  void toggleSplitScrollSync() {
    if (_disposed) return;
    _splitScrollSyncNotifier.value = !_splitScrollSyncNotifier.value;
  }

  void publishLiveNoteDraft(
    String noteId,
    String relativePath,
    String rawContent,
  ) {
    if (_disposed) return;
    final prev = _liveNoteDraftNotifier.value;
    if (prev != null &&
        prev.noteId == noteId &&
        prev.rawContent == rawContent) {
      return;
    }
    _liveNoteDraftNotifier.value = LiveNoteDraft(
      noteId: noteId,
      relativePath: relativePath,
      rawContent: rawContent,
    );
  }

  void clearLiveNoteDraft([String? noteId]) {
    if (_disposed) return;
    final prev = _liveNoteDraftNotifier.value;
    if (prev == null) return;
    if (noteId == null || prev.noteId == noteId) {
      _liveNoteDraftNotifier.value = null;
    }
  }

  void publishSplitScrollFraction(String relativePath, double fraction) {
    if (_disposed || !_splitScrollSyncNotifier.value) return;
    final clamped = fraction.clamp(0.0, 1.0);
    final prev = _splitScrollPositionNotifier.value;
    if (prev != null &&
        prev.relativePath == relativePath &&
        (prev.fraction - clamped).abs() < 0.002) {
      return;
    }
    _splitScrollPositionNotifier.value = SplitScrollPosition(
      relativePath: relativePath,
      fraction: clamped,
    );
  }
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

  String? _pendingSettingsCategory;
  final Set<String> _pluginCodeBlockLanguages = <String>{};

  Future<List<plugin_bridge.PluginInfo>> listPlugins() => _listPluginsImpl();

  Future<List<plugin_bridge.PluginInfo>> reloadPlugins() =>
      _reloadPluginsImpl();

  Future<plugin_bridge.PluginInfo?> setPluginEnabled(
    String pluginId,
    bool enabled, {
    List<String>? permissions,
  }) => _setPluginEnabledImpl(pluginId, enabled, permissions: permissions);

  Future<String> pluginGetData(String pluginId) => _pluginGetDataImpl(pluginId);

  Future<List<plugin_bridge.PluginInfo>> pluginUninstall(String pluginId) =>
      _pluginUninstallImpl(pluginId);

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
    _liveNoteDraftNotifier.dispose();
    _splitScrollSyncNotifier.dispose();
    _splitScrollPositionNotifier.dispose();
    _displayNotifier.dispose();
    _statusBarNotifier.dispose();
    _shellContentNotifier.dispose();
    super.dispose();
  }
}
