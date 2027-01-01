import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/commands.dart';
import '../core/dictionary_lookup_coordinator.dart';
import '../core/file_viewer_registry.dart';
import '../core/media_service.dart';
import '../core/module.dart';
import '../core/settings.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../ui/media_player_view.dart';
import '../ui/pdf_viewer_view.dart';
import '../ui/sketch_view.dart';
import 'calendar_module.dart';
import 'home_module.dart';
import 'rss_module.dart';

/// Shell-level actions modules can invoke (dialogs/pickers that need context).
class ModuleShellActions {
  const ModuleShellActions({
    required this.newNoteDialog,
    required this.pickVaultFolder,
    required this.checkForUpdates,
    this.openQuickNotes,
    this.openRssReader,
    this.openSketch,
    this.openHome,
    this.openCalendar,
    this.openHomeNote,
    this.openHomeDailyNote,
    this.openVaultHealthCenter,
    this.openActiveRecall,
    this.openHomeGraph,
    this.openSavedRssNote,
    this.insertRssQuote,
    this.splitNoteDialog,
    this.openSlides,
    this.createUniqueNote,
  });

  final Future<void> Function() newNoteDialog;
  final Future<void> Function() pickVaultFolder;
  final Future<void> Function() checkForUpdates;
  final VoidCallback? openQuickNotes;
  final VoidCallback? openRssReader;
  final VoidCallback? openSketch;
  final VoidCallback? openHome;
  final void Function(DateTime date)? openCalendar;
  final void Function(String path, {bool newTab})? openHomeNote;
  final Future<void> Function(DateTime date)? openHomeDailyNote;
  final VoidCallback? openVaultHealthCenter;
  final VoidCallback? openActiveRecall;
  final void Function(String? path)? openHomeGraph;
  final ValueChanged<String>? openSavedRssNote;
  final Future<void> Function(String markdownQuote)? insertRssQuote;
  final Future<void> Function()? splitNoteDialog;
  final VoidCallback? openSlides;
  final Future<void> Function()? createUniqueNote;
}

class _GraphModule extends LocusModule {
  const _GraphModule(this.controller);
  final WorkspaceController controller;

  @override
  String get id => 'graph';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.moduleGraphName;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.moduleGraphDesc;
  @override
  IconData get icon => LucideIcons.network;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerSettings(
      SettingsSchema(
        moduleId: id,
        fields: <SettingField>[
          SettingField(
            key: 'graph.ambientMotion',
            label: (l10n) => l10n.settingsGraphAmbientMotion,
            kind: SettingKind.toggle,
            defaultValue: false,
          ),
          SettingField(
            key: 'graph.inlineBacklinks',
            label: (l10n) => l10n.settingsInlineBacklinks,
            kind: SettingKind.toggle,
            defaultValue: true,
          ),
        ],
      ),
    );
    void syncGraphSettings() {
      final ambient = ctx.settings.get<bool>('graph.ambientMotion');
      if (ambient != null) unawaited(controller.setGraphAmbientMotion(ambient));
      final inline = ctx.settings.get<bool>('graph.inlineBacklinks');
      if (inline != null) unawaited(controller.setInlineBacklinks(inline));
    }

    ctx.settings.addListener(syncGraphSettings);
    ctx.cleanups.add(() => ctx.settings.removeListener(syncGraphSettings));
    syncGraphSettings();
    ctx.registerCommand(
      AppCommand(
        id: 'graph.toggleView',
        labelBuilder: (l10n) => l10n.commandToggleView,
        groupBuilder: (l10n) => l10n.moduleGraphName,
        callback: () async => controller.setViewMode(
          controller.viewMode == GraphViewMode.network
              ? GraphViewMode.lens
              : GraphViewMode.network,
        ),
      ),
    );
    ctx.registerCommand(
      AppCommand(
        id: 'graph.fit',
        labelBuilder: (l10n) => l10n.commandFitView,
        groupBuilder: (l10n) => l10n.moduleGraphName,
        callback: () async => controller.requestFitToView(),
      ),
    );
    ctx.registerCommand(
      AppCommand(
        id: 'graph.cycleStudy',
        labelBuilder: (l10n) => l10n.commandToggleStudy,
        groupBuilder: (l10n) => l10n.moduleGraphName,
        callback: () async => controller.cycleOcclusionMode(),
      ),
    );
    ctx.registerCommand(
      AppCommand(
        id: 'graph.toggleConnect',
        labelBuilder: (l10n) => l10n.commandToggleLinkMode,
        groupBuilder: (l10n) => l10n.moduleGraphName,
        callback: () async => controller.toggleLinkMode(),
      ),
    );
    ctx.registerCommand(
      AppCommand(
        id: 'graph.relationQuery',
        labelBuilder: (l10n) => l10n.commandRelationQuery,
        groupBuilder: (l10n) => l10n.moduleGraphName,
        callback: () async =>
            controller.openOverlay(WorkspaceOverlay.relationQuery),
      ),
      defaults: const <String>['Alt+Q'],
    );
  }
}

