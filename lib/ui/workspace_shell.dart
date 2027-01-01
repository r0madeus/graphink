import 'file_viewers.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/commands.dart';
import '../core/deep_link_service.dart';
import '../core/file_viewer_registry.dart';
import '../core/mcp_service.dart';
import '../core/media_service.dart';
import '../core/module.dart';
import '../core/platform_window_chrome.dart';
import '../core/task_reminder_notifications.dart';
import '../core/task_reminders.dart';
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
import 'home/home_view.dart';
import 'locus_ui.dart';
import 'palette_overlay.dart';
import 'plugin_manager.dart';
import 'quick_notes_board.dart';
import 'global_replace_overlay.dart';
import 'reminders_overlay.dart';
import 'onboarding_overlay.dart';
import 'relation_query.dart';
import 'search_overlay.dart';
import 'base_view.dart';
import 'calendar_view.dart';
import 'canvas_board.dart';
import 'floating_note_window.dart';
import 'mobile_markdown_gamepad.dart';
import 'settings_screen.dart';
import 'workspace/workspace_components.dart';
import 'workspace/workspace_sidebars.dart';
import '../core/workspace_layout.dart' show SplitAxis;
import '../core/workspace_v2.dart';
import '../state/note_tab_state.dart';
import '../state/workspace_session.dart';
import 'mobile_tab_switcher.dart';
import 'motion_primitives.dart';
import 'note_drawer.dart';
import 'note_stats_dialog.dart';
import 'update_dialog.dart';
import 'vault_manager.dart';
import 'workspace/workspace_layouts_overlay.dart';
import 'app_text_scaler.dart';
import 'responsive_utils.dart';

part 'workspace_shell_widgets.dart';
part 'workspace_shell_mobile.dart';
part 'workspace_shell_graph_chrome.dart';

/// Responsive form-factor tier for Locus's workspace shell.
enum _LayoutTier { phone, tablet, desktop }

