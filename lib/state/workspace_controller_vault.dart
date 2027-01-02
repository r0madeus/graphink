part of 'workspace_controller.dart';

/// Vault I/O, note CRUD, links/relations, and watcher operations.
extension WorkspaceControllerVaultOps on WorkspaceController {
  /// Scans a local folder on disk (Obsidian-compatible) in a background isolate.
  Future<void> openVaultDirectory(String rootPath) async {
    _isLoading = true;
    _errorMessage = null;
    _isEditing = false;
    _notify();

    try {
      await VaultStateStore.migrateLegacyDir(rootPath);
      _unlockedNotePasswords.clear();
      _lockedDiskRaw.clear();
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
      _notify();
    }
  }

  Future<void> removeRecentVault(String path) async {
    final next = _recentVaultPaths.where((item) => item != path).toList();
    _recentVaultPaths = next;
    await preferences.saveRecentVaultPaths(next);
    _notify();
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
      _notify();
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
      _notify();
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
    _notify();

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

  void _applySnapshot(
    VaultSnapshot next, {
    List<NoteDocument>? graphUpserts,
    List<String>? graphRemovedIds,
  }) {
    _snapshot = next;
    final upserts = graphUpserts ?? const <NoteDocument>[];
    final removedIds = graphRemovedIds ?? const <String>[];
    if (upserts.isNotEmpty || removedIds.isNotEmpty) {
      final scopedUpserts = upserts
          .where(_noteInGraphScope)
          .toList(growable: false);
      if (_applyIncrementalGraphUpdate(scopedUpserts, removedIds)) {
        return;
      }
    }
    _rebuildGraph();
  }

  static bool _matchesFolderPrefix(String noteFolder, String prefix) {
    return noteFolder == prefix || noteFolder.startsWith('$prefix/');
  }

  bool _noteInGraphScope(NoteDocument note) {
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
  }

  void _rebuildGraph() {
    final notes = _snapshot.notes
        .where(_noteInGraphScope)
        .toList(growable: false);
    final result = graph_bridge.graphSessionBuild(
      key: _graphSessionKey,
      notes: <graph_bridge.GraphNoteInput>[
        for (final note in notes) graphNoteInputFor(note),
      ],
    );
    _graph = GraphBuilder.fromRustBuild(result, notes);
    _graphEdgesById
      ..clear()
      ..addEntries(_graph.edges.map((edge) => MapEntry(edge.id, edge)));
    _afterGraphChanged();
  }

  bool _applyIncrementalGraphUpdate(
    List<NoteDocument> upserts,
    List<String> removedIds,
  ) {
    try {
      final delta = graph_bridge.graphSessionUpdate(
        key: _graphSessionKey,
        upserts: <graph_bridge.GraphNoteInput>[
          for (final note in upserts) graphNoteInputFor(note),
        ],
        removedIds: removedIds,
      );
      final changedNotes = <String, NoteDocument>{
        for (final note in upserts) note.id: note,
      };
      _applyGraphDelta(delta, changedNotes);
      _afterGraphChanged();
      return true;
    } catch (_) {
      // Session missing (e.g. first update) falls back to a full rebuild.
      return false;
    }
  }

  void _applyGraphDelta(
    graph_bridge.GraphDelta delta,
    Map<String, NoteDocument> changedNotes,
  ) {
    final graph = _graph;
    for (final id in delta.removedNodeIds) {
      graph.nodes.remove(id);
    }
    for (final data in delta.nodes) {
      final existing = graph.nodes[data.id];
      final note = data.isGhost
          ? null
          : (changedNotes[data.id] ?? existing?.note);
      graph.nodes[data.id] = GraphNode(
        id: data.id,
        label: data.label,
        isGhost: data.isGhost,
        inDegree: data.inDegree,
        outDegree: data.outDegree,
        note: note,
        tags: List<String>.unmodifiable(data.tags),
      );
    }
    for (final edgeId in delta.removedEdgeIds) {
      final old = _graphEdgesById.remove(edgeId);
      if (old != null) _removeEdgeFromGraph(graph, old);
    }
    for (final data in delta.edges) {
      final old = _graphEdgesById[data.id];
      if (old != null) _removeEdgeFromGraph(graph, old);
      final edge = GraphEdge(
        id: data.id,
        sourceId: data.sourceId,
        targetId: data.targetId,
        category: GraphBuilder.categoryFromName(data.category),
        rawType: data.rawType,
        note: data.note,
      );
      graph.edges.add(edge);
      graph.outgoing.putIfAbsent(edge.sourceId, () => <GraphEdge>[]).add(edge);
      graph.incoming.putIfAbsent(edge.targetId, () => <GraphEdge>[]).add(edge);
      _graphEdgesById[edge.id] = edge;
    }
    graph.relationTypes
      ..clear()
      ..addAll(delta.relationTypes);
    graph.tags
      ..clear()
      ..addAll(delta.tags);
  }

  void _removeEdgeFromGraph(GraphIndex graph, GraphEdge edge) {
    final edgeIndex = graph.edges.indexWhere((e) => identical(e, edge));
    if (edgeIndex >= 0) graph.edges.removeAt(edgeIndex);
    final outgoing = graph.outgoing[edge.sourceId];
    if (outgoing != null) {
      outgoing.removeWhere((e) => identical(e, edge));
      if (outgoing.isEmpty) graph.outgoing.remove(edge.sourceId);
    }
    final incoming = graph.incoming[edge.targetId];
    if (incoming != null) {
      incoming.removeWhere((e) => identical(e, edge));
      if (incoming.isEmpty) graph.incoming.remove(edge.targetId);
    }
  }

  void _afterGraphChanged() {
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
    final upserts = <NoteDocument>[];
    final removedIds = <String>[];
    for (final rawPath in changedPaths) {
      final normPath = p.normalize(rawPath);
      final reparsed = await scanner.parseSingleFile(
        rootPath: rootPath,
        absolutePath: normPath,
      );
      if (reparsed == null) {
        final removed = notesByPath.remove(normPath);
        if (removed != null) {
          removedIds.add(removed.id);
          mutated = true;
        }
      } else {
        notesByPath[normPath] = reparsed;
        upserts.add(reparsed);
        mutated = true;
      }
    }

    if (!mutated) return;

    final nextNotes = notesByPath.values.toList(growable: false)
      ..sort((a, b) => a.relativePath.compareTo(b.relativePath));

    _applySnapshot(
      VaultSnapshot(
        rootPath: _snapshot.rootPath,
        name: _snapshot.name,
        notes: nextNotes,
        scannedAt: DateTime.now(),
        isSample: false,
      ),
      graphUpserts: upserts,
      graphRemovedIds: removedIds,
    );
    _notify();
  }

  void selectNode(String? nodeId, {bool openDrawer = true, bool? editing}) {
    _selectedNodeId = nodeId;
    final openedNode = nodeId != null ? _graph.nodes[nodeId] : null;
    final autoEdit =
        openedNode != null &&
        !openedNode.isGhost &&
        openedNode.note != null &&
        !_snapshot.isSample &&
        _defaultEditMode;
    _isEditing = editing ?? autoEdit;
    if (nodeId != null) {
      final openedNote = _graph.nodes[nodeId]?.note;
      if (openedNote != null && openedNote.relativePath.isNotEmpty) {
        _rememberOpenedNote(openedNote.relativePath);
        _recordInsightDelta(opened: 1);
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
    _notify();
  }

  void focusNodeInLens(String nodeId) {
    if (!_graph.nodes.containsKey(nodeId)) return;
    _selectedNodeId = nodeId;
    _viewMode = GraphViewMode.lens;
    _isDrawerOpen = true;
    _isEditing = false;
    _notify();
  }

  void setViewMode(GraphViewMode mode) {
    if (_viewMode == mode) return;
    _viewMode = mode;
    if (mode == GraphViewMode.lens && _selectedNodeId == null) {
      _selectedNodeId = _pickDefaultFocusNode(_graph);
    }
    _notify();
  }

  void toggleRelationType(String type) {
    if (!_activeRelationTypes.remove(type)) {
      _activeRelationTypes.add(type);
    }
    _notify();
  }

  void clearRelationFilters() {
    if (_activeRelationTypes.isEmpty && _showUntypedLinks) return;
    _activeRelationTypes.clear();
    _showUntypedLinks = true;
    _notify();
  }

  void toggleUntypedLinks() {
    _showUntypedLinks = !_showUntypedLinks;
    _notify();
  }

  void setOcclusionMode(OcclusionMode mode) {
    if (_occlusionMode == mode) return;
    _occlusionMode = mode;
    _revealedNodeIds.clear();
    _revealedEdgeIds.clear();
    _notify();
  }

  void cycleOcclusionMode() {
    final values = OcclusionMode.values;
    final next = values[(_occlusionMode.index + 1) % values.length];
    setOcclusionMode(next);
  }

  void revealAll() {
    _revealedNodeIds.addAll(_graph.nodes.keys);
    _revealedEdgeIds.addAll(_graph.edges.map((e) => e.id));
    _notify();
  }

  void resetReveals() {
    _revealedNodeIds.clear();
    _revealedEdgeIds.clear();
    _notify();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _notify();
  }

  void setDrawerOpen(bool value) {
    if (_isDrawerOpen == value) return;
    _isDrawerOpen = value;
    if (!_isDrawerOpen) _isEditing = false;
    _notify();
  }

  void toggleDrawer() {
    setDrawerOpen(!_isDrawerOpen);
  }

  void setEditing(bool value) {
    if (selectedNode?.note == null) return;
    _isEditing = value;
    _notify();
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
  /// Imports files dropped from the OS: Markdown becomes a vault note,
  /// other files become attachments. Returns the created relative paths.
  Future<({List<String> notes, List<String> attachments, List<String> errors})>
  importDroppedPaths(List<String> paths, {String? folder}) async {
    final createdNotes = <String>[];
    final importedAttachments = <String>[];
    final errors = <String>[];
    final cleanFolder = (folder ?? defaultNewNoteFolder)
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'^/+|/+$'), '')
        .trim();
    for (final rawPath in paths) {
      final source = File(rawPath);
      if (!await source.exists()) {
        errors.add(rawPath);
        continue;
      }
      final ext = p.extension(rawPath).toLowerCase();
      if (ext == '.md') {
        try {
          if (_snapshot.isSample) {
            final content = await source.readAsString();
            final title = p.basenameWithoutExtension(rawPath);
            final unique = _uniqueNoteTitleForDrop(title);
            await createNote(
              title: unique,
              folder: cleanFolder,
              initialBody: content,
              openDrawer: false,
              select: false,
            );
            createdNotes.add('$unique.md');
            continue;
          }
          final normSource = p.normalize(rawPath);
          final normRoot = p.normalize(_snapshot.rootPath);
          if (p.isWithin(normRoot, normSource) ||
              p.equals(normRoot, normSource)) {
            final rel = p
                .relative(normSource, from: normRoot)
                .replaceAll('\\', '/');
            createdNotes.add(rel);
            continue;
          }
          final content = await source.readAsString();
          final title = p.basenameWithoutExtension(rawPath).trim();
          final slug = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-').trim();
          final baseName = slug.isEmpty ? 'Imported' : slug;
          var candidate = cleanFolder.isEmpty
              ? '$baseName.md'
              : '$cleanFolder/$baseName.md';
          var index = 2;
          while (true) {
            final target = p.joinAll(<String>[
              _snapshot.rootPath,
              ...candidate.split('/'),
            ]);
            final ok = await scanner.createNoteFile(
              rootPath: _snapshot.rootPath,
              relativePath: candidate,
              content: content,
            );
            if (ok) {
              _suppressNextWatch = true;
              await applyIncrementalFileChanges(<String>{target});
              createdNotes.add(candidate);
              break;
            }
            candidate = cleanFolder.isEmpty
                ? '$baseName $index.md'
                : '$cleanFolder/$baseName $index.md';
            index++;
            if (index > 1000) break;
          }
        } catch (err) {
          errors.add('$rawPath: $err');
        }
        continue;
      }
      if (_snapshot.isSample) {
        errors.add('$rawPath: sample vault is read-only');
        continue;
      }
      try {
        final rel = await importAttachmentFile(rawPath);
        if (rel != null) {
          importedAttachments.add(rel);
        } else {
          errors.add(rawPath);
        }
      } catch (err) {
        errors.add('$rawPath: $err');
      }
    }
    if (importedAttachments.isNotEmpty) {
      await reloadCurrentVault();
    }
    return (
      notes: createdNotes,
      attachments: importedAttachments,
      errors: errors,
    );
  }

  String _uniqueNoteTitleForDrop(String title) {
    final existing = _snapshot.notes.map((n) => n.title.toLowerCase()).toSet();
    final base = title.trim().isEmpty ? 'Imported' : title.trim();
    if (!existing.contains(base.toLowerCase())) return base;
    var i = 2;
    while (existing.contains('$base $i'.toLowerCase())) {
      i++;
    }
    return '$base $i';
  }

  Future<void> saveSelectedNote(
    String updatedContent, {
    bool exitEditMode = true,
    String? overrideExpectedRawContent,
  }) async {
    final note = selectedNode?.note;
    if (note == null) return;
    await saveNoteById(
      note.id,
      updatedContent,
      exitEditMode: exitEditMode,
      overrideExpectedRawContent: overrideExpectedRawContent,
    );
  }

  /// Persists edited Markdown content for a specific note [noteId], even if
  /// another note has already become active (e.g. flushing pending autosave on
  /// note switch or editor disposal).
  Future<void> saveNoteById(
    String noteId,
    String updatedContent, {
    bool exitEditMode = false,
    String? overrideExpectedRawContent,
  }) async {
    final note = _snapshot.notes.where((n) => n.id == noteId).firstOrNull;
    if (note == null) return;
    if (overrideExpectedRawContent == null &&
        note.rawContent == updatedContent) {
      if (exitEditMode && _selectedNodeId == noteId && _isEditing) {
        _isEditing = false;
        _notify();
      }
      return;
    }

    _suppressNextWatch = !note.isInMemory;
    final sessionPassword = _unlockedNotePasswords[noteId];
    final diskContent = sessionPassword == null
        ? updatedContent
        : await NoteLockService.lock(updatedContent, sessionPassword);
    final expectedRaw = overrideExpectedRawContent ??
        (sessionPassword == null
            ? null
            : (_lockedDiskRaw[noteId] ?? note.rawContent));
    final savedNote = await scanner.saveNote(
      note: note,
      content: diskContent,
      expectedRawContent: expectedRaw,
    );
    NoteDocument updatedNote = savedNote;
    if (sessionPassword != null) {
      _lockedDiskRaw[noteId] = diskContent;
      updatedNote = const MarkdownNoteParser().parse(
        rawContent: updatedContent,
        relativePath: note.relativePath,
        absolutePath: note.absolutePath,
        modifiedAt: DateTime.now(),
      );
    }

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
      graphUpserts: <NoteDocument>[updatedNote],
    );
    if (wasSelected) {
      _selectedNodeId = updatedNote.id;
      if (exitEditMode) {
        _isEditing = false;
      }
    }
    if (!NoteLockService.isLocked(updatedNote.rawContent)) {
      if (!LocusCore.isInitialized) {
        await LocusCore.ensureInitialized();
      }
      final oldStats = note_bridge.noteStats(rawContent: note.rawContent);
      final newStats = note_bridge.noteStats(rawContent: updatedContent);
      _recordInsightDelta(
        edited: 1,
        wordsAdded: newStats.wordCount > oldStats.wordCount
            ? newStats.wordCount - oldStats.wordCount
            : 0,
        wordsDeleted: oldStats.wordCount > newStats.wordCount
            ? oldStats.wordCount - newStats.wordCount
            : 0,
        links: newStats.wikilinkCount > oldStats.wikilinkCount
            ? newStats.wikilinkCount - oldStats.wikilinkCount
            : 0,
        tasksDone: newStats.completedTaskCount > oldStats.completedTaskCount
            ? newStats.completedTaskCount - oldStats.completedTaskCount
            : 0,
      );
    }
    _notify();
    if (!_snapshot.isSample && _snapshot.rootPath.isNotEmpty) {
      unawaited(
        pluginDispatchEvent('noteSave', <String, dynamic>{
          'path': updatedNote.relativePath,
          'title': updatedNote.title,
        }).catchError((_) {}),
      );
    }
  }

  /// Whether a locked note is currently decrypted only in this session.
  bool isNoteUnlocked(String noteId) =>
      _unlockedNotePasswords.containsKey(noteId);

  /// Decrypts a locked note into memory (disk stays encrypted) and rebuilds
  /// the graph so the note becomes readable/editable for this session.
  Future<bool> unlockNote(
    String noteId,
    String password, {
    bool persistPlaintext = false,
  }) async {
    final note = _snapshot.notes.where((n) => n.id == noteId).firstOrNull;
    if (note == null) return false;
    if (!NoteLockService.isLocked(note.rawContent)) return true;
    final plaintext = await NoteLockService.unlock(note.rawContent, password);
    if (_snapshot.isSample || note.isInMemory) {
      final unlockedNote = const MarkdownNoteParser().parse(
        rawContent: plaintext,
        relativePath: note.relativePath,
        absolutePath: note.absolutePath,
        modifiedAt: note.modifiedAt,
      );
      _applySnapshot(
        VaultSnapshot(
          rootPath: _snapshot.rootPath,
          name: _snapshot.name,
          notes: _snapshot.notes
              .map((n) => n.id == note.id ? unlockedNote : n)
              .toList(growable: false),
          scannedAt: DateTime.now(),
          isSample: _snapshot.isSample,
        ),
        graphUpserts: <NoteDocument>[unlockedNote],
      );
      _notify();
      return true;
    }
    if (persistPlaintext) {
      final saved = await scanner.saveNote(
        note: note,
        content: plaintext,
        expectedRawContent: note.rawContent,
      );
      _replaceNoteInSnapshot(saved);
      _notify();
      return true;
    }
    _lockedDiskRaw[noteId] = note.rawContent;
    _unlockedNotePasswords[noteId] = password;
    final unlockedNote = const MarkdownNoteParser().parse(
      rawContent: plaintext,
      relativePath: note.relativePath,
      absolutePath: note.absolutePath,
      modifiedAt: note.modifiedAt,
    );
    _replaceNoteInSnapshot(unlockedNote);
    _notify();
    return true;
  }

  /// Encrypts [noteId] in place with [password] and replaces it with the locked
  /// envelope in the snapshot.
  Future<bool> lockNote(String noteId, String password) async {
    if (password.isEmpty) return false;
    final note = _snapshot.notes.where((n) => n.id == noteId).firstOrNull;
    if (note == null || _snapshot.isSample || note.isInMemory) return false;
    if (NoteLockService.isLocked(note.rawContent)) return true;
    final encrypted = await NoteLockService.lock(note.rawContent, password);
    final expectedRaw = _lockedDiskRaw[noteId] ?? note.rawContent;
    final lockedNote = await scanner.saveNote(
      note: note,
      content: encrypted,
      expectedRawContent: expectedRaw,
    );
    _unlockedNotePasswords.remove(noteId);
    _lockedDiskRaw.remove(noteId);
    _replaceNoteInSnapshot(lockedNote);
    _notify();
    return true;
  }

  /// Removes at-rest encryption after a note was unlocked in this session.
  Future<bool> removeNoteLock(String noteId) async {
    final note = _snapshot.notes.where((n) => n.id == noteId).firstOrNull;
    if (note == null) return false;
    final password = _unlockedNotePasswords[noteId];
    if (password == null) return false;
    final plainNote = await scanner.saveNote(
      note: note,
      content: note.rawContent,
      expectedRawContent: _lockedDiskRaw[noteId] ?? note.rawContent,
    );
    _unlockedNotePasswords.remove(noteId);
    _lockedDiskRaw.remove(noteId);
    _replaceNoteInSnapshot(plainNote);
    _notify();
    return true;
  }

  void _replaceNoteInSnapshot(NoteDocument updated) {
    _applySnapshot(
      VaultSnapshot(
        rootPath: _snapshot.rootPath,
        name: _snapshot.name,
        notes: _snapshot.notes
            .map((n) => n.id == updated.id ? updated : n)
            .toList(growable: false),
        scannedAt: DateTime.now(),
        isSample: _snapshot.isSample,
      ),
      graphUpserts: <NoteDocument>[updated],
    );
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
    bool select = true,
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
        graphUpserts: <NoteDocument>[newNote],
      );
      if (select) {
        _selectedNodeId = newNote.id;
        if (openDrawer) {
          _isDrawerOpen = true;
          _isEditing = cleanSummary.isEmpty;
        }
      }
      if (!LocusCore.isInitialized) {
        await LocusCore.ensureInitialized();
      }
      final createdStats = note_bridge.noteStats(rawContent: content);
      _recordInsightDelta(created: 1, wordsAdded: createdStats.wordCount);
      _notify();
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
      if (select) {
        _selectedNodeId = createdId;
        if (openDrawer) {
          _isDrawerOpen = true;
          _isEditing = cleanSummary.isEmpty;
        }
      }
      if (!LocusCore.isInitialized) {
        await LocusCore.ensureInitialized();
      }
      final createdStats = note_bridge.noteStats(rawContent: content);
      _recordInsightDelta(created: 1, wordsAdded: createdStats.wordCount);
      _notify();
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
}
