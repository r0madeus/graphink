import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/commands.dart';
import '../core/deep_link_service.dart';
import '../core/module.dart';
import '../l10n/app_localizations.dart';
import '../l10n/relation_labels.dart';
import '../modules/builtin_modules.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../update/app_updater.dart';
import '../vault/mobile_vault_storage.dart';
import '../vault/models.dart';
import 'context_panel.dart';
import 'graph_canvas.dart';
import 'palette_overlay.dart';
import 'plugin_manager.dart';
import 'relation_query.dart';
import 'search_overlay.dart';
import 'settings_screen.dart';
import 'workspace/workspace_components.dart';
import 'workspace/workspace_sidebars.dart';
import '../core/workspace_v2.dart';
import '../state/note_tab_state.dart';
import '../state/workspace_session.dart';
import 'motion_primitives.dart';
import 'note_drawer.dart';
import 'update_dialog.dart';
import 'vault_manager.dart';
import 'workspace/workspace_layouts_overlay.dart';

part 'workspace_shell_widgets.dart';

/// Responsive form-factor tier for Graphink's workspace shell.
enum _LayoutTier { phone, tablet, desktop }

enum _VaultMenuAction {
  openVault,
  reloadVault,
  loadDemo,
  languageSystem,
  languageTurkish,
  languageEnglish,
  checkUpdates,
  toggleFiles,
  quickSwitcher,
  globalSearch,
  commandPalette,
  contextPanel,
  workspace,
  settings,
  plugins,
  relationQuery,
  vaultManager,
}

class _OpenRecentVault {
  const _OpenRecentVault(this.path);
  final String path;
}

