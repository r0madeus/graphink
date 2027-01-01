import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/commands.dart';
import '../core/module.dart';
import '../state/workspace_controller.dart';
import '../ui/home/home_widgets.dart';
import 'builtin_modules.dart';

/// Built-in toggleable Home dashboard module: registers the core widget set,
/// the ribbon/command entry point and widget-specific settings forms.
class HomeModule extends LocusModule {
  const HomeModule(this.controller, this.actions);

  final WorkspaceController controller;
  final ModuleShellActions actions;

  @override
  String get id => 'home';

  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.homeTitle;

  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.homeModuleDesc;

  @override
  IconData get icon => LucideIcons.house;

  HomeWidgetHost get _host => HomeWidgetHost(
    controller: controller,
    openNote: (path, {newTab = false}) {
      final callback = actions.openHomeNote;
      if (callback != null) {
        callback(path, newTab: newTab);
      } else {
        unawaited(controller.openNoteByPath(path, openDrawer: true));
      }
    },
    openDailyNote: (date) {
      final callback = actions.openHomeDailyNote;
      if (callback != null) return callback(date);
      return controller.openOrCreateDailyNoteForDate(date);
    },
    openNewNote: () => unawaited(actions.newNoteDialog()),
    openVaultHealth: () {
      final callback = actions.openVaultHealthCenter;
      if (callback != null) {
        callback();
      } else {
        controller.openVaultHealthCenter();
      }
    },
    openActiveRecall: () {
      actions.openActiveRecall?.call();
    },
    openGraph: (path) {
      final callback = actions.openHomeGraph;
      if (callback != null) {
        callback(path);
      } else if (path != null) {
        unawaited(controller.openNoteByPath(path, openDrawer: false));
      }
    },
    openRss: () {
      actions.openRssReader?.call();
    },
    openCalendar: (date) {
      final callback = actions.openCalendar;
      if (callback != null) {
        callback(date);
      } else {
        unawaited(controller.openOrCreateDailyNoteForDate(date));
      }
    },
  );

