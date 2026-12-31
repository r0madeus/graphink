import 'dart:async';

import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import 'commands.dart';
import 'settings.dart';

typedef ModuleLabelBuilder = String Function(AppLocalizations l10n);

/// Sidebar side for module-contributed panels.
enum SidebarSide { left, right }

/// Ribbon icon action contributed by a built-in module or plugin.
class RibbonActionContribution {
  const RibbonActionContribution({
    required this.id,
    required this.moduleId,
    required this.icon,
    required this.tooltipBuilder,
    required this.onTap,
    this.order = 100,
    this.isActive,
  });

  final String id;
  final String moduleId;
  final IconData icon;
  final ModuleLabelBuilder tooltipBuilder;
  final VoidCallback onTap;
  final int order;
  final bool Function()? isActive;
}

/// Sidebar panel contributed by a built-in module or plugin.
class SidebarPanelContribution {
  const SidebarPanelContribution({
    required this.id,
    required this.moduleId,
    required this.side,
    required this.icon,
    required this.labelBuilder,
    required this.builder,
    this.order = 100,
  });

  final String id;
  final String moduleId;
  final SidebarSide side;
  final IconData icon;
  final ModuleLabelBuilder labelBuilder;
  final Widget Function(BuildContext context, AppLocalizations l10n) builder;
  final int order;
}

/// Main-pane view type contributed by a built-in module or plugin.
class ViewTypeContribution {
  const ViewTypeContribution({
    required this.kind,
    required this.moduleId,
    required this.labelBuilder,
    required this.builder,
    this.icon,
  });

  final String kind;
  final String moduleId;
  final ModuleLabelBuilder labelBuilder;
  final Widget Function(
    BuildContext context,
    AppLocalizations l10n,
    String? targetId,
  )
  builder;
  final IconData? icon;
}

/// Home dashboard widget contributed by a built-in module or plugin.
class HomeWidgetContribution {
  const HomeWidgetContribution({
    required this.id,
    required this.moduleId,
    required this.icon,
    required this.titleBuilder,
    required this.builder,
    this.descriptionBuilder,
    this.settingsBuilder,
    this.defaultSpan = 1,
    this.minSpan = 1,
    this.maxSpan = 3,
    this.order = 100,
  });

  final String id;
  final String moduleId;
  final IconData icon;
  final ModuleLabelBuilder titleBuilder;
  final ModuleLabelBuilder? descriptionBuilder;
  final Widget Function(
    BuildContext context,
    AppLocalizations l10n,
    Map<String, dynamic> config,
    ValueChanged<Map<String, dynamic>> onConfigChanged,
  )
  builder;

  /// Optional widget-specific settings form shown in Home edit mode.
  final Widget Function(
    BuildContext context,
    AppLocalizations l10n,
    Map<String, dynamic> config,
    ValueChanged<Map<String, dynamic>> onConfigChanged,
  )?
  settingsBuilder;

  final int defaultSpan;
  final int minSpan;
  final int maxSpan;
  final int order;
}

/// Status bar item contributed by a built-in module or plugin.
class StatusBarItemContribution {
  const StatusBarItemContribution({
    required this.id,
    required this.moduleId,
    required this.textBuilder,
    this.tooltipBuilder,
    this.onTap,
    this.order = 100,
  });

  final String id;
  final String moduleId;
  final ModuleLabelBuilder textBuilder;
  final ModuleLabelBuilder? tooltipBuilder;
  final VoidCallback? onTap;
  final int order;
}

/// Editor toolbar action contributed by a built-in module (e.g. voice recorder
/// or camera photo capture), automatically removed when the module is disabled.
class EditorToolbarContribution {
  const EditorToolbarContribution({
    required this.id,
    required this.moduleId,
    required this.builder,
    this.order = 100,
  });