class _CommandPaletteModule extends LocusModule {
  const _CommandPaletteModule(this.controller);
  final WorkspaceController controller;

  @override
  String get id => 'command-palette';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.moduleCommandsName;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.moduleCommandsDesc;
  @override
  IconData get icon => LucideIcons.terminal;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerCommand(
      AppCommand(
        id: 'commandPalette.open',
        labelBuilder: (l10n) => l10n.commandPaletteTitle,
        groupBuilder: (l10n) => l10n.moduleCommandsName,
        callback: () async =>
            controller.openOverlay(WorkspaceOverlay.commandPalette),
      ),
      defaults: const <String>['Ctrl+P', 'Meta+P'],
    );
  }
}

class _SearchModule extends LocusModule {
  const _SearchModule(this.controller);
  final WorkspaceController controller;

  @override
  String get id => 'search';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.moduleSearchName;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.moduleSearchDesc;
  @override
  IconData get icon => LucideIcons.search;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerCommand(
      AppCommand(
        id: 'search.quickSwitch',
        labelBuilder: (l10n) => l10n.quickSwitcherTitle,
        groupBuilder: (l10n) => l10n.moduleSearchName,
        callback: () async =>
            controller.openOverlay(WorkspaceOverlay.quickSwitcher),
      ),
      defaults: const <String>['Ctrl+O', 'Meta+O'],
    );
    ctx.registerCommand(
      AppCommand(
        id: 'search.global',
        labelBuilder: (l10n) => l10n.globalSearchTitle,
        groupBuilder: (l10n) => l10n.moduleSearchName,
        callback: () async =>
            controller.openOverlay(WorkspaceOverlay.globalSearch),
      ),
      defaults: const <String>['Ctrl+Shift+F', 'Meta+Shift+F'],
    );
    ctx.registerCommand(
      AppCommand(
        id: 'reminders.open',
        labelBuilder: (l10n) => l10n.commandReminders,
        groupBuilder: (l10n) => l10n.moduleSearchName,
        callback: () async =>
            controller.openOverlay(WorkspaceOverlay.reminders),
      ),
    );
    ctx.registerCommand(
      AppCommand(
        id: 'search.globalReplace',
        labelBuilder: (l10n) => l10n.commandGlobalReplace,
        groupBuilder: (l10n) => l10n.moduleSearchName,
        callback: () async =>
            controller.openOverlay(WorkspaceOverlay.globalReplace),
      ),
      defaults: const <String>['Ctrl+Shift+H', 'Meta+Shift+H'],
    );
  }
}

class _FilesModule extends LocusModule {
  const _FilesModule(this.controller, this.actions);
  final WorkspaceController controller;
  final ModuleShellActions actions;

  @override
  String get id => 'files';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.moduleFilesName;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.moduleFilesDesc;
  @override
  IconData get icon => LucideIcons.folderClosed;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerCommand(
      AppCommand(
        id: 'files.toggle',
        labelBuilder: (l10n) => l10n.commandOpenFiles,
        groupBuilder: (l10n) => l10n.moduleFilesName,
        callback: () async => controller.toggleSidebar(),
      ),
      defaults: const <String>['Ctrl+Shift+E', 'Meta+Shift+E'],
    );
    ctx.registerCommand(
      AppCommand(
        id: 'files.newNote',
        labelBuilder: (l10n) => l10n.commandNewNote,
        groupBuilder: (l10n) => l10n.moduleFilesName,
        callback: actions.newNoteDialog,
      ),
    );
    ctx.registerCommand(
      AppCommand(
        id: 'files.openVault',
        labelBuilder: (l10n) => l10n.commandOpenVault,
        groupBuilder: (l10n) => l10n.moduleFilesName,
        callback: actions.pickVaultFolder,
      ),
    );
    ctx.registerCommand(
      AppCommand(
        id: 'files.reloadVault',
        labelBuilder: (l10n) => l10n.commandReloadVault,
        groupBuilder: (l10n) => l10n.moduleFilesName,
        callback: () async => controller.reloadCurrentVault(),
      ),
    );
    ctx.registerCommand(
      AppCommand(
        id: 'files.loadDemo',
        labelBuilder: (l10n) => l10n.commandLoadDemo,
        groupBuilder: (l10n) => l10n.moduleFilesName,
        callback: () async => controller.loadSampleVault(),
      ),
    );
  }
}

