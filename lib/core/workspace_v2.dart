import 'dart:convert';

import 'workspace_layout.dart' show SplitAxis;

/// View types that can live inside a workspace tab.
enum WorkspaceViewKind {
  home,
  calendar,
  graph,
  note,
  search,
  bookmarks,
  relationQuery,
  canvas,
  base,
  quickNotes,
  rss,
  sketch,
  fileViewer,
  plugin,
}

/// Sections available in the left sidebar.
enum WorkspaceLeftSection { files, search, bookmarks }

/// Panels available in the right sidebar.
enum WorkspaceRightPanel { backlinks, footnotes, outgoing, outline, tags, properties }

/// A single tab inside a workspace pane.
class WorkspaceTabV2 {
  WorkspaceTabV2({
    required this.id,
    required this.kind,
    this.notePath,
    this.viewKey,
  });

  final String id;
  WorkspaceViewKind kind;
  String? notePath;
  String? viewKey;
  bool pinned = false;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'kind': kind.name,
    if (notePath != null) 'notePath': notePath,
    if (viewKey != null) 'viewKey': viewKey,
    if (pinned) 'pinned': true,
  };

  factory WorkspaceTabV2.fromJson(Map<String, dynamic> json) {
    final kind = WorkspaceViewKind.values.firstWhere(
      (value) => value.name == json['kind'],
      orElse: () => WorkspaceViewKind.graph,
    );
    return WorkspaceTabV2(
      id: json['id'] as String? ?? 'tab',
      kind: kind,
      notePath: json['notePath'] as String?,
      viewKey: json['viewKey'] as String?,
    )..pinned = json['pinned'] == true;
  }
}

/// Base node of the v2 workspace pane tree.
sealed class WorkspacePaneNodeV2 {
  WorkspacePaneNodeV2({required this.id});
  final String id;

  Map<String, dynamic> toJson();

  static WorkspacePaneNodeV2? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    switch (raw['kind']) {
      case 'leaf':
        return WorkspacePaneLeafV2.fromJson(raw);
      case 'split':
        try {
          return WorkspacePaneSplitV2.fromJson(raw);
        } catch (_) {
          return null;
        }
    }
    return null;
  }
}

/// Leaf pane holding an ordered list of tabs.
class WorkspacePaneLeafV2 extends WorkspacePaneNodeV2 {
  WorkspacePaneLeafV2({
    required super.id,
    List<WorkspaceTabV2>? tabs,
    this.activeTabId,
    this.stacked = false,
  }) : tabs = tabs ?? <WorkspaceTabV2>[];

  final List<WorkspaceTabV2> tabs;
  String? activeTabId;
  bool stacked;

  WorkspaceTabV2? get activeTab {
    if (tabs.isEmpty) return null;
    for (final tab in tabs) {
      if (tab.id == activeTabId) return tab;
    }
    return tabs.first;
  }

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'kind': 'leaf',
    'id': id,
    'tabs': tabs.map((tab) => tab.toJson()).toList(growable: false),
    if (activeTabId != null) 'activeTabId': activeTabId,
    if (stacked) 'stacked': true,
  };

  factory WorkspacePaneLeafV2.fromJson(Map<String, dynamic> json) {
    final tabs = (json['tabs'] as List<dynamic>? ?? const <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .map(WorkspaceTabV2.fromJson)
        .toList();
    final active = json['activeTabId'] as String?;
    return WorkspacePaneLeafV2(
      id: json['id'] as String? ?? 'pane',
      tabs: tabs,
      activeTabId: tabs.any((tab) => tab.id == active) ? active : null,
      stacked: json['stacked'] == true,
    );
  }
}

/// Binary split containing two workspace panes.
class WorkspacePaneSplitV2 extends WorkspacePaneNodeV2 {
  WorkspacePaneSplitV2({
    required super.id,
    required this.axis,
    required this.first,
    required this.second,
    this.ratio = 0.5,
  });

