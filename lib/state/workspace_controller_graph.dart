part of 'workspace_controller.dart';

extension WorkspaceControllerGraph on WorkspaceController {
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
}