class _EditorModule extends LocusModule {
  const _EditorModule(this.controller, this.actions);
  final WorkspaceController controller;
  final ModuleShellActions actions;

  @override
  String get id => 'editor';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.moduleEditorName;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.moduleEditorDesc;
  @override
  IconData get icon => LucideIcons.penLine;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerCommand(
      AppCommand(
        id: 'editor.toggleBookmark',
        labelBuilder: (l10n) => l10n.toggleBookmarkCommand,
        groupBuilder: (l10n) => l10n.moduleEditorName,
        callback: () async => controller.toggleBookmark(),
      ),
      defaults: const <String>['Alt+B'],
    );
    if (actions.splitNoteDialog != null) {
      ctx.registerCommand(
        AppCommand(
          id: 'editor.splitNote',
          labelBuilder: (l10n) => l10n.splitNoteCommand,
          groupBuilder: (l10n) => l10n.moduleEditorName,
          callback: () async => actions.splitNoteDialog?.call(),
        ),
      );
    }
    if (actions.openSlides != null) {
      ctx.registerCommand(
        AppCommand(
          id: 'editor.slides',
          labelBuilder: (l10n) => l10n.openSlidesCommand,
          groupBuilder: (l10n) => l10n.moduleEditorName,
          callback: () async => actions.openSlides?.call(),
        ),
      );
    }
  }
}

class _RandomNoteModule extends LocusModule {
  const _RandomNoteModule(this.controller);
  final WorkspaceController controller;

  @override
  String get id => 'random-note';
  @override
  ModuleLabelBuilder get nameBuilder => (l10n) => l10n.moduleRandomName;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.moduleRandomDesc;
  @override
  IconData get icon => LucideIcons.shuffle;

  @override
  Future<void> enable(ModuleContext ctx) async {
    Future<void> openRandom() async {
      final notes = controller.snapshot.notes
          .where((note) => note.relativePath.isNotEmpty)
          .toList(growable: false);
      if (notes.isEmpty) return;
      final currentId = controller.selectedNode?.id;
      final pool = notes.length > 1 && currentId != null
          ? notes.where((note) => note.id != currentId).toList(growable: false)
          : notes;
      final pick = pool[math.Random().nextInt(pool.length)];
      controller.selectNode(pick.id, openDrawer: true);
    }

    ctx.registerCommand(
      AppCommand(
        id: 'randomNote.open',
        labelBuilder: (l10n) => l10n.commandRandomNote,
        groupBuilder: (l10n) => l10n.moduleRandomName,
        callback: openRandom,
      ),
    );
    ctx.registerRibbonAction(
      RibbonActionContribution(
        id: 'module.randomNote',
        moduleId: id,
        icon: LucideIcons.shuffle,
        tooltipBuilder: (l10n) => l10n.moduleRandomName,
        order: 25,
        onTap: () => unawaited(openRandom()),
      ),
    );
  }
}

class _UniqueNoteModule extends LocusModule {
  const _UniqueNoteModule(this.actions);
  final ModuleShellActions actions;

  @override
  String get id => 'unique-note';
  @override
  ModuleLabelBuilder get nameBuilder => (l10n) => l10n.uniqueNoteGroup;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.uniqueNoteDesc;
  @override
  IconData get icon => LucideIcons.fileClock;

  @override
  Future<void> enable(ModuleContext ctx) async {
    final create = actions.createUniqueNote;
    if (create == null) return;
    ctx.registerCommand(
      AppCommand(
        id: 'uniqueNote.create',
        labelBuilder: (l10n) => l10n.uniqueNoteCommand,
        groupBuilder: (l10n) => l10n.uniqueNoteGroup,
        callback: create,
      ),
    );
    ctx.registerRibbonAction(
      RibbonActionContribution(
        id: 'module.uniqueNote',
        moduleId: id,
        icon: LucideIcons.fileClock,
        tooltipBuilder: (l10n) => l10n.uniqueNoteCommand,
        order: 26,
        onTap: () => unawaited(create()),
      ),
    );
  }
}

class _DictionaryModule extends LocusModule {
  const _DictionaryModule();