  final String id;
  final String moduleId;
  final Widget Function(
    BuildContext context,
    AppLocalizations l10n,
    Future<void> Function(String snippet) insertSnippet,
    Future<bool> Function(String sourcePath) insertImageFromPath,
  )
  builder;
  final int order;
}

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
    required Map<String, SettingsSchema> settingsSchemas,
    required List<void Function()> layoutReadyCallbacks,
    required Map<String, RibbonActionContribution> ribbonActions,
    required Map<String, SidebarPanelContribution> sidebarPanels,
    required Map<String, ViewTypeContribution> viewTypes,
    required Map<String, StatusBarItemContribution> statusBarItems,
    required Map<String, EditorToolbarContribution> editorToolbarItems,
    required Map<String, HomeWidgetContribution> homeWidgets,
    required VoidCallback onContributionsChanged,
  }) : _settingsSchemas = settingsSchemas,
       _layoutReadyCallbacks = layoutReadyCallbacks,
       _ribbonActions = ribbonActions,
       _sidebarPanels = sidebarPanels,
       _viewTypes = viewTypes,
       _statusBarItems = statusBarItems,
       _editorToolbarItems = editorToolbarItems,
       _homeWidgets = homeWidgets,
       _onContributionsChanged = onContributionsChanged;

  final String moduleId;
  final CommandRegistry commands;
  final KeybindingService keybindings;
  final SettingsStore settings;
  final CleanupStack cleanups;
  final Map<String, SettingsSchema> _settingsSchemas;
  final List<void Function()> _layoutReadyCallbacks;
  final Map<String, RibbonActionContribution> _ribbonActions;
  final Map<String, SidebarPanelContribution> _sidebarPanels;
  final Map<String, ViewTypeContribution> _viewTypes;
  final Map<String, StatusBarItemContribution> _statusBarItems;
  final Map<String, EditorToolbarContribution> _editorToolbarItems;
  final Map<String, HomeWidgetContribution> _homeWidgets;
  final VoidCallback _onContributionsChanged;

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

  /// Registers a ribbon action icon; automatically removed on module disable.
  void registerRibbonAction(RibbonActionContribution action) {
    _ribbonActions[action.id] = action;
    _onContributionsChanged();
    cleanups.add(() {
      _ribbonActions.remove(action.id);
      _onContributionsChanged();
    });
  }

  /// Registers a left or right sidebar panel; automatically removed on disable.
  void registerSidebarPanel(SidebarPanelContribution panel) {
    _sidebarPanels[panel.id] = panel;
    _onContributionsChanged();
    cleanups.add(() {
      _sidebarPanels.remove(panel.id);
      _onContributionsChanged();
    });
  }

  /// Registers a custom workspace view type; automatically removed on disable.
  void registerViewType(ViewTypeContribution viewType) {
    _viewTypes[viewType.kind] = viewType;
    _onContributionsChanged();
    cleanups.add(() {
      _viewTypes.remove(viewType.kind);
      _onContributionsChanged();
    });
  }

  /// Registers a Home dashboard widget; automatically removed on disable.
  void registerHomeWidget(HomeWidgetContribution widget) {
    _homeWidgets[widget.id] = widget;
    _onContributionsChanged();
    cleanups.add(() {
      _homeWidgets.remove(widget.id);
      _onContributionsChanged();
    });
  }

  /// Registers a status bar item; automatically removed on module disable.
  void registerStatusBarItem(StatusBarItemContribution item) {
    _statusBarItems[item.id] = item;
    _onContributionsChanged();
    cleanups.add(() {
      _statusBarItems.remove(item.id);
      _onContributionsChanged();
    });
  }

  /// Registers an editor toolbar item; automatically removed on module disable.
  void registerEditorToolbarItem(EditorToolbarContribution item) {
    _editorToolbarItems[item.id] = item;
    _onContributionsChanged();
    cleanups.add(() {
      _editorToolbarItems.remove(item.id);
      _onContributionsChanged();
    });
  }

  void onLayoutReady(void Function() callback) {
    _layoutReadyCallbacks.add(callback);
  }
}

/// Lifecycle contract for every built-in module (and later, host modules).
abstract class LocusModule {
  const LocusModule();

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
  final LocusModule module;
  ModuleContext? context;
  bool initialized = false;
  bool enabled = false;
}

