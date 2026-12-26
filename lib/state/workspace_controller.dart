import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../graph/graph_builder.dart';
import '../graph/graph_models.dart';
import '../vault/layout_store.dart';
import '../vault/markdown_parser.dart';
import '../vault/models.dart';
import '../vault/note_editor_ops.dart';
import '../vault/sample_vault.dart';
import '../vault/vault_preferences.dart';
import '../vault/vault_scanner.dart';

/// Primary visualization mode for the concept graph canvas.
enum GraphViewMode { network, lens }

/// Active recall (occlusion) mode for self-testing concept names and relations.
enum OcclusionMode { off, nodeLabels, relationLabels, both }

/// Central workspace state coordinating the local Markdown vault, indexed
/// concept graph, view mode, filters, recall occlusion, and note drawer.
class WorkspaceController extends ChangeNotifier {
  WorkspaceController({
    this.scanner = const VaultScanner(),
    this.builder = const GraphBuilder(),
    this.preferences = const VaultPreferences(),
    this.layoutStore = const VaultLayoutStore(),
  }) {
    loadSampleVault();
  }

  final VaultScanner scanner;
  final GraphBuilder builder;
  final VaultPreferences preferences;
  final VaultLayoutStore layoutStore;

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
      final savedExcluded = await preferences.loadExcludedFolders(rootPath);
      final savedPinned = await layoutStore.loadPinnedPositions(rootPath);
      _activeFolder = null;
      _excludedFolders
        ..clear()
        ..addAll(savedExcluded);
      _pinnedPositions
        ..clear()
        ..addAll(savedPinned);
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

  /// Restores the saved locale, recent vaults list, and last opened local
  /// vault directory if it still exists on disk.
  Future<void> restoreLastVault() async {
    final savedLocale = await preferences.loadLocaleCode();
    if (savedLocale != null && savedLocale.isNotEmpty) {
      _locale = Locale(savedLocale);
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

  void toggleDrawer() {
    _isDrawerOpen = !_isDrawerOpen;
    if (!_isDrawerOpen) _isEditing = false;
    notifyListeners();
  }

  void setEditing(bool value) {
    if (selectedNode?.note == null) return;
    _isEditing = value;
    notifyListeners();
  }

  /// Navigates to a wikilink target clicked inside the note drawer.
  void navigateToWikilink(String rawTarget) {
    final targetId = _graph.findNodeByQuery(rawTarget);
    if (targetId != null) {
      selectNode(targetId);
    }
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

    _suppressNextWatch = !note.isInMemory;
    final updatedNote = await scanner.saveNote(
      note: note,
      content: updatedContent,
    );

    final nextNotes = _snapshot.notes
        .map((n) => n.id == note.id ? updatedNote : n)
        .toList(growable: false);

    _applySnapshot(
      VaultSnapshot(
        rootPath: _snapshot.rootPath,
        name: _snapshot.name,
        notes: nextNotes,
        scannedAt: DateTime.now(),
        isSample: _snapshot.isSample,
      ),
    );
    _selectedNodeId = updatedNote.id;
    if (exitEditMode) {
      _isEditing = false;
    }
    notifyListeners();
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
