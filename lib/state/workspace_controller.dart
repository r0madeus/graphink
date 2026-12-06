import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../graph/graph_builder.dart';
import '../graph/graph_models.dart';
import '../vault/models.dart';
import '../vault/sample_vault.dart';
import '../vault/vault_preferences.dart';
import '../vault/vault_scanner.dart';

/// Primary visualization mode for the concept graph canvas.
enum GraphViewMode {
  network,
  lens,
}

/// Active recall (occlusion) mode for self-testing concept names and relations.
enum OcclusionMode {
  off,
  nodeLabels,
  relationLabels,
  both,
}

/// Central workspace state coordinating the local Markdown vault, indexed
/// concept graph, view mode, filters, recall occlusion, and note drawer.
class WorkspaceController extends ChangeNotifier {
  WorkspaceController({
    this.scanner = const VaultScanner(),
    this.builder = const GraphBuilder(),
    this.preferences = const VaultPreferences(),
  }) {
    loadSampleVault();
  }

  final VaultScanner scanner;
  final GraphBuilder builder;
  final VaultPreferences preferences;

  StreamSubscription<void>? _watchSub;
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
  bool _showUntypedLinks = true;
  OcclusionMode _occlusionMode = OcclusionMode.off;
  final Set<String> _revealedNodeIds = <String>{};
  final Set<String> _revealedEdgeIds = <String>{};
  String _searchQuery = '';
  bool _isDrawerOpen = false;
  bool _isEditing = false;
  int _fitRequestCount = 0;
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
  bool get showUntypedLinks => _showUntypedLinks;
  OcclusionMode get occlusionMode => _occlusionMode;
  Set<String> get revealedNodeIds => Set<String>.unmodifiable(_revealedNodeIds);
  Set<String> get revealedEdgeIds => Set<String>.unmodifiable(_revealedEdgeIds);
  String get searchQuery => _searchQuery;
  bool get isDrawerOpen => _isDrawerOpen;
  bool get isEditing => _isEditing;
  int get fitRequestCount => _fitRequestCount;
  int get lensDepth => _lensDepth;
  bool get isLinkMode => _isLinkMode;
  Locale? get locale => _locale;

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

  GraphNode? get selectedNode =>
      _selectedNodeId == null ? null : _graph.nodes[_selectedNodeId];

  /// Returns node IDs matching the active context tag slice (empty when no
  /// tag slice is active).
  Set<String> get contextTaggedNodeIds {
    final tag = _activeTag;
    if (tag == null) return const <String>{};
    return _graph.nodes.values
        .where((node) => node.tags.contains(tag))
        .map((node) => node.id)
        .toSet();
  }

  /// Returns edges passing the active relation-type, untyped-link, and
  /// optional context-tag slice filters.
  List<GraphEdge> get visibleEdges {
    final taggedIds = contextTaggedNodeIds;
    return _graph.edges.where((edge) {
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
    }).toList(growable: false);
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
    final hidesNodes = _occlusionMode == OcclusionMode.nodeLabels ||
        _occlusionMode == OcclusionMode.both;
    if (!hidesNodes) return false;
    return !_revealedNodeIds.contains(nodeId);
  }

  bool isEdgeLabelHidden(String edgeId) {
    final hidesRelations = _occlusionMode == OcclusionMode.relationLabels ||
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
      _applySnapshot(scanned);
      _startWatching(rootPath);
      await preferences.saveLastVaultPath(rootPath);
    } catch (err) {
      _errorMessage = 'Failed to open vault: $err';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Restores the saved locale and last opened local vault directory if it
  /// still exists on disk.
  Future<void> restoreLastVault() async {
    final savedLocale = await preferences.loadLocaleCode();
    if (savedLocale != null && savedLocale.isNotEmpty) {
      _locale = Locale(savedLocale);
      notifyListeners();
    }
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
    _graph = builder.build(next);
    _activeRelationTypes.removeWhere(
      (type) => !_graph.relationTypes.contains(type),
    );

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
    _watchSub = scanner.watchVault(rootPath).listen((_) {
      if (_suppressNextWatch) {
        _suppressNextWatch = false;
        return;
      }
      reloadCurrentVault();
    });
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

    final safeName = node.label
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '-')
        .trim();
    if (safeName.isEmpty) return;

    final targetPath = p.join(_snapshot.rootPath, '$safeName.md');
    final file = File(targetPath);
    if (!await file.exists()) {
      _suppressNextWatch = true;
      await file.writeAsString('# ${node.label}\n\n');
    }
    await reloadCurrentVault();
    final createdId = _graph.findNodeByQuery(node.label);
    if (createdId != null) {
      selectNode(createdId);
    }
  }

