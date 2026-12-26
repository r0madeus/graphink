import 'dart:async';

import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import 'commands.dart';
import 'settings.dart';

typedef ModuleLabelBuilder = String Function(AppLocalizations l10n);

/// Executes cleanup callbacks in LIFO order (Obsidian-style unload safety).
class CleanupStack {
  final List<Cleanup> _cleanups = <Cleanup>[];

  void add(Cleanup cleanup) => _cleanups.add(cleanup);

  Future<void> runAll() async {
    while (_cleanups.isNotEmpty) {
      final cleanup = _cleanups.removeLast();
      try {
        await cleanup();
      } catch (_) {
        // A failing module cleanup must never block other cleanups.
      }
    }
  }
}

/// Context passed to a module while it enables its contributions.
class ModuleContext {
  ModuleContext({
    required this.moduleId,
    required this.commands,
    required this.keybindings,
    required this.settings,
    required this.cleanups,
    required this._settingsSchemas,
    required this._layoutReadyCallbacks,
  });

  final String moduleId;
  final CommandRegistry commands;
  final KeybindingService keybindings;
  final SettingsStore settings;
  final CleanupStack cleanups;
  final Map<String, SettingsSchema> _settingsSchemas;
  final List<void Function()> _layoutReadyCallbacks;

  /// Registers a command with optional default shortcut chords.
  void registerCommand(AppCommand command, {List<String> defaults = const []}) {
    final withModule = AppCommand(
      id: command.id,
      labelBuilder: command.labelBuilder,
      groupBuilder: command.groupBuilder,
      callback: command.callback,
      isEnabled: command.isEnabled,
      moduleId: moduleId,
    );
    commands.register(withModule);
    if (defaults.isNotEmpty) {
      keybindings.registerDefaults(command.id, defaults);
    }
    cleanups.add(() {
      commands.unregister(command.id);
      keybindings.unregister(command.id);
    });
  }

  void registerSettings(SettingsSchema schema) {
    _settingsSchemas[schema.moduleId] = schema;
    cleanups.add(() {
      _settingsSchemas.remove(schema.moduleId);
    });
  }

  void onLayoutReady(void Function() callback) {
    _layoutReadyCallbacks.add(callback);
  }
}

/// Lifecycle contract for every built-in module (and later, host modules).
abstract class GraphinkModule {
  const GraphinkModule();

  String get id;
  ModuleLabelBuilder get nameBuilder;
  ModuleLabelBuilder? get descriptionBuilder => null;
  bool get defaultEnabled => true;
  List<String> get requires => const <String>[];
  IconData? get icon => null;

  /// Called once while the module is enabled; register commands/settings here.
  Future<void> enable(ModuleContext ctx);
  Future<void> disable(ModuleContext ctx) async {}
}

class _ModuleEntry {
  _ModuleEntry(this.module);
  final GraphinkModule module;
  ModuleContext? context;
  bool initialized = false;
  bool enabled = false;
}

/// Registry that loads built-in modules, tracks enabled state and routes
/// commands/keybindings/settings through one shared place.
class ModuleRegistry extends ChangeNotifier {
  ModuleRegistry({
    CommandRegistry? commands,
    KeybindingService? keybindings,
    SettingsStore? settings,
  }) : commands = commands ?? CommandRegistry(),
       keybindings = keybindings ?? KeybindingService(),
       settings = settings ?? SettingsStore();

  final CommandRegistry commands;
  final KeybindingService keybindings;
  final SettingsStore settings;
  final Map<String, _ModuleEntry> _entries = <String, _ModuleEntry>{};
  final Map<String, SettingsSchema> _settingsSchemas =
      <String, SettingsSchema>{};
  final List<void Function()> _layoutReadyCallbacks = <void Function()>[];
  Future<void> Function(Map<String, bool> enabledMap)? onEnabledChanged;
  bool _layoutReady = false;

  Iterable<GraphinkModule> get modules =>
      _entries.values.map((entry) => entry.module);