/// Registry that loads built-in modules, tracks enabled state and routes
/// commands/keybindings/settings and UI contributions through one shared place.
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
  final Map<String, RibbonActionContribution> _ribbonActions =
      <String, RibbonActionContribution>{};
  final Map<String, SidebarPanelContribution> _sidebarPanels =
      <String, SidebarPanelContribution>{};
  final Map<String, ViewTypeContribution> _viewTypes =
      <String, ViewTypeContribution>{};
  final Map<String, StatusBarItemContribution> _statusBarItems =
      <String, StatusBarItemContribution>{};
  final Map<String, EditorToolbarContribution> _editorToolbarItems =
      <String, EditorToolbarContribution>{};
  final Map<String, HomeWidgetContribution> _homeWidgets =
      <String, HomeWidgetContribution>{};
  final List<void Function()> _layoutReadyCallbacks = <void Function()>[];
  Future<void> Function(Map<String, bool> enabledMap)? onEnabledChanged;
  bool _layoutReady = false;
  bool _batching = false;

  Iterable<LocusModule> get modules =>
      _entries.values.map((entry) => entry.module);

  Map<String, SettingsSchema> get settingsSchemas =>
      Map<String, SettingsSchema>.unmodifiable(_settingsSchemas);

  List<RibbonActionContribution> get ribbonActions {
    final list = _ribbonActions.values.toList(growable: false)
      ..sort((a, b) => a.order.compareTo(b.order));
    return list;
  }

  List<SidebarPanelContribution> sidebarPanelsFor(SidebarSide side) {
    final list =
        _sidebarPanels.values
            .where((panel) => panel.side == side)
            .toList(growable: false)
          ..sort((a, b) => a.order.compareTo(b.order));
    return list;
  }

  Map<String, ViewTypeContribution> get viewTypes =>
      Map<String, ViewTypeContribution>.unmodifiable(_viewTypes);

  ViewTypeContribution? viewType(String kind) => _viewTypes[kind];

  List<StatusBarItemContribution> get statusBarItems {
    final list = _statusBarItems.values.toList(growable: false)
      ..sort((a, b) => a.order.compareTo(b.order));
    return list;
  }

  List<EditorToolbarContribution> get editorToolbarItems {
    final list = _editorToolbarItems.values.toList(growable: false)
      ..sort((a, b) => a.order.compareTo(b.order));
    return list;
  }

  List<HomeWidgetContribution> get homeWidgets {
    final list = _homeWidgets.values.toList(growable: false)
      ..sort((a, b) => a.order.compareTo(b.order));
    return list;
  }

  HomeWidgetContribution? homeWidget(String id) => _homeWidgets[id];

  void _notifyContributionsChanged() {
    if (!_batching) {
      notifyListeners();
    }
  }

  /// Registers a dynamic ribbon action (e.g. from a QuickJS plugin).
  void registerExternalRibbonAction(RibbonActionContribution action) {
    _ribbonActions[action.id] = action;
    notifyListeners();
  }

  /// Registers a dynamic sidebar panel (e.g. from a QuickJS plugin).
  void registerExternalSidebarPanel(SidebarPanelContribution panel) {
    _sidebarPanels[panel.id] = panel;
    notifyListeners();
  }

  /// Registers a dynamic view type (e.g. from a QuickJS plugin).
  void registerExternalViewType(ViewTypeContribution viewType) {
    _viewTypes[viewType.kind] = viewType;
    notifyListeners();
  }

  /// Registers a dynamic Home widget (e.g. from a QuickJS plugin view with
  /// `location: 'home'`).
  void registerExternalHomeWidget(HomeWidgetContribution widget) {
    _homeWidgets[widget.id] = widget;
    notifyListeners();
  }

  /// Registers or updates a dynamic status bar item (e.g. from a plugin).
  void registerExternalStatusBarItem(StatusBarItemContribution item) {
    _statusBarItems[item.id] = item;
    notifyListeners();
  }

  /// Removes all UI contributions owned by [moduleId].
  void unregisterExternalContributions(String moduleId) {
    _ribbonActions.removeWhere((_, item) => item.moduleId == moduleId);
    _sidebarPanels.removeWhere((_, item) => item.moduleId == moduleId);
    _viewTypes.removeWhere((_, item) => item.moduleId == moduleId);
    _statusBarItems.removeWhere((_, item) => item.moduleId == moduleId);
    _editorToolbarItems.removeWhere((_, item) => item.moduleId == moduleId);
    _homeWidgets.removeWhere((_, item) => item.moduleId == moduleId);
    notifyListeners();
  }

  bool isEnabled(String moduleId) => _entries[moduleId]?.enabled ?? false;

  bool isRegistered(String moduleId) => _entries.containsKey(moduleId);

  Map<String, bool> enabledMap() => <String, bool>{
    for (final entry in _entries.entries) entry.key: entry.value.enabled,
  };

  /// Loads modules in dependency order. [enabledOverrides] restores prior
  /// on/off choices; unknown modules keep their defaults.
  Future<void> load(
    Iterable<LocusModule> modules, {
    Map<String, bool>? enabledOverrides,
  }) async {
    _batching = true;
    try {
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
    } finally {
      _batching = false;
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
      ribbonActions: _ribbonActions,
      sidebarPanels: _sidebarPanels,
      viewTypes: _viewTypes,
      statusBarItems: _statusBarItems,
      editorToolbarItems: _editorToolbarItems,
      homeWidgets: _homeWidgets,
      onContributionsChanged: _notifyContributionsChanged,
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
    _batching = true;
    try {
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
        await entry.context?.cleanups.runAll();
        await entry.module.disable(entry.context!);
        entry.enabled = false;
      }
    } finally {
      _batching = false;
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
    _batching = true;
    try {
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
      _ribbonActions.clear();
      _sidebarPanels.clear();
      _viewTypes.clear();
      _statusBarItems.clear();
      _editorToolbarItems.clear();
      _homeWidgets.clear();
    } finally {
      _batching = false;
    }
    notifyListeners();
  }
}