  /// Creates a new concept note (on disk for local vaults, in memory for the
  /// demo vault), selects it, and opens the drawer in edit mode.
  Future<void> createNote({
    required String title,
    String initialBody = '',
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;

    final safeName = trimmed.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-').trim();
    if (safeName.isEmpty) return;

    final content = initialBody.trim().isEmpty
        ? '---\ntitle: $trimmed\n---\n# $trimmed\n\n'
        : initialBody;

    if (_snapshot.isSample) {
      final relativePath = '$safeName.md';
      final newNote = await scanner.saveNote(
        note: NoteDocument(
          id: safeName.toLowerCase(),
          title: trimmed,
          relativePath: relativePath,
          absolutePath: '',
          rawContent: content,
          body: content,
          modifiedAt: DateTime.now(),
        ),
        content: content,
      );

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
      _isDrawerOpen = true;
      _isEditing = true;
      notifyListeners();
      return;
    }

    final targetPath = p.join(_snapshot.rootPath, '$safeName.md');
    final file = File(targetPath);
    if (!await file.exists()) {
      _suppressNextWatch = true;
      await file.writeAsString(content);
    }
    await reloadCurrentVault();
    final createdId = _graph.findNodeByQuery(trimmed);
    if (createdId != null) {
      _selectedNodeId = createdId;
      _isDrawerOpen = true;
      _isEditing = true;
      notifyListeners();
    }
  }

  /// Appends a Dataview-compatible inline typed relation
  /// (`type:: [[Target]]` or `type:: [[Target]] — condition`) to [sourceId]
  /// and immediately persists + re-indexes the graph.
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
    final cleanNote = note?.trim();
    if (targetDoc == null || cleanType.isEmpty || cleanTarget.isEmpty) return;

    final existing = targetDoc.rawContent;
    final separator = existing.endsWith('\n') ? '' : '\n';
    final suffix =
        (cleanNote != null && cleanNote.isNotEmpty) ? ' — $cleanNote' : '';
    final updated = '$existing$separator$cleanType:: [[$cleanTarget]]$suffix\n';

    _selectedNodeId = sourceId;
    await saveSelectedNote(updated);
  }

  /// Removes an outgoing [edge] from its source note (matching inline typed
  /// lines, frontmatter relation list entries, or inline wikilinks) and
  /// immediately persists + re-indexes the graph.
  Future<void> removeRelation(GraphEdge edge) async {
    final sourceNode = _graph.nodes[edge.sourceId];
    final targetNode = _graph.nodes[edge.targetId];
    final note = sourceNode?.note;
    if (note == null) return;

    final targetNames = <String>{
      if (targetNode != null) targetNode.label,
      if (targetNode?.note != null)
        p.basenameWithoutExtension(targetNode!.note!.relativePath),
      if (targetNode?.note != null) ...targetNode!.note!.aliases,
    }.map((s) => s.toLowerCase()).toSet();

    final lines = note.rawContent.split('\n');
    final kept = <String>[];
    var removedAny = false;

    for (final line in lines) {
      final lower = line.toLowerCase();
      final mentionsTarget = targetNames.any(
        (t) =>
            lower.contains('[[$t]]') ||
            lower.contains('[[$t|') ||
            lower.contains('[[$t#') ||
            (edge.rawType != null &&
                line.trimLeft().startsWith('- ') &&
                lower.contains(t)),
      );

      if (mentionsTarget) {
        if (edge.rawType != null) {
          final typeLower = edge.rawType!.toLowerCase();
          // Match inline Dataview line (`type:: [[Target]]`) or YAML item.
          final isInlineTyped = lower.contains('$typeLower::');
          final isYamlBullet = line.trimLeft().startsWith('- ');
          if (isInlineTyped || isYamlBullet) {
            removedAny = true;
            continue;
          }
        } else {
          // Untyped link: remove bracketed wikilink reference while keeping prose.
          var updatedLine = line;
          for (final t in targetNames) {
            final escaped = RegExp.escape(t);
            updatedLine = updatedLine.replaceAll(
              RegExp(r'\[\[' + escaped + r'(?:[#|][^\]]*)?\]\]',
                  caseSensitive: false),
              '',
            );
          }
          if (updatedLine != line) {
            removedAny = true;
            if (updatedLine.trim().isNotEmpty) {
              kept.add(updatedLine);
            }
            continue;
          }
        }
      }
      kept.add(line);
    }

    if (!removedAny) return;
    _selectedNodeId = edge.sourceId;
    await saveSelectedNote(kept.join('\n'), exitEditMode: !_isEditing);
  }

  /// Changes the semantic relation type of an outgoing [edge] in place.
  Future<void> retypeRelation(GraphEdge edge, String newType) async {
    final cleanType = newType.trim().replaceAll(RegExp(r'\s+'), '_');
    if (cleanType.isEmpty || cleanType == edge.rawType) return;

    final targetNode = _graph.nodes[edge.targetId];
    if (targetNode == null) return;

    await removeRelation(edge);
    await addTypedRelation(
      sourceId: edge.sourceId,
      relationType: cleanType,
      targetTitle: targetNode.label,
    );
  }

  @override
  void dispose() {
    _watchSub?.cancel();
    super.dispose();
  }
}
