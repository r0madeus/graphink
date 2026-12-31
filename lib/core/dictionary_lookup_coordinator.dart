import 'dart:async';

/// Bridges the shell-level dictionary command/shortcut to whichever note
/// editor is currently active.
class DictionaryLookupCoordinator {
  DictionaryLookupCoordinator._();

  static final DictionaryLookupCoordinator instance =
      DictionaryLookupCoordinator._();

  Future<void> Function()? _handler;

  bool get hasActiveHost => _handler != null;

  void register(Future<void> Function() handler) {
    _handler = handler;
  }

  void unregister(Future<void> Function() handler) {
    if (_handler == handler) _handler = null;
  }

  Future<void> lookupSelection() async {
    final handler = _handler;
    if (handler != null) await handler();
  }
}
