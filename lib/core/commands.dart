import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';

typedef CommandLabelBuilder = String Function(AppLocalizations l10n);

/// A single command contributed by a core module or (later) a plugin.
class AppCommand {
  AppCommand({
    required this.id,
    required this.labelBuilder,
    this.groupBuilder,
    this.callback,
    this.isEnabled,
    this.moduleId,
  });

  final String id;
  final CommandLabelBuilder labelBuilder;
  final CommandLabelBuilder? groupBuilder;
  final Future<void> Function()? callback;
  final bool Function()? isEnabled;
  final String? moduleId;

  String label(AppLocalizations l10n) => labelBuilder(l10n);
  String? group(AppLocalizations l10n) => groupBuilder?.call(l10n);
  bool get enabled => isEnabled?.call() ?? true;
}

typedef Cleanup = FutureOr<void> Function();

/// Registry of executable commands with namespaced ids and cleanup support.
class CommandRegistry extends ChangeNotifier {
  final Map<String, AppCommand> _commands = <String, AppCommand>{};

  Iterable<AppCommand> get commands => _commands.values;

  void register(AppCommand command) {
    if (_commands.containsKey(command.id)) {
      throw StateError('Command already registered: ${command.id}');
    }
    _commands[command.id] = command;
    notifyListeners();
  }

  void registerAll(Iterable<AppCommand> commands) {
    for (final command in commands) {
      _commands[command.id] = command;
    }
    notifyListeners();
  }

  void unregister(String id) {
    if (_commands.remove(id) != null) notifyListeners();
  }

  void unregisterModule(String moduleId) {
    final before = _commands.length;
    _commands.removeWhere((_, command) => command.moduleId == moduleId);
    if (_commands.length != before) notifyListeners();
  }

  AppCommand? byId(String id) => _commands[id];

  Iterable<AppCommand> search(String query, AppLocalizations l10n) {
    final q = query.trim().toLowerCase();
    final all = _commands.values.toList();
    all.sort((a, b) => a.label(l10n).compareTo(b.label(l10n)));
    if (q.isEmpty) return all;
    return all.where((command) {
      final label = command.label(l10n).toLowerCase();
      final group = command.group(l10n)?.toLowerCase() ?? '';
      final id = command.id.toLowerCase();
      return label.contains(q) || group.contains(q) || id.contains(q);
    });
  }

  Future<void> execute(String id) async {
    final command = _commands[id];
    if (command == null || !command.enabled) return;
    await command.callback?.call();
  }
}

/// Parses and formats human-friendly shortcut strings such as `Ctrl+Shift+F`.
abstract final class KeyChord {
  static const Map<String, LogicalKeyboardKey> _namedKeys =
      <String, LogicalKeyboardKey>{
        'space': LogicalKeyboardKey.space,
        'escape': LogicalKeyboardKey.escape,
        'esc': LogicalKeyboardKey.escape,
        'enter': LogicalKeyboardKey.enter,
        'tab': LogicalKeyboardKey.tab,
        'backspace': LogicalKeyboardKey.backspace,
        'delete': LogicalKeyboardKey.delete,
        'f1': LogicalKeyboardKey.f1,
        'f2': LogicalKeyboardKey.f2,
        'f3': LogicalKeyboardKey.f3,
        'f4': LogicalKeyboardKey.f4,
        'f5': LogicalKeyboardKey.f5,
        'f6': LogicalKeyboardKey.f6,
        'f7': LogicalKeyboardKey.f7,
        'f8': LogicalKeyboardKey.f8,
        'f9': LogicalKeyboardKey.f9,
        'f10': LogicalKeyboardKey.f10,
        'f11': LogicalKeyboardKey.f11,
        'f12': LogicalKeyboardKey.f12,
      };

  static LogicalKeyboardKey? keyForToken(String token) {
    final lower = token.trim().toLowerCase();
    if (lower.length == 1) {
      final code = lower.codeUnitAt(0);
      if (code >= 0x61 && code <= 0x7a) {
        return LogicalKeyboardKey(0x00000061 + (code - 0x61));
      }
      if (code >= 0x30 && code <= 0x39) {
        return LogicalKeyboardKey(0x00000030 + (code - 0x30));
      }
    }
    return _namedKeys[lower];
  }

  /// Returns null when [chord] cannot be parsed.
  static SingleActivator? parse(String chord) {
    final parts = chord
        .split('+')
        .map((part) => part.trim().toLowerCase())
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return null;
    var ctrl = false, shift = false, alt = false, meta = false;
    String? keyToken;
    for (final part in parts) {
      switch (part) {
        case 'ctrl' || 'control':
          ctrl = true;
        case 'shift':
          shift = true;
        case 'alt' || 'option':
          alt = true;
        case 'meta' || 'cmd' || 'command' || 'super':
          meta = true;
        default:
          keyToken = part;
      }
    }
    if (keyToken == null) return null;
    final key = keyForToken(keyToken);
    if (key == null) return null;
    return SingleActivator(
      key,
      control: ctrl,
      shift: shift,
      alt: alt,
      meta: meta,
    );
  }