  final SplitAxis axis;
  WorkspacePaneNodeV2 first;
  WorkspacePaneNodeV2 second;
  double ratio;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'kind': 'split',
    'id': id,
    'axis': axis.name,
    'ratio': ratio,
    'first': first.toJson(),
    'second': second.toJson(),
  };

  factory WorkspacePaneSplitV2.fromJson(Map<String, dynamic> json) {
    final first = WorkspacePaneNodeV2.fromJson(json['first']);
    final second = WorkspacePaneNodeV2.fromJson(json['second']);
    if (first == null || second == null) {
      throw const FormatException('Invalid v2 workspace split');
    }
    return WorkspacePaneSplitV2(
      id: json['id'] as String? ?? 'split',
      axis: json['axis'] == 'vertical'
          ? SplitAxis.vertical
          : SplitAxis.horizontal,
      ratio: ((json['ratio'] as num?)?.toDouble() ?? 0.5).clamp(0.15, 0.85),
      first: first,
      second: second,
    );
  }
}

/// Full persisted v2 workspace layout: pane tree plus sidebar and ribbon state.
class WorkspaceV2State {
  WorkspaceV2State({
    required this.root,
    this.activePaneId,
    this.leftSidebarVisible = false,
    this.leftSidebarWidth = 260,
    this.leftSidebarSection = WorkspaceLeftSection.files,
    this.rightSidebarVisible = false,
    this.rightSidebarWidth = 280,
    this.rightSidebarPanel = WorkspaceRightPanel.backlinks,
    this.ribbonVisible = true,
    this.pinnedSidebarNotePath,
  });

  WorkspacePaneNodeV2 root;
  String? activePaneId;
  bool leftSidebarVisible;
  double leftSidebarWidth;
  WorkspaceLeftSection leftSidebarSection;
  bool rightSidebarVisible;
  double rightSidebarWidth;
  WorkspaceRightPanel rightSidebarPanel;
  bool ribbonVisible;
  String? pinnedSidebarNotePath;

  static int _counter = 0;

  static String nextId(String prefix) {
    _counter += 1;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_counter';
  }

  factory WorkspaceV2State.initial({bool includeGraph = true}) {
    final leaf = WorkspacePaneLeafV2(
      id: nextId('pane'),
      tabs: includeGraph
          ? <WorkspaceTabV2>[
              WorkspaceTabV2(id: nextId('tab'), kind: WorkspaceViewKind.graph),
            ]
          : <WorkspaceTabV2>[],
      activeTabId: null,
    );
    if (leaf.tabs.isNotEmpty) leaf.activeTabId = leaf.tabs.first.id;
    return WorkspaceV2State(root: leaf, activePaneId: leaf.id);
  }

  Iterable<WorkspacePaneLeafV2> get leaves => _leaves(root);

  static Iterable<WorkspacePaneLeafV2> _leaves(WorkspacePaneNodeV2 node) sync* {
    switch (node) {
      case WorkspacePaneLeafV2():
        yield node;
      case WorkspacePaneSplitV2():
        yield* _leaves(node.first);
        yield* _leaves(node.second);
    }
  }

  WorkspacePaneLeafV2? paneById(String id) {
    for (final leaf in leaves) {
      if (leaf.id == id) return leaf;
    }
    return null;
  }

  WorkspacePaneLeafV2 get activeLeaf {
    final active = activePaneId == null ? null : paneById(activePaneId!);
    if (active != null) return active;
    final first = leaves.first;
    activePaneId = first.id;
    return first;
  }

  WorkspacePaneLeafV2 focusPane(String paneId) {
    final leaf = paneById(paneId) ?? activeLeaf;
    activePaneId = leaf.id;
    return leaf;
  }

  Iterable<WorkspaceTabV2> get allTabs sync* {
    for (final leaf in leaves) {
      yield* leaf.tabs;
    }
  }

