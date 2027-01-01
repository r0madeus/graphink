import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/commands.dart';
import '../core/module.dart';
import 'builtin_modules.dart';

/// Built-in Calendar module: registers the ribbon/command entry point for the
/// full-screen calendar view.
class CalendarModule extends LocusModule {
  const CalendarModule(this.actions);

  final ModuleShellActions actions;

  static const String moduleId = 'calendar';

  @override
  String get id => moduleId;

  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.calendarTitle;

  @override
  ModuleLabelBuilder get descriptionBuilder =>
      (l10n) => l10n.calendarModuleDesc;

  @override
  IconData get icon => LucideIcons.calendarDays;

  @override
  Future<void> enable(ModuleContext ctx) async {
    final open = actions.openCalendar;
    if (open == null) return;
    ctx.registerRibbonAction(
      RibbonActionContribution(
        id: 'module.calendar',
        moduleId: id,
        icon: LucideIcons.calendarDays,
        tooltipBuilder: (l10n) => l10n.calendarTitle,
        order: 8,
        onTap: () => open(DateTime.now()),
      ),
    );
    ctx.registerCommand(
      AppCommand(
        id: 'calendar.open',
        labelBuilder: (l10n) => l10n.calendarTitle,
        groupBuilder: (l10n) => l10n.calendarTitle,
        callback: () async => open(DateTime.now()),
      ),
    );
  }
}
