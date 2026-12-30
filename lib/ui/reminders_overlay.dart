import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/task_reminders.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'responsive_utils.dart';

/// Lists overdue, today's and upcoming dated tasks across the vault.
class RemindersOverlay extends StatefulWidget {
  const RemindersOverlay({
    required this.controller,
    required this.onClose,
    this.now,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;
  final DateTime? now;

  @override
  State<RemindersOverlay> createState() => _RemindersOverlayState();
}

class _RemindersOverlayState extends State<RemindersOverlay> {
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final touch = isTouchLayout(context);
    final now = widget.now ?? DateTime.now();
    final all = TaskReminderParser.parseAll(widget.controller.snapshot.notes);
    final dueCount = all
        .where(
          (reminder) =>
              !reminder.dueAt.isAfter(now) || reminder.isDueToday(now),
        )
        .length;
    final visible = _showAll
        ? all
        : all
              .where(
                (reminder) =>
                    !reminder.dueAt.isAfter(now.add(const Duration(days: 30))),
              )
              .toList(growable: false);

    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(320.0, 620.0),
        constraints: const BoxConstraints(maxHeight: 620),
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          border: Border.all(color: AppTokens.borderSubtle, width: 1),
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          boxShadow: AppTheme.elevatedShadow(),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: touch
                  ? AppTokens.mobileTopBarHeight
                  : AppTokens.modalHeaderHeight,
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space5),
              decoration: BoxDecoration(
                color: AppTokens.surface,
                border: Border(
                  bottom: BorderSide(
                    color: AppTokens.borderSubtle,
                    width: 0.75,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.alarmClock,
                    size: AppTokens.iconSm,
                    color: AppTokens.inkSecondary,
                  ),
                  const SizedBox(width: AppTokens.space2 + 2),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.remindersTitle,
                          style: AppTheme.ui(
                            size: AppTokens.textSection,
                            weight: FontWeight.w600,
                          ),
                        ),
                        if (dueCount > 0)
                          Text(
                            l10n.remindersDueCount(dueCount),
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.signalRec,
                              weight: FontWeight.w600,
                              tabular: true,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    iconSize: touch ? AppTokens.iconMd : AppTokens.iconSm,
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints(
                      minWidth: touch ? kMinTouchTarget : 32,
                      minHeight: touch ? kMinTouchTarget : 32,
                    ),
                    onPressed: widget.onClose,
                    icon: Icon(LucideIcons.x, color: AppTokens.inkSecondary),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space5,
                AppTokens.space2,
                AppTokens.space5,
                AppTokens.space2,
              ),
              child: Row(
                children: [
                  Text(
                    l10n.remindersTitle,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => setState(() => _showAll = !_showAll),
                    child: Text(
                      _showAll ? l10n.remindersUpcoming : l10n.remindersShowAll,
                      style: AppTheme.ui(size: AppTokens.textKicker),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppTokens.borderSubtle),
            Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppTokens.space6),
                        child: Text(
                          l10n.remindersEmpty,
                          textAlign: TextAlign.center,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            color: AppTokens.inkMuted,
                            height: 1.5,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(AppTokens.space4),
                      itemCount: visible.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppTokens.space2),
                      itemBuilder: (context, index) {
                        final reminder = visible[index];
                        final overdue =
                            reminder.dueAt.isBefore(now) &&
                            !reminder.isDueToday(now);
                        final today = reminder.isDueToday(now);
                        final color = overdue || today
                            ? AppTokens.signalRec
                            : AppTokens.inkSecondary;
                        return Material(
                          color: AppTokens.surface,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusMd,
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusMd,
                            ),
                            hoverColor: AppTokens.hoverBg,
                            onTap: () {
                              widget.onClose();
                              widget.controller.openNoteByPath(
                                reminder.noteRelativePath,
                                openDrawer: true,
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(AppTokens.space3),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    overdue
                                        ? LucideIcons.triangleAlert
                                        : today
                                        ? LucideIcons.alarmClock
                                        : LucideIcons.calendarClock,
                                    size: AppTokens.iconSm,
                                    color: color,
                                  ),
                                  const SizedBox(width: AppTokens.space3),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          reminder.text,
                                          style: AppTheme.ui(
                                            size: AppTokens.textMeta,
                                            weight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          overdue
                                              ? '${l10n.remindersOverdue} · ${reminder.dueLabel}'
                                              : today
                                              ? '${l10n.remindersToday} · ${reminder.dueLabel}'
                                              : reminder.dueLabel,
                                          style: AppTheme.ui(
                                            size: AppTokens.textKicker,
                                            color: color,
                                            tabular: true,
                                          ),
                                        ),
                                        Text(
                                          reminder.noteRelativePath,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTheme.ui(
                                            size: AppTokens.textKicker,
                                            color: AppTokens.inkMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    LucideIcons.arrowUpRight,
                                    size: AppTokens.iconXs,
                                    color: AppTokens.inkMuted,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
