import 'dart:convert';

/// Split orientation for a workspace pane tree.
enum SplitAxis { horizontal, vertical }

/// Node in a persisted pane/tab layout tree.
sealed class PaneNode {
  const PaneNode();

  Map<String, dynamic> toJson();

  static PaneNode? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final kind = raw['kind'];
    if (kind == 'leaf') {
      return PaneLeaf.fromJson(raw);
    }
    if (kind == 'split') {
      return PaneSplit.fromJson(raw);
    }
    return null;
  }
}

/// A leaf pane containing an ordered list of note tabs and an active tab.
class PaneLeaf extends PaneNode {
  PaneLeaf({required this.id, List<String>? tabs, this.activePath})
    : tabs = tabs ?? <String>[];

  final String id;
  final List<String> tabs;
  String? activePath;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'kind': 'leaf',
    'id': id,
    'tabs': tabs,
    'active': activePath,
  };

  factory PaneLeaf.fromJson(Map<String, dynamic> json) {
    final tabs = (json['tabs'] as List<dynamic>? ?? const <dynamic>[])
        .whereType<String>()
        .toList();
    final active = json['active'] as String?;
    return PaneLeaf(
      id: json['id'] as String? ?? 'pane',
      tabs: tabs,
      activePath: active != null && tabs.contains(active)
          ? active
          : (tabs.isNotEmpty ? tabs.first : null),
    );
  }
}

/// A binary split containing two child panes and a fractional ratio.
class PaneSplit extends PaneNode {
  const PaneSplit({
    required this.id,
    required this.axis,
    required this.first,
    required this.second,
    this.ratio = 0.5,
  });

  final String id;
  final SplitAxis axis;
  final PaneNode first;
  final PaneNode second;
  final double ratio;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'kind': 'split',
    'id': id,
    'axis': axis.name,
    'ratio': ratio,
    'first': first.toJson(),
    'second': second.toJson(),
  };

  factory PaneSplit.fromJson(Map<String, dynamic> json) {
    final first = PaneNode.fromJson(json['first']);
    final second = PaneNode.fromJson(json['second']);
    if (first == null || second == null) {
      throw const FormatException('Invalid split pane layout');
    }
    final axis = json['axis'] == 'vertical'
        ? SplitAxis.vertical
        : SplitAxis.horizontal;
    final ratio = (json['ratio'] as num?)?.toDouble() ?? 0.5;
    return PaneSplit(
      id: json['id'] as String? ?? 'split',
      axis: axis,
      first: first,
      second: second,
      ratio: ratio.clamp(0.15, 0.85),
    );
  }
}

/// Persisted workspace tab/split layout stored in `.graphink/workspace.json`.
class WorkspaceLayout {
  WorkspaceLayout({required this.root});

  PaneNode root;

  factory WorkspaceLayout.empty() {
    return WorkspaceLayout(root: PaneLeaf(id: 'main'));
  }

  Iterable<PaneLeaf> get leaves => _leaves(root);

  static Iterable<PaneLeaf> _leaves(PaneNode node) sync* {
    switch (node) {
      case PaneLeaf():
        yield node;
      case PaneSplit():
        yield* _leaves(node.first);
        yield* _leaves(node.second);
    }
  }

  PaneLeaf? paneById(String id) {
    for (final leaf in leaves) {
      if (leaf.id == id) return leaf;
    }
    return null;
  }

  PaneLeaf get firstLeaf => leaves.first;

  /// Opens [notePath] in the given [paneId] (or first pane). Reuses an
  /// existing tab when present and activates it. Returns the pane id.
  String openNote(String notePath, {String? paneId}) {
    final leaf = (paneId == null ? null : paneById(paneId)) ?? firstLeaf;
    if (!leaf.tabs.contains(notePath)) {
      leaf.tabs.add(notePath);
    }
    leaf.activePath = notePath;
    return leaf.id;
  }

  /// Closes a tab; empties/collapses pane leaves when they lose their last tab.
  void closeTab(String paneId, String notePath) {
    final leaf = paneById(paneId);
    if (leaf == null) return;
    leaf.tabs.remove(notePath);
    if (leaf.activePath == notePath) {
      leaf.activePath = leaf.tabs.isEmpty ? null : leaf.tabs.last;
    }
    if (leaf.tabs.isEmpty && leaves.length > 1) {
      root = _removeLeaf(root, paneId) ?? PaneLeaf(id: 'main');
    }
  }

  static PaneNode? _removeLeaf(PaneNode node, String paneId) {
    switch (node) {
      case PaneLeaf():
        return node.id == paneId ? null : node;
      case PaneSplit():
        if (node.first case PaneLeaf r when r.id == paneId) {
          return node.second;
        }
        if (node.second case PaneLeaf r when r.id == paneId) {
          return node.first;
        }
        final updatedFirst = _removeLeaf(node.first, paneId);
        final updatedSecond = _removeLeaf(node.second, paneId);
        if (updatedFirst == null) return updatedSecond;
        if (updatedSecond == null) return updatedFirst;
        return PaneSplit(
          id: node.id,
          axis: node.axis,
          first: updatedFirst,
          second: updatedSecond,
          ratio: node.ratio,
        );
    }
  }

  /// Splits [paneId] along [axis] and opens [notePath] (optional) in the new pane.
  String splitPane(String paneId, SplitAxis axis, {String? notePath}) {
    final target = paneById(paneId) ?? firstLeaf;
    final newLeaf = PaneLeaf(
      id: 'pane_${DateTime.now().microsecondsSinceEpoch}',
      tabs: notePath == null ? <String>[] : <String>[notePath],
      activePath: notePath,
    );
    final newSplit = PaneSplit(
      id: 'split_${DateTime.now().microsecondsSinceEpoch}',
      axis: axis,
      first: PaneLeaf(
        id: target.id,
        tabs: List<String>.of(target.tabs),
        activePath: target.activePath,
      ),
      second: newLeaf,
    );
    root = _replaceLeaf(root, paneId, newSplit);
    return newLeaf.id;
  }

  static PaneNode _replaceLeaf(
    PaneNode node,
    String paneId,
    PaneNode replacement,
  ) {
    switch (node) {
      case PaneLeaf():
        return node.id == paneId ? replacement : node;
      case PaneSplit():
        return PaneSplit(
          id: node.id,
          axis: node.axis,
          first: _replaceLeaf(node.first, paneId, replacement),
          second: _replaceLeaf(node.second, paneId, replacement),
          ratio: node.ratio,
        );
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'version': 1,
    'root': root.toJson(),
  };

  String encode() => const JsonEncoder.withIndent('  ').convert(toJson());

  static WorkspaceLayout decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final root = PaneNode.fromJson(decoded['root']);
        if (root != null) return WorkspaceLayout(root: root);
      }
    } catch (_) {
      // Fall through to an empty layout on corrupt state.
    }
    return WorkspaceLayout.empty();
  }
}