  @override
  String get id => 'dictionary';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.moduleDictionaryName;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.moduleDictionaryDesc;
  @override
  IconData get icon => LucideIcons.bookOpen;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerCommand(
      AppCommand(
        id: 'dictionary.lookup',
        labelBuilder: (l10n) => l10n.dictionaryLookupAction,
        groupBuilder: (l10n) => l10n.moduleDictionaryName,
        callback: () async =>
            DictionaryLookupCoordinator.instance.lookupSelection(),
        isEnabled: () => DictionaryLookupCoordinator.instance.hasActiveHost,
      ),
      defaults: const <String>['Ctrl+Shift+D', 'Meta+Shift+D'],
    );
  }
}

class _PanelsModule extends LocusModule {
  const _PanelsModule(this.controller);
  final WorkspaceController controller;

  @override
  String get id => 'panels';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.modulePanelsName;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.modulePanelsDesc;
  @override
  IconData get icon => LucideIcons.panelRight;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerCommand(
      AppCommand(
        id: 'panels.toggle',
        labelBuilder: (l10n) => l10n.commandToggleContextPanel,
        groupBuilder: (l10n) => l10n.modulePanelsName,
        callback: () async {
          if (controller.overlay == WorkspaceOverlay.contextPanel) {
            controller.closeOverlay();
          } else {
            controller.openOverlay(WorkspaceOverlay.contextPanel);
          }
        },
      ),
      defaults: const <String>['Ctrl+Shift+B', 'Meta+Shift+B'],
    );
  }
}

class _DailyNotesModule extends LocusModule {
  const _DailyNotesModule(this.controller);
  final WorkspaceController controller;

  @override
  String get id => 'daily-notes';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.moduleDailyName;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.moduleDailyDesc;
  @override
  IconData get icon => LucideIcons.calendarDays;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerSettings(
      SettingsSchema(
        moduleId: id,
        fields: <SettingField>[
          SettingField(
            key: 'daily-notes.folder',
            label: (l10n) => l10n.settingsDailyFolder,
            kind: SettingKind.text,
            defaultValue: 'Günlük',
          ),
        ],
      ),
    );
    ctx.registerCommand(
      AppCommand(
        id: 'dailyNotes.openToday',
        labelBuilder: (l10n) => l10n.dailyNoteCommand,
        groupBuilder: (l10n) => l10n.moduleDailyName,
        callback: () async {
          String two(int v) => v.toString().padLeft(2, '0');
          final now = DateTime.now();
          final title = '${now.year}-${two(now.month)}-${two(now.day)}';
          final folderSetting = ctx.settings.getString(
            'daily-notes.folder',
            fallback: controller.dailyFolder,
          );
          final folder = folderSetting.trim().replaceAll(
            RegExp(r'^/+|/+$'),
            '',
          );
          final relative = folder.isEmpty ? '$title.md' : '$folder/$title.md';
          final existing = controller.snapshot.notes
              .where((n) => n.relativePath == relative)
              .firstOrNull;
          if (existing != null) {
            await controller.openNoteByPath(existing.relativePath);
            controller.closeOverlay();
            return;
          }
          final id = await controller.createNote(
            title: title,
            folder: folder,
            initialBody: '# $title\n\n',
          );
          if (id != null) controller.closeOverlay();
        },
      ),
      defaults: const <String>['Alt+D'],
    );
  }
}

class _TemplatesModule extends LocusModule {
  const _TemplatesModule(this.controller);
  final WorkspaceController controller;

  @override
  String get id => 'templates';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.moduleTemplatesName;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.moduleTemplatesDesc;
  @override
  IconData get icon => LucideIcons.copy;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerSettings(
      SettingsSchema(
        moduleId: id,
        fields: <SettingField>[
          SettingField(
            key: 'templates.folder',
            label: (l10n) => l10n.settingsTemplatesFolder,
            kind: SettingKind.text,
            defaultValue: 'Templates',
          ),
        ],
      ),
    );
    ctx.registerCommand(
      AppCommand(
        id: 'templates.newFrom',
        labelBuilder: (l10n) => l10n.newFromTemplateCommand,
        groupBuilder: (l10n) => l10n.moduleTemplatesName,
        callback: () async =>
            controller.openOverlay(WorkspaceOverlay.templates),
      ),
    );
  }
}

class _BookmarksModule extends LocusModule {
  const _BookmarksModule(this.controller);
  final WorkspaceController controller;