  Map<String, SettingsSchema> get settingsSchemas =>
      Map<String, SettingsSchema>.unmodifiable(_settingsSchemas);

  bool isEnabled(String moduleId) => _entries[moduleId]?.enabled ?? false;

  bool isRegistered(String moduleId) => _entries.containsKey(moduleId);

  Map<String, bool> enabledMap() => <String, bool>{
    for (final entry in _entries.entries) entry.key: entry.value.enabled,
  };

  /// Loads modules in dependency order. [enabledOverrides] restores prior
  /// on/off choices; unknown modules keep their defaults.
  Future<void> load(
    Iterable<GraphinkModule> modules, {
    Map<String, bool>? enabledOverrides,
  }) async {
    for (final module in modules) {
      _entries[module.id] = _ModuleEntry(module);
    }
    final ordered = <String>[];
    final visiting = <String>{};
    void visit(String id) {
      if (ordered.contains(id)) return;
      final entry = _entries[id];
      if (entry == null) return;
      if (!visiting.add(id)) return;
      for (final dependency in entry.module.requires) {
        visit(dependency);
      }
      visiting.remove(id);
      ordered.add(id);
    }

    for (final module in modules) {
      visit(module.id);
    }
    for (final id in ordered) {
      final entry = _entries[id]!;
      final wanted = enabledOverrides?[id] ?? entry.module.defaultEnabled;
      if (wanted) {
        await _enableEntry(entry);
      }
    }
    notifyListeners();
  }

  ModuleContext _contextFor(_ModuleEntry entry) {
    if (entry.context != null) return entry.context!;
    final ctx = ModuleContext(
      moduleId: entry.module.id,
      commands: commands,
      keybindings: keybindings,
      settings: settings,
      cleanups: CleanupStack(),
      settingsSchemas: _settingsSchemas,
      layoutReadyCallbacks: _layoutReadyCallbacks,
    );
    entry.context = ctx;
    return ctx;
  }

  Future<void> _enableEntry(_ModuleEntry entry) async {
    if (entry.enabled) return;
    for (final dependency in entry.module.requires) {
      final dep = _entries[dependency];
      if (dep != null && !dep.enabled) {
        await _enableEntry(dep);
      }
    }
    final ctx = _contextFor(entry);
    await entry.module.enable(ctx);
    entry.initialized = true;
    entry.enabled = true;
    if (_layoutReady) {
      _fireLayoutReady();
    }
  }

  void _fireLayoutReady() {
    final callbacks = List<void Function()>.of(_layoutReadyCallbacks);
    _layoutReadyCallbacks.clear();
    for (final callback in callbacks) {
      callback();
    }
  }

  Future<void> setEnabled(String id, bool enabled) async {
    final entry = _entries[id];
    if (entry == null) return;
    if (enabled) {
      await _enableEntry(entry);
    } else {
      if (!entry.enabled) return;
      final dependents = _entries.values.where(
        (other) => other.enabled && other.module.requires.contains(id),
      );
      for (final dependent in dependents.toList()) {
        await setEnabled(dependent.module.id, false);
      }
      entry.context?.cleanups.runAll();
      await entry.module.disable(entry.context!);
      entry.enabled = false;
    }
    notifyListeners();
    await onEnabledChanged?.call(enabledMap());
  }

  void markLayoutReady() {
    _layoutReady = true;
    final callbacks = List<void Function()>.of(_layoutReadyCallbacks);
    _layoutReadyCallbacks.clear();
    for (final callback in callbacks) {
      callback();
    }
  }

  /// Runs all module cleanups (used on vault switch/dispose).
  Future<void> unloadAll() async {
    for (final entry in _entries.values.toList().reversed) {
      if (entry.enabled) {
        await entry.context?.cleanups.runAll();
        try {
          await entry.module.disable(entry.context!);
        } catch (_) {}
        entry.enabled = false;
      }
    }
    _settingsSchemas.clear();
    notifyListeners();
  }
}