  /// Opens or focuses a note tab. When [paneId] is omitted, the active pane is
  /// used. Navigating within a non-pinned note tab replaces its path.
  WorkspaceTabV2 openNote(
    String? notePath, {
    String? paneId,
    String? replaceActiveNoteInPane,
  }) {
    final leaf = (paneId == null ? null : paneById(paneId)) ?? activeLeaf;
    activePaneId = leaf.id;
    final normalized = notePath ?? '';
    final replaceId = replaceActiveNoteInPane;
    if (replaceId != null) {
      for (final tab in leaf.tabs) {
        if (tab.id == replaceId && tab.kind == WorkspaceViewKind.note) {
          tab.notePath = normalized;
          leaf.activeTabId = tab.id;
          return tab;
        }
      }
    }
    for (final tab in leaf.tabs) {
      if (tab.kind == WorkspaceViewKind.note &&
          (tab.notePath ?? '') == normalized) {
        leaf.activeTabId = tab.id;
        return tab;
      }
    }
    final tab = WorkspaceTabV2(
      id: nextId('tab'),
      kind: WorkspaceViewKind.note,
      notePath: normalized,
    );
    leaf.tabs.add(tab);
    leaf.activeTabId = tab.id;
    return tab;
  }

  WorkspaceTabV2 openView(WorkspaceViewKind kind, {String? paneId}) {
    final leaf = (paneId == null ? null : paneById(paneId)) ?? activeLeaf;
    activePaneId = leaf.id;
    if (kind != WorkspaceViewKind.note) {
      for (final tab in leaf.tabs) {
        if (tab.kind == kind) {
          leaf.activeTabId = tab.id;
          return tab;
        }
      }
    }
    final tab = WorkspaceTabV2(id: nextId('tab'), kind: kind);
    leaf.tabs.add(tab);
    leaf.activeTabId = tab.id;
    return tab;
  }

  void activateTab(String paneId, String tabId) {
    final leaf = paneById(paneId);
    if (leaf == null) return;
    if (!leaf.tabs.any((tab) => tab.id == tabId)) return;
    leaf.activeTabId = tabId;
    activePaneId = paneId;
  }

  void toggleStacked(String paneId) {
    final leaf = paneById(paneId);
    if (leaf == null) return;
    leaf.stacked = !leaf.stacked;
  }

  void splitPaneWithTab(
    String paneId,
    SplitAxis axis,
    WorkspaceTabV2 tab, {
    bool before = false,
  }) {
    final target = paneById(paneId) ?? activeLeaf;
    final newLeaf = WorkspacePaneLeafV2(
      id: nextId('pane'),
      tabs: <WorkspaceTabV2>[
        WorkspaceTabV2(
          id: nextId('tab'),
          kind: tab.kind,
          notePath: tab.notePath,
          viewKey: tab.viewKey,
        ),
      ],
    );
    newLeaf.activeTabId = newLeaf.tabs.first.id;
    final existingLeaf = WorkspacePaneLeafV2(
      id: target.id,
      tabs: target.tabs,
      activeTabId: target.activeTabId,
      stacked: target.stacked,
    );
    final newSplit = WorkspacePaneSplitV2(
      id: nextId('split'),
      axis: axis,
      first: before ? newLeaf : existingLeaf,
      second: before ? existingLeaf : newLeaf,
    );
    root = _replaceLeaf(root, paneId, newSplit);
    activePaneId = newLeaf.id;
  }

  void closeTab(String paneId, String tabId, {bool force = false}) {
    final leaf = paneById(paneId);
    if (leaf == null) return;
    final index = leaf.tabs.indexWhere((tab) => tab.id == tabId);
    if (index == -1) return;
    if (!force && leaf.tabs[index].pinned) return;
    leaf.tabs.removeAt(index);
    if (leaf.activeTabId == tabId) {
      if (leaf.tabs.isEmpty) {
        leaf.activeTabId = null;
      } else {
        leaf.activeTabId = leaf.tabs[index.clamp(0, leaf.tabs.length - 1)].id;
      }
    }
    if (leaf.tabs.isEmpty && leaves.length > 1) {
      root =
          _removeLeaf(root, paneId) ?? WorkspacePaneLeafV2(id: nextId('pane'));
      if (activePaneId == paneId) {
        activePaneId = leaves.first.id;
      }
    }
  }

