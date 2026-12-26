import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/commands.dart';
import '../core/module.dart';
import '../core/settings.dart';
import '../state/workspace_controller.dart';

/// Shell-level actions modules can invoke (dialogs/pickers that need context).
class ModuleShellActions {
  const ModuleShellActions({
    required this.newNoteDialog,
    required this.pickVaultFolder,
    required this.checkForUpdates,
  });

  final Future<void> Function() newNoteDialog;
  final Future<void> Function() pickVaultFolder;
  final Future<void> Function() checkForUpdates;
}

class _GraphModule extends GraphinkModule {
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

class _CommandPaletteModule extends GraphinkModule {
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

class _SearchModule extends GraphinkModule {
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
  }
}

class _FilesModule extends GraphinkModule {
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

class _EditorModule extends GraphinkModule {
  const _EditorModule(this.controller);
  final WorkspaceController controller;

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
  }
}

class _PanelsModule extends GraphinkModule {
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

class _DailyNotesModule extends GraphinkModule {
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
          final two = (int v) => v.toString().padLeft(2, '0');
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

class _TemplatesModule extends GraphinkModule {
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

class _BookmarksModule extends GraphinkModule {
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

class _WorkspaceModule extends GraphinkModule {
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

class _UpdatesModule extends GraphinkModule {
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

/// Built-in core modules. All features stay toggleable "lego" pieces.
List<GraphinkModule> buildBuiltInModules(
  WorkspaceController controller,
  ModuleShellActions actions,
) {
  return <GraphinkModule>[
    _GraphModule(controller),
    _FilesModule(controller, actions),
    _SearchModule(controller),
    _CommandPaletteModule(controller),
    _EditorModule(controller),
    _PanelsModule(controller),
    _DailyNotesModule(controller),
    _TemplatesModule(controller),
    _BookmarksModule(controller),
    _WorkspaceModule(controller),
    _UpdatesModule(actions),
  ];
}