/// Calm, full-bleed Obsidian-inspired workspace shell in Monochrome + REC.
///
/// The concept graph fills 100% of the viewport, framed only by minimal
/// floating controls with localized, human-friendly terminology.
class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    required this.controller,
    this.updater,
    this.autoCheckUpdates = false,
    this.enableAmbientMotion = true,
    super.key,
  });

  final WorkspaceController controller;
  final AppUpdater? updater;
  final bool autoCheckUpdates;
  final bool enableAmbientMotion;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  late final AppUpdater _updater;
  late final bool _ownsUpdater;
  UpdateCheckResult? _availableUpdate;

  bool _mobileSearchOpen = false;
  bool _isFiltersOpen = false;
  bool _isDrawerExpanded = false;
  late final ModuleRegistry _modules;
  bool _modulesReady = false;
  final Set<String> _pluginCommandIds = <String>{};
  final Set<String> _pluginOwnerIds = <String>{};
  Timer? _pluginEventDebounce;
  String? _lastPluginNotePath;
  DateTime? _lastPluginScannedAt;
  StreamSubscription<Uri>? _deepLinkSubscription;
  String _moduleStateRoot = '';
  String _pendingModuleRoot = '';
  late final WorkspaceSession _session;
  bool _syncingNoteTab = false;
  String _sessionRootKey = '';
  bool _noteExpanded = false;
  bool _lastControllerSidebarOpen = false;
  final GlobalKey<NoteDrawerState> _noteDrawerKey =
      GlobalKey<NoteDrawerState>();
  final NoteTabStateStore _tabStates = NoteTabStateStore();
  final List<String> _historyPaths = <String>[];
  int _historyIndex = -1;
  String? _lastHistoryPath;
  bool _navigatingHistory = false;
  double? _swipeStartX;
  bool _swipeFromLeft = false;
  double _swipeDx = 0;

  @override
  void initState() {
    super.initState();
    _ownsUpdater = widget.updater == null;
    _updater = widget.updater ?? AppUpdater();
    if (widget.autoCheckUpdates) {
      _silentUpdateCheck();
    }
    _session = WorkspaceSession(stateStore: widget.controller.stateStore);
    _sessionRootKey =
        '${widget.controller.snapshot.isSample}:${widget.controller.snapshot.rootPath}';
    _lastControllerSidebarOpen = widget.controller.isSidebarOpen;
    unawaited(_loadSessionForCurrentVault());
    _modules = ModuleRegistry();
    _modules.settings.persister = (values) {
      final root = widget.controller.snapshot.rootPath;
      if (root.isEmpty || widget.controller.snapshot.isSample) {
        return Future<void>.value();
      }
      return widget.controller.stateStore.saveMap(
        root,
        'module-settings.json',
        values,
      );
    };
    _modules.onEnabledChanged = (map) {
      final root = widget.controller.snapshot.rootPath;
      if (root.isEmpty || widget.controller.snapshot.isSample) {
        return Future<void>.value();
      }
      return widget.controller.stateStore.saveMap(
        root,
        'modules.json',
        <String, dynamic>{'enabled': map},
      );
    };
    widget.controller.addListener(_onControllerChanged);
    _deepLinkSubscription = DeepLinkService.stream.listen((uri) {
      unawaited(widget.controller.handleDeepLink(uri));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pending = DeepLinkService.takePending();
      for (final uri in pending) {
        unawaited(widget.controller.handleDeepLink(uri));
      }
    });
    _initModules();
  }

  Future<void> _initModules() async {
    final controller = widget.controller;
    Map<String, bool>? overrides;
    Map<String, dynamic>? storedSettings;
    final root = controller.snapshot.rootPath;
    if (root.isNotEmpty && !controller.snapshot.isSample) {
      final moduleState = await controller.stateStore.loadMap(
        root,
        'modules.json',
      );
      final rawEnabled = moduleState['enabled'];
      if (rawEnabled is Map<String, dynamic>) {
        overrides = <String, bool>{
          for (final entry in rawEnabled.entries)
            if (entry.value is bool) entry.key: entry.value as bool,
        };
      }
      storedSettings = await controller.stateStore.loadMap(
        root,
        'module-settings.json',
      );
      _moduleStateRoot = root;
    }
    if (storedSettings != null && storedSettings.isNotEmpty) {
      _modules.settings.replaceAll(storedSettings);
    }
    final actions = ModuleShellActions(
      newNoteDialog: _showNewNoteDialog,
      pickVaultFolder: _pickVaultFolder,
      checkForUpdates: _openUpdateDialog,
    );
    await _modules.load(
      buildBuiltInModules(controller, actions),
      enabledOverrides: overrides,
    );
    if (mounted) {
      setState(() => _modulesReady = true);
    }
    final pendingRoot = _pendingModuleRoot.isNotEmpty
        ? _pendingModuleRoot
        : controller.snapshot.rootPath;
    if (pendingRoot.isNotEmpty &&
        !controller.snapshot.isSample &&
        pendingRoot != _moduleStateRoot) {
      _pendingModuleRoot = '';
      unawaited(_reloadModuleState(pendingRoot));
    } else {
      unawaited(_syncPluginCommands());
    }
  }

  Future<void> _drainAndHandlePluginEvents() async {
    final controller = widget.controller;
    if (controller.snapshot.isSample || controller.snapshot.rootPath.isEmpty) {
      return;
    }
    try {
      final events = await controller.pluginDrainEvents();
      if (!mounted || events.isEmpty) return;
      var needsSync = false;
      for (final event in events) {
        switch (event.kind) {
          case 'notification':
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: AppTokens.overlay,
                content: Text(
                  event.message,
                  style: AppTheme.ui(size: AppTokens.textMeta),
                ),
              ),
            );
          case 'status_bar':
          case 'view_updated':
            needsSync = true;
          case 'editor_replace':
          case 'editor_insert':
            await _applyPluginEditorEvent(event.kind, event.payloadJson);
        }
      }
      if (needsSync && mounted) {
        await _syncPluginCommands();
      }
    } catch (_) {
      // Event draining failures must never break the workspace.
    }
  }

  Future<void> _applyPluginEditorEvent(String kind, String payloadJson) async {
    final controller = widget.controller;
    final note = controller.selectedNode?.note;
    if (note == null) return;
    try {
      final decoded = jsonDecode(payloadJson);
      if (decoded is! Map<String, dynamic>) return;
      final targetPath = decoded['path']?.toString() ?? '';
      if (targetPath.isNotEmpty && targetPath != note.relativePath) return;
      final text = decoded['text']?.toString() ?? '';
      final current = note.rawContent;
      String next;
      if (kind == 'editor_replace') {
        final start = ((decoded['start'] as num?)?.toInt() ?? 0).clamp(
          0,
          current.length,
        );
        final end = ((decoded['end'] as num?)?.toInt() ?? start).clamp(
          start,
          current.length,
        );
        next = current.replaceRange(start, end, text);
      } else {
        final offset =
            ((decoded['offset'] as num?)?.toInt() ?? current.length).clamp(
              0,
              current.length,
            );
        next = current.replaceRange(offset, offset, text);
      }
      if (next != current) {
        await controller.saveSelectedNote(next, exitEditMode: false);
      }
    } catch (_) {
      // Ignore malformed editor mutation payloads.
    }
  }

  void _schedulePluginEvent(String eventName, Map<String, dynamic> payload) {
    final controller = widget.controller;
    if (controller.snapshot.isSample || controller.snapshot.rootPath.isEmpty) {
      return;
    }
    _pluginEventDebounce?.cancel();
    _pluginEventDebounce = Timer(const Duration(milliseconds: 120), () async {
      if (!mounted) return;
      try {
        await controller.pluginDispatchEvent(eventName, payload);
        await _drainAndHandlePluginEvents();
      } catch (_) {
        // Plugin event failures must not break workspace updates.
      }
    });
  }

  Future<void> _syncPluginCommands() async {
    if (!_modulesReady) return;
    for (final id in _pluginCommandIds.toList()) {
      _modules.commands.unregister(id);
      _modules.keybindings.unregister(id);
    }
    _pluginCommandIds.clear();
    for (final ownerId in _pluginOwnerIds.toList()) {
      _modules.unregisterExternalContributions(ownerId);
    }
    _pluginOwnerIds.clear();
    final controller = widget.controller;
    final root = controller.snapshot.rootPath;
    if (root.isEmpty || controller.snapshot.isSample) {
      controller.updatePluginCodeBlockLanguages(const <String>[]);
      return;
    }
    try {
      final plugins = await controller.listPlugins();
      final allCodeBlocks = <String>{};
      for (final plugin in plugins.where((p) => p.loaded)) {
        final ownerId = 'plugin:${plugin.id}';
        _pluginOwnerIds.add(ownerId);
        allCodeBlocks.addAll(plugin.codeBlocks);

        final shortcutsByCommand = <String, List<String>>{};
        for (final kb in plugin.keybindings) {
          shortcutsByCommand
              .putIfAbsent(kb.commandId, () => <String>[])
              .add(kb.shortcut);
        }

        for (final command in plugin.commands) {
          final id = 'plugin:${plugin.id}:${command.id}';
          _modules.commands.register(
            AppCommand(
              id: id,
              labelBuilder: (_) => '${command.title} · ${plugin.name}',
              groupBuilder: (l10n) => l10n.pluginsTitle,
              moduleId: ownerId,
              callback: () async {
                try {
                  final note = controller.selectedNode?.note;
                  if (note != null) {
                    await controller.pluginSetEditorState(
                      path: note.relativePath,
                      content: note.rawContent,
                      selectionStart: 0,
                      selectionEnd: 0,
                    );
                  }
                  await controller.invokePluginCommand(plugin.id, command.id);
                  await _drainAndHandlePluginEvents();
                } catch (err) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: AppTokens.overlay,
                      content: Text(
                        '$err',
                        style: AppTheme.ui(size: AppTokens.textMeta),
                      ),
                    ),
                  );
                }
              },
            ),
          );
          final defaults = shortcutsByCommand[command.id];
          if (defaults != null && defaults.isNotEmpty) {
            _modules.keybindings.registerDefaults(id, defaults);
          }
          _pluginCommandIds.add(id);
        }

        if (plugin.statusText.trim().isNotEmpty) {
          final statusText = plugin.statusText.trim();
          _modules.registerExternalStatusBarItem(
            StatusBarItemContribution(
              id: '$ownerId:status',
              moduleId: ownerId,
              order: 200,
              textBuilder: (_) => statusText,
              tooltipBuilder: (_) => plugin.name,
            ),
          );
        }

        for (final view in plugin.views) {
          Widget buildViewWidget(BuildContext context) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(AppTokens.space2),
              child: PluginViewPanel(
                pluginId: plugin.id,
                viewId: view.id,
                schemaJson: view.schemaJson,
                onEvent: (event) async {
                  await controller.pluginUiEvent(
                    plugin.id,
                    view.id,
                    jsonEncode(event),
                  );
                  await _drainAndHandlePluginEvents();
                  await _syncPluginCommands();
                },
              ),
            );
          }

          final viewKey = '${plugin.id}:${view.id}';
          if (view.location == 'left' || view.location == 'right') {
            _modules.registerExternalSidebarPanel(
              SidebarPanelContribution(
                id: '$ownerId:view:${view.id}',
                moduleId: ownerId,
                side: view.location == 'left'
                    ? SidebarSide.left
                    : SidebarSide.right,
                icon: LucideIcons.puzzle,
                labelBuilder: (_) => view.title,
                order: 200,
                builder: (context, l10n) => buildViewWidget(context),
              ),
            );
          } else if (view.location == 'tab') {
            _modules.registerExternalViewType(
              ViewTypeContribution(
                kind: 'plugin:$viewKey',
                moduleId: ownerId,
                icon: LucideIcons.puzzle,
                labelBuilder: (_) => view.title,
                builder: (context, l10n, _) => buildViewWidget(context),
              ),
            );
            _modules.registerExternalRibbonAction(
              RibbonActionContribution(
                id: '$ownerId:ribbon:${view.id}',
                moduleId: ownerId,
                icon: LucideIcons.puzzle,
                tooltipBuilder: (_) => '${view.title} · ${plugin.name}',
                order: 200,
                onTap: () => _session.openOrFocusPluginView(viewKey),
              ),
            );
          }
        }
      }
      controller.updatePluginCodeBlockLanguages(allCodeBlocks);
    } catch (_) {
      // Plugin discovery failures must never break the workspace.
    }
    if (mounted) setState(() {});
  }

  void _onControllerChanged() {
    final controller = widget.controller;
    final root = controller.snapshot.rootPath;
    final rootKey = '${controller.snapshot.isSample}:$root';
    final selectedNote = controller.selectedNode?.note;
    final selectedPath = selectedNote?.relativePath;
    if (!_navigatingHistory &&
        selectedPath != null &&
        selectedPath != _lastHistoryPath) {
      _lastHistoryPath = selectedPath;
      if (_historyIndex < _historyPaths.length - 1) {
        _historyPaths.removeRange(_historyIndex + 1, _historyPaths.length);
      }
      _historyPaths.add(selectedPath);
      _historyIndex = _historyPaths.length - 1;
    }
    if (!controller.snapshot.isSample && root.isNotEmpty) {
      if (selectedPath != null && selectedPath != _lastPluginNotePath) {
        _lastPluginNotePath = selectedPath;
        unawaited(
          controller.pluginSetEditorState(
            path: selectedPath,
            content: selectedNote?.rawContent ?? '',
            selectionStart: 0,
            selectionEnd: 0,
          ),
        );
        _schedulePluginEvent('noteOpen', <String, dynamic>{
          'path': selectedPath,
          'title': selectedNote?.title ?? '',
        });
      }
      final scannedAt = controller.snapshot.scannedAt;
      if (_lastPluginScannedAt != null && _lastPluginScannedAt != scannedAt) {
        _schedulePluginEvent('vaultChange', <String, dynamic>{
          'rootPath': root,
          'noteCount': controller.snapshot.notes.length,
        });
      }
      _lastPluginScannedAt = scannedAt;
    }
    if (rootKey != _sessionRootKey) {
      _sessionRootKey = rootKey;
      unawaited(_loadSessionForCurrentVault());
    } else {
      if (controller.isSidebarOpen != _lastControllerSidebarOpen) {
        _lastControllerSidebarOpen = controller.isSidebarOpen;
        _session.toggleLeftSidebar(visible: controller.isSidebarOpen);
        if (controller.isSidebarOpen) {
          _session.setLeftSection(WorkspaceLeftSection.files);
        }
      }
      _syncSessionWithNoteSelection();
    }
    if (root != _moduleStateRoot &&
        root.isNotEmpty &&
        !controller.snapshot.isSample) {
      if (!_modulesReady) {
        _pendingModuleRoot = root;
        return;
      }
      unawaited(_reloadModuleState(root));
    }
  }

  Future<void> _reloadModuleState(String root) async {
    if (!_modulesReady) {
      _pendingModuleRoot = root;
      return;
    }
    _moduleStateRoot = root;
    final stored = await widget.controller.stateStore.loadMap(
      root,
      'module-settings.json',
    );
    _modules.settings.replaceAll(stored);
    final moduleState = await widget.controller.stateStore.loadMap(
      root,
      'modules.json',
    );
    final rawEnabled = moduleState['enabled'];
    if (rawEnabled is Map<String, dynamic>) {
      for (final entry in rawEnabled.entries) {
        if (entry.value is! bool) continue;
        if (!_modules.isRegistered(entry.key)) continue;
        final wanted = entry.value as bool;
        if (_modules.isEnabled(entry.key) != wanted) {
          await _modules.setEnabled(entry.key, wanted);
        }
      }
    }
    unawaited(_syncPluginCommands());
  }

  bool _isModuleVisible(String moduleId) =>
      !_modules.isRegistered(moduleId) || _modules.isEnabled(moduleId);

  Future<void> _loadSessionForCurrentVault() async {
    final controller = widget.controller;
    _historyPaths.clear();
    _historyIndex = -1;
    _lastHistoryPath = null;
    await _session.load(
      rootPath: controller.snapshot.rootPath,
      isSample: controller.snapshot.isSample,
    );
    if (!mounted) return;
    if (!controller.snapshot.isSample &&
        !_session.hadSavedState &&
        controller.selectedNode?.note?.relativePath != null) {
      _syncingNoteTab = true;
      try {
        _session.openNote(controller.selectedNode!.note!.relativePath);
        if (!_session.state.leftSidebarVisible) {
          _session.toggleLeftSidebar(visible: true);
        }
        if (!controller.isDrawerOpen) {
          controller.setDrawerOpen(true);
        }
      } finally {
        _syncingNoteTab = false;
      }
    }
    // Real first run (owned controller, no saved vault): open Vault Manager.
    if (mounted &&
        widget.autoCheckUpdates &&
        controller.snapshot.isSample &&
        controller.overlay == WorkspaceOverlay.none) {
      final last = await controller.preferences.loadLastVaultPath();
      if (mounted && last == null && controller.snapshot.isSample) {
        controller.openOverlay(WorkspaceOverlay.vaultManager);
      }
    }
  }

  Future<void> _openNoteInNewTab(String relativePath) async {
    _syncingNoteTab = true;
    try {
      _session.openNoteInNewTab(relativePath);
      await widget.controller.openNoteByPath(relativePath, openDrawer: true);
    } finally {
      _syncingNoteTab = false;
    }
  }

  Future<void> _openNoteToRight(String relativePath) async {
    _syncingNoteTab = true;
    try {
      _session.openNoteToRight(relativePath);
      await widget.controller.openNoteByPath(relativePath, openDrawer: true);
    } finally {
      _syncingNoteTab = false;
    }
  }

  String? _draggedNotePath(Object? data) {
    if (data is NoteDocument) {
      return data.relativePath;
    }
    if (data is WorkspaceTabDragData) {
      for (final leaf in _session.state.leaves) {
        for (final tab in leaf.tabs) {
          if (tab.id == data.tabId) return tab.notePath;
        }
      }
    }
    return null;
  }

  void _syncSessionWithNoteSelection() {
    if (_syncingNoteTab) return;
    final controller = widget.controller;
    final selectedPath = controller.selectedNode?.note?.relativePath;
    final hasNoteTabs = _session.state.leaves.any(
      (leaf) => leaf.tabs.any((tab) => tab.kind == WorkspaceViewKind.note),
    );
    if (!controller.isDrawerOpen) {
      if (hasNoteTabs) {
        _syncingNoteTab = true;
        _session.closeActiveNoteTabs();
        _syncingNoteTab = false;
      }
      return;
    }
    final activeLeaf = _session.state.activeLeaf;
    final activeTab = activeLeaf.activeTab;
    _syncingNoteTab = true;
    try {
      if (activeTab?.kind == WorkspaceViewKind.note) {
        if ((activeTab?.notePath ?? '') != (selectedPath ?? '')) {
          _session.openNote(selectedPath, paneId: activeLeaf.id);
        }
      } else if (selectedPath != null) {
        _session.openNote(selectedPath);
      } else if (!hasNoteTabs) {
        _session.openNote(null);
      }
    } finally {
      _syncingNoteTab = false;
    }
  }

  Future<void> _activateWorkspaceTab(
    WorkspacePaneLeafV2 leaf,
    WorkspaceTabV2 tab,
  ) async {
    _syncingNoteTab = true;
    try {
      _session.activateTab(leaf.id, tab.id);
    } finally {
      _syncingNoteTab = false;
    }
    if (tab.kind == WorkspaceViewKind.note) {
      final path = tab.notePath ?? '';
      _syncingNoteTab = true;
      try {
        if (path.isNotEmpty) {
          await widget.controller.openNoteByPath(path, openDrawer: true);
        } else {
          widget.controller.setDrawerOpen(true);
        }
      } finally {
        _syncingNoteTab = false;
      }
    }
  }

  Future<void> _closeWorkspaceTab(
    WorkspacePaneLeafV2 leaf,
    WorkspaceTabV2 tab,
  ) async {
    _syncingNoteTab = true;
    try {
      _session.closeTab(leaf.id, tab.id);
      final hasNoteTabs = _session.state.leaves.any(
        (l) => l.tabs.any((t) => t.kind == WorkspaceViewKind.note),
      );
      if (tab.kind == WorkspaceViewKind.note && !hasNoteTabs) {
        widget.controller.setDrawerOpen(false);
      }
    } finally {
      _syncingNoteTab = false;
    }
  }

  void _openNoteTab() {
    final controller = widget.controller;
    final activeTab = _session.state.activeLeaf.activeTab;
    _syncingNoteTab = true;
    try {
      if (activeTab?.kind == WorkspaceViewKind.note) {
        _session.openView(WorkspaceViewKind.graph);
      } else if (controller.selectedNode?.note?.relativePath != null) {
        _session.openNote(controller.selectedNode!.note!.relativePath);
        controller.setDrawerOpen(true);
      } else {
        _showNewNoteDialog();
      }
    } finally {
      _syncingNoteTab = false;
    }
  }

  void _cycleActivePaneTab(int delta) {
    final leaf = _session.state.activeLeaf;
    if (leaf.tabs.length < 2) return;
    final current = leaf.tabs.indexWhere((tab) => tab.id == leaf.activeTabId);
    final next = ((current < 0 ? 0 : current) + delta) % leaf.tabs.length;
    final tab = leaf.tabs[(next + leaf.tabs.length) % leaf.tabs.length];
    unawaited(_activateWorkspaceTab(leaf, tab));
  }

  static int _wordCount(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return 0;
    return RegExp(r'\S+').allMatches(trimmed).length;
  }

  Widget _buildDesktopWorkspace(
    WorkspaceController controller, {
    required AppLocalizations l10n,
    required _LayoutTier tier,
  }) {
    final state = _session.state;
    final main = Column(
      children: [
        Expanded(
          child: WorkspacePaneTree(
            session: _session,
            node: state.root,
            leafBuilder: (context, leaf, isActive) =>
                _buildWorkspacePane(controller, l10n, tier, leaf, isActive),
          ),
        ),
        WorkspaceStatusBar(
          l10n: l10n,
          vaultLabel: controller.snapshot.name.split('·').first.trim(),
          noteLabel: controller.selectedNode?.label,
          backlinks: controller.selectedNode == null
              ? 0
              : (controller
                        .graph
                        .incoming[controller.selectedNode!.id]
                        ?.length ??
                    0),
          words: _wordCount(controller.selectedNode?.note?.body ?? ''),
          modeLabel: controller.isEditing
              ? l10n.statusEditing
              : l10n.statusReading,
          onToggleRightSidebar: () => _session.toggleRightSidebar(),
          extraItems: _modules.statusBarItems,
        ),
      ],
    );

    final mainWithFilters = LayoutBuilder(
      builder: (context, constraints) {
        final hasActiveModes =
            (controller.viewMode == GraphViewMode.lens &&
                controller.selectedNode != null) ||
            controller.isLinkMode;
        return Stack(
          children: [
            Positioned.fill(child: main),
            Positioned(
              left: AppTokens.space3,
              right: AppTokens.space3,
              top: 44,
              child: AnimatedPopoverCard(
                visible: hasActiveModes,
                reducedMotion: controller.reducedMotion,
                child: _buildActiveModeBadges(controller, l10n: l10n),
              ),
            ),
            Positioned(
              right: AppTokens.space3,
              top: 44,
              child: AnimatedPopoverCard(
                visible: _isFiltersOpen,
                reducedMotion: controller.reducedMotion,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 292,
                    maxHeight: (constraints.maxHeight - 88).clamp(
                      160.0,
                      520.0,
                    ),
                  ),
                  child: _buildFiltersPopover(controller, l10n: l10n),
                ),
              ),
            ),
          ],
        );
      },
    );

    return Row(
      children: [
        if (state.ribbonVisible)
          WorkspaceRibbon(
            l10n: l10n,
            leftSidebarVisible: state.leftSidebarVisible,
            rightSidebarVisible: state.rightSidebarVisible,
            isModuleEnabled: _isModuleVisible,
            extraActions: _modules.ribbonActions,
            onToggleLeft: () {
              final next = !state.leftSidebarVisible;
              _session.toggleLeftSidebar(visible: next);
              _lastControllerSidebarOpen = next;
              controller.setSidebarOpen(next);
            },
            onToggleRight: () => _session.toggleRightSidebar(),
            onFiles: () {
              _session.setLeftSection(WorkspaceLeftSection.files);
              _lastControllerSidebarOpen = true;
              controller.setSidebarOpen(true);
            },
            onSearch: () {
              _session.setLeftSection(WorkspaceLeftSection.search);
              _lastControllerSidebarOpen = true;
              controller.setSidebarOpen(true);
            },
            onBookmarks: () {
              _session.setLeftSection(WorkspaceLeftSection.bookmarks);
              _lastControllerSidebarOpen = true;
              controller.setSidebarOpen(true);
            },
            onQuickSwitcher: () =>
                controller.openOverlay(WorkspaceOverlay.quickSwitcher),
            onCommandPalette: () =>
                controller.openOverlay(WorkspaceOverlay.commandPalette),
            onGraph: () {
              _session.openOrFocusView(WorkspaceViewKind.graph);
            },
            onRelationQuery: () {
              _session.openOrFocusView(WorkspaceViewKind.relationQuery);
            },
            onSettings: () => controller.openOverlay(WorkspaceOverlay.settings),
            onPlugins: () => controller.openOverlay(WorkspaceOverlay.plugins),
            onVaultProfile: () =>
                controller.openOverlay(WorkspaceOverlay.vaultManager),
          ),
        AnimatedSidebarHost(
          visible: state.leftSidebarVisible,
          width: state.leftSidebarWidth,
          reducedMotion: controller.reducedMotion,
          child: DragTarget<Object>(
            onWillAcceptWithDetails: (details) =>
                _draggedNotePath(details.data) != null,
            onAcceptWithDetails: (details) {
              final path = _draggedNotePath(details.data);
              if (path != null) _openNoteInNewTab(path);
            },
            builder: (context, candidates, rejected) => Container(
              decoration: BoxDecoration(
                border: candidates.isNotEmpty
                    ? Border.all(color: AppTokens.signalRec, width: 1)
                    : null,
              ),
              child: WorkspaceLeftSidebar(
                controller: controller,
                session: _session,
                l10n: l10n,
                onOpenVault: _pickVaultFolder,
                onOpenInNewTab: (path) => _openNoteInNewTab(path),
                onOpenToRight: (path) => _openNoteToRight(path),
                isModuleEnabled: _isModuleVisible,
                extraPanels: _modules.sidebarPanelsFor(SidebarSide.left),
              ),
            ),
          ),
        ),
        if (state.leftSidebarVisible)
          WorkspaceResizeHandle(
            onDrag: (dx) => _session.setLeftWidth(state.leftSidebarWidth + dx),
            onDoubleTap: () => _session.setLeftWidth(260),
          ),
        Expanded(child: mainWithFilters),
        if (state.rightSidebarVisible)
          WorkspaceResizeHandle(
            onDrag: (dx) =>
                _session.setRightWidth(state.rightSidebarWidth - dx),
            onDoubleTap: () => _session.setRightWidth(280),
          ),
        AnimatedSidebarHost(
          visible: state.rightSidebarVisible,
          width: state.rightSidebarWidth,
          reducedMotion: controller.reducedMotion,
          fromRight: true,
          child: DragTarget<Object>(
            onWillAcceptWithDetails: (details) =>
                _draggedNotePath(details.data) != null,
            onAcceptWithDetails: (details) {
              final path = _draggedNotePath(details.data);
              if (path != null) _session.setPinnedSidebarNote(path);
            },
            builder: (context, candidates, rejected) => Container(
              decoration: BoxDecoration(
                border: candidates.isNotEmpty
                    ? Border.all(color: AppTokens.signalRec, width: 1)
                    : null,
              ),
              child: WorkspaceRightSidebar(
                controller: controller,
                session: _session,
                l10n: l10n,
                extraPanels: _modules.sidebarPanelsFor(SidebarSide.right),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWorkspacePane(
    WorkspaceController controller,
    AppLocalizations l10n,
    _LayoutTier tier,
    WorkspacePaneLeafV2 leaf,
    bool isActivePane,
  ) {
    final tab = leaf.activeTab;
    final isFirstLeaf = _session.state.leaves.first.id == leaf.id;
    return DragTarget<WorkspaceTabDragData>(
      onWillAcceptWithDetails: (details) => details.data.paneId != leaf.id,
      onAcceptWithDetails: (details) {
        _session.moveTab(details.data.paneId, details.data.tabId, leaf.id);
      },
      builder: (context, candidates, rejected) {
        return Container(
          decoration: BoxDecoration(
            color: AppTokens.canvas,
            border: candidates.isNotEmpty
                ? Border.all(color: AppTokens.signalRec, width: 1.5)
                : null,
          ),
          child: Column(
            children: [
              WorkspaceTabStrip(
                session: _session,
                leaf: leaf,
                isActivePane: isActivePane,
                l10n: l10n,
                onActivate: (tab) => _activateWorkspaceTab(leaf, tab),
                onClose: (tab) => _closeWorkspaceTab(leaf, tab),
                onNewTab: _openNoteTab,
                leading: isFirstLeaf
                    ? Padding(
                        padding: const EdgeInsets.only(right: AppTokens.space1),
                        child: _buildTopLeftPill(
                          controller,
                          l10n: l10n,
                          tier: tier,
                        ),
                      )
                    : null,
                trailing: isActivePane
                    ? Padding(
                        padding: const EdgeInsets.only(left: AppTokens.space1),
                        child: _buildTopRightPill(controller, l10n: l10n),
                      )
                    : null,
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () {
                    if (!isActivePane) {
                      _session.focusPane(leaf.id);
                      _syncFocusedPaneNote(leaf);
                    }
                  },
                  child: leaf.stacked && leaf.tabs.length > 1
                      ? _StackedTabsPageView(
                          key: ValueKey('stacked-${leaf.id}'),
                          activeIndex: leaf.tabs
                              .indexWhere((t) => t.id == leaf.activeTabId)
                              .clamp(0, leaf.tabs.length - 1),
                          onPageChanged: (index) {
                            if (index < 0 || index >= leaf.tabs.length) return;
                            final target = leaf.tabs[index];
                            if (target.id != leaf.activeTabId) {
                              unawaited(_activateWorkspaceTab(leaf, target));
                            }
                          },
                          children: [
                            for (final stackedTab in leaf.tabs)
                              _buildTabContent(
                                controller,
                                l10n,
                                tier,
                                stackedTab,
                                isActivePane:
                                    isActivePane &&
                                    stackedTab.id == leaf.activeTabId,
                              ),
                          ],
                        )
                      : AnimatedSwitcher(
                          duration: AppTokens.duration(
                            AppTokens.motionMicro,
                            reducedMotion: controller.reducedMotion,
                          ),
                          switchInCurve: AppTokens.curveStandard,
                          child: KeyedSubtree(
                            key: ValueKey<String>(
                              'kind-${tab?.kind.name ?? 'empty'}',
                            ),
                            child: _buildTabContent(
                              controller,
                              l10n,
                              tier,
                              tab,
                              isActivePane: isActivePane,
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _syncFocusedPaneNote(WorkspacePaneLeafV2 leaf) {
    final tab = leaf.activeTab;
    if (tab?.kind != WorkspaceViewKind.note) return;
    final path = tab?.notePath ?? '';
    if (path.isEmpty) return;
    _syncingNoteTab = true;
    try {
      unawaited(widget.controller.openNoteByPath(path, openDrawer: true));
    } finally {
      _syncingNoteTab = false;
    }
  }

  Widget _buildTabContent(
    WorkspaceController controller,
    AppLocalizations l10n,
    _LayoutTier tier,
    WorkspaceTabV2? tab, {
    bool isActivePane = true,
  }) {
    if (tab == null) {
      return Center(
        child: Text(
          l10n.paneEmpty,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkMuted,
          ),
        ),
      );
    }
    final customView = _modules.viewType(tab.kind.name);
    if (customView != null) {
      return customView.builder(context, l10n, tab.notePath);
    }
    switch (tab.kind) {
      case WorkspaceViewKind.graph:
        return _buildCanvasStage(controller, l10n: l10n, tier: tier);
      case WorkspaceViewKind.note:
        if (!isActivePane) {
          return _InactiveNotePreview(
            controller: controller,
            relativePath: tab.notePath ?? '',
          );
        }
        return NoteDrawer(
          key: _noteDrawerKey,
          controller: controller,
          width: double.infinity,
          isExpanded: _noteExpanded,
          onToggleExpand: () => setState(() => _noteExpanded = !_noteExpanded),
          tabId: tab.id,
          tabStateStore: _tabStates,
        );
      case WorkspaceViewKind.search:
        return WorkspaceSearchSidebar(controller: controller, l10n: l10n);
      case WorkspaceViewKind.bookmarks:
        return WorkspaceBookmarksSidebar(controller: controller, l10n: l10n);
      case WorkspaceViewKind.relationQuery:
        return RelationQueryOverlay(
          controller: controller,
          onClose: () => _session.activateTab(
            _session.state.activeLeaf.id,
            _session.state.activeLeaf.tabs.first.id,
          ),
        );
      case WorkspaceViewKind.plugin:
        final pluginView = _modules.viewType('plugin:${tab.viewKey ?? ''}');
        if (pluginView != null) {
          return pluginView.builder(context, l10n, tab.viewKey);
        }
        return Center(
          child: Text(
            l10n.panelEmpty,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkMuted,
            ),
          ),
        );
    }
  }

  void _historyMove(int delta) {
    final next = _historyIndex + delta;
    if (next < 0 || next >= _historyPaths.length) return;
    _historyIndex = next;
    final path = _historyPaths[next];
    _navigatingHistory = true;
    controllerHistoryOpen(path).whenComplete(() => _navigatingHistory = false);
  }

  Future<void> controllerHistoryOpen(String path) =>
      widget.controller.openNoteByPath(path, openDrawer: true);

  Future<void> _openTabSwitcherSheet(AppLocalizations l10n) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTokens.overlay,
      isScrollControlled: true,
      builder: (context) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.72,
            ),
            child: ListenableBuilder(
              listenable: Listenable.merge([widget.controller, _session]),
              builder: (context, _) {
                final leaves = _session.state.leaves.toList();
                final tabs = <({WorkspacePaneLeafV2 leaf, WorkspaceTabV2 tab})>[
                  for (final leaf in leaves)
                    for (final tab in leaf.tabs) (leaf: leaf, tab: tab),
                ];
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppTokens.space4,
                        AppTokens.space3,
                        AppTokens.space2,
                        AppTokens.space2,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.tabsTitle,
                              style: AppTheme.ui(
                                size: AppTokens.textSection,
                                weight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: l10n.newTab,
                            iconSize: 16,
                            onPressed: () {
                              Navigator.of(context).pop();
                              _openNoteTab();
                            },
                            icon: const Icon(LucideIcons.plus),
                          ),
                          IconButton(
                            tooltip: l10n.close,
                            iconSize: 16,
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(LucideIcons.x),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final item in tabs)
                            ListTile(
                              dense: true,
                              leading: Icon(
                                workspaceViewIcon(item.tab),
                                size: 16,
                                color: AppTokens.inkSecondary,
                              ),
                              title: Text(
                                workspaceViewTitle(l10n, item.tab),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.ui(size: AppTokens.textMeta),
                              ),
                              selected: item.tab.id == item.leaf.activeTabId,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: item.tab.pinned
                                        ? l10n.tabMenuUnpin
                                        : l10n.tabMenuPin,
                                    iconSize: 14,
                                    onPressed: () {
                                      _session.togglePin(
                                        item.leaf.id,
                                        item.tab.id,
                                      );
                                    },
                                    icon: Icon(
                                      item.tab.pinned
                                          ? LucideIcons.bookmarkCheck
                                          : LucideIcons.bookmark,
                                      size: 14,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: l10n.closeTab,
                                    iconSize: 14,
                                    onPressed: () {
                                      unawaited(
                                        _closeWorkspaceTab(item.leaf, item.tab),
                                      );
                                    },
                                    icon: const Icon(LucideIcons.x, size: 14),
                                  ),
                                ],
                              ),
                              onTap: () async {
                                Navigator.of(context).pop();
                                await _activateWorkspaceTab(
                                  item.leaf,
                                  item.tab,
                                );
                                if (item.tab.kind == WorkspaceViewKind.note) {
                                  widget.controller.setDrawerOpen(true);
                                } else if (item.tab.kind ==
                                    WorkspaceViewKind.graph) {
                                  widget.controller.setDrawerOpen(false);
                                }
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildMobileEditorToolbar(
    WorkspaceController controller,
    AppLocalizations l10n,
  ) {
    Widget action(IconData icon, String tooltip, VoidCallback onTap) {
      return Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 16, color: AppTokens.inkSecondary),
          ),
        ),
      );
    }

    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(top: BorderSide(color: AppTokens.border, width: 1)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          action(
            LucideIcons.link2,
            l10n.quickLinkButton,
            () => _noteDrawerKey.currentState?.toolbarInsertLink(),
          ),
          action(
            LucideIcons.check,
            l10n.slashTaskList,
            () => _noteDrawerKey.currentState?.toolbarInsertTask(),
          ),
          action(
            LucideIcons.fileText,
            l10n.slashCallout,
            () => _noteDrawerKey.currentState?.toolbarInsertCallout(),
          ),
          action(
            LucideIcons.pencil,
            l10n.mobileEditorBold,
            () => _noteDrawerKey.currentState?.toolbarInsertBold(),
          ),
          action(
            LucideIcons.terminal,
            l10n.ribbonCommands,
            () => controller.openOverlay(WorkspaceOverlay.commandPalette),
          ),
          action(
            LucideIcons.code,
            l10n.mobileToggleMode,
            () => _noteDrawerKey.currentState?.toolbarToggleMode(),
          ),
          action(
            LucideIcons.search,
            l10n.mobileFind,
            () => _noteDrawerKey.currentState?.toolbarOpenFind(),
          ),
          action(
            LucideIcons.undo2,
            l10n.undoLabel,
            () => _noteDrawerKey.currentState?.toolbarUndo(),
          ),
          action(
            LucideIcons.redo2,
            l10n.redoLabel,
            () => _noteDrawerKey.currentState?.toolbarRedo(),
          ),
        ],
      ),
    );
  }

  Widget _buildPhoneChrome(
    WorkspaceController controller,
    AppLocalizations l10n,
    Widget content,
  ) {
    final state = _session.state;
    final canBack = _historyIndex > 0;
    final canForward =
        _historyIndex >= 0 && _historyIndex < _historyPaths.length - 1;
    final headerTitle =
        controller.isDrawerOpen && controller.selectedNode != null
        ? controller.selectedNode!.label
        : 'Graphink';
    final body = Column(
      children: [
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space1),
          decoration: BoxDecoration(
            color: AppTokens.surface,
            border: Border(
              bottom: BorderSide(color: AppTokens.border, width: 1),
            ),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: l10n.toggleLeftSidebar,
                iconSize: 19,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                onPressed: () {
                  final next = !state.leftSidebarVisible;
                  _session.toggleLeftSidebar(visible: next);
                  _lastControllerSidebarOpen = next;
                  controller.setSidebarOpen(next);
                },
                icon: const Icon(LucideIcons.layoutPanelLeft),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space1,
                  ),
                  child: Text(
                    headerTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppTheme.ui(
                      size: AppTokens.textBody,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.searchTooltip,
                iconSize: 18,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                onPressed: () {
                  setState(() => _mobileSearchOpen = true);
                  _searchFocusNode.requestFocus();
                },
                icon: const Icon(LucideIcons.search),
              ),
              PopupMenuButton<String>(
                tooltip: l10n.mobileMore,
                padding: EdgeInsets.zero,
                iconSize: 19,
                onSelected: (action) {
                  switch (action) {
                    case 'new':
                      _showNewNoteDialog();
                    case 'quick':
                      controller.openOverlay(WorkspaceOverlay.quickSwitcher);
                    case 'search':
                      controller.openOverlay(WorkspaceOverlay.globalSearch);
                    case 'commands':
                      controller.openOverlay(WorkspaceOverlay.commandPalette);
                    case 'graph':
                      _session.openOrFocusView(WorkspaceViewKind.graph);
                      controller.setDrawerOpen(false);
                    case 'settings':
                      controller.openOverlay(WorkspaceOverlay.settings);
                    case 'vault':
                      controller.openOverlay(WorkspaceOverlay.vaultManager);
                    case 'layouts':
                      controller.openOverlay(WorkspaceOverlay.workspace);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'new',
                    child: Text(l10n.newNoteDialogTitle),
                  ),
                  PopupMenuItem(
                    value: 'quick',
                    child: Text(l10n.quickSwitcherTitle),
                  ),
                  PopupMenuItem(
                    value: 'search',
                    child: Text(l10n.globalSearchTitle),
                  ),
                  PopupMenuItem(
                    value: 'commands',
                    child: Text(l10n.commandPaletteTitle),
                  ),
                  PopupMenuItem(value: 'graph', child: Text(l10n.ribbonGraph)),
                  const PopupMenuDivider(height: 1),
                  PopupMenuItem(
                    value: 'layouts',
                    child: Text(l10n.workspaceLayoutsTitle),
                  ),
                  PopupMenuItem(
                    value: 'vault',
                    child: Text(l10n.vaultManagerTitle),
                  ),
                  PopupMenuItem(
                    value: 'settings',
                    child: Text(l10n.settingsTitle),
                  ),
                ],
              ),
              IconButton(
                tooltip: l10n.toggleRightSidebar,
                iconSize: 19,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                onPressed: () => _session.toggleRightSidebar(),
                icon: const Icon(LucideIcons.panelRight),
              ),
            ],
          ),
        ),
        Expanded(child: content),
        AnimatedSwitcher(
          duration: AppTokens.duration(
            AppTokens.motionMicro,
            reducedMotion: controller.reducedMotion,
          ),
          switchInCurve: AppTokens.curveStandard,
          child: controller.isEditing
              ? KeyedSubtree(
                  key: const ValueKey<String>('mobile_editor_toolbar'),
                  child: _buildMobileEditorToolbar(controller, l10n),
                )
              : Container(
                  key: const ValueKey<String>('mobile_nav_bar'),
                  height: 50,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTokens.surface,
                    border: Border(
                      top: BorderSide(color: AppTokens.border, width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: l10n.mobileTabs,
                        iconSize: 18,
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                        onPressed: () => _openTabSwitcherSheet(l10n),
                        icon: const Icon(LucideIcons.files),
                      ),
                      IconButton(
                        tooltip: l10n.mobileBack,
                        iconSize: 18,
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                        onPressed: canBack ? () => _historyMove(-1) : null,
                        icon: const Icon(LucideIcons.arrowLeft),
                      ),
                      IconButton(
                        tooltip: l10n.mobileForward,
                        iconSize: 18,
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                        onPressed: canForward ? () => _historyMove(1) : null,
                        icon: const Icon(LucideIcons.arrowRight),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: l10n.quickSwitcherTitle,
                        iconSize: 18,
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                        onPressed: () => controller.openOverlay(
                          WorkspaceOverlay.quickSwitcher,
                        ),
                        icon: const Icon(LucideIcons.zap),
                      ),
                      IconButton(
                        tooltip: l10n.ribbonSearch,
                        iconSize: 18,
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                        onPressed: () => controller.openOverlay(
                          WorkspaceOverlay.globalSearch,
                        ),
                        icon: const Icon(LucideIcons.search),
                      ),
                      IconButton(
                        tooltip: l10n.newNoteDialogTitle,
                        iconSize: 18,
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                        onPressed: _showNewNoteDialog,
                        icon: const Icon(LucideIcons.filePlus),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );

    final width = MediaQuery.sizeOf(context).width;
    final drawerWidth = width < 260
        ? width
        : (width * 0.84).clamp(260.0, 360.0);
    return Listener(
      onPointerDown: (event) {
        if (event.position.dx <= 24) {
          _swipeFromLeft = true;
          _swipeStartX = event.position.dx;
          _swipeDx = 0;
        } else if (event.position.dx >= width - 24) {
          _swipeFromLeft = false;
          _swipeStartX = event.position.dx;
          _swipeDx = 0;
        }
      },
      onPointerMove: (event) {
        if (_swipeStartX != null) {
          _swipeDx = event.position.dx - _swipeStartX!;
        }
      },
      onPointerUp: (_) {
        if (_swipeStartX != null) {
          if (_swipeDx > 60) {
            if (_swipeFromLeft) {
              _session.toggleLeftSidebar(visible: true);
              _lastControllerSidebarOpen = true;
              controller.setSidebarOpen(true);
            } else {
              _session.toggleRightSidebar(visible: false);
            }
          } else if (_swipeDx < -60) {
            if (_swipeFromLeft) {
              _session.toggleLeftSidebar(visible: false);
              _lastControllerSidebarOpen = false;
              controller.setSidebarOpen(false);
            } else {
              _session.toggleRightSidebar(visible: true);
            }
          }
        }
        _swipeStartX = null;
        _swipeDx = 0;
      },
      onPointerCancel: (_) {
        _swipeStartX = null;
        _swipeDx = 0;
      },
      child: Stack(
        children: [
          Positioned.fill(child: body),
          Positioned.fill(
            child: AnimatedEdgeDrawer(
              visible: state.leftSidebarVisible,
              alignment: Alignment.centerLeft,
              beginOffset: const Offset(-1, 0),
              reducedMotion: controller.reducedMotion,
              onDismiss: () {
                _session.toggleLeftSidebar(visible: false);
                _lastControllerSidebarOpen = false;
                controller.setSidebarOpen(false);
              },
              child: SizedBox(
                width: drawerWidth,
                child: SafeArea(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(AppTokens.radiusMd),
                    ),
                    child: WorkspaceLeftSidebar(
                      controller: controller,
                      session: _session,
                      l10n: l10n,
                      onOpenVault: _pickVaultFolder,
                      onOpenInNewTab: (path) => _openNoteInNewTab(path),
                      onOpenToRight: (path) => _openNoteToRight(path),
                      isModuleEnabled: _isModuleVisible,
                      extraPanels: _modules.sidebarPanelsFor(SidebarSide.left),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: AnimatedEdgeDrawer(
              visible: state.rightSidebarVisible,
              alignment: Alignment.centerRight,
              beginOffset: const Offset(1, 0),
              reducedMotion: controller.reducedMotion,
              onDismiss: () => _session.toggleRightSidebar(visible: false),
              child: SizedBox(
                width: drawerWidth,
                child: SafeArea(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(AppTokens.radiusMd),
                    ),
                    child: WorkspaceRightSidebar(
                      controller: controller,
                      session: _session,
                      l10n: l10n,
                      extraPanels: _modules.sidebarPanelsFor(SidebarSide.right),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _silentUpdateCheck() async {
    try {
      final result = await _updater.checkForUpdates();
      if (mounted && result.hasUpdate) {
        setState(() => _availableUpdate = result);
      }
    } catch (_) {
      // Background update checks fail silently when offline.
    }
  }

  Future<void> _openUpdateDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) =>
          UpdateDialog(updater: _updater, initialCheck: _availableUpdate),
    );
  }

  @override
  void dispose() {
    _pluginEventDebounce?.cancel();
    widget.controller.removeListener(_onControllerChanged);
    _session.dispose();
    unawaited(_deepLinkSubscription?.cancel());
    unawaited(_modules.unloadAll());
    _searchController.dispose();
    _searchFocusNode.dispose();
    if (_ownsUpdater) {
      _updater.dispose();
    }
    super.dispose();
  }

  Future<void> _createNoteFromTemplate(NoteDocument template) async {
    final l10n = AppLocalizations.of(context)!;
    final titleController = TextEditingController(text: template.title);
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.newNoteDialogTitle),
        content: TextField(
          controller: titleController,
          autofocus: true,
          decoration: InputDecoration(labelText: l10n.nameLabel),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(titleController.text),
            child: Text(l10n.create),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 500),
      titleController.dispose,
    );
    if (title == null || title.trim().isEmpty) return;
    final content = widget.controller.renderTemplate(
      template.rawContent,
      title: title.trim(),
    );
    widget.controller.closeOverlay();
    await widget.controller.createNote(
      title: title.trim(),
      folder: widget.controller.defaultNewNoteFolder,
      initialBody: content,
    );
  }

  _LayoutTier _tierForWidth(double width) {
    if (width < 600) return _LayoutTier.phone;
    if (width < 960) return _LayoutTier.tablet;
    return _LayoutTier.desktop;
  }

  bool get _isTypingInTextField {
    final primary = FocusManager.instance.primaryFocus;
    final context = primary?.context;
    if (context == null) return false;
    return context.widget is EditableText ||
        context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  Future<void> _pickVaultFolder() async {
    final l10n = AppLocalizations.of(context)!;
    await MobileVaultStorage.ensureStorageAccess();
    final selectedDir = await getDirectoryPath(
      confirmButtonText: l10n.openFolder,
    );
    if (selectedDir != null && selectedDir.isNotEmpty) {
      final resolved = await MobileVaultStorage.resolveVaultPath(selectedDir);
      await widget.controller.openVaultDirectory(resolved);
    }
  }

  Future<void> _showNewNoteDialog() async {
    final controller = widget.controller;
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _NewNoteDialog(
        availableFolders: controller.availableFolders,
        initialFolder: controller.defaultNewNoteFolder,
      ),
    );

    if (result != null && result.$1.trim().isNotEmpty) {
      await controller.createNote(title: result.$1, folder: result.$2);
    }
  }

  String _studyModeLabel(AppLocalizations l10n, OcclusionMode mode) =>
      switch (mode) {
        OcclusionMode.off => l10n.studyModeOff,
        OcclusionMode.nodeLabels => l10n.studyModeHideTitles,
        OcclusionMode.relationLabels => l10n.studyModeHideLinks,
        OcclusionMode.both => l10n.studyModeHideAll,
      };

  bool _hasActiveFilterOrMode(WorkspaceController controller) {
    return controller.viewMode == GraphViewMode.lens ||
        controller.occlusionMode != OcclusionMode.off ||
        controller.isLinkMode ||
        controller.activeRelationTypes.isNotEmpty ||
        !controller.showUntypedLinks ||
        controller.activeTag != null ||
        controller.activeFolder != null ||
        controller.excludedFolders.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.controller,
        _modules,
        _session,
      ]),
      builder: (context, _) {
        final controller = widget.controller;
        final size = MediaQuery.sizeOf(context);
        final tier = _tierForWidth(size.width);
        final shortcuts = <ShortcutActivator, VoidCallback>{
          ..._modules.keybindings.buildBindings(_modules.commands),
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
            if (tier == _LayoutTier.phone && !_mobileSearchOpen) {
              setState(() => _mobileSearchOpen = true);
            }
            _searchFocusNode.requestFocus();
          },
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () {
            if (tier == _LayoutTier.phone && !_mobileSearchOpen) {
              setState(() => _mobileSearchOpen = true);
            }
            _searchFocusNode.requestFocus();
          },
          const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
            _showNewNoteDialog();
          },
          const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () {
            _showNewNoteDialog();
          },
          const SingleActivator(LogicalKeyboardKey.keyF): () {
            if (!_isTypingInTextField) controller.requestFitToView();
          },
          const SingleActivator(LogicalKeyboardKey.keyR): () {
            if (!_isTypingInTextField) controller.cycleOcclusionMode();
          },
          const SingleActivator(LogicalKeyboardKey.keyL): () {
            if (!_isTypingInTextField) controller.toggleLinkMode();
          },
          const SingleActivator(LogicalKeyboardKey.space): () {
            if (!_isTypingInTextField) {
              controller.setViewMode(
                controller.viewMode == GraphViewMode.network
                    ? GraphViewMode.lens
                    : GraphViewMode.network,
              );
            }
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (controller.overlay != WorkspaceOverlay.none) {
              controller.closeOverlay();
            } else if (controller.isEditing) {
              controller.setEditing(false);
            } else if (_isFiltersOpen) {
              setState(() => _isFiltersOpen = false);
            } else if (_mobileSearchOpen || controller.searchQuery.isNotEmpty) {
              _searchController.clear();
              controller.setSearchQuery('');
              _searchFocusNode.unfocus();
              if (_mobileSearchOpen) {
                setState(() => _mobileSearchOpen = false);
              }
            } else if (controller.isDrawerOpen) {
              controller.toggleDrawer();
            } else if (controller.selectedNodeId != null) {
              controller.selectNode(null, openDrawer: false);
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyT, control: true): () {
            _openNoteTab();
          },
          const SingleActivator(LogicalKeyboardKey.keyT, meta: true): () {
            _openNoteTab();
          },
          const SingleActivator(LogicalKeyboardKey.keyE, control: true): () {
            if (controller.overlay == WorkspaceOverlay.none) {
              controller.toggleEditing();
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyE, meta: true): () {
            if (controller.overlay == WorkspaceOverlay.none) {
              controller.toggleEditing();
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyW, control: true): () {
            final leaf = _session.state.activeLeaf;
            final tab = leaf.activeTab;
            if (tab != null) {
              unawaited(_closeWorkspaceTab(leaf, tab));
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyW, meta: true): () {
            final leaf = _session.state.activeLeaf;
            final tab = leaf.activeTab;
            if (tab != null) {
              unawaited(_closeWorkspaceTab(leaf, tab));
            }
          },
          const SingleActivator(LogicalKeyboardKey.tab, control: true): () {
            _cycleActivePaneTab(1);
          },
          const SingleActivator(
            LogicalKeyboardKey.tab,
            control: true,
            shift: true,
          ): () {
            _cycleActivePaneTab(-1);
          },
        };

        Widget content = _buildRootLayout(controller, l10n: l10n, tier: tier);
        if (tier != _LayoutTier.desktop) {
          content = _buildPhoneChrome(controller, l10n, content);
        }

        final app = MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(controller.fontScale)),
          child: CallbackShortcuts(
            bindings: shortcuts,
            child: PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, result) {
                if (didPop) return;
                _handleBack(controller);
              },
              child: Focus(
                autofocus: true,
                child: Scaffold(
                  backgroundColor: AppTokens.canvas,
                  body: SafeArea(child: content),
                ),
              ),
            ),
          ),
        );
        return _buildOverlayStack(app, controller: controller, l10n: l10n);
      },
    );
  }

  void _handleBack(WorkspaceController controller) {
    if (controller.overlay != WorkspaceOverlay.none) {
      controller.closeOverlay();
    } else if (_session.state.rightSidebarVisible) {
      _session.toggleRightSidebar(visible: false);
    } else if (_session.state.leftSidebarVisible || controller.isSidebarOpen) {
      _session.toggleLeftSidebar(visible: false);
      _lastControllerSidebarOpen = false;
      controller.setSidebarOpen(false);
    } else if (_isFiltersOpen) {
      setState(() => _isFiltersOpen = false);
    } else if (_mobileSearchOpen) {
      setState(() => _mobileSearchOpen = false);
    } else if (controller.isDrawerOpen) {
      controller.toggleDrawer();
    } else if (controller.selectedNodeId != null) {
      controller.selectNode(null, openDrawer: false);
    } else {
      SystemNavigator.pop();
    }
  }

  Widget _buildOverlayStack(
    Widget base, {
    required WorkspaceController controller,
    required AppLocalizations l10n,
  }) {
    final overlay = controller.overlay;
    Widget? panel;
    switch (overlay) {
      case WorkspaceOverlay.quickSwitcher:
        panel = QuickSwitcherOverlay(
          key: const ValueKey<String>('overlay_quick_switcher'),
          controller: controller,
          onClose: controller.closeOverlay,
          onOpenInNewTab: (path) => unawaited(_openNoteInNewTab(path)),
          onOpenToRight: (path) => unawaited(_openNoteToRight(path)),
        );
      case WorkspaceOverlay.commandPalette:
        panel = CommandPaletteOverlay(
          key: const ValueKey<String>('overlay_command_palette'),
          registry: _modules,
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.globalSearch:
        panel = GlobalSearchOverlay(
          key: const ValueKey<String>('overlay_global_search'),
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.contextPanel:
        panel = ContextPanelOverlay(
          key: const ValueKey<String>('overlay_context_panel'),
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.settings:
        panel = SettingsOverlay(
          key: const ValueKey<String>('overlay_settings'),
          controller: controller,
          registry: _modules,
          onClose: controller.closeOverlay,
          onOpenVault: _pickVaultFolder,
          onReloadVault: controller.reloadCurrentVault,
        );
      case WorkspaceOverlay.templates:
        panel = TemplateChooserOverlay(
          key: const ValueKey<String>('overlay_templates'),
          controller: controller,
          onChoose: _createNoteFromTemplate,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.bookmarks:
        panel = BookmarksOverlay(
          key: const ValueKey<String>('overlay_bookmarks'),
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.workspace:
        panel = WorkspaceLayoutsOverlay(
          key: const ValueKey<String>('overlay_workspace'),
          controller: controller,
          session: _session,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.plugins:
        panel = PluginManagerOverlay(
          key: const ValueKey<String>('overlay_plugins'),
          controller: controller,
          onClose: controller.closeOverlay,
          onPluginsChanged: () => unawaited(_syncPluginCommands()),
        );
      case WorkspaceOverlay.relationQuery:
        panel = RelationQueryOverlay(
          key: const ValueKey<String>('overlay_relation_query'),
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.vaultManager:
        panel = VaultManagerOverlay(
          key: const ValueKey<String>('overlay_vault_manager'),
          controller: controller,
          onClose: controller.closeOverlay,
          onOpenVault: _pickVaultFolder,
        );
      case WorkspaceOverlay.none:
        panel = null;
    }
    return Stack(
      children: [
        Positioned.fill(child: base),
        Positioned.fill(
          child: AnimatedOverlayTransition(
            visible: panel != null,
            reducedMotion: controller.reducedMotion,
            onDismiss: controller.closeOverlay,
            child: panel == null
                ? null
                : SafeArea(
                    key: panel.key,
                    child: Padding(
                      padding: const EdgeInsets.all(AppTokens.space3),
                      child: panel,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildRootLayout(
    WorkspaceController controller, {
    required AppLocalizations l10n,
    required _LayoutTier tier,
  }) {
    final canvasStage = _buildCanvasStage(controller, l10n: l10n, tier: tier);

    if (tier == _LayoutTier.desktop) {
      return _buildDesktopWorkspace(controller, l10n: l10n, tier: tier);
    }

    if (tier == _LayoutTier.tablet) {
      return Stack(
        children: [
          Positioned.fill(child: canvasStage),
          Positioned.fill(
            child: AnimatedEdgeDrawer(
              visible: controller.isDrawerOpen,
              alignment: Alignment.centerRight,
              beginOffset: const Offset(1, 0),
              reducedMotion: controller.reducedMotion,
              onDismiss: controller.toggleDrawer,
              child: GestureDetector(
                onHorizontalDragEnd: (details) {
                  if ((details.primaryVelocity ?? 0) > 260) {
                    controller.toggleDrawer();
                  }
                },
                child: NoteDrawer(
                  key: _noteDrawerKey,
                  controller: controller,
                  width: _isDrawerExpanded ? 520 : 380,
                  isExpanded: _isDrawerExpanded,
                  onToggleExpand: () =>
                      setState(() => _isDrawerExpanded = !_isDrawerExpanded),
                ),
              ),
            ),
          ),
        ],
      );
    }

    // Phone layout: full-bleed canvas with Obsidian-style full-height animated
    // note view.
    return LayoutBuilder(
      builder: (context, constraints) {
        final factor = _isDrawerExpanded ? 1.0 : 0.94;
        final sheetHeight = (constraints.maxHeight * factor).clamp(
          260.0,
          constraints.maxHeight,
        );
        return Stack(
          children: [
            Positioned.fill(child: canvasStage),
            Positioned.fill(
              child: AnimatedEdgeDrawer(
                visible: controller.isDrawerOpen,
                alignment: Alignment.bottomCenter,
                beginOffset: const Offset(0, 1),
                reducedMotion: controller.reducedMotion,
                onDismiss: controller.toggleDrawer,
                child: SizedBox(
                  width: double.infinity,
                  height: sheetHeight,
                  child: GestureDetector(
                    onVerticalDragEnd: (details) {
                      final vy = details.primaryVelocity ?? 0;
                      if (vy > 280) {
                        if (_isDrawerExpanded) {
                          setState(() => _isDrawerExpanded = false);
                        } else {
                          controller.toggleDrawer();
                        }
                      } else if (vy < -280 && !_isDrawerExpanded) {
                        setState(() => _isDrawerExpanded = true);
                      }
                    },
                    child: NoteDrawer(
                      key: _noteDrawerKey,
                      controller: controller,
                      isBottomSheet: true,
                      isExpanded: _isDrawerExpanded,
                      onToggleExpand: () =>
                          setState(() => _isDrawerExpanded = !_isDrawerExpanded),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCanvasStage(
    WorkspaceController controller, {
    required AppLocalizations l10n,
    required _LayoutTier tier,
  }) {
    final isPhone = tier == _LayoutTier.phone;
    final hasActiveModes =
        (controller.viewMode == GraphViewMode.lens &&
            controller.selectedNode != null) ||
        controller.isLinkMode;

    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          children: [
            Positioned.fill(child: _buildCanvasContent(controller, l10n: l10n)),

            if (tier != _LayoutTier.desktop) ...[
              if (isPhone && _mobileSearchOpen)
                Positioned(
                  left: AppTokens.space3,
                  right: AppTokens.space3,
                  top: AppTokens.space3,
                  child: _buildPhoneSearchPill(controller, l10n: l10n),
                )
              else
                Positioned(
                  right: AppTokens.space3,
                  top: AppTokens.space3,
                  child: _buildTopRightPill(controller, l10n: l10n),
                ),

              Positioned(
                left: AppTokens.space3,
                right: AppTokens.space3,
                top: 56,
                child: AnimatedPopoverCard(
                  visible: hasActiveModes,
                  reducedMotion: controller.reducedMotion,
                  child: _buildActiveModeBadges(controller, l10n: l10n),
                ),
              ),

              Positioned(
                right: AppTokens.space3,
                top: 56,
                child: AnimatedPopoverCard(
                  visible: _isFiltersOpen,
                  reducedMotion: controller.reducedMotion,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isPhone
                          ? (constraints.maxWidth - AppTokens.space6).clamp(
                              220.0,
                              310.0,
                            )
                          : 292,
                      maxHeight: (constraints.maxHeight - 104).clamp(
                        160.0,
                        520.0,
                      ),
                    ),
                    child: _buildFiltersPopover(controller, l10n: l10n),
                  ),
                ),
              ),
            ],

            if (!isPhone && controller.graph.nodeCount > 0)
              Positioned(
                right: AppTokens.space4,
                bottom: AppTokens.space4,
                child: _buildBottomRightPill(controller, l10n: l10n),
              ),
          ],
        );
      },
    );
  }

  Widget _buildCanvasContent(
    WorkspaceController controller, {
    required AppLocalizations l10n,
  }) {
    if (controller.isLoading) {
      return _buildStateBox(
        icon: LucideIcons.loaderCircle,
        title: l10n.loadingTitle,
        detail: l10n.loadingDetail,
      );
    }

    if (controller.errorMessage != null) {
      return _buildStateBox(
        icon: LucideIcons.triangleAlert,
        title: l10n.errorTitle,
        detail: controller.errorMessage!,
        isError: true,
        actionLabel: l10n.loadDemoNotes,
        onAction: controller.loadSampleVault,
      );
    }

    if (controller.graph.nodeCount == 0) {
      return _buildStateBox(
        icon: LucideIcons.fileQuestion,
        title: l10n.emptyTitle,
        detail: l10n.emptyDetail,
        actionLabel: l10n.loadDemoNotes,
        onAction: controller.loadSampleVault,
      );
    }

    return GraphCanvas(
      controller: controller,
      enableAmbientMotion:
          widget.enableAmbientMotion && !controller.reducedMotion,
    );
  }

  Widget _buildTopLeftPill(
    WorkspaceController controller, {
    required AppLocalizations l10n,
    required _LayoutTier tier,
  }) {
    final isPhone = tier == _LayoutTier.phone;
    final hasUpdate = _availableUpdate?.hasUpdate == true;
    final currentLocaleCode = controller.locale?.languageCode;

    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: AppTokens.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PopupMenuButton<Object>(
            tooltip: l10n.menuTooltip,
            offset: const Offset(0, 42),
            color: AppTokens.overlay,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              side: BorderSide(color: AppTokens.borderStrong, width: 1),
            ),
            onSelected: (action) {
              if (action is _OpenRecentVault) {
                controller.openVaultDirectory(action.path);
                return;
              }
              switch (action) {
                case _VaultMenuAction.openVault:
                  _pickVaultFolder();
                case _VaultMenuAction.reloadVault:
                  controller.reloadCurrentVault();
                case _VaultMenuAction.loadDemo:
                  controller.loadSampleVault();
                case _VaultMenuAction.languageSystem:
                  controller.setLocale(null);
                case _VaultMenuAction.languageTurkish:
                  controller.setLocale(const Locale('tr'));
                case _VaultMenuAction.languageEnglish:
                  controller.setLocale(const Locale('en'));
                case _VaultMenuAction.checkUpdates:
                  _openUpdateDialog();
                case _VaultMenuAction.toggleFiles:
                  controller.toggleSidebar();
                case _VaultMenuAction.quickSwitcher:
                  controller.openOverlay(WorkspaceOverlay.quickSwitcher);
                case _VaultMenuAction.globalSearch:
                  controller.openOverlay(WorkspaceOverlay.globalSearch);
                case _VaultMenuAction.commandPalette:
                  controller.openOverlay(WorkspaceOverlay.commandPalette);
                case _VaultMenuAction.contextPanel:
                  controller.openOverlay(WorkspaceOverlay.contextPanel);
                case _VaultMenuAction.workspace:
                  controller.openOverlay(WorkspaceOverlay.workspace);
                case _VaultMenuAction.settings:
                  controller.openOverlay(WorkspaceOverlay.settings);
                case _VaultMenuAction.plugins:
                  controller.openOverlay(WorkspaceOverlay.plugins);
                case _VaultMenuAction.relationQuery:
                  controller.openOverlay(WorkspaceOverlay.relationQuery);
                case _VaultMenuAction.vaultManager:
                  controller.openOverlay(WorkspaceOverlay.vaultManager);
              }
            },
            itemBuilder: (context) {
              final recentPaths = controller.recentVaultPaths
                  .where((rp) => rp != controller.snapshot.rootPath)
                  .toList(growable: false);
              return <PopupMenuEntry<Object>>[
                PopupMenuItem<Object>(
                  enabled: false,
                  height: 30,
                  child: Text(
                    controller.snapshot.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w500,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
                const PopupMenuDivider(height: 1),
                PopupMenuItem<Object>(
                  value: _VaultMenuAction.openVault,
                  height: 36,
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.folderOpen,
                        size: 14,
                        color: AppTokens.inkPrimary,
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Text(
                        l10n.openFolder,
                        style: AppTheme.ui(size: AppTokens.textMeta),
                      ),
                    ],
                  ),
                ),
                if (recentPaths.isNotEmpty) ...[
                  const PopupMenuDivider(height: 1),
                  PopupMenuItem<Object>(
                    enabled: false,
                    height: 26,
                    child: Text(
                      l10n.recentFolders,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                  for (final recent in recentPaths)
                    PopupMenuItem<Object>(
                      value: _OpenRecentVault(recent),
                      height: 34,
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.history,
                            size: 13,
                            color: AppTokens.inkMuted,
                          ),
                          const SizedBox(width: AppTokens.space2),
                          Expanded(
                            child: Text(
                              p.basename(recent).isEmpty
                                  ? recent
                                  : p.basename(recent),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.ui(
                                size: AppTokens.textMeta,
                                color: AppTokens.inkSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                if (!controller.snapshot.isSample) ...[
                  PopupMenuItem<Object>(
                    value: _VaultMenuAction.reloadVault,
                    height: 36,
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.refreshCw,
                          size: 14,
                          color: AppTokens.inkSecondary,
                        ),
                        const SizedBox(width: AppTokens.space2),
                        Text(
                          l10n.reloadFolder,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem<Object>(
                    value: _VaultMenuAction.loadDemo,
                    height: 36,
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.bookOpen,
                          size: 14,
                          color: AppTokens.inkSecondary,
                        ),
                        const SizedBox(width: AppTokens.space2),
                        Text(
                          l10n.loadDemoNotes,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                        ),
                      ],
                    ),
                  ),
                ],
                const PopupMenuDivider(height: 1),
                _buildActionMenuItem(
                  value: _VaultMenuAction.toggleFiles,
                  icon: LucideIcons.folderClosed,
                  label: l10n.filesTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.quickSwitcher,
                  icon: LucideIcons.zap,
                  label: l10n.quickSwitcherTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.globalSearch,
                  icon: LucideIcons.search,
                  label: l10n.globalSearchTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.commandPalette,
                  icon: LucideIcons.terminal,
                  label: l10n.commandPaletteTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.contextPanel,
                  icon: LucideIcons.panelRight,
                  label: l10n.contextPanelTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.workspace,
                  icon: LucideIcons.layoutPanelLeft,
                  label: l10n.workspaceTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.relationQuery,
                  icon: LucideIcons.table2,
                  label: l10n.relationQueryTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.vaultManager,
                  icon: LucideIcons.bookOpen,
                  label: l10n.vaultManagerTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.plugins,
                  icon: LucideIcons.puzzle,
                  label: l10n.pluginsTitle,
                ),
                _buildActionMenuItem(
                  value: _VaultMenuAction.settings,
                  icon: LucideIcons.settings,
                  label: l10n.settingsTitle,
                ),
                const PopupMenuDivider(height: 1),
                PopupMenuItem<Object>(
                  enabled: false,
                  height: 26,
                  child: Text(
                    l10n.language,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
                _buildLanguageMenuItem(
                  value: _VaultMenuAction.languageSystem,
                  label: l10n.languageSystem,
                  selected: currentLocaleCode == null,
                ),
                _buildLanguageMenuItem(
                  value: _VaultMenuAction.languageTurkish,
                  label: l10n.languageTurkish,
                  selected: currentLocaleCode == 'tr',
                ),
                _buildLanguageMenuItem(
                  value: _VaultMenuAction.languageEnglish,
                  label: l10n.languageEnglish,
                  selected: currentLocaleCode == 'en',
                ),
                const PopupMenuDivider(height: 1),
                PopupMenuItem<Object>(
                  value: _VaultMenuAction.checkUpdates,
                  height: 36,
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.download,
                        size: 14,
                        color: hasUpdate
                            ? AppTokens.signalRec
                            : AppTokens.inkSecondary,
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Text(
                        hasUpdate
                            ? l10n.updateAvailableTag(
                                _availableUpdate!.release!.tagName,
                              )
                            : l10n.checkForUpdates,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: hasUpdate
                              ? AppTokens.signalRec
                              : AppTokens.inkPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ];
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: AppTokens.signalRec,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Text(
                    l10n.appTitle,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w600,
                      color: AppTokens.inkPrimary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    LucideIcons.chevronDown,
                    size: 12,
                    color: AppTokens.inkMuted,
                  ),
                ],
              ),
            ),
          ),
          Container(width: 1, height: 22, color: AppTokens.border),
          if (isPhone)
            _FloatingIconAction(
              icon: LucideIcons.search,
              tooltip: l10n.searchTooltip,
              isHighlighted: controller.searchQuery.isNotEmpty,
              onPressed: () {
                setState(() => _mobileSearchOpen = true);
                _searchFocusNode.requestFocus();
              },
            )
          else
            SizedBox(
              width: tier == _LayoutTier.tablet ? 170 : 220,
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                onChanged: controller.setSearchQuery,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  hintText: l10n.searchHintShortcut,
                  hintStyle: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkMuted,
                  ),
                  filled: false,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2,
                    vertical: 9,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  prefixIcon: Icon(
                    LucideIcons.search,
                    size: 13,
                    color: AppTokens.inkMuted,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                  suffixIcon: controller.searchQuery.isEmpty
                      ? null
                      : InkWell(
                          onTap: () {
                            _searchController.clear();
                            controller.setSearchQuery('');
                          },
                          child: Icon(
                            LucideIcons.x,
                            size: 13,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  PopupMenuItem<Object> _buildActionMenuItem({
    required _VaultMenuAction value,
    required IconData icon,
    required String label,
  }) {
    return PopupMenuItem<Object>(
      value: value,
      height: 36,
      child: Row(
        children: [
          Icon(icon, size: 14, color: AppTokens.inkSecondary),
          const SizedBox(width: AppTokens.space2),
          Text(label, style: AppTheme.ui(size: AppTokens.textMeta)),
        ],
      ),
    );
  }

  PopupMenuItem<Object> _buildLanguageMenuItem({
    required _VaultMenuAction value,
    required String label,
    required bool selected,
  }) {
    return PopupMenuItem<Object>(
      value: value,
      height: 32,
      child: Row(
        children: [
          SizedBox(
            width: 14,
            child: selected
                ? Icon(
                    LucideIcons.check,
                    size: 13,
                    color: AppTokens.inkPrimary,
                  )
                : null,
          ),
          const SizedBox(width: AppTokens.space2),
          Text(
            label,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              weight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? AppTokens.inkPrimary : AppTokens.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhoneSearchPill(
    WorkspaceController controller, {
    required AppLocalizations l10n,
  }) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: AppTokens.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.borderStrong, width: 1),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      child: Row(
        children: [
          Icon(LucideIcons.search, size: 14, color: AppTokens.inkMuted),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              autofocus: true,
              onChanged: controller.setSearchQuery,
              style: AppTheme.ui(size: AppTokens.textMeta),
              decoration: InputDecoration(
                hintText: l10n.searchHint,
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          _FloatingIconAction(
            icon: LucideIcons.x,
            tooltip: l10n.closeSearchTooltip,
            onPressed: () {
              _searchController.clear();
              controller.setSearchQuery('');
              setState(() => _mobileSearchOpen = false);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTopRightPill(
    WorkspaceController controller, {
    required AppLocalizations l10n,
  }) {
    final hasActiveFilters = _hasActiveFilterOrMode(controller);

    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: AppTokens.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.border, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _FloatingIconAction(
            icon: LucideIcons.filePlus,
            tooltip: l10n.newNoteTooltip,
            onPressed: controller.isLoading ? null : _showNewNoteDialog,
          ),
          Container(width: 1, height: 22, color: AppTokens.border),
          _FloatingIconAction(
            icon: LucideIcons.slidersHorizontal,
            tooltip: l10n.viewAndFiltersTooltip,
            isActive: _isFiltersOpen,
            showSignalDot: hasActiveFilters,
            onPressed: () => setState(() => _isFiltersOpen = !_isFiltersOpen),
          ),
          Container(width: 1, height: 22, color: AppTokens.border),
          _FloatingIconAction(
            icon: LucideIcons.panelRight,
            tooltip: controller.isDrawerOpen
                ? l10n.hideNotePanelTooltip
                : l10n.showNotePanelTooltip,
            isActive: controller.isDrawerOpen,
            onPressed: controller.toggleDrawer,
          ),
        ],
      ),
    );
  }

  Widget _buildActiveModeBadges(
    WorkspaceController controller, {
    required AppLocalizations l10n,
  }) {
    return Wrap(
      spacing: AppTokens.space2,
      runSpacing: AppTokens.space2,
      children: [
        if (controller.viewMode == GraphViewMode.lens &&
            controller.selectedNode != null)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: 5,
            ),
            decoration: BoxDecoration(
              color: AppTokens.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(color: AppTokens.borderStrong, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: AppTokens.signalRec,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                Flexible(
                  child: Text(
                    l10n.focusBadge(controller.selectedNode!.label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w500,
                      color: AppTokens.inkPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                InkWell(
                  onTap: controller.toggleLensDepth,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: controller.lensDepth == 2
                          ? AppTokens.accentPrimary
                          : AppTokens.canvas,
                      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                      border: Border.all(
                        color: controller.lensDepth == 2
                            ? AppTokens.accentPrimary
                            : AppTokens.borderStrong,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      controller.lensDepth == 2
                          ? l10n.focusDepthWide
                          : l10n.focusDepthNear,
                      style: AppTheme.ui(
                        size: 11,
                        weight: FontWeight.w500,
                        color: controller.lensDepth == 2
                            ? AppTokens.accentOnPrimary
                            : AppTokens.inkSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                InkWell(
                  onTap: () => controller.setViewMode(GraphViewMode.network),
                  child: Icon(
                    LucideIcons.x,
                    size: 12,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        if (controller.activeFolder != null)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: 5,
            ),
            decoration: BoxDecoration(
              color: AppTokens.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(color: AppTokens.borderStrong, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.folder,
                  size: 12,
                  color: AppTokens.inkSecondary,
                ),
                const SizedBox(width: AppTokens.space2),
                Flexible(
                  child: Text(
                    l10n.folderScopeBadge(controller.activeFolder!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w500,
                      color: AppTokens.inkPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                InkWell(
                  onTap: controller.clearFolderFilter,
                  child: Icon(
                    LucideIcons.x,
                    size: 12,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        if (controller.isLinkMode)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: 5,
            ),
            decoration: BoxDecoration(
              color: AppTokens.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(color: AppTokens.signalRec, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.connectModeBanner,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: FontWeight.w500,
                    color: AppTokens.signalRec,
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                InkWell(
                  onTap: controller.toggleLinkMode,
                  child: Icon(
                    LucideIcons.x,
                    size: 12,
                    color: AppTokens.signalRec,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildFiltersPopover(
    WorkspaceController controller, {
    required AppLocalizations l10n,
  }) {
    final isRecallActive = controller.occlusionMode != OcclusionMode.off;
    final activeTypes = controller.activeRelationTypes;
    final allActive = activeTypes.isEmpty && controller.showUntypedLinks;

    return Container(
      decoration: BoxDecoration(
        color: AppTokens.overlay.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.borderStrong, width: 1),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.space4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  l10n.viewAndFiltersTitle,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    weight: FontWeight.w600,
                    color: AppTokens.inkPrimary,
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: () => setState(() => _isFiltersOpen = false),
                  child: Icon(
                    LucideIcons.x,
                    size: 14,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.space3),

            // View mode segment: All vs Focus
            Container(
              decoration: BoxDecoration(
                color: AppTokens.canvas,
                borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                border: Border.all(color: AppTokens.border, width: 1),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModeSegment(
                      label: l10n.viewAll,
                      icon: LucideIcons.network,
                      isActive: controller.viewMode == GraphViewMode.network,
                      onTap: () =>
                          controller.setViewMode(GraphViewMode.network),
                    ),
                  ),
                  Container(width: 1, height: 28, color: AppTokens.border),
                  Expanded(
                    child: _ModeSegment(
                      label: l10n.viewFocus,
                      icon: LucideIcons.focus,
                      isActive: controller.viewMode == GraphViewMode.lens,
                      onTap: () => controller.setViewMode(GraphViewMode.lens),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppTokens.space3),

            // Study mode & Connect tools
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: controller.cycleOcclusionMode,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space2,
                        vertical: AppTokens.space2,
                      ),
                      side: BorderSide(
                        color: isRecallActive
                            ? AppTokens.signalRec
                            : AppTokens.border,
                        width: 1,
                      ),
                      foregroundColor: isRecallActive
                          ? AppTokens.signalRec
                          : AppTokens.inkPrimary,
                    ),
                    icon: Icon(
                      isRecallActive ? LucideIcons.eyeOff : LucideIcons.eye,
                      size: 13,
                    ),
                    label: Text(
                      _studyModeLabel(l10n, controller.occlusionMode),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (isRecallActive) ...[
                  const SizedBox(width: AppTokens.space2),
                  Tooltip(
                    message: l10n.revealAllTooltip,
                    child: OutlinedButton(
                      onPressed: controller.revealAll,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space2,
                          vertical: AppTokens.space2,
                        ),
                        minimumSize: const Size(34, 34),
                      ),
                      child: const Icon(LucideIcons.sparkles, size: 13),
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: AppTokens.space2),

            OutlinedButton.icon(
              onPressed: controller.toggleLinkMode,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: AppTokens.space2,
                ),
                side: BorderSide(
                  color: controller.isLinkMode
                      ? AppTokens.signalRec
                      : AppTokens.border,
                  width: 1,
                ),
                foregroundColor: controller.isLinkMode
                    ? AppTokens.signalRec
                    : AppTokens.inkPrimary,
              ),
              icon: const Icon(LucideIcons.link2, size: 13),
              label: Text(
                controller.isLinkMode
                    ? l10n.exitConnectNotesAction
                    : l10n.connectNotesAction,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),

            // Links filter chips
            if (controller.graph.relationTypes.isNotEmpty) ...[
              const SizedBox(height: AppTokens.space4),
              Text(
                l10n.linksSection,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w500,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                children: [
                  _FilterChip(
                    label: l10n.filterAll,
                    isSelected: allActive,
                    onTap: controller.clearRelationFilters,
                  ),
                  for (final type in controller.graph.relationTypes)
                    _FilterChip(
                      label: localizedRelationLabel(l10n, type),
                      isSelected: activeTypes.contains(type),
                      onTap: () => controller.toggleRelationType(type),
                    ),
                  _FilterChip(
                    label: l10n.filterPlainLinks,
                    isSelected:
                        controller.showUntypedLinks && activeTypes.isEmpty,
                    onTap: controller.toggleUntypedLinks,
                  ),
                ],
              ),
            ],

            // Tags slice chips
            if (controller.graph.tags.isNotEmpty) ...[
              const SizedBox(height: AppTokens.space4),
              Text(
                l10n.tagsSection,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w500,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                children: [
                  for (final tag in controller.graph.tags)
                    _FilterChip(
                      label: '#$tag',
                      isSelected: controller.activeTag == tag,
                      onTap: () => controller.toggleTagFilter(tag),
                    ),
                ],
              ),
            ],

            // Folder scope & exclusion chips
            if (controller.availableFolders.isNotEmpty) ...[
              const SizedBox(height: AppTokens.space4),
              Text(
                l10n.foldersSection,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w500,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                children: [
                  for (final folder in controller.availableFolders)
                    _FolderFilterChip(
                      folder: folder,
                      isScoped: controller.activeFolder == folder,
                      isExcluded: controller.excludedFolders.contains(folder),
                      hideTooltip: l10n.hideFolderTooltip,
                      showTooltip: l10n.showFolderTooltip,
                      onScopeTap: () => controller.toggleFolderFilter(folder),
                      onExcludeTap: () =>
                          controller.toggleExcludedFolder(folder),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBottomRightPill(
    WorkspaceController controller, {
    required AppLocalizations l10n,
  }) {
    final visibleEdgeCount = controller.visibleEdges.length;
    final hasUpdate = _availableUpdate?.hasUpdate == true;

    return InkWell(
      onTap: _openUpdateDialog,
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: AppTokens.surface.withValues(alpha: 0.90),
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: Border.all(
            color: hasUpdate ? AppTokens.signalRec : AppTokens.border,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.statsSummary(controller.graph.nodeCount, visibleEdgeCount),
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
            if (hasUpdate) ...[
              const SizedBox(width: AppTokens.space2),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: AppTokens.signalRec,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                _availableUpdate!.release!.tagName,
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.signalRec,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStateBox({
    required IconData icon,
    required String title,
    required String detail,
    bool isError = false,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.space4),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.all(AppTokens.space6),
          decoration: BoxDecoration(
            color: AppTokens.surface,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            border: Border.all(
              color: isError ? AppTokens.signalRec : AppTokens.border,
              width: 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 20,
                color: isError ? AppTokens.signalRec : AppTokens.inkSecondary,
              ),
              const SizedBox(height: AppTokens.space3),
              Text(title, style: AppTheme.heading(size: AppTokens.textSection)),
              const SizedBox(height: AppTokens.space2),
              Text(
                detail,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: AppTokens.inkSecondary,
                  height: 1.45,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppTokens.space4),
                OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