/// Calm, full-bleed Obsidian-inspired workspace shell in Monochrome + REC.
///
/// The concept graph fills 100% of the viewport, framed only by minimal
/// floating controls with localized, human-friendly terminology.
class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    required this.controller,
    this.updater,
    this.autoCheckUpdates = false,
    this.enableAmbientMotion = false,
    super.key,
  });

  final WorkspaceController controller;
  final AppUpdater? updater;
  final bool autoCheckUpdates;

  /// Ambient graph sway; off by default to avoid idle GPU/CPU wakeups (K34).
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
  String _lastMcpRoot = '';
  String? _lastMcpActivePath;
  McpAttention? _lastMcpAttention;
  StreamSubscription<Uri>? _deepLinkSubscription;
  String _moduleStateRoot = '';
  DateTime? _calendarFocusDate;
  int _calendarFocusNonce = 0;
  String _pendingModuleRoot = '';
  late final WorkspaceSession _session;
  bool _syncingNoteTab = false;
  String _sessionRootKey = '';
  String? _popoutNotePath;
  bool _lastControllerSidebarOpen = false;
  final GlobalKey<NoteDrawerState> _noteDrawerKey =
      GlobalKey<NoteDrawerState>();
  final GlobalKey<NoteDrawerState> _mobileNoteDrawerKey =
      GlobalKey<NoteDrawerState>();
  bool _lastDrawerOpen = false;
  final NoteTabStateStore _tabStates = NoteTabStateStore();
  final List<String> _historyPaths = <String>[];
  int _historyIndex = -1;
  String? _lastHistoryPath;
  bool _navigatingHistory = false;
  double? _swipeStartX;
  double? _swipeStartY;
  bool _swipeFromLeft = false;
  double _swipeDx = 0;
  double _swipeDy = 0;
  bool _isResizingLeft = false;
  bool _isResizingRight = false;
  bool _windowMaximized = false;
  bool _isDraggingExternal = false;
  bool _externalDropBusy = false;
  Timer? _reminderTimer;
  Set<String> _notifiedReminderIds = <String>{};
  String _reminderStateRoot = '';
  String? _cachedWordBody;
  int _cachedWordCount = 0;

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
    _sessionRootKey =
        '${widget.controller.snapshot.isSample}:${widget.controller.snapshot.rootPath}';
    widget.controller.addListener(_onControllerChanged);
    final mcp = McpService.instance;
    mcp.openNoteHandler = (path) => widget.controller.openNoteByPath(path);
    mcp.insertTextHandler = (text) async =>
        await _activeNoteDrawerState()?.insertAtSelection(text);
    mcp.runCommandHandler = (id) async {
      final command = _modules.commands.byId(id);
      if (command == null || !command.enabled) {
        throw StateError('Command is not available: $id');
      }
      await _modules.commands.execute(id);
    };
    mcp.attention.addListener(_onMcpAttentionChanged);
    _deepLinkSubscription = DeepLinkService.stream.listen((uri) {
      unawaited(widget.controller.handleDeepLink(uri));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pending = DeepLinkService.takePending();
      for (final uri in pending) {
        unawaited(widget.controller.handleDeepLink(uri));
      }
      unawaited(_refreshWindowMaximized());
    });
    _initModules();
    _reminderTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_checkDueReminders()),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_checkDueReminders());
    });
  }

  Future<void> _loadReminderState(String root) async {
    _reminderStateRoot = root;
    _notifiedReminderIds = <String>{};
    if (root.isEmpty || widget.controller.snapshot.isSample) return;
    try {
      final data = await widget.controller.stateStore.loadMap(
        root,
        'reminders.json',
      );
      final raw = data['notified'];
      if (raw is List) {
        _notifiedReminderIds = raw.whereType<String>().toSet();
      }
    } catch (_) {}
  }

  Future<void> _persistReminderState() async {
    final root = widget.controller.snapshot.rootPath;
    if (root.isEmpty || widget.controller.snapshot.isSample) return;
    try {
      await widget.controller.stateStore.saveMap(
        root,
        'reminders.json',
        <String, dynamic>{'notified': _notifiedReminderIds.toList()},
      );
    } catch (_) {}
  }

  Future<void> _checkDueReminders() async {
    final controller = widget.controller;
    final root = controller.snapshot.rootPath;
    if (root != _reminderStateRoot) {
      await _loadReminderState(root);
    }
    final due = TaskReminderParser.dueNow(
      controller.snapshot.notes,
      now: DateTime.now(),
      alreadyNotified: _notifiedReminderIds,
    );
    if (due.isEmpty || !mounted) return;
    final l10n = AppLocalizations.of(context)!;
    var added = false;
    for (final reminder in due) {
      _notifiedReminderIds.add(reminder.id);
      added = true;
      if (!mounted) break;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            l10n.reminderDue(reminder.text),
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
          action: SnackBarAction(
            label: l10n.reminderOpenNote,
            onPressed: () =>
                unawaited(controller.openNoteByPath(reminder.noteRelativePath)),
          ),
        ),
      );
      unawaited(
        TaskReminderNotifications.show(
          id: reminder.id.hashCode & 0x7fffffff,
          title: l10n.remindersTitle,
          body: '${reminder.text} · ${reminder.dueLabel}',
        ),
      );
    }
    if (added) await _persistReminderState();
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
      openQuickNotes: () {
        _session.openOrFocusView(WorkspaceViewKind.quickNotes);
        if (controller.isDrawerOpen) {
          controller.setDrawerOpen(false);
        }
      },
      openRssReader: () {
        _session.openOrFocusView(WorkspaceViewKind.rss);
        if (controller.isDrawerOpen) {
          controller.setDrawerOpen(false);
        }
      },
      openSketch: () {
        _session.openOrFocusView(WorkspaceViewKind.sketch);
        if (controller.isDrawerOpen) {
          controller.setDrawerOpen(false);
        }
      },
      openHome: () {
        _session.openOrFocusView(WorkspaceViewKind.home);
        if (controller.isDrawerOpen) {
          controller.setDrawerOpen(false);
        }
      },
      openCalendar: _openCalendarFromAnywhere,
      openHomeNote: (path, {newTab = false}) {
        unawaited(_openNoteFromHome(path, newTab: newTab));
      },
      openHomeDailyNote: (date) => _openDailyNoteFromHome(date),
      openVaultHealthCenter: () => controller.openVaultHealthCenter(),
      openActiveRecall: _openActiveRecall,
      openHomeGraph: _openGraphFromHome,
      openSavedRssNote: (relPath) {
        unawaited(() async {
          await controller.reloadCurrentVault();
          _openNoteInNewTab(relPath);
        }());
      },
      insertRssQuote: (markdownQuote) async {
        final root = controller.snapshot.rootPath;
        if (root.isEmpty || controller.snapshot.isSample) return;
        final selected = controller.selectedNode?.note;
        if (selected != null && selected.relativePath.isNotEmpty) {
          await controller.saveNoteById(
            selected.id,
            '${selected.rawContent.trimRight()}\n$markdownQuote',
            exitEditMode: false,
          );
          return;
        }
        const fallbackRel = 'Inbox/RSS-Quotes.md';
        final file = File(p.join(root, fallbackRel));
        if (!await file.parent.exists()) {
          await file.parent.create(recursive: true);
        }
        final existing = await file.exists()
            ? await file.readAsString()
            : '# RSS Quotes\n';
        await file.writeAsString(
          '${existing.trimRight()}\n$markdownQuote',
          flush: true,
        );
        await controller.reloadCurrentVault();
        _openNoteInNewTab(fallbackRel);
      },
      splitNoteDialog: _openSplitNoteDialog,
      openSlides: _openSlides,
      createUniqueNote: _createUniqueNoteDialog,
    );
    await _modules.load(
      buildBuiltInModules(controller, actions),
      enabledOverrides: overrides,
    );
    if (mounted) {
      setState(() => _modulesReady = true);
    }
    _updateMcpCommands();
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

  NoteDrawerState? _activeNoteDrawerState() =>
      _noteDrawerKey.currentState ?? _mobileNoteDrawerKey.currentState;

  void _onMcpAttentionChanged() {
    final attention = McpService.instance.attention.value;
    final previous = _lastMcpAttention;
    _lastMcpAttention = attention;
    if (!mounted || !attention.hasAttention) return;
    final increased =
        previous == null ||
        attention.pendingConnections > previous.pendingConnections ||
        attention.pendingProposals > previous.pendingProposals;
    if (!increased) return;
    final l10n = AppLocalizations.of(context);
    if (l10n == null) return;
    final message = attention.pendingConnections > 0
        ? l10n.mcpAttentionConnection
        : l10n.mcpAttentionProposal;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(message, style: AppTheme.ui(size: AppTokens.textMeta)),
        action: SnackBarAction(
          label: l10n.mcpOpenSettings,
          onPressed: () => widget.controller.openSettings(category: 'ai'),
        ),
      ),
    );
  }

  void _updateMcpCommands() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    if (l10n == null) return;
    final commands = <Map<String, String>>[];
    for (final command in _modules.commands.commands) {
      if (!command.enabled) continue;
      final entry = <String, String>{
        'id': command.id,
        'title': command.label(l10n),
      };
      final group = command.group(l10n);
      if (group != null && group.isNotEmpty) entry['group'] = group;
      commands.add(entry);
    }
    McpService.instance.setCommandsJson(jsonEncode(commands));
  }

  Future<void> _syncMcpVault() async {
    if (!isMcpSupportedPlatform) return;
    final controller = widget.controller;
    final root = controller.snapshot.rootPath;
    if (controller.snapshot.isSample || root.isEmpty) {
      if (_lastMcpRoot.isNotEmpty) {
        _lastMcpRoot = '';
        _lastMcpActivePath = null;
        await McpService.instance.detach();
      }
      return;
    }
    if (root == _lastMcpRoot) return;
    _lastMcpRoot = root;
    final vaultId = await controller.currentVaultId();
    if (vaultId == null || _lastMcpRoot != root) return;
    await McpService.instance.attach(vaultId);
    _updateMcpCommands();
    final note = controller.selectedNode?.note;
    _lastMcpActivePath = note?.relativePath;
    McpService.instance.setActiveNote(note?.relativePath, note?.title);
  }

  Future<void> _openSplitNoteDialog() async {
    await _activeNoteDrawerState()?.openSplitNoteDialog();
  }

  void _openSlides() {
    _activeNoteDrawerState()?.openSlides();
  }

  String _uniqueTitleFor(String base) {
    final existing = widget.controller.snapshot.notes
        .map((note) => note.title.toLowerCase())
        .toSet();
    var candidate = base.trim();
    if (candidate.isEmpty) candidate = 'Yeni Not';
    if (!existing.contains(candidate.toLowerCase())) return candidate;
    var counter = 2;
    while (existing.contains('$candidate $counter'.toLowerCase())) {
      counter++;
    }
    return '$candidate $counter';
  }

  Future<void> _createUniqueNoteDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final templates = controller.templateNotes();
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${two(now.month)}${two(now.day)}${two(now.hour)}${two(now.minute)}';
    final titleController = TextEditingController(text: stamp);
    var selectedTemplateId = '';
    final result = await showDialog<(String, String?)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: AppTokens.overlay,
          title: Text(l10n.uniqueNoteDialogTitle),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: titleController,
                  autofocus: true,
                  style: AppTheme.ui(size: AppTokens.textMeta),
                  decoration: InputDecoration(labelText: l10n.nameLabel),
                ),
                if (templates.isNotEmpty) ...[
                  const SizedBox(height: AppTokens.space3),
                  DropdownButton<String>(
                    isExpanded: true,
                    value: selectedTemplateId,
                    dropdownColor: AppTokens.overlay,
                    items: [
                      DropdownMenuItem<String>(
                        value: '',
                        child: Text(
                          l10n.uniqueNoteBlankTemplate,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                        ),
                      ),
                      for (final template in templates)
                        DropdownMenuItem<String>(
                          value: template.id,
                          child: Text(
                            template.title,
                            style: AppTheme.ui(size: AppTokens.textMeta),
                          ),
                        ),
                    ],
                    onChanged: (value) => setDialogState(
                      () => selectedTemplateId = value ?? '',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop((
                titleController.text,
                selectedTemplateId.isEmpty ? null : selectedTemplateId,
              )),
              child: Text(l10n.create),
            ),
          ],
        ),
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      titleController.dispose,
    );
    if (result == null || !mounted) return;
    final title = _uniqueTitleFor(result.$1);
    final template = templates
        .where((item) => item.id == result.$2)
        .firstOrNull;
    final body = template == null
        ? '# $title\n\n'
        : controller.renderTemplate(template.rawContent, title: title);
    await controller.createNote(
      title: title,
      folder: controller.defaultNewNoteFolder,
      initialBody: body,
    );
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
          case 'media_action':
            await _applyPluginMediaEvent(event.message, event.payloadJson);
          case 'capture_action':
            await _applyPluginCaptureEvent(event.message);
        }
      }
      if (needsSync && mounted) {
        await _syncPluginCommands();
      }
    } catch (_) {
      // Event draining failures must never break the workspace.
    }
  }

  Future<void> _applyPluginMediaEvent(String action, String payloadJson) async {
    final root = widget.controller.snapshot.rootPath;
    try {
      final decoded = jsonDecode(payloadJson);
      final map = decoded is Map<String, dynamic>
          ? decoded
          : const <String, dynamic>{};
      switch (action) {
        case 'play':
          final rawPath = (map['path'] as String? ?? '').trim();
          if (rawPath.isEmpty) return;
          final abs = p.isAbsolute(rawPath) ? rawPath : p.join(root, rawPath);
          await MediaService.instance.playFile(abs, relativePath: rawPath);
        case 'pause':
          await MediaService.instance.pause();
        case 'seek':
          final sec = (map['seconds'] as num?)?.toDouble() ?? 0;
          await MediaService.instance.seek(
            Duration(milliseconds: (sec * 1000).round()),
          );
        case 'stop':
          await MediaService.instance.stop();
      }
    } catch (_) {}
  }

  Future<void> _applyPluginCaptureEvent(String action) async {
    final root = widget.controller.snapshot.rootPath;
    if (root.isEmpty || widget.controller.snapshot.isSample) return;
    if (action == 'audio') {
      if (MediaService.instance.isRecording) {
        final rel = await MediaService.instance.stopVoiceRecording(root);
        if (rel != null) {
          await widget.controller.createNote(
            title: p.basenameWithoutExtension(rel),
            folder: 'Inbox',
            initialBody: '![[$rel]]\n',
          );
        }
      } else {
        await MediaService.instance.startVoiceRecording(root);
      }
    } else if (action == 'photo') {
      final path = await MediaService.instance.captureCameraPhoto();
      if (path != null && path.isNotEmpty) {
        final rel = await widget.controller.importAttachmentFile(path);
        if (rel != null) {
          await widget.controller.createNote(
            title: p.basenameWithoutExtension(rel),
            folder: 'Inbox',
            initialBody: '![[$rel]]\n',
          );
        }
      }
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
        final offset = ((decoded['offset'] as num?)?.toInt() ?? current.length)
            .clamp(0, current.length);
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
          } else if (view.location == 'home') {
            _modules.registerExternalHomeWidget(
              HomeWidgetContribution(
                id: '$ownerId:home:${view.id}',
                moduleId: ownerId,
                icon: LucideIcons.puzzle,
                titleBuilder: (_) => view.title,
                descriptionBuilder: (_) => plugin.name,
                defaultSpan: 1,
                order: 200,
                builder: (context, l10n, config, onConfigChanged) {
                  return PluginViewPanel(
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
                  );
                },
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
    _updateMcpCommands();
  }

  void _onControllerChanged() {
    final controller = widget.controller;
    final pendingFile = controller.pendingFileOpenPath;
    if (pendingFile != null && pendingFile.isNotEmpty) {
      final fragment = controller.pendingFileOpenFragment;
      controller.clearPendingFileOpen();
      _session.openOrFocusFileViewer(pendingFile, fragment: fragment);
      if (controller.isDrawerOpen) {
        controller.setDrawerOpen(false);
      }
    }
    if (controller.pendingRssItemId != null) {
      controller.clearPendingRssItemOpen();
      _session.openOrFocusView(WorkspaceViewKind.rss);
      if (controller.isDrawerOpen) {
        controller.setDrawerOpen(false);
      }
    }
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
      if (mounted &&
          isMobileShellLayout(context) &&
          (_session.state.leftSidebarVisible ||
              _session.state.rightSidebarVisible)) {
        _closeMobileDrawers(controller);
      }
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
    if (isMcpSupportedPlatform &&
        !controller.snapshot.isSample &&
        root.isNotEmpty) {
      if (selectedPath != _lastMcpActivePath) {
        _lastMcpActivePath = selectedPath;
        McpService.instance.setActiveNote(
          selectedPath,
          selectedNote?.title,
        );
      }
    }
    unawaited(_syncMcpVault());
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
    }
    _syncSessionWithNoteSelection();
    if (controller.overlay == WorkspaceOverlay.globalReplace) {
      _noteDrawerKey.currentState?.flushPendingChanges();
      _mobileNoteDrawerKey.currentState?.flushPendingChanges();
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
    if (!controller.snapshot.isSample && !_session.hadSavedState) {
      _syncingNoteTab = true;
      try {
        if (controller.openHomeOnStartup) {
          _session.openView(WorkspaceViewKind.home);
          controller.setDrawerOpen(false);
        } else {
          final initialPath =
              controller.selectedNode?.note?.relativePath ??
              controller.snapshot.notes.firstOrNull?.relativePath;
          if (initialPath != null && initialPath.isNotEmpty) {
            _session.openNote(initialPath);
            if (!controller.isDrawerOpen) {
              controller.setDrawerOpen(true);
            }
          } else {
            _session.openNote('');
          }
        }
        // Phones open the note full-bleed like Obsidian Mobile; tablets and
        // desktops keep the file sidebar visible next to the note.
        if (!_session.state.leftSidebarVisible &&
            MediaQuery.sizeOf(context).width >= 600) {
          _session.toggleLeftSidebar(visible: true);
        }
      } finally {
        _syncingNoteTab = false;
      }
    }
    // Real first run (owned controller, no saved vault): show onboarding.
    if (mounted &&
        widget.autoCheckUpdates &&
        controller.snapshot.isSample &&
        controller.overlay == WorkspaceOverlay.none) {
      final last = await controller.preferences.loadLastVaultPath();
      final seen = await controller.preferences.loadOnboardingSeen();
      if (mounted && last == null && !seen && controller.snapshot.isSample) {
        controller.openOverlay(WorkspaceOverlay.onboarding);
      }
    }
  }

  Future<void> _openNoteFromHome(
    String path, {
    bool newTab = false,
    int? line,
  }) async {
    if (path.trim().isEmpty) return;
    if (newTab) {
      await _openNoteInNewTab(path);
      return;
    }
    final leaf = _session.state.activeLeaf;
    final tab = leaf.activeTab;
    _syncingNoteTab = true;
    try {
      if (tab != null && tab.kind == WorkspaceViewKind.home && !tab.pinned) {
        _session.replaceTabWithNote(leaf.id, tab.id, path);
      } else {
        _session.openNote(path, paneId: leaf.id);
      }
      await widget.controller.openNoteByPath(
        path,
        openDrawer: true,
        line: line,
      );
    } finally {
      _syncingNoteTab = false;
    }
  }

  void _openCalendarFromAnywhere(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    _calendarFocusDate = normalized;
    _calendarFocusNonce++;
    _session.openOrFocusView(WorkspaceViewKind.calendar);
    if (widget.controller.isDrawerOpen) {
      widget.controller.setDrawerOpen(false);
    }
    if (mounted) setState(() {});
  }

  Widget _buildCalendarView(
    WorkspaceController controller,
    AppLocalizations l10n,
  ) {
    if (!_isModuleVisible('calendar')) {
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
    return CalendarView(
      key: ValueKey<String>('calendar-${_calendarFocusNonce}'),
      controller: controller,
      initialDate: _calendarFocusDate,
      openNote: (path, {int? line}) =>
          _openNoteFromHome(path, line: line),
      openDailyNote: _openDailyNoteFromHome,
    );
  }

  Future<void> _openDailyNoteFromHome(DateTime date) async {
    final controller = widget.controller;
    final folder = controller.dailyFolder.trim();
    final dateStr =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final relPath = folder.isEmpty ? '$dateStr.md' : '$folder/$dateStr.md';
    final existing = controller.snapshot.notes
        .where((n) => n.relativePath == relPath)
        .firstOrNull;
    if (existing != null) {
      await _openNoteFromHome(existing.relativePath);
      return;
    }
    _syncingNoteTab = true;
    try {
      final id = await controller.createNote(
        title: dateStr,
        folder: folder,
        initialBody: '# $dateStr\n\n',
        openDrawer: true,
      );
      if (id == null) return;
      final created = controller.snapshot.notes
          .where((n) => n.id == id)
          .firstOrNull;
      if (created == null) return;
      final leaf = _session.state.activeLeaf;
      final tab = leaf.activeTab;
      if (tab != null && tab.kind == WorkspaceViewKind.home && !tab.pinned) {
        _session.replaceTabWithNote(leaf.id, tab.id, created.relativePath);
      } else {
        _session.openNote(created.relativePath, paneId: leaf.id);
      }
    } finally {
      _syncingNoteTab = false;
    }
  }

  void _openActiveRecall() {
    _session.openOrFocusPluginView('flashcards-srs:srs-recall');
    if (widget.controller.isDrawerOpen) {
      widget.controller.setDrawerOpen(false);
    }
  }

  void _openHomeRss() {
    widget.controller.clearRssInitialItem();
    _session.openOrFocusView(WorkspaceViewKind.rss);
    if (widget.controller.isDrawerOpen) {
      widget.controller.setDrawerOpen(false);
    }
  }

  void _openGraphFromHome(String? path) {
    final controller = widget.controller;
    _syncingNoteTab = true;
    try {
      if (path != null && path.isNotEmpty) {
        final note = controller.snapshot.notes
            .where((n) => n.relativePath == path)
            .firstOrNull;
        if (note != null) {
          controller.selectNode(note.id, openDrawer: false, editing: false);
        }
      }
      _session.openOrFocusView(WorkspaceViewKind.graph);
    } finally {
      _syncingNoteTab = false;
    }
  }

  Widget _buildHomeView(WorkspaceController controller, AppLocalizations l10n) {
    if (!_isModuleVisible('home')) {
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
    return HomeView(
      controller: controller,
      widgets: _modules.homeWidgets,
      onOpenNote: (path, {newTab = false}) =>
          unawaited(_openNoteFromHome(path, newTab: newTab)),
      onOpenDailyNote: _openDailyNoteFromHome,
      onOpenNewNote: () => unawaited(_showNewNoteDialog()),
      onOpenVaultHealth: () => controller.openVaultHealthCenter(),
      onOpenActiveRecall: _openActiveRecall,
      onOpenGraph: _openGraphFromHome,
      onOpenRss: _openHomeRss,
    );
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
    final wasDrawerOpen = _lastDrawerOpen;
    _lastDrawerOpen = controller.isDrawerOpen;
    if (!controller.isDrawerOpen) {
      if (wasDrawerOpen) {
        final activeLeaf = _session.state.activeLeaf;
        final activeTab = activeLeaf.activeTab;
        if (activeTab != null && activeTab.kind == WorkspaceViewKind.note) {
          _syncingNoteTab = true;
          try {
            final graphTab = activeLeaf.tabs
                .where((t) => t.kind == WorkspaceViewKind.graph)
                .firstOrNull;
            if (graphTab != null) {
              _session.activateTab(activeLeaf.id, graphTab.id);
            } else if (!activeTab.pinned) {
              _session.closeTab(activeLeaf.id, activeTab.id);
            }
          } finally {
            _syncingNoteTab = false;
          }
        }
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
        _session.openNote(selectedPath, paneId: activeLeaf.id);
      } else {
        _session.openNote(null, paneId: activeLeaf.id);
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
    if (tab.pinned) return;
    _syncingNoteTab = true;
    try {
      _tabStates.remove(tab.id);
      _session.closeTab(leaf.id, tab.id);
      final next = _session.state.activeLeaf.activeTab;
      if (next?.kind == WorkspaceViewKind.note &&
          (next?.notePath ?? '').isNotEmpty) {
        await widget.controller.openNoteByPath(
          next!.notePath!,
          openDrawer: true,
        );
      } else {
        final hasNoteTabs = _session.state.leaves.any(
          (l) => l.tabs.any((t) => t.kind == WorkspaceViewKind.note),
        );
        if (tab.kind == WorkspaceViewKind.note && !hasNoteTabs) {
          widget.controller.setDrawerOpen(false);
        }
      }
    } finally {
      _syncingNoteTab = false;
    }
  }

  void _openNoteTab() {
    if (widget.controller.homeForNewTab) {
      _session.openView(WorkspaceViewKind.home);
      widget.controller.setDrawerOpen(false);
      return;
    }
    _syncingNoteTab = true;
    try {
      _session.openNote(null, inNewTab: true);
      widget.controller.setDrawerOpen(true);
    } finally {
      _syncingNoteTab = false;
    }
  }

  Future<void> _bookmarkOpenTabs() async {
    final leaf = _session.state.activeLeaf;
    var added = 0;
    for (final tab in leaf.tabs) {
      if (tab.kind != WorkspaceViewKind.note) continue;
      final path = tab.notePath ?? '';
      if (path.isEmpty || widget.controller.isBookmarked(path)) continue;
      await widget.controller.addBookmark(path);
      added++;
    }
    if (added > 0 && mounted) {
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            l10n.bookmarkAdded,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
      );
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

  int _wordCount(String body) {
    if (_cachedWordBody == body) return _cachedWordCount;
    _cachedWordBody = body;
    final trimmed = body.trim();
    _cachedWordCount = trimmed.isEmpty
        ? 0
        : RegExp(r'\S+').allMatches(trimmed).length;
    return _cachedWordCount;
  }

  void _toggleOrSwitchLeftSection(
    WorkspaceController controller,
    WorkspaceLeftSection section,
  ) {
    final state = _session.state;
    if (state.leftSidebarVisible && state.leftSidebarSection == section) {
      _session.toggleLeftSidebar(visible: false);
      _lastControllerSidebarOpen = false;
      controller.setSidebarOpen(false);
    } else {
      _session.setLeftSection(section);
      _lastControllerSidebarOpen = true;
      controller.setSidebarOpen(true);
    }
  }

  Future<void> _refreshWindowMaximized() async {
    if (!PlatformWindowChrome.usesCustomTitleBar) return;
    final maximized = await PlatformWindowChrome.isMaximized();
    if (mounted && maximized != _windowMaximized) {
      setState(() => _windowMaximized = maximized);
    }
  }

  Future<void> _toggleWindowMaximize() async {
    final next = !_windowMaximized;
    if (mounted) setState(() => _windowMaximized = next);
    await PlatformWindowChrome.toggleMaximize();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await _refreshWindowMaximized();
  }

  Widget _buildWindowDragHandle() {
    if (!PlatformWindowChrome.usesCustomTitleBar) {
      return const SizedBox.shrink();
    }
    return MouseRegion(
      key: const ValueKey('window-drag-handle'),
      cursor: SystemMouseCursors.move,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => unawaited(PlatformWindowChrome.startDrag()),
        onDoubleTap: () => unawaited(_toggleWindowMaximize()),
        child: const SizedBox.expand(),
      ),
    );
  }

  void _flattenDropItems(List<DropItem> items, List<String> paths) {
    for (final item in items) {
      if (item is DropItemDirectory) {
        _flattenDropItems(item.children, paths);
      } else if (item.path.isNotEmpty) {
        paths.add(item.path);
      }
    }
  }

  Future<void> _handleExternalDrop(List<DropItem> items) async {
    if (_externalDropBusy) return;
    final paths = <String>[];
    _flattenDropItems(items, paths);
    if (paths.isEmpty) return;
    setState(() => _externalDropBusy = true);
    try {
      final result = await widget.controller.importDroppedPaths(paths);
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      if (result.attachments.isNotEmpty) {
        final drawer =
            (_noteDrawerKey.currentState ?? _mobileNoteDrawerKey.currentState);
        final activeNote = widget.controller.selectedNode?.note;
        if (widget.controller.isEditing &&
            activeNote != null &&
            drawer != null) {
          drawer.insertDroppedAttachments(result.attachments);
        } else {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              backgroundColor: AppTokens.overlay,
              content: Text(
                l10n.droppedAttachmentsImported(result.attachments.length),
                style: AppTheme.ui(size: AppTokens.textMeta),
              ),
            ),
          );
        }
      }
      if (result.notes.isNotEmpty) {
        unawaited(
          widget.controller.openNoteByPath(
            result.notes.first,
            openDrawer: true,
          ),
        );
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              l10n.droppedNotesImported(result.notes.length),
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
        );
      }
      if (result.errors.isNotEmpty) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              l10n.droppedImportErrors(result.errors.length),
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.signalRec,
              ),
            ),
          ),
        );
      }
    } catch (err) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              '${l10n.errorTitle}: $err',
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _externalDropBusy = false;
          _isDraggingExternal = false;
        });
      }
    }
  }

  Widget _buildDropAware(Widget child, AppLocalizations l10n) {
    return DropTarget(
      onDragEntered: (_) {
        if (!_isDraggingExternal && mounted) {
          setState(() => _isDraggingExternal = true);
        }
      },
      onDragExited: (_) {
        if (_isDraggingExternal && mounted) {
          setState(() => _isDraggingExternal = false);
        }
      },
      onDragDone: (details) {
        if (mounted) setState(() => _isDraggingExternal = false);
        unawaited(_handleExternalDrop(details.files));
      },
      child: Stack(
        children: [
          Positioned.fill(child: child),
          if (_isDraggingExternal)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  color: AppTokens.scrimColor.withValues(alpha: 0.45),
                  alignment: Alignment.center,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space6,
                      vertical: AppTokens.space5,
                    ),
                    decoration: BoxDecoration(
                      color: AppTokens.overlay,
                      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                      border: Border.all(
                        color: AppTokens.accentPrimary,
                        width: 1.5,
                      ),
                      boxShadow: AppTheme.elevatedShadow(),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.download,
                          size: AppTokens.iconLg,
                          color: AppTokens.accentPrimary,
                        ),
                        const SizedBox(height: AppTokens.space2),
                        Text(
                          l10n.dropFilesHere,
                          style: AppTheme.ui(
                            size: AppTokens.textBody,
                            weight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppTokens.space1),
                        Text(
                          l10n.dropFilesHint,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildFramelessResizeHandles() {
    if (!Platform.isLinux || !PlatformWindowChrome.usesCustomTitleBar) {
      return const <Widget>[];
    }
    const thickness = 6.0;
    const corner = 10.0;
    Widget edge({
      required WindowResizeEdge edge,
      required MouseCursor cursor,
      double? left,
      double? right,
      double? top,
      double? bottom,
      double? width,
      double? height,
    }) {
      return Positioned(
        left: left,
        right: right,
        top: top,
        bottom: bottom,
        width: width,
        height: height,
        child: MouseRegion(
          cursor: cursor,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) =>
                unawaited(PlatformWindowChrome.startResize(edge)),
            child: const SizedBox.expand(),
          ),
        ),
      );
    }

    return <Widget>[
      edge(
        edge: WindowResizeEdge.left,
        cursor: SystemMouseCursors.resizeLeftRight,
        left: 0,
        top: corner,
        bottom: corner,
        width: thickness,
      ),
      edge(
        edge: WindowResizeEdge.right,
        cursor: SystemMouseCursors.resizeLeftRight,
        right: 0,
        top: corner,
        bottom: corner,
        width: thickness,
      ),
      edge(
        edge: WindowResizeEdge.top,
        cursor: SystemMouseCursors.resizeUpDown,
        top: 0,
        left: corner,
        right: corner,
        height: thickness,
      ),
      edge(
        edge: WindowResizeEdge.bottom,
        cursor: SystemMouseCursors.resizeUpDown,
        bottom: 0,
        left: corner,
        right: corner,
        height: thickness,
      ),
      edge(
        edge: WindowResizeEdge.topLeft,
        cursor: SystemMouseCursors.resizeUpLeftDownRight,
        left: 0,
        top: 0,
        width: corner,
        height: corner,
      ),
      edge(
        edge: WindowResizeEdge.topRight,
        cursor: SystemMouseCursors.resizeUpRightDownLeft,
        right: 0,
        top: 0,
        width: corner,
        height: corner,
      ),
      edge(
        edge: WindowResizeEdge.bottomLeft,
        cursor: SystemMouseCursors.resizeUpRightDownLeft,
        left: 0,
        bottom: 0,
        width: corner,
        height: corner,
      ),
      edge(
        edge: WindowResizeEdge.bottomRight,
        cursor: SystemMouseCursors.resizeUpLeftDownRight,
        right: 0,
        bottom: 0,
        width: corner,
        height: corner,
      ),
    ];
  }

  Widget _buildWindowControls(AppLocalizations l10n) {
    if (!PlatformWindowChrome.usesCustomTitleBar) {
      return const SizedBox.shrink();
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _WindowControlButton(
          buttonKey: const ValueKey('window-minimize'),
          icon: LucideIcons.minus,
          tooltip: l10n.windowMinimize,
          onTap: () => unawaited(PlatformWindowChrome.minimize()),
        ),
        _WindowControlButton(
          buttonKey: const ValueKey('window-maximize'),
          icon: _windowMaximized ? LucideIcons.copy : LucideIcons.square,
          tooltip: _windowMaximized ? l10n.windowRestore : l10n.windowMaximize,
          onTap: () => unawaited(_toggleWindowMaximize()),
        ),
        _WindowControlButton(
          buttonKey: const ValueKey('window-close'),
          icon: LucideIcons.x,
          tooltip: l10n.close,
          destructive: true,
          onTap: () => unawaited(PlatformWindowChrome.close()),
        ),
      ],
    );
  }

  Widget _buildDesktopTabActions(
    WorkspaceController controller,
    AppLocalizations l10n,
  ) {
    final state = _session.state;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: l10n.toggleRightSidebar,
          child: InkWell(
            onTap: () => _session.toggleRightSidebar(),
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            hoverColor: AppTokens.hoverBg,
            child: Container(
              width: 32,
              height: 30,
              decoration: BoxDecoration(
                color: state.rightSidebarVisible
                    ? AppTokens.activeBg
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              child: Icon(
                LucideIcons.panelRight,
                size: AppTokens.iconXs,
                color: state.rightSidebarVisible
                    ? AppTokens.accentPrimary
                    : AppTokens.inkSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        _buildWindowControls(l10n),
      ],
    );
  }

  Widget _buildDesktopWorkspace(
    WorkspaceController controller, {
    required AppLocalizations l10n,
    required _LayoutTier tier,
  }) {
    final state = _session.state;
    final activeTab = state.activeLeaf.activeTab;
    final isNoteTab =
        activeTab?.kind == WorkspaceViewKind.note &&
        (activeTab?.notePath ?? '').isNotEmpty;
    final statusItems = _modules.statusBarItems;
    final hasStatusItems = statusItems.any(
      (item) => item.textBuilder(l10n).trim().isNotEmpty,
    );
    final showStatusBar = isNoteTab || hasStatusItems;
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
        if (showStatusBar)
          WorkspaceStatusBar(
            l10n: l10n,
            vaultLabel: controller.snapshot.name.split('·').first.trim(),
            noteLabel: isNoteTab ? controller.selectedNode?.label : null,
            showNoteMetrics: isNoteTab && controller.selectedNode != null,
            rightSidebarVisible: state.rightSidebarVisible,
            backlinks: controller.selectedNode == null
                ? 0
                : (controller
                          .graph
                          .incoming[controller.selectedNode!.id]
                          ?.length ??
                      0),
            words: isNoteTab
                ? _wordCount(controller.selectedNode?.note?.body ?? '')
                : 0,
            chars: isNoteTab
                ? noteCharCount(controller.selectedNode?.note?.body ?? '')
                : 0,
            modeLabel: controller.isEditing
                ? l10n.statusEditing
                : l10n.statusReading,
            onTapStats: controller.selectedNode == null
                ? null
                : () => showNoteStatsDialog(
                    context: context,
                    controller: controller,
                    node: controller.selectedNode!,
                    l10n: l10n,
                  ),
            onTapBacklinks: () =>
                _session.setRightPanel(WorkspaceRightPanel.backlinks),
            onTapMode: () => controller.toggleEditing(),
            extraItems: statusItems,
          ),
      ],
    );

    return Row(
      children: [
        if (state.ribbonVisible)
          WorkspaceRibbon(
            l10n: l10n,
            leftSidebarVisible: state.leftSidebarVisible,
            rightSidebarVisible: state.rightSidebarVisible,
            activeLeftSection: state.leftSidebarSection,
            activeViewKind: activeTab?.kind,
            isModuleEnabled: _isModuleVisible,
            hasUpdate: _availableUpdate?.hasUpdate == true,
            extraActions: <RibbonActionContribution>[
              RibbonActionContribution(
                id: 'builtin.canvas',
                moduleId: 'canvas',
                icon: LucideIcons.layoutDashboard,
                tooltipBuilder: (_) => 'Canvas',
                order: 10,
                isActive: () => activeTab?.kind == WorkspaceViewKind.canvas,
                onTap: () => _session.openOrFocusView(WorkspaceViewKind.canvas),
              ),
              RibbonActionContribution(
                id: 'builtin.bases',
                moduleId: 'bases',
                icon: LucideIcons.database,
                tooltipBuilder: (_) => 'Bases',
                order: 11,
                isActive: () => activeTab?.kind == WorkspaceViewKind.base,
                onTap: () => _session.openOrFocusView(WorkspaceViewKind.base),
              ),
              ..._modules.ribbonActions,
            ],
            onToggleLeft: () {
              final next = !state.leftSidebarVisible;
              _session.toggleLeftSidebar(visible: next);
              _lastControllerSidebarOpen = next;
              controller.setSidebarOpen(next);
            },
            onToggleRight: () => _session.toggleRightSidebar(),
            onFiles: () => _toggleOrSwitchLeftSection(
              controller,
              WorkspaceLeftSection.files,
            ),
            onSearch: () => _toggleOrSwitchLeftSection(
              controller,
              WorkspaceLeftSection.search,
            ),
            onBookmarks: () => _toggleOrSwitchLeftSection(
              controller,
              WorkspaceLeftSection.bookmarks,
            ),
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
          isResizing: _isResizingLeft,
          child: WorkspaceLeftSidebar(
            controller: controller,
            session: _session,
            l10n: l10n,
            onOpenVault: _pickVaultFolder,
            onOpenInNewTab: (path) => _openNoteInNewTab(path),
            onOpenToRight: (path) => _openNoteToRight(path),
            onOpenView: (kind) => _session.openOrFocusView(kind),
            onOpenOverlay: (overlay) => controller.openOverlay(overlay),
            isModuleEnabled: _isModuleVisible,
            extraPanels: _modules.sidebarPanelsFor(SidebarSide.left),
          ),
        ),
        if (state.leftSidebarVisible)
          WorkspaceResizeHandle(
            onDragStart: () => setState(() => _isResizingLeft = true),
            onDragEnd: () => setState(() => _isResizingLeft = false),
            onDrag: (dx) => _session.setLeftWidth(state.leftSidebarWidth + dx),
            onDoubleTap: () => _session.setLeftWidth(260),
          ),
        Expanded(child: main),
        if (state.rightSidebarVisible)
          WorkspaceResizeHandle(
            onDragStart: () => setState(() => _isResizingRight = true),
            onDragEnd: () => setState(() => _isResizingRight = false),
            onDrag: (dx) =>
                _session.setRightWidth(state.rightSidebarWidth - dx),
            onDoubleTap: () => _session.setRightWidth(280),
          ),
        AnimatedSidebarHost(
          visible: state.rightSidebarVisible,
          width: state.rightSidebarWidth,
          reducedMotion: controller.reducedMotion,
          fromRight: true,
          isResizing: _isResizingRight,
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
                    ? Border.all(color: AppTokens.accentPrimary, width: 1.5)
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

  Widget _buildSplitDropZone({
    required WorkspacePaneLeafV2 leaf,
    required SplitAxis axis,
    required bool before,
    required bool canSplitSelf,
  }) {
    return DragTarget<Object>(
      onWillAcceptWithDetails: (details) {
        final data = details.data;
        if (data is WorkspaceTabDragData) {
          return data.paneId != leaf.id || canSplitSelf;
        }
        return _draggedNotePath(data) != null;
      },
      onAcceptWithDetails: (details) {
        final data = details.data;
        if (data is WorkspaceTabDragData) {
          _session.splitPaneByMovingTab(
            data.paneId,
            data.tabId,
            leaf.id,
            axis,
            before: before,
          );
          return;
        }
        final notePath = _draggedNotePath(data);
        if (notePath != null) {
          _session.splitPane(leaf.id, axis, notePath: notePath, before: before);
        }
      },
      builder: (context, hover, _) {
        if (hover.isEmpty) return const SizedBox.shrink();
        return IgnorePointer(
          child: Container(
            margin: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppTokens.accentPrimary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              border: Border.all(
                color: AppTokens.accentPrimary.withValues(alpha: 0.55),
                width: 1.5,
              ),
            ),
          ),
        );
      },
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
    return DragTarget<Object>(
      onWillAcceptWithDetails: (details) {
        final data = details.data;
        if (data is WorkspaceTabDragData) return data.paneId != leaf.id;
        return _draggedNotePath(data) != null;
      },
      onAcceptWithDetails: (details) {
        final data = details.data;
        if (data is WorkspaceTabDragData) {
          _session.moveTab(data.paneId, data.tabId, leaf.id);
          return;
        }
        final notePath = _draggedNotePath(data);
        if (notePath != null) {
          _session.openNote(notePath, paneId: leaf.id, inNewTab: true);
        }
      },
      builder: (context, candidates, rejected) {
        return Container(
          decoration: BoxDecoration(
            color: AppTokens.canvas,
            border: candidates.isNotEmpty
                ? Border.all(color: AppTokens.accentPrimary, width: 1.5)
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
                onBookmarkTabs: () => unawaited(_bookmarkOpenTabs()),
                noteIconResolver: (path) => controller.noteIconFor(path),
                dragHandle: isActivePane ? _buildWindowDragHandle() : null,
                trailing: isActivePane
                    ? _buildDesktopTabActions(controller, l10n)
                    : null,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, paneBox) {
                    final edgeW = (paneBox.maxWidth * 0.22).clamp(48.0, 128.0);
                    final edgeH = (paneBox.maxHeight * 0.22).clamp(48.0, 128.0);
                    final canSplitSelf = leaf.tabs.length > 1;
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: Listener(
                            behavior: HitTestBehavior.translucent,
                            onPointerDown: (_) {
                              if (!isActivePane) {
                                _session.focusPane(leaf.id);
                                unawaited(_syncFocusedPaneNote(leaf));
                              }
                            },
                            child: leaf.stacked && leaf.tabs.length > 1
                                ? _StackedTabsPageView(
                                    key: ValueKey('stacked-${leaf.id}'),
                                    activeIndex: leaf.tabs
                                        .indexWhere(
                                          (t) => t.id == leaf.activeTabId,
                                        )
                                        .clamp(0, leaf.tabs.length - 1),
                                    titles: [
                                      for (final t in leaf.tabs)
                                        workspaceViewTitle(l10n, t),
                                    ],
                                    icons: [
                                      for (final t in leaf.tabs)
                                        workspaceViewIcon(t),
                                    ],
                                    onPageChanged: (index) {
                                      if (index < 0 ||
                                          index >= leaf.tabs.length) {
                                        return;
                                      }
                                      final target = leaf.tabs[index];
                                      if (target.id != leaf.activeTabId) {
                                        unawaited(
                                          _activateWorkspaceTab(leaf, target),
                                        );
                                      }
                                    },
                                    children: [
                                      for (final stackedTab in leaf.tabs)
                                        TickerMode(
                                          enabled:
                                              isActivePane &&
                                              stackedTab.id == leaf.activeTabId,
                                          child: _buildTabContent(
                                            controller,
                                            l10n,
                                            tier,
                                            stackedTab,
                                            leaf: leaf,
                                            isActivePane:
                                                isActivePane &&
                                                stackedTab.id ==
                                                    leaf.activeTabId,
                                          ),
                                        ),
                                    ],
                                  )
                                : KeyedSubtree(
                                    // Instant tab swaps: animating the whole tab
                                    // content retained ~150 MB of GPU raster
                                    // cache in Skia/Impeller (K34).
                                    key: ValueKey<String>(
                                      'tab-${tab?.id ?? 'empty'}-${tab?.kind.name ?? 'none'}',
                                    ),
                                    child: TickerMode(
                                      enabled: isActivePane,
                                      child: _buildTabContent(
                                        controller,
                                        l10n,
                                        tier,
                                        tab,
                                        leaf: leaf,
                                        isActivePane: isActivePane,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        // 4-way Obsidian-style drag-to-split zones (left, right, top, bottom).
                        Positioned(
                          top: edgeH,
                          bottom: edgeH,
                          left: 0,
                          width: edgeW,
                          child: _buildSplitDropZone(
                            leaf: leaf,
                            axis: SplitAxis.horizontal,
                            before: true,
                            canSplitSelf: canSplitSelf,
                          ),
                        ),
                        Positioned(
                          top: edgeH,
                          bottom: edgeH,
                          right: 0,
                          width: edgeW,
                          child: _buildSplitDropZone(
                            leaf: leaf,
                            axis: SplitAxis.horizontal,
                            before: false,
                            canSplitSelf: canSplitSelf,
                          ),
                        ),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: edgeH,
                          child: _buildSplitDropZone(
                            leaf: leaf,
                            axis: SplitAxis.vertical,
                            before: true,
                            canSplitSelf: canSplitSelf,
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          height: edgeH,
                          child: _buildSplitDropZone(
                            leaf: leaf,
                            axis: SplitAxis.vertical,
                            before: false,
                            canSplitSelf: canSplitSelf,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _syncFocusedPaneNote(WorkspacePaneLeafV2 leaf) async {
    final tab = leaf.activeTab;
    if (tab?.kind != WorkspaceViewKind.note) return;
    final path = tab?.notePath ?? '';
    if (path.isEmpty) return;
    _syncingNoteTab = true;
    try {
      await widget.controller.openNoteByPath(path, openDrawer: true);
    } finally {
      _syncingNoteTab = false;
    }
  }

  Widget _buildObsidianEmptyTab(
    WorkspaceController controller,
    AppLocalizations l10n,
    WorkspacePaneLeafV2? leaf,
  ) {
    Widget actionRow(
      IconData icon,
      String label,
      String shortcut,
      VoidCallback onTap,
    ) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AppTokens.iconSm, color: AppTokens.inkMuted),
              const SizedBox(width: 10),
              Text(
                label,
                style: AppTheme.ui(
                  size: AppTokens.textBody,
                  color: AppTokens.inkSecondary,
                  weight: FontWeight.w500,
                ),
              ),
              if (shortcut.isNotEmpty) ...[
                const SizedBox(width: 12),
                Text(
                  shortcut,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: FontWeight.w500,
                    color: AppTokens.inkMuted,
                    tabular: true,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppTokens.surface,
              shape: BoxShape.circle,
            ),
            child: Icon(
              LucideIcons.fileText,
              size: AppTokens.iconLg,
              color: AppTokens.inkMuted,
            ),
          ),
          const SizedBox(height: AppTokens.space3),
          Text(
            l10n.paneEmpty,
            style: AppTheme.ui(
              size: AppTokens.textSection,
              color: AppTokens.inkMuted,
              weight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: AppTokens.space4),
          actionRow(
            LucideIcons.filePlus,
            l10n.newNoteDialogTitle,
            'Ctrl+N',
            () => unawaited(_showNewNoteDialog()),
          ),
          actionRow(
            LucideIcons.search,
            l10n.quickSwitcherTitle,
            'Ctrl+O',
            () => controller.openOverlay(WorkspaceOverlay.quickSwitcher),
          ),
          actionRow(
            LucideIcons.network,
            l10n.ribbonGraph,
            'Ctrl+G',
            () => _session.openOrFocusView(WorkspaceViewKind.graph),
          ),
          if (leaf != null && leaf.activeTab != null && leaf.tabs.length > 1)
            actionRow(
              LucideIcons.x,
              l10n.close,
              'Ctrl+W',
              () => unawaited(_closeWorkspaceTab(leaf, leaf.activeTab!)),
            ),
        ],
      ),
    );
  }

  Widget _buildTabContent(
    WorkspaceController controller,
    AppLocalizations l10n,
    _LayoutTier tier,
    WorkspaceTabV2? tab, {
    WorkspacePaneLeafV2? leaf,
    bool isActivePane = true,
  }) {
    if (tab == null) {
      return _buildObsidianEmptyTab(controller, l10n, leaf);
    }
    final customView = _modules.viewType(tab.kind.name);
    if (customView != null) {
      return customView.builder(context, l10n, tab.notePath);
    }
    switch (tab.kind) {
      case WorkspaceViewKind.home:
        return _buildHomeView(controller, l10n);
      case WorkspaceViewKind.calendar:
        return _buildCalendarView(controller, l10n);
      case WorkspaceViewKind.graph:
        return _buildCanvasStage(controller, l10n: l10n, tier: tier);
      case WorkspaceViewKind.note:
        if ((tab.notePath ?? '').isEmpty &&
            (!controller.isDrawerOpen || controller.selectedNode == null)) {
          return _buildObsidianEmptyTab(controller, l10n, leaf);
        }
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
          isExpanded: _isDrawerExpanded,
          onToggleExpand: () =>
              setState(() => _isDrawerExpanded = !_isDrawerExpanded),
          tabId: tab.id,
          tabStateStore: _tabStates,
          editorToolbarItems: _modules.editorToolbarItems,
          onNavigateBack: _historyIndex > 0 ? () => _historyMove(-1) : null,
          onNavigateForward:
              _historyIndex >= 0 && _historyIndex < _historyPaths.length - 1
              ? () => _historyMove(1)
              : null,
          onRevealInExplorer: () {
            if (!_session.state.leftSidebarVisible) {
              _session.toggleLeftSidebar(visible: true);
              _lastControllerSidebarOpen = true;
              controller.setSidebarOpen(true);
            }
            _session.setLeftSection(WorkspaceLeftSection.files);
          },
        );
      case WorkspaceViewKind.search:
        return WorkspaceSearchSidebar(controller: controller, l10n: l10n);
      case WorkspaceViewKind.bookmarks:
        return WorkspaceBookmarksSidebar(controller: controller, l10n: l10n);
      case WorkspaceViewKind.relationQuery:
        return RelationQueryOverlay(
          controller: controller,
          embedded: true,
          onClose: () => _session.activateTab(
            _session.state.activeLeaf.id,
            _session.state.activeLeaf.tabs.first.id,
          ),
        );
      case WorkspaceViewKind.canvas:
        final canvasPath = (tab.notePath ?? '').isNotEmpty
            ? tab.notePath!
            : 'Board.canvas';
        return CanvasBoardView(
          key: ValueKey('canvas-${tab.id}-$canvasPath'),
          controller: controller,
          canvasRelativePath: canvasPath,
        );
      case WorkspaceViewKind.base:
        final basePath = (tab.notePath ?? '').isNotEmpty
            ? tab.notePath!
            : 'Vault.base';
        return BasesWorkspaceView(
          key: ValueKey('base-${tab.id}-$basePath'),
          controller: controller,
          baseRelativePath: basePath,
        );
      case WorkspaceViewKind.quickNotes:
        return QuickNotesBoardView(
          key: ValueKey('quicknotes-${tab.id}'),
          controller: controller,
          onOpenNote: (path) => _openNoteInNewTab(path),
          showVoiceCapture: _isModuleVisible('media'),
          showCameraCapture: _isModuleVisible('camera'),
        );
      case WorkspaceViewKind.rss:
        final rssView = _modules.viewType('rss');
        if (rssView != null) {
          return rssView.builder(context, l10n, tab.viewKey);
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
      case WorkspaceViewKind.fileViewer:
        final path = tab.notePath ?? '';
        final reg = FileViewerRegistry.instance.viewerForPath(path);
        if (reg != null) {
          return reg.builder(context, controller, path, tab.viewKey);
        }
        if (path.isEmpty) {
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
        return UnknownFileCard(controller: controller, relativePath: path);
      case WorkspaceViewKind.sketch:
        final sketchView = _modules.viewType('sketch');
        if (sketchView != null) {
          return sketchView.builder(context, l10n, null);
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
    _reminderTimer?.cancel();
    _pluginEventDebounce?.cancel();
    final mcp = McpService.instance;
    mcp.attention.removeListener(_onMcpAttentionChanged);
    mcp.openNoteHandler = null;
    mcp.insertTextHandler = null;
    mcp.runCommandHandler = null;
    unawaited(mcp.detach());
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

  _LayoutTier _tierForWidth(double width, [double height = double.infinity]) {
    // Landscape phones (short height) stay in the full-screen phone layout
    // instead of becoming a cramped tablet/desktop drawer layout.
    if (height < 500 && width < 1000) return _LayoutTier.phone;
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.controller.syncSystemReducedMotion(
      MediaQuery.disableAnimationsOf(context),
    );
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
        final tier = _tierForWidth(size.width, size.height);
        final activeTabKind = _session.state.activeLeaf.activeTab?.kind;
        final isGraphActive = tier != _LayoutTier.desktop
            ? !controller.isDrawerOpen
            : activeTabKind == WorkspaceViewKind.graph;
        final canFireGraphSingleKey =
            isGraphActive &&
            controller.overlay == WorkspaceOverlay.none &&
            !_isTypingInTextField;
        final shortcuts = <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
            if (isGraphActive) {
              if (tier == _LayoutTier.phone && !_mobileSearchOpen) {
                setState(() => _mobileSearchOpen = true);
              }
              _searchFocusNode.requestFocus();
            } else {
              controller.openOverlay(WorkspaceOverlay.quickSwitcher);
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () {
            if (isGraphActive) {
              if (tier == _LayoutTier.phone && !_mobileSearchOpen) {
                setState(() => _mobileSearchOpen = true);
              }
              _searchFocusNode.requestFocus();
            } else {
              controller.openOverlay(WorkspaceOverlay.quickSwitcher);
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
            _showNewNoteDialog();
          },
          const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () {
            _showNewNoteDialog();
          },
          const SingleActivator(LogicalKeyboardKey.keyG, control: true): () {
            _session.openOrFocusView(WorkspaceViewKind.graph);
          },
          const SingleActivator(LogicalKeyboardKey.keyG, meta: true): () {
            _session.openOrFocusView(WorkspaceViewKind.graph);
          },
          const SingleActivator(LogicalKeyboardKey.keyF): () {
            if (canFireGraphSingleKey) controller.requestFitToView();
          },
          const SingleActivator(LogicalKeyboardKey.keyR): () {
            if (canFireGraphSingleKey) controller.cycleOcclusionMode();
          },
          const SingleActivator(LogicalKeyboardKey.keyL): () {
            if (canFireGraphSingleKey) controller.toggleLinkMode();
          },
          const SingleActivator(LogicalKeyboardKey.space): () {
            if (canFireGraphSingleKey) {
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
            } else if (_popoutNotePath != null) {
              setState(() => _popoutNotePath = null);
            } else if (_isFiltersOpen) {
              setState(() => _isFiltersOpen = false);
            } else if (_mobileSearchOpen || controller.searchQuery.isNotEmpty) {
              _searchController.clear();
              controller.setSearchQuery('');
              _searchFocusNode.unfocus();
              if (_mobileSearchOpen) {
                setState(() => _mobileSearchOpen = false);
              }
            } else if (controller.isEditing) {
              controller.setEditing(false);
            } else if (tier != _LayoutTier.desktop && controller.isDrawerOpen) {
              controller.toggleDrawer();
            } else if (isGraphActive && controller.selectedNodeId != null) {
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
            if (controller.overlay == WorkspaceOverlay.none &&
                (activeTabKind == WorkspaceViewKind.note ||
                    controller.isDrawerOpen)) {
              controller.toggleEditing();
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyE, meta: true): () {
            if (controller.overlay == WorkspaceOverlay.none &&
                (activeTabKind == WorkspaceViewKind.note ||
                    controller.isDrawerOpen)) {
              controller.toggleEditing();
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyW, control: true): () {
            final leaf = _session.state.activeLeaf;
            final tab = leaf.activeTab;
            if (tab != null && !tab.pinned) {
              unawaited(_closeWorkspaceTab(leaf, tab));
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyW, meta: true): () {
            final leaf = _session.state.activeLeaf;
            final tab = leaf.activeTab;
            if (tab != null && !tab.pinned) {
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
          ..._modules.keybindings.buildBindings(_modules.commands),
        };

        Widget content = _buildRootLayout(controller, l10n: l10n, tier: tier);
        if (tier != _LayoutTier.desktop) {
          content = _buildPhoneChrome(controller, l10n, content);
        }

        final parentMedia = MediaQuery.of(context);
        final systemReducedMotion = parentMedia.disableAnimations;
        final effectiveReducedMotion =
            controller.reducedMotion || systemReducedMotion;
        final baseBody = tier == _LayoutTier.desktop
            ? SafeArea(child: content)
            : content;
        final framedBody = tier == _LayoutTier.desktop
            ? Stack(
                children: [
                  Positioned.fill(child: baseBody),
                  ..._buildFramelessResizeHandles(),
                ],
              )
            : baseBody;
        final dropAwareBody = _buildDropAware(framedBody, l10n);
        return MediaQuery(
          data: parentMedia.copyWith(
            textScaler: AppTextScaler(
              system: parentMedia.textScaler,
              userScale: controller.fontScale,
            ),
            disableAnimations: effectiveReducedMotion,
          ),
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
                  body: _buildOverlayStack(
                    dropAwareBody,
                    controller: controller,
                    l10n: l10n,
                  ),
                ),
              ),
            ),
          ),
        );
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
    } else if (controller.isDrawerOpen && _historyIndex > 0) {
      _historyMove(-1);
    } else if (controller.isEditing) {
      controller.setEditing(false);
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
          onCheckUpdates: _openUpdateDialog,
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
      case WorkspaceOverlay.globalReplace:
        panel = GlobalReplaceOverlay(
          key: const ValueKey<String>('overlay_global_replace'),
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.reminders:
        panel = RemindersOverlay(
          key: const ValueKey<String>('overlay_reminders'),
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.onboarding:
        panel = OnboardingOverlay(
          key: const ValueKey<String>('overlay_onboarding'),
          controller: controller,
          onDone: () async {
            await controller.preferences.saveOnboardingSeen(true);
            controller.closeOverlay();
          },
        );
      case WorkspaceOverlay.vaultManager:
        panel = VaultManagerOverlay(
          key: const ValueKey<String>('overlay_vault_manager'),
          controller: controller,
          onClose: controller.closeOverlay,
          onOpenVault: _pickVaultFolder,
          startHealth: controller.consumePendingVaultHealthRequest(),
        );
      case WorkspaceOverlay.none:
        panel = null;
    }
    final popoutNote = _popoutNotePath == null
        ? null
        : controller.snapshot.notes
              .where((n) => n.relativePath == _popoutNotePath)
              .firstOrNull;
    return Stack(
      children: [
        Positioned.fill(child: base),
        if (popoutNote != null)
          FloatingNoteWindow(
            note: popoutNote,
            controller: controller,
            onClose: () => setState(() => _popoutNotePath = null),
            onDockBack: () {
              final target = popoutNote.relativePath;
              setState(() => _popoutNotePath = null);
              unawaited(_openNoteInNewTab(target));
            },
          ),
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

    final activeTab = _session.state.activeLeaf.activeTab;

    Widget buildNonNoteTabView() {
      if (activeTab == null) return canvasStage;
      switch (activeTab.kind) {
        case WorkspaceViewKind.home:
          return _buildHomeView(controller, l10n);
        case WorkspaceViewKind.calendar:
          return _buildCalendarView(controller, l10n);
        case WorkspaceViewKind.graph:
          return canvasStage;
        case WorkspaceViewKind.note:
          return canvasStage;
        case WorkspaceViewKind.canvas:
          return CanvasBoardView(
            key: ValueKey(
              'mobile-canvas-${activeTab.id}-${activeTab.notePath}',
            ),
            controller: controller,
            canvasRelativePath: (activeTab.notePath ?? '').isNotEmpty
                ? activeTab.notePath!
                : 'Board.canvas',
          );
        case WorkspaceViewKind.base:
          return BasesWorkspaceView(
            key: ValueKey('mobile-base-${activeTab.id}-${activeTab.notePath}'),
            controller: controller,
            baseRelativePath: (activeTab.notePath ?? '').isNotEmpty
                ? activeTab.notePath!
                : 'Vault.base',
          );
        case WorkspaceViewKind.quickNotes:
          return QuickNotesBoardView(
            controller: controller,
            onOpenNote: (path) => _openNoteInNewTab(path),
            showVoiceCapture: _isModuleVisible('media'),
            showCameraCapture: _isModuleVisible('camera'),
          );
        case WorkspaceViewKind.rss:
          final rssView = _modules.viewType('rss');
          if (rssView != null) {
            return rssView.builder(context, l10n, activeTab.viewKey);
          }
          return canvasStage;
        case WorkspaceViewKind.fileViewer:
          final path = activeTab.notePath ?? '';
          final reg = FileViewerRegistry.instance.viewerForPath(path);
          if (reg != null) {
            return reg.builder(context, controller, path, activeTab.viewKey);
          }
          if (path.isNotEmpty) {
            return UnknownFileCard(controller: controller, relativePath: path);
          }
          return canvasStage;
        case WorkspaceViewKind.relationQuery:
          return RelationQueryOverlay(
            controller: controller,
            embedded: true,
            onClose: () => _session.openOrFocusView(WorkspaceViewKind.graph),
          );
        case WorkspaceViewKind.search:
          return WorkspaceSearchSidebar(controller: controller, l10n: l10n);
        case WorkspaceViewKind.bookmarks:
          return WorkspaceBookmarksSidebar(controller: controller, l10n: l10n);
        case WorkspaceViewKind.sketch:
          final sketchView = _modules.viewType('sketch');
          if (sketchView != null) {
            return sketchView.builder(context, l10n, null);
          }
          return canvasStage;
        case WorkspaceViewKind.plugin:
          final pluginView = activeTab.viewKey != null
              ? _modules.viewType(activeTab.viewKey!)
              : null;
          if (pluginView != null) {
            return pluginView.builder(context, l10n, activeTab.viewKey);
          }
          return canvasStage;
      }
    }

    if (controller.isDrawerOpen && controller.selectedNode != null) {
      return NoteDrawer(
        key: _mobileNoteDrawerKey,
        controller: controller,
        width: double.infinity,
        isExpanded: true,
        hideChromeHeader: true,
        tabId: activeTab?.id,
        tabStateStore: _tabStates,
        editorToolbarItems: _modules.editorToolbarItems,
      );
    }
    return buildNonNoteTabView();
  }

  void _updateState(VoidCallback fn) => setState(fn);
}

class _WindowControlButton extends StatefulWidget {
  const _WindowControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.destructive = false,
    this.buttonKey,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool destructive;
  final Key? buttonKey;

  @override
  State<_WindowControlButton> createState() => _WindowControlButtonState();
}

class _WindowControlButtonState extends State<_WindowControlButton> {
  bool _hovered = false;
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final duration = AppTokens.duration(
      const Duration(milliseconds: 90),
      reducedMotion: reducedMotion,
    );
    final active = _hovered || _pressed;
    final background = widget.destructive
        ? (_pressed
              ? AppTokens.signalRec
              : _hovered
              ? AppTokens.signalRec.withValues(alpha: 0.9)
              : Colors.transparent)
        : _pressed
        ? AppTokens.activeBg
        : _hovered
        ? AppTokens.hoverBg
        : Colors.transparent;
    final iconColor = widget.destructive
        ? (active ? Colors.white : AppTokens.inkSecondary)
        : (active ? AppTokens.inkPrimary : AppTokens.inkMuted);
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: Tooltip(
        message: widget.tooltip,
        waitDuration: const Duration(milliseconds: 320),
        exitDuration: const Duration(milliseconds: 80),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) {
            setState(() {
              _hovered = false;
              _pressed = false;
            });
          },
          child: GestureDetector(
            key: widget.buttonKey,
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            onTap: widget.onTap,
            child: AnimatedScale(
              scale: _pressed ? 0.92 : 1.0,
              duration: duration,
              curve: AppTokens.curveStandard,
              child: AnimatedContainer(
                duration: duration,
                curve: AppTokens.curveStandard,
                width: 44,
                height: AppTokens.topBarHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: background),
                child: Icon(
                  widget.icon,
                  size: AppTokens.iconXs,
                  color: iconColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