  String splitPane(
    String paneId,
    SplitAxis axis, {
    String? notePath,
    bool before = false,
  }) {
    final target = paneById(paneId) ?? activeLeaf;
    final newLeaf = WorkspacePaneLeafV2(id: nextId('pane'));
    if (notePath != null) {
      final tab = WorkspaceTabV2(
        id: nextId('tab'),
        kind: WorkspaceViewKind.note,
        notePath: notePath,
      );
      newLeaf.tabs.add(tab);
      newLeaf.activeTabId = tab.id;
    }
    final existingLeaf = WorkspacePaneLeafV2(
      id: target.id,
      tabs: target.tabs,
      activeTabId: target.activeTabId,
      stacked: target.stacked,
    );
    final newSplit = WorkspacePaneSplitV2(
      id: nextId('split'),
      axis: axis,
      first: before ? newLeaf : existingLeaf,
      second: before ? existingLeaf : newLeaf,
    );
    root = _replaceLeaf(root, paneId, newSplit);
    activePaneId = newLeaf.id;
    return newLeaf.id;
  }

  void moveTab(
    String fromPaneId,
    String tabId,
    String toPaneId, {
    int? insertIndex,
  }) {
    if (fromPaneId == toPaneId) return;
    final from = paneById(fromPaneId);
    final to = paneById(toPaneId);
    if (from == null || to == null) return;
    final index = from.tabs.indexWhere((tab) => tab.id == tabId);
    if (index == -1) return;
    final tab = from.tabs.removeAt(index);
    if (from.activeTabId == tabId) {
      from.activeTabId = from.tabs.isEmpty
          ? null
          : from.tabs[index.clamp(0, from.tabs.length - 1)].id;
    }
    if (insertIndex != null) {
      to.tabs.insert(insertIndex.clamp(0, to.tabs.length), tab);
    } else {
      to.tabs.add(tab);
    }
    to.activeTabId = tab.id;
    activePaneId = to.id;
    if (from.tabs.isEmpty && leaves.length > 1) {
      root = _removeLeaf(root, fromPaneId) ?? to;
    }
  }

  /// Splits [targetPaneId] along [axis] and moves [tabId] from [fromPaneId]
  /// into the newly created pane. No-ops if dragging the only tab of a pane
  /// onto the same pane.
  void splitPaneByMovingTab(
    String fromPaneId,
    String tabId,
    String targetPaneId,
    SplitAxis axis,
  ) {
    final from = paneById(fromPaneId);
    final target = paneById(targetPaneId);
    if (from == null || target == null) return;
    if (from.id == target.id && from.tabs.length <= 1) return;
    final index = from.tabs.indexWhere((tab) => tab.id == tabId);
    if (index == -1) return;
    final tab = from.tabs.removeAt(index);
    if (from.activeTabId == tabId) {
      from.activeTabId = from.tabs.isEmpty
          ? null
          : from.tabs[index.clamp(0, from.tabs.length - 1)].id;
    }
    final newLeaf = WorkspacePaneLeafV2(
      id: nextId('pane'),
      tabs: <WorkspaceTabV2>[tab],
      activeTabId: tab.id,
    );
    final newSplit = WorkspacePaneSplitV2(
      id: nextId('split'),
      axis: axis,
      first: WorkspacePaneLeafV2(
        id: target.id,
        tabs: List<WorkspaceTabV2>.from(target.tabs),
        activeTabId: target.activeTabId,
        stacked: target.stacked,
      ),
      second: newLeaf,
    );
    root = _replaceLeaf(root, targetPaneId, newSplit);
    activePaneId = newLeaf.id;
    if (from.id != target.id && from.tabs.isEmpty && leaves.length > 1) {
      root = _removeLeaf(root, fromPaneId) ?? newLeaf;
    }
  }

  void reorderTab(String paneId, int oldIndex, int newIndex) {
    final leaf = paneById(paneId);
    if (leaf == null) return;
    if (oldIndex < 0 || oldIndex >= leaf.tabs.length) return;
    final tab = leaf.tabs.removeAt(oldIndex);
    final clamped = newIndex.clamp(0, leaf.tabs.length);
    leaf.tabs.insert(clamped, tab);
  }

