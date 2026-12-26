import 'package:flutter/foundation.dart';

import '../core/vault_state_store.dart';
import '../core/workspace_layout.dart' show SplitAxis;
import '../core/workspace_v2.dart';

/// Owns the v2 workspace layout and persists it per vault in
/// `.graphink/workspace-v2.json`.
class WorkspaceSession extends ChangeNotifier {
  WorkspaceSession({this.stateStore = const VaultStateStore()});

  final VaultStateStore stateStore;
  WorkspaceV2State _state = WorkspaceV2State.initial();
  String _rootPath = '';
  bool _isSample = true;
  bool _loaded = false;
  Future<void> _pendingWrites = Future<void>.value();

  WorkspaceV2State get state => _state;
  bool get isLoaded => _loaded;
  String get rootPath => _rootPath;

  Future<void> load({required String rootPath, required bool isSample}) async {
    _rootPath = rootPath;
    _isSample = isSample;
    if (isSample || rootPath.isEmpty) {
      _state = WorkspaceV2State.initial();
      _loaded = true;
      notifyListeners();
      return;
    }
    try {
      final file = stateStore.fileFor(rootPath, 'workspace-v2.json');
      final raw = file.existsSync() ? file.readAsStringSync() : null;
      _state = raw == null || raw.trim().isEmpty
          ? WorkspaceV2State.initial()
          : WorkspaceV2State.decode(raw);
    } catch (_) {
      _state = WorkspaceV2State.initial();
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> reload() => load(rootPath: _rootPath, isSample: _isSample);

  Future<void> _persist() async {
    if (_isSample || _rootPath.isEmpty) return;
    await stateStore.saveString(
      _rootPath,
      'workspace-v2.json',
      _state.encode(),
    );
  }

  /// Waits for queued workspace sidecar writes to finish.
  Future<void> flush() => _pendingWrites;

  void _changed({bool persist = true}) {
    notifyListeners();
    if (persist) {
      _pendingWrites = _pendingWrites.then((_) => _persist());
    }
  }

  WorkspaceTabV2 openNote(String? notePath, {String? paneId}) {
    final active = _state.activeLeaf.activeTab;
    final replaceId =
        active != null &&
            active.kind == WorkspaceViewKind.note &&
            !active.pinned &&
            paneId == null
        ? active.id
        : null;
    final tab = _state.openNote(
      notePath,
      paneId: paneId,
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

  void activateTab(String paneId, String tabId) {
    _state.activateTab(paneId, tabId);
    _changed();
  }

  void focusPane(String paneId) {
    _state.focusPane(paneId);
    _changed();
  }

  void closeTab(String paneId, String tabId) {
    _state.closeTab(paneId, tabId);
    _changed();
  }

  String splitPane(String paneId, SplitAxis axis, {String? notePath}) {
    final newPane = _state.splitPane(paneId, axis, notePath: notePath);
    _changed();
    return newPane;
  }

  void moveTab(String fromPaneId, String tabId, String toPaneId) {
    _state.moveTab(fromPaneId, tabId, toPaneId);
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
    _changed();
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
    _changed();
  }

  void setRightWidth(double width) {
    _state.rightSidebarWidth = width.clamp(220, 440);
    _changed();
  }

  void toggleRibbon() {
    _state.ribbonVisible = !_state.ribbonVisible;
    _changed();
  }

  void closeActiveNoteTabs() {
    final leaves = _state.leaves.toList();
    for (final leaf in leaves) {
      for (final tab
          in leaf.tabs
              .where((tab) => tab.kind == WorkspaceViewKind.note)
              .toList()) {
        _state.closeTab(leaf.id, tab.id);
      }
    }
    _changed();
  }

  void closeTabById(String tabId) {
    for (final leaf in _state.leaves.toList()) {
      if (leaf.tabs.any((tab) => tab.id == tabId)) {
        closeTab(leaf.id, tabId);
        return;
      }
    }
  }
}
