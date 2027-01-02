part of 'workspace_controller.dart';

extension WorkspaceControllerSettings on WorkspaceController {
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

  String _normalizeSpellWord(String raw) =>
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
}