  void togglePin(String paneId, String tabId) {
    final leaf = paneById(paneId);
    if (leaf == null) return;
    for (final tab in leaf.tabs) {
      if (tab.id == tabId) tab.pinned = !tab.pinned;
    }
  }

  static WorkspacePaneNodeV2 _replaceLeaf(
    WorkspacePaneNodeV2 node,
    String paneId,
    WorkspacePaneNodeV2 replacement,
  ) {
    switch (node) {
      case WorkspacePaneLeafV2():
        return node.id == paneId ? replacement : node;
      case WorkspacePaneSplitV2():
        return WorkspacePaneSplitV2(
          id: node.id,
          axis: node.axis,
          ratio: node.ratio,
          first: _replaceLeaf(node.first, paneId, replacement),
          second: _replaceLeaf(node.second, paneId, replacement),
        );
    }
  }

  static WorkspacePaneNodeV2? _removeLeaf(
    WorkspacePaneNodeV2 node,
    String paneId,
  ) {
    switch (node) {
      case WorkspacePaneLeafV2():
        return node.id == paneId ? null : node;
      case WorkspacePaneSplitV2():
        final first = _removeLeaf(node.first, paneId);
        final second = _removeLeaf(node.second, paneId);
        if (first == null) return second;
        if (second == null) return first;
        return WorkspacePaneSplitV2(
          id: node.id,
          axis: node.axis,
          ratio: node.ratio,
          first: first,
          second: second,
        );
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'version': 2,
    'root': root.toJson(),
    if (activePaneId != null) 'activePaneId': activePaneId,
    'leftSidebar': <String, dynamic>{
      'visible': leftSidebarVisible,
      'width': leftSidebarWidth,
      'section': leftSidebarSection.name,
    },
    'rightSidebar': <String, dynamic>{
      'visible': rightSidebarVisible,
      'width': rightSidebarWidth,
      'panel': rightSidebarPanel.name,
    },
    'ribbonVisible': ribbonVisible,
    if (pinnedSidebarNotePath != null)
      'pinnedSidebarNotePath': pinnedSidebarNotePath,
  };

  factory WorkspaceV2State.fromJson(Map<String, dynamic> json) {
    final root = WorkspacePaneNodeV2.fromJson(json['root']);
    final base = root == null
        ? WorkspaceV2State.initial()
        : WorkspaceV2State(
            root: root,
            activePaneId: json['activePaneId'] as String?,
          );
    if (root == null) return base;
    final left = json['leftSidebar'];
    if (left is Map<String, dynamic>) {
      base.leftSidebarVisible = left['visible'] != false;
      final width = (left['width'] as num?)?.toDouble();
      if (width != null) base.leftSidebarWidth = width.clamp(200, 420);
      final section = left['section'];
      base.leftSidebarSection = WorkspaceLeftSection.values.firstWhere(
        (value) => value.name == section,
        orElse: () => WorkspaceLeftSection.files,
      );
    }
    final right = json['rightSidebar'];
    if (right is Map<String, dynamic>) {
      base.rightSidebarVisible = right['visible'] == true;
      final width = (right['width'] as num?)?.toDouble();
      if (width != null) base.rightSidebarWidth = width.clamp(220, 440);
      final panel = right['panel'];
      base.rightSidebarPanel = WorkspaceRightPanel.values.firstWhere(
        (value) => value.name == panel,
        orElse: () => WorkspaceRightPanel.backlinks,
      );
    }
    base.ribbonVisible = json['ribbonVisible'] != false;
    base.pinnedSidebarNotePath = json['pinnedSidebarNotePath'] as String?;
    if (base.paneById(base.activePaneId ?? '') == null) {
      base.activePaneId = base.leaves.first.id;
    }
    return base;
  }

  static WorkspaceV2State decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded['version'] == 2) {
        return WorkspaceV2State.fromJson(decoded);
      }
    } catch (_) {
      // Corrupt or legacy payloads fall back to a fresh workspace.
    }
    return WorkspaceV2State.initial();
  }

  String encode() => const JsonEncoder.withIndent('  ').convert(toJson());
}