  static String format(SingleActivator activator) {
    final parts = <String>[];
    if (activator.control) parts.add('Ctrl');
    if (activator.meta) parts.add('Meta');
    if (activator.alt) parts.add('Alt');
    if (activator.shift) parts.add('Shift');
    parts.add(_labelFor(activator.trigger));
    return parts.join('+');
  }

  static String _labelFor(LogicalKeyboardKey key) {
    for (final entry in _namedKeys.entries) {
      if (entry.value == key) {
        final name = entry.key;
        if (name == 'escape' || name == 'esc') return 'Esc';
        if (name.length <= 3 && name.startsWith('f')) return name.toUpperCase();
        return name[0].toUpperCase() + name.substring(1);
      }
    }
    for (var i = 0; i < 26; i++) {
      if (key == LogicalKeyboardKey(0x00000061 + i)) {
        return String.fromCharCode(0x41 + i);
      }
    }
    for (var i = 0; i < 10; i++) {
      if (key == LogicalKeyboardKey(0x00000030 + i)) {
        return '$i';
      }
    }
    return key.keyLabel.isEmpty ? key.debugName ?? 'Key' : key.keyLabel;
  }
}

/// Stores active keybindings per command and builds Flutter shortcut maps.
class KeybindingService extends ChangeNotifier {
  KeybindingService();

  final Map<String, List<SingleActivator>> _defaults =
      <String, List<SingleActivator>>{};
  final Map<String, List<SingleActivator>> _bindings =
      <String, List<SingleActivator>>{};

  void registerDefaults(String commandId, List<String> chords) {
    final parsed = <SingleActivator>[];
    for (final chord in chords) {
      final activator = KeyChord.parse(chord);
      if (activator != null) parsed.add(activator);
    }
    _defaults[commandId] = parsed;
    _bindings.putIfAbsent(commandId, () => List<SingleActivator>.of(parsed));
  }

  void unregister(String commandId) {
    _defaults.remove(commandId);
    _bindings.remove(commandId);
    notifyListeners();
  }

  List<SingleActivator> bindingsFor(String commandId) =>
      List<SingleActivator>.unmodifiable(
        _bindings[commandId] ?? const <SingleActivator>[],
      );

  /// Replaces the bindings for [commandId]. Returns false when no chord parses.
  bool bind(String commandId, List<String> chords) {
    final parsed = <SingleActivator>[];
    for (final chord in chords) {
      final activator = KeyChord.parse(chord);
      if (activator != null) parsed.add(activator);
    }
    if (parsed.isEmpty && chords.isNotEmpty) return false;
    _bindings[commandId] = parsed;
    notifyListeners();
    return true;
  }

  void reset(String commandId) {
    _bindings[commandId] = List<SingleActivator>.of(
      _defaults[commandId] ?? const <SingleActivator>[],
    );
    notifyListeners();
  }

  void resetAll() {
    for (final entry in _defaults.entries) {
      _bindings[entry.key] = List<SingleActivator>.of(entry.value);
    }
    notifyListeners();
  }

  Map<String, List<String>> exportOverrides() {
    final result = <String, List<String>>{};
    for (final entry in _bindings.entries) {
      final defaults = _defaults[entry.key] ?? const <SingleActivator>[];
      final labels = entry.value.map(KeyChord.format).toList();
      final defaultLabels = defaults.map(KeyChord.format).toList();
      if (labels.join('|') != defaultLabels.join('|')) {
        result[entry.key] = labels;
      }
    }
    return result;
  }

  void importOverrides(Map<String, dynamic> raw) {
    for (final entry in raw.entries) {
      if (entry.value is List) {
        final chords = (entry.value as List<dynamic>)
            .whereType<String>()
            .toList();
        final parsed = <SingleActivator>[];
        for (final chord in chords) {
          final activator = KeyChord.parse(chord);
          if (activator != null) parsed.add(activator);
        }
        _bindings[entry.key] = parsed;
      }
    }
    notifyListeners();
  }

  /// Builds a `CallbackShortcuts` map, skipping disabled commands.
  Map<ShortcutActivator, VoidCallback> buildBindings(
    CommandRegistry commands, {
    bool Function(String commandId)? when,
  }) {
    final result = <ShortcutActivator, VoidCallback>{};
    for (final entry in _bindings.entries) {
      final command = commands.byId(entry.key);
      if (command == null) continue;
      for (final activator in entry.value) {
        result[activator] = () {
          if (command.enabled && (when == null || when(entry.key))) {
            command.callback?.call();
          }
        };
      }
    }
    return result;
  }
}
