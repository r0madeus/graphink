import 'package:flutter/services.dart';

/// Per-tab editor and reader UI state preserved across tab switches and pane
/// focus changes.
class NoteTabViewState {
  NoteTabViewState({
    this.scrollOffset = 0.0,
    this.selection,
    this.liveMode,
    this.showRawFrontmatter = false,
  });

  double scrollOffset;
  TextSelection? selection;
  bool? liveMode;
  bool showRawFrontmatter;
}

/// In-memory store keyed by workspace tab ID (or note path fallback) so
/// switching between tabs preserves scroll position, cursor selection, and
/// Live/Source mode per tab.
class NoteTabStateStore {
  final Map<String, NoteTabViewState> _states = <String, NoteTabViewState>{};

  NoteTabViewState? get(String key) => _states[key];

  NoteTabViewState ensure(String key) =>
      _states.putIfAbsent(key, NoteTabViewState.new);

  void remove(String key) => _states.remove(key);

  void retainKeys(Set<String> activeKeys) {
    _states.removeWhere((key, _) => !activeKeys.contains(key));
  }

  void clear() => _states.clear();
}
