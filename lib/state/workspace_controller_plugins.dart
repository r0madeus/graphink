part of 'workspace_controller.dart';

extension WorkspaceControllerPlugins on WorkspaceController {
  Future<String?> _vaultIdForQueries() async {
    if (_snapshot.isSample || _snapshot.rootPath.isEmpty) return null;
    final core = await LocusCore.ensureInitialized();
    return core.ensureVaultId(_snapshot.rootPath);
  }

  /// Public vault id for integrations (MCP bridge, plugins) when a real vault
  /// is open; null for the sample vault or before a vault is loaded.
  Future<String?> currentVaultId() => _vaultIdForQueries();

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

  Future<List<plugin_bridge.PluginInfo>> _listPluginsImpl() async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <plugin_bridge.PluginInfo>[];
    final core = await LocusCore.ensureInitialized();
    return core.listPlugins(vaultId);
  }

  Future<List<plugin_bridge.PluginInfo>> _reloadPluginsImpl() async {
    final vaultId = await _vaultIdForQueries();
    if (vaultId == null) return const <plugin_bridge.PluginInfo>[];
    final core = await LocusCore.ensureInitialized();
    return core.reloadPlugins(vaultId);
  }

  Future<plugin_bridge.PluginInfo?> _setPluginEnabledImpl(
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

  Future<String> _pluginGetDataImpl(String pluginId) async {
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

  Future<List<plugin_bridge.PluginInfo>> _pluginUninstallImpl(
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
}