  @override
  Future<void> enable(ModuleContext ctx) async {
    final openHome = actions.openHome;
    if (openHome != null) {
      ctx.registerRibbonAction(
        RibbonActionContribution(
          id: 'module.home',
          moduleId: id,
          icon: LucideIcons.house,
          tooltipBuilder: (l10n) => l10n.homeTitle,
          order: 7,
          onTap: openHome,
        ),
      );
      ctx.registerCommand(
        AppCommand(
          id: 'home.open',
          labelBuilder: (l10n) => l10n.homeTitle,
          groupBuilder: (l10n) => l10n.homeTitle,
          callback: () async => openHome(),
        ),
      );
    }

    ctx.registerHomeWidget(
      HomeWidgetContribution(
        id: 'heatmap',
        moduleId: id,
        icon: LucideIcons.flame,
        titleBuilder: (l10n) => l10n.homeHeatmapTitle,
        descriptionBuilder: (l10n) => l10n.homeHeatmapDesc,
        defaultSpan: 2,
        order: 10,
        builder: (context, l10n, config, onConfigChanged) =>
            HeatmapHomeWidget(host: _host, config: config),
        settingsBuilder: (context, l10n, config, onConfigChanged) {
          final weeksRaw = config['weeks'];
          final weeks = weeksRaw is num
              ? weeksRaw.toInt()
              : int.tryParse('${weeksRaw ?? ''}') ?? 26;
          return HomeNumberSetting(
            label: l10n.homeHeatmapSettingsWeeks,
            value: weeks,
            min: 4,
            max: 53,
            onChanged: (value) =>
                onConfigChanged(<String, dynamic>{...config, 'weeks': value}),
          );
        },
      ),
    );

    ctx.registerHomeWidget(
      HomeWidgetContribution(
        id: 'calendar',
        moduleId: id,
        icon: LucideIcons.calendarDays,
        titleBuilder: (l10n) => l10n.homeCalendarTitle,
        descriptionBuilder: (l10n) => l10n.homeCalendarDesc,
        defaultSpan: 1,
        order: 20,
        builder: (context, l10n, config, onConfigChanged) =>
            CalendarHomeWidget(host: _host),
      ),
    );

    ctx.registerHomeWidget(
      HomeWidgetContribution(
        id: 'recent_bookmarks',
        moduleId: id,
        icon: LucideIcons.bookmark,
        titleBuilder: (l10n) => l10n.homeRecentTitle,
        descriptionBuilder: (l10n) => l10n.homeRecentDesc,
        defaultSpan: 1,
        order: 30,
        builder: (context, l10n, config, onConfigChanged) =>
            RecentBookmarksHomeWidget(host: _host, config: config),
        settingsBuilder: (context, l10n, config, onConfigChanged) {
          final raw = config['limit'];
          final limit = raw is num
              ? raw.toInt()
              : int.tryParse('${raw ?? ''}') ?? 6;
          return HomeNumberSetting(
            label: l10n.homeLimitSetting,
            value: limit,
            min: 3,
            max: 12,
            onChanged: (value) =>
                onConfigChanged(<String, dynamic>{...config, 'limit': value}),
          );
        },
      ),
    );

    ctx.registerHomeWidget(
      HomeWidgetContribution(
        id: 'quick_capture',
        moduleId: id,
        icon: LucideIcons.zap,
        titleBuilder: (l10n) => l10n.homeCaptureTitle,
        descriptionBuilder: (l10n) => l10n.homeCaptureDesc,
        defaultSpan: 3,
        order: 40,
        builder: (context, l10n, config, onConfigChanged) =>
            QuickCaptureHomeWidget(host: _host, config: config),
        settingsBuilder: (context, l10n, config, onConfigChanged) {
          final target = config['target']?.toString() == 'daily'
              ? 'daily'
              : 'inbox';
          return HomeChoiceSetting(
            label: l10n.homeCaptureTarget,
            value: target,
            options: [
              (value: 'inbox', label: l10n.homeCaptureTargetInbox),
              (value: 'daily', label: l10n.homeCaptureTargetDaily),
            ],
            onChanged: (value) =>
                onConfigChanged(<String, dynamic>{...config, 'target': value}),
          );
        },
      ),
    );

    ctx.registerHomeWidget(
      HomeWidgetContribution(
        id: 'tasks',
        moduleId: id,
        icon: LucideIcons.listTodo,
        titleBuilder: (l10n) => l10n.homeTasksTitle,
        descriptionBuilder: (l10n) => l10n.homeTasksDesc,
        defaultSpan: 1,
        order: 50,
        builder: (context, l10n, config, onConfigChanged) =>
            OpenTasksHomeWidget(host: _host, config: config),
        settingsBuilder: (context, l10n, config, onConfigChanged) {
          final raw = config['limit'];
          final limit = raw is num
              ? raw.toInt()
              : int.tryParse('${raw ?? ''}') ?? 5;
          return HomeNumberSetting(
            label: l10n.homeLimitSetting,
            value: limit,
            min: 3,
            max: 10,
            onChanged: (value) =>
                onConfigChanged(<String, dynamic>{...config, 'limit': value}),
          );
        },
      ),
    );

    ctx.registerHomeWidget(
      HomeWidgetContribution(
        id: 'vault_health',
        moduleId: id,
        icon: LucideIcons.shieldCheck,
        titleBuilder: (l10n) => l10n.homeVaultHealthTitle,
        descriptionBuilder: (l10n) => l10n.homeVaultHealthDesc,
        defaultSpan: 1,
        order: 60,
        builder: (context, l10n, config, onConfigChanged) =>
            VaultPulseHomeWidget(host: _host),
      ),
    );

    ctx.registerHomeWidget(
      HomeWidgetContribution(
        id: 'concept_spotlight',
        moduleId: id,
        icon: LucideIcons.sparkles,
        titleBuilder: (l10n) => l10n.homeConceptTitle,
        descriptionBuilder: (l10n) => l10n.homeConceptDesc,
        defaultSpan: 1,
        order: 70,
        builder: (context, l10n, config, onConfigChanged) =>
            ConceptSpotlightHomeWidget(host: _host),
      ),
    );
  }
}