  @override
  String get id => 'bookmarks';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.moduleBookmarksName;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.moduleBookmarksDesc;
  @override
  IconData get icon => LucideIcons.bookmark;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerCommand(
      AppCommand(
        id: 'bookmarks.open',
        labelBuilder: (l10n) => l10n.openBookmarksCommand,
        groupBuilder: (l10n) => l10n.moduleBookmarksName,
        callback: () async =>
            controller.openOverlay(WorkspaceOverlay.bookmarks),
      ),
      defaults: const <String>['Alt+1'],
    );
  }
}

class _WorkspaceModule extends LocusModule {
  const _WorkspaceModule(this.controller);
  final WorkspaceController controller;

  @override
  String get id => 'workspace';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.workspaceTitle;
  @override
  IconData get icon => LucideIcons.layoutPanelLeft;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerCommand(
      AppCommand(
        id: 'workspace.open',
        labelBuilder: (l10n) => l10n.workspaceTitle,
        callback: () async =>
            controller.openOverlay(WorkspaceOverlay.workspace),
      ),
      defaults: const <String>['Alt+W'],
    );
    ctx.registerCommand(
      AppCommand(
        id: 'settings.open',
        labelBuilder: (l10n) => l10n.commandOpenSettings,
        callback: () async => controller.openOverlay(WorkspaceOverlay.settings),
      ),
      defaults: const <String>['Ctrl+Alt+S', 'Meta+Alt+S'],
    );
    ctx.registerCommand(
      AppCommand(
        id: 'plugins.open',
        labelBuilder: (l10n) => l10n.pluginsTitle,
        callback: () async => controller.openOverlay(WorkspaceOverlay.plugins),
      ),
      defaults: const <String>['Alt+P'],
    );
  }
}

class _UpdatesModule extends LocusModule {
  const _UpdatesModule(this.actions);
  final ModuleShellActions actions;

  @override
  String get id => 'updates';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.checkForUpdates;
  @override
  IconData get icon => LucideIcons.refreshCw;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerCommand(
      AppCommand(
        id: 'updates.check',
        labelBuilder: (l10n) => l10n.commandCheckUpdates,
        callback: actions.checkForUpdates,
      ),
    );
  }
}

class _QuickNotesModule extends LocusModule {
  const _QuickNotesModule(this.actions);
  final ModuleShellActions actions;

  @override
  String get id => 'quick-notes';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.quickNotesTitle;
  @override
  IconData get icon => LucideIcons.stickyNote;

  @override
  Future<void> enable(ModuleContext ctx) async {
    final open = actions.openQuickNotes;
    if (open != null) {
      ctx.registerRibbonAction(
        RibbonActionContribution(
          id: 'module.quickNotes',
          moduleId: id,
          icon: LucideIcons.stickyNote,
          tooltipBuilder: (l10n) => l10n.quickNotesTitle,
          order: 9,
          onTap: open,
        ),
      );
      ctx.registerCommand(
        AppCommand(
          id: 'quickNotes.open',
          labelBuilder: (l10n) => l10n.quickNotesTitle,
          callback: () async => open(),
        ),
      );
    }
  }
}

class _PdfViewerModule extends LocusModule {
  const _PdfViewerModule();

  @override
  String get id => 'pdf-viewer';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (_) => 'PDF Viewer';
  @override
  IconData get icon => LucideIcons.fileText;

  @override
  Future<void> enable(ModuleContext ctx) async {
    FileViewerRegistry.instance.register(
      FileViewerRegistration(
        id: 'builtin.pdf',
        label: 'PDF Viewer',
        icon: LucideIcons.fileText,
        extensions: const <String>{'.pdf'},
        builder: (context, controller, relativePath, fragment) => PdfViewerView(
          controller: controller,
          relativePath: relativePath,
          initialPage: PdfViewerView.parsePageFragment(fragment),
        ),
      ),
    );
    ctx.cleanups.add(() {
      FileViewerRegistry.instance.unregister('builtin.pdf');
    });
  }
}

class _MediaModule extends LocusModule {
  const _MediaModule(this.controller);
  final WorkspaceController controller;

  @override
  String get id => 'media';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.mediaRecordVoice;
  @override
  IconData get icon => LucideIcons.music;

