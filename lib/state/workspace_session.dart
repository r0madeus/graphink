import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/vault_state_store.dart';
import '../core/workspace_layout.dart'
    show SplitAxis, WorkspaceLayout, PaneLeaf, PaneSplit, PaneNode;
import '../core/workspace_v2.dart';

/// Owns the v2 workspace layout and persists it per vault in
/// `.locus/workspace.json`.
class WorkspaceSession extends ChangeNotifier {
  WorkspaceSession({this.stateStore = const VaultStateStore()});

  final VaultStateStore stateStore;
  WorkspaceV2State _state = WorkspaceV2State.initial();
  String _rootPath = '';
  bool _isSample = true;
  bool _loaded = false;
  bool _hadSavedState = false;
  Future<void> _pendingWrites = Future<void>.value();
  Timer? _persistDebounce;
  bool _dirtyForPersist = false;

  WorkspaceV2State get state => _state;
  bool get isLoaded => _loaded;
  bool get hadSavedState => _hadSavedState;
  String get rootPath => _rootPath;

  Future<void> load({required String rootPath, required bool isSample}) async {
    _persistDebounce?.cancel();
    _persistDebounce = null;
    _dirtyForPersist = false;
    _rootPath = rootPath;
    _isSample = isSample;
    if (isSample || rootPath.isEmpty) {
      _state = WorkspaceV2State.initial();
      _hadSavedState = false;
      _loaded = true;
      notifyListeners();
      return;
    }
    _hadSavedState = false;
    try {
      final file = stateStore.fileFor(rootPath, 'workspace.json');
      final raw = file.existsSync() ? file.readAsStringSync() : null;
      if (raw != null && raw.trim().isNotEmpty) {
        _hadSavedState = true;
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic> && decoded['version'] == 2) {
          _state = WorkspaceV2State.fromJson(decoded);
        } else if (decoded is Map<String, dynamic>) {
          _state = _migrateLegacy(raw);
          _changed();
        } else {
          _state = WorkspaceV2State.initial();
        }
      } else {
        _state = WorkspaceV2State.initial();
      }
    } catch (_) {
      _state = WorkspaceV2State.initial();
    }
    _loaded = true;
    notifyListeners();
  }

  WorkspaceV2State _migrateLegacy(String raw) {
    try {
      final legacy = WorkspaceLayout.decode(raw);
      WorkspacePaneNodeV2 convert(PaneNode node) {
        switch (node) {
          case PaneLeaf():
            final tabs = <WorkspaceTabV2>[];
            for (final path in node.tabs) {
              tabs.add(
                WorkspaceTabV2(
                  id: WorkspaceV2State.nextId('tab'),
                  kind: WorkspaceViewKind.note,
                  notePath: path,
                ),
              );
            }
            if (tabs.isEmpty) {
              tabs.add(
                WorkspaceTabV2(
                  id: WorkspaceV2State.nextId('tab'),
                  kind: WorkspaceViewKind.graph,
                ),
              );
            }
            final active = node.activePath == null
                ? tabs.first.id
                : tabs
                      .firstWhere(
                        (tab) => tab.notePath == node.activePath,
                        orElse: () => tabs.first,
                      )
                      .id;
            return WorkspacePaneLeafV2(
              id: node.id,
              tabs: tabs,
              activeTabId: active,
            );
          case PaneSplit():
            return WorkspacePaneSplitV2(
              id: node.id,
              axis: node.axis,
              ratio: node.ratio,
              first: convert(node.first),
              second: convert(node.second),
            );
        }
      }

      final root = convert(legacy.root);
      final migrated = WorkspaceV2State(root: root);
      migrated.activePaneId = migrated.leaves.first.id;
      return migrated;
    } catch (_) {
      return WorkspaceV2State.initial();
    }
  }

  Future<void> reload() => load(rootPath: _rootPath, isSample: _isSample);

  Future<void> _persist() async {
    if (_isSample || _rootPath.isEmpty) return;
    _dirtyForPersist = false;
    await stateStore.saveString(_rootPath, 'workspace.json', _state.encode());
  }

  /// Waits for queued workspace sidecar writes to finish, flushing any
  /// debounced resize/layout edits immediately.
  Future<void> flush() {
    if (_persistDebounce != null) {
      _persistDebounce!.cancel();
      _persistDebounce = null;
      if (_dirtyForPersist) {
        _pendingWrites = _pendingWrites.then((_) => _persist());
      }
    }
    return _pendingWrites;
  }

  void _changed({bool persist = true, bool debouncePersist = false}) {
    notifyListeners();
    if (!persist) return;
    if (debouncePersist) {
      _dirtyForPersist = true;
      _persistDebounce?.cancel();
      _persistDebounce = Timer(const Duration(milliseconds: 250), () {
        _persistDebounce = null;
        if (_dirtyForPersist) {
          _pendingWrites = _pendingWrites.then((_) => _persist());
        }
      });
    } else {
      _persistDebounce?.cancel();
      _persistDebounce = null;
      _dirtyForPersist = false;
      _pendingWrites = _pendingWrites.then((_) => _persist());
    }
  }

  @override
  void dispose() {
    if (_persistDebounce != null) {
      _persistDebounce!.cancel();
      _persistDebounce = null;
      if (_dirtyForPersist) {
        unawaited(_persist());
      }
    }
    super.dispose();
  }

  WorkspaceTabV2 openNote(
    String? notePath, {
    String? paneId,
    bool inNewTab = false,
  }) {
    final targetLeaf = paneId == null
        ? _state.activeLeaf
        : _state.leaves.where((l) => l.id == paneId).firstOrNull ??
              _state.activeLeaf;
    final active = targetLeaf.activeTab;
    final replaceId =
        !inNewTab &&
            active != null &&
            active.kind == WorkspaceViewKind.note &&
            !active.pinned
        ? active.id
        : null;
    final tab = _state.openNote(
      notePath,
      paneId: targetLeaf.id,
      replaceActiveNoteInPane: replaceId,
    );
    _changed();
    return tab;
  }

  WorkspaceTabV2 openView(WorkspaceViewKind kind, {String? paneId}) {
    final tab = _state.openView(kind, paneId: paneId);
    _changed();
    return tab;
  }

  void openOrFocusView(WorkspaceViewKind kind) {
    final existing = _state.leaves
        .expand((leaf) => leaf.tabs)
        .where((tab) => tab.kind == kind)
        .toList();
    if (existing.isNotEmpty) {
      for (final leaf in _state.leaves) {
        if (leaf.tabs.any((tab) => tab.id == existing.first.id)) {
          _state.activePaneId = leaf.id;
          leaf.activeTabId = existing.first.id;
          _changed();
          return;
        }
      }
    }
    _state.openView(kind);
    _changed();
  }

  WorkspaceTabV2 openOrFocusPluginView(String viewKey, {String? paneId}) {
    for (final leaf in _state.leaves) {
      for (final tab in leaf.tabs) {
        if (tab.kind == WorkspaceViewKind.plugin && tab.viewKey == viewKey) {
          _state.activePaneId = leaf.id;
          leaf.activeTabId = tab.id;
          _changed();
          return tab;
        }
      }
    }
    final leaf = paneId == null
        ? _state.activeLeaf
        : _state.leaves.where((l) => l.id == paneId).firstOrNull ??
              _state.activeLeaf;
    final tab = WorkspaceTabV2(
      id: WorkspaceV2State.nextId('tab'),
      kind: WorkspaceViewKind.plugin,
      viewKey: viewKey,
    );
    leaf.tabs.add(tab);
    leaf.activeTabId = tab.id;
    _state.activePaneId = leaf.id;
    _changed();
    return tab;
  }

  /// Opens or focuses a modular file viewer tab (e.g. `.pdf`, `.mp3`, `.mp4`)
  /// using [relativePath] and an optional [fragment] such as `page=14`.
  WorkspaceTabV2 openOrFocusFileViewer(
    String relativePath, {
    String? fragment,
    String? paneId,
  }) {
    final cleanPath = relativePath.replaceAll('\\', '/');
    for (final leaf in _state.leaves) {
      for (final tab in leaf.tabs) {
        if (tab.kind == WorkspaceViewKind.fileViewer &&
            tab.notePath == cleanPath) {
          if (fragment != null && fragment.isNotEmpty) {
            tab.viewKey = fragment;
          }
          _state.activePaneId = leaf.id;
          leaf.activeTabId = tab.id;
          _changed();
          return tab;
        }
      }
    }
    final leaf = paneId == null
        ? _state.activeLeaf
        : _state.leaves.where((l) => l.id == paneId).firstOrNull ??
              _state.activeLeaf;
    final tab = WorkspaceTabV2(
      id: WorkspaceV2State.nextId('tab'),
      kind: WorkspaceViewKind.fileViewer,
      notePath: cleanPath,
      viewKey: fragment,
    );
    leaf.tabs.add(tab);
    leaf.activeTabId = tab.id;
    _state.activePaneId = leaf.id;
    _changed();
    return tab;
  }

  /// Turns an existing non-pinned tab (typically Home) into a note tab so
  /// opening a note from Home does not accumulate extra tabs.
  WorkspaceTabV2? replaceTabWithNote(
    String paneId,
    String tabId,
    String notePath,
  ) {
    final leaf = _state.paneById(paneId);
    if (leaf == null) return null;
    final index = leaf.tabs.indexWhere((tab) => tab.id == tabId);
    if (index == -1) return null;
    final tab = leaf.tabs[index];
    if (tab.pinned) return null;
    tab.kind = WorkspaceViewKind.note;
    tab.notePath = notePath;
    tab.viewKey = null;
    leaf.activeTabId = tab.id;
    _state.activePaneId = leaf.id;
    _changed();
    return tab;
  }

  WorkspaceTabV2 openNoteInNewTab(String path) {
    final leaf = _state.activeLeaf;
    final tab = WorkspaceTabV2(
      id: WorkspaceV2State.nextId('tab'),
      kind: WorkspaceViewKind.note,
      notePath: path,
    );
    leaf.tabs.add(tab);
    leaf.activeTabId = tab.id;
    _changed();
    return tab;
  }

  String openNoteToRight(String path) {
    final paneId = _state.splitPane(
      _state.activeLeaf.id,
      SplitAxis.horizontal,
      notePath: path,
    );
    _changed();
    return paneId;
  }

  void toggleStacked(String paneId) {
    _state.toggleStacked(paneId);
    _changed();
  }

  void setPinnedSidebarNote(String? path) {
    _state.pinnedSidebarNotePath = path;
    _state.rightSidebarVisible = path != null;
    _changed();
  }

  void closePinnedSidebarNote() {
    _state.pinnedSidebarNotePath = null;
    _changed();
  }

  void activateTab(String paneId, String tabId) {
    _state.activateTab(paneId, tabId);
    _changed();
  }

  void focusPane(String paneId) {
    _state.focusPane(paneId);
    _changed();
  }

  void closeTab(String paneId, String tabId, {bool force = false}) {
    _state.closeTab(paneId, tabId, force: force);
    _changed();
  }

  void closeOtherTabs(String paneId, String keepTabId) {
    final leaf = _state.paneById(paneId);
    if (leaf == null) return;
    for (final tab in leaf.tabs.toList()) {
      if (tab.id != keepTabId && !tab.pinned) {
        _state.closeTab(paneId, tab.id);
      }
    }
    _changed();
  }

  void closeAllTabs(String paneId) {
    final leaf = _state.paneById(paneId);
    if (leaf == null) return;
    for (final tab in leaf.tabs.toList()) {
      if (!tab.pinned) {
        _state.closeTab(paneId, tab.id);
      }
    }
    _changed();
  }

  void closeTabsToRight(String paneId, String tabId) {
    final leaf = _state.paneById(paneId);
    if (leaf == null) return;
    final idx = leaf.tabs.indexWhere((t) => t.id == tabId);
    if (idx == -1) return;
    for (final tab in leaf.tabs.sublist(idx + 1).toList()) {
      if (!tab.pinned) {
        _state.closeTab(paneId, tab.id);
      }
    }
    _changed();
  }

  WorkspaceTabV2? duplicateTab(String paneId, String tabId) {
    final leaf = _state.paneById(paneId);
    if (leaf == null) return null;
    final idx = leaf.tabs.indexWhere((t) => t.id == tabId);
    if (idx == -1) return null;
    final src = leaf.tabs[idx];
    final copy = WorkspaceTabV2(
      id: WorkspaceV2State.nextId('tab'),
      kind: src.kind,
      notePath: src.notePath,
      viewKey: src.viewKey,
    );
    leaf.tabs.insert(idx + 1, copy);
    leaf.activeTabId = copy.id;
    _state.activePaneId = leaf.id;
    _changed();
    return copy;
  }

  String splitPane(
    String paneId,
    SplitAxis axis, {
    String? notePath,
    bool before = false,
  }) {
    final newPane = _state.splitPane(
      paneId,
      axis,
      notePath: notePath,
      before: before,
    );
    _changed();
    return newPane;
  }

  void splitPaneWithTab(
    String paneId,
    SplitAxis axis,
    WorkspaceTabV2 tab, {
    bool before = false,
  }) {
    _state.splitPaneWithTab(paneId, axis, tab, before: before);
    _changed();
  }

  void moveTab(
    String fromPaneId,
    String tabId,
    String toPaneId, {
    int? insertIndex,
  }) {
    _state.moveTab(fromPaneId, tabId, toPaneId, insertIndex: insertIndex);
    _changed();
  }

  void splitPaneByMovingTab(
    String fromPaneId,
    String tabId,
    String targetPaneId,
    SplitAxis axis, {
    bool before = false,
  }) {
    if (before) {
      final from = _state.paneById(fromPaneId);
      final tab = from?.tabs.where((t) => t.id == tabId).firstOrNull;
      if (from != null && tab != null) {
        _state.splitPaneWithTab(targetPaneId, axis, tab, before: true);
        _state.closeTab(fromPaneId, tabId, force: true);
        _changed();
        return;
      }
    }
    _state.splitPaneByMovingTab(fromPaneId, tabId, targetPaneId, axis);
    _changed();
  }

  void reorderTab(String paneId, int oldIndex, int newIndex) {
    _state.reorderTab(paneId, oldIndex, newIndex);
    _changed();
  }

  void togglePin(String paneId, String tabId) {
    _state.togglePin(paneId, tabId);
    _changed();
  }

  void setPaneRatio(WorkspacePaneSplitV2 split, double ratio) {
    split.ratio = ratio.clamp(0.15, 0.85);
    _changed(debouncePersist: true);
  }

  void toggleLeftSidebar({bool? visible}) {
    _state.leftSidebarVisible = visible ?? !_state.leftSidebarVisible;
    _changed();
  }

  void toggleRightSidebar({bool? visible}) {
    _state.rightSidebarVisible = visible ?? !_state.rightSidebarVisible;
    _changed();
  }

  void setLeftSection(WorkspaceLeftSection section) {
    _state.leftSidebarSection = section;
    _state.leftSidebarVisible = true;
    _changed();
  }

  void setRightPanel(WorkspaceRightPanel panel) {
    _state.rightSidebarPanel = panel;
    _state.rightSidebarVisible = true;
    _changed();
  }

  void setLeftWidth(double width) {
    _state.leftSidebarWidth = width.clamp(200, 420);
    _changed(debouncePersist: true);
  }

  void setRightWidth(double width) {
    _state.rightSidebarWidth = width.clamp(220, 440);
    _changed(debouncePersist: true);
  }

  void toggleRibbon() {
    _state.ribbonVisible = !_state.ribbonVisible;
    _changed();
  }

  Future<Map<String, dynamic>> loadNamedLayouts() async {
    if (_isSample || _rootPath.isEmpty) return <String, dynamic>{};
    try {
      final file = stateStore.fileFor(_rootPath, 'workspaces.json');
      if (!file.existsSync()) return <String, dynamic>{};
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Corrupt layouts fall back to an empty list.
    }
    return <String, dynamic>{};
  }

  Future<void> _writeNamedLayouts(Map<String, dynamic> data) async {
    if (_isSample || _rootPath.isEmpty) return;
    try {
      final file = stateStore.fileFor(_rootPath, 'workspaces.json');
      file.parent.createSync(recursive: true);
      final tmp = File(
        '${file.path}.tmp-${DateTime.now().microsecondsSinceEpoch}',
      );
      const encoder = JsonEncoder.withIndent('  ');
      tmp.writeAsStringSync('${encoder.convert(data)}\n');
      try {
        tmp.renameSync(file.path);
      } on FileSystemException {
        if (file.existsSync()) file.deleteSync();
        tmp.renameSync(file.path);
      }
    } catch (_) {
      // Ignore write failures in read-only vaults.
    }
  }

  Future<void> saveNamedLayout(String name) async {
    final clean = name.trim();
    if (clean.isEmpty || _isSample || _rootPath.isEmpty) return;
    final all = await loadNamedLayouts();
    all[clean] = _state.toJson();
    await _writeNamedLayouts(all);
  }

  Future<void> deleteNamedLayout(String name) async {
    if (_isSample || _rootPath.isEmpty) return;
    final all = await loadNamedLayouts();
    all.remove(name);
    await _writeNamedLayouts(all);
  }

  void restoreNamedLayout(Map<String, dynamic> layout) {
    _state = WorkspaceV2State.fromJson(layout);
    _changed();
  }

  void closeActiveNoteTabs() {
    final leaves = _state.leaves.toList();
    for (final leaf in leaves) {
      for (final tab
          in leaf.tabs
              .where((tab) => tab.kind == WorkspaceViewKind.note && !tab.pinned)
              .toList()) {
        _state.closeTab(leaf.id, tab.id);
      }
    }
    _changed();
  }

  void closeTabById(String tabId, {bool force = false}) {
    for (final leaf in _state.leaves.toList()) {
      if (leaf.tabs.any((tab) => tab.id == tabId)) {
        closeTab(leaf.id, tabId, force: force);
        return;
      }
    }
  }
}