  @override
  Future<void> enable(ModuleContext ctx) async {
    registerMediaFileViewers(FileViewerRegistry.instance);
    ctx.cleanups.add(() {
      FileViewerRegistry.instance.unregister('builtin.audio');
      FileViewerRegistry.instance.unregister('builtin.video');
    });

    ctx.registerEditorToolbarItem(
      EditorToolbarContribution(
        id: 'module.media.voiceRecord',
        moduleId: id,
        order: 10,
        builder: (context, l10n, insertSnippet, _) {
          return ListenableBuilder(
            listenable: MediaService.instance,
            builder: (context, _) {
              final rec = MediaService.instance.isRecording;
              return Tooltip(
                message: rec ? l10n.mediaStopRecording : l10n.mediaRecordVoice,
                child: InkWell(
                  onTap: () => unawaited(() async {
                    final root = controller.snapshot.rootPath;
                    if (root.isEmpty || controller.snapshot.isSample) return;
                    if (MediaService.instance.isRecording) {
                      final rel = await MediaService.instance
                          .stopVoiceRecording(root);
                      if (rel != null) {
                        await insertSnippet('![[$rel]]\n');
                      }
                    } else {
                      await MediaService.instance.startVoiceRecording(root);
                    }
                  }()),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          rec ? LucideIcons.square : LucideIcons.mic,
                          size: 13,
                          color: rec ? AppTokens.signalRec : AppTokens.inkMuted,
                        ),
                        if (rec) ...[
                          const SizedBox(width: 3),
                          Text(
                            MediaService.formatTimestamp(
                              MediaService.instance.recordingElapsed,
                            ),
                            style: AppTheme.mono(
                              size: 10.5,
                              color: AppTokens.signalRec,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _CameraModule extends LocusModule {
  const _CameraModule(this.controller);
  final WorkspaceController controller;

  @override
  String get id => 'camera';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.mediaCapturePhoto;
  @override
  IconData get icon => LucideIcons.camera;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerEditorToolbarItem(
      EditorToolbarContribution(
        id: 'module.camera.capture',
        moduleId: id,
        order: 20,
        builder: (context, l10n, _, insertImageFromPath) {
          return Tooltip(
            message: l10n.mediaCapturePhoto,
            child: InkWell(
              onTap: () => unawaited(() async {
                if (controller.snapshot.isSample) return;
                final path = await MediaService.instance.captureCameraPhoto();
                if (path != null && path.isNotEmpty) {
                  await insertImageFromPath(path);
                }
              }()),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  LucideIcons.camera,
                  size: 13,
                  color: AppTokens.inkMuted,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Built-in core modules. All features stay toggleable "lego" pieces.
class _SketchModule extends LocusModule {
  const _SketchModule(this.controller, this.actions);
  final WorkspaceController controller;
  final ModuleShellActions actions;

  @override
  String get id => 'sketch';
  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.sketchTitle;
  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.sketchDesc;
  @override
  IconData get icon => LucideIcons.pencilRuler;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerViewType(
      ViewTypeContribution(
        kind: 'sketch',
        moduleId: id,
        icon: LucideIcons.pencilRuler,
        labelBuilder: (l10n) => l10n.sketchTitle,
        builder: (context, l10n, _) => SketchView(controller: controller),
      ),
    );
    final open = actions.openSketch;
    if (open != null) {
      ctx.registerRibbonAction(
        RibbonActionContribution(
          id: 'module.sketch',
          moduleId: id,
          icon: LucideIcons.pencilRuler,
          tooltipBuilder: (l10n) => l10n.sketchTitle,
          order: 12,
          onTap: open,
        ),
      );
      ctx.registerCommand(
        AppCommand(
          id: 'sketch.open',
          labelBuilder: (l10n) => l10n.sketchTitle,
          callback: () async => open(),
        ),
      );
    }
  }
}

List<LocusModule> buildBuiltInModules(
  WorkspaceController controller,
  ModuleShellActions actions,
) {
  return <LocusModule>[
    _GraphModule(controller),
    _FilesModule(controller, actions),
    _SearchModule(controller),
    _CommandPaletteModule(controller),
    _EditorModule(controller, actions),
    const _DictionaryModule(),
    _PanelsModule(controller),
    _DailyNotesModule(controller),
    _TemplatesModule(controller),
    _BookmarksModule(controller),
    HomeModule(controller, actions),
    CalendarModule(actions),
    _QuickNotesModule(actions),
    RssReaderModule(controller, actions),
    _SketchModule(controller, actions),
    const _PdfViewerModule(),
    _MediaModule(controller),
    _CameraModule(controller),
    _RandomNoteModule(controller),
    _UniqueNoteModule(actions),
    _WorkspaceModule(controller),
    _UpdatesModule(actions),
  ];
}
