import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/calendar/calendar_aggregator.dart';
import '../core/calendar/calendar_models.dart';
import '../core/calendar/calendar_service.dart';
import '../core/calendar/calendar_store.dart';
import '../core/calendar/calendar_writer.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'locus_ui.dart';

enum CalendarViewMode { month, week, agenda }

class CalendarView extends StatefulWidget {
  const CalendarView({
    required this.controller,
    required this.openNote,
    required this.openDailyNote,
    this.initialDate,
    this.clock,
    super.key,
  });

  final WorkspaceController controller;
  final Future<void> Function(String path, {int? line}) openNote;
  final Future<void> Function(DateTime date) openDailyNote;
  final DateTime? initialDate;
  final DateTime Function()? clock;

  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> {
  CalendarViewMode _mode = CalendarViewMode.month;
  late DateTime _selectedDate;
  late DateTime _anchorMonth;
  String _boundRoot = '';
  CalendarStore? _store;
  CalendarService? _service;
  List<CalendarSubscription> _subscriptions = const <CalendarSubscription>[];
  List<CalendarEvent> _externalEvents = const <CalendarEvent>[];
  final ScrollController _weekScrollController = ScrollController(
    initialScrollOffset: 7 * 44.0,
  );

  WorkspaceController get _controller => widget.controller;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    final initial = calendarDateOnly(widget.initialDate ?? _now);
    _selectedDate = initial;
    _anchorMonth = DateTime(initial.year, initial.month, 1);
    _controller.addListener(_onControllerChanged);
    _bindVault(_controller.snapshot.rootPath);
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _weekScrollController.dispose();
    _service?.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final root = _controller.snapshot.rootPath;
    if (root != _boundRoot) {
      _bindVault(root);
    }
  }

  void _bindVault(String root) {
    _boundRoot = root;
    _service?.dispose();
    _service = null;
    _store = null;
    _subscriptions = const <CalendarSubscription>[];
    _externalEvents = const <CalendarEvent>[];
    if (root.isEmpty || _controller.snapshot.isSample) {
      if (mounted) setState(() {});
      return;
    }
    final store = CalendarStore(vaultPath: root);
    final service = CalendarService(store: store);
    _store = store;
    _service = service;
    unawaited(_reloadSources());
  }

  Future<void> _reloadSources() async {
    final store = _store;
    if (store == null) return;
    final subscriptions = await store.loadSubscriptions();
    final events = await store.loadAllCachedEvents();
    if (!mounted || _store != store) return;
    setState(() {
      _subscriptions = subscriptions;
      _externalEvents = events;
    });
  }

  DateTime get _weekStart =>
      addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));

  ({DateTime start, DateTime end}) _visibleRange() {
    switch (_mode) {
      case CalendarViewMode.month:
        final leading = _anchorMonth.weekday - 1;
        final start = addCalendarDays(_anchorMonth, -leading);
        return (start: start, end: addCalendarDays(start, 41));
      case CalendarViewMode.week:
        final start = _weekStart;
        return (start: start, end: addCalendarDays(start, 6));
      case CalendarViewMode.agenda:
        return (start: _selectedDate, end: addCalendarDays(_selectedDate, 90));
    }
  }

  void _selectDate(DateTime date, {bool openCompactSheet = true}) {
    final normalized = calendarDateOnly(date);
    setState(() {
      _selectedDate = normalized;
      if (_mode == CalendarViewMode.month) {
        _anchorMonth = DateTime(normalized.year, normalized.month, 1);
      }
    });
    if (openCompactSheet && MediaQuery.sizeOf(context).width < 820) {
      _openMobileDaySheet(normalized);
    }
  }

  void _onPrev() {
    setState(() {
      switch (_mode) {
        case CalendarViewMode.month:
          final next = DateTime(_anchorMonth.year, _anchorMonth.month - 1, 1);
          final lastDay = DateTime(next.year, next.month + 1, 0).day;
          _anchorMonth = next;
          _selectedDate = DateTime(
            next.year,
            next.month,
            _selectedDate.day.clamp(1, lastDay),
          );
        case CalendarViewMode.week:
          _selectedDate = addCalendarDays(_selectedDate, -7);
          _anchorMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
        case CalendarViewMode.agenda:
          _selectedDate = addCalendarDays(_selectedDate, -30);
          _anchorMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
      }
    });
  }

  void _onNext() {
    setState(() {
      switch (_mode) {
        case CalendarViewMode.month:
          final next = DateTime(_anchorMonth.year, _anchorMonth.month + 1, 1);
          final lastDay = DateTime(next.year, next.month + 1, 0).day;
          _anchorMonth = next;
          _selectedDate = DateTime(
            next.year,
            next.month,
            _selectedDate.day.clamp(1, lastDay),
          );
        case CalendarViewMode.week:
          _selectedDate = addCalendarDays(_selectedDate, 7);
          _anchorMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
        case CalendarViewMode.agenda:
          _selectedDate = addCalendarDays(_selectedDate, 30);
          _anchorMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
      }
    });
  }

  void _onToday() {
    final today = calendarDateOnly(_now);
    setState(() {
      _selectedDate = today;
      _anchorMonth = DateTime(today.year, today.month, 1);
    });
  }

  String _headerTitle(MaterialLocalizations material) {
    switch (_mode) {
      case CalendarViewMode.month:
        return material.formatMonthYear(_anchorMonth);
      case CalendarViewMode.week:
        final start = _weekStart;
        final end = addCalendarDays(start, 6);
        return '${material.formatShortDate(start)} – ${material.formatShortDate(end)}';
      case CalendarViewMode.agenda:
        return material.formatMonthYear(_selectedDate);
    }
  }

  List<CalendarEvent> _eventsFor(
    DateTime start,
    DateTime end,
    Map<String, List<CalendarEvent>>? cache,
  ) {
    cache?.clear();
    final aggregator = CalendarAggregator(dailyFolder: _controller.dailyFolder);
    final events = aggregator.eventsInRange(
      _controller.snapshot.notes,
      start,
      end,
      externalEvents: _externalEvents,
    );
    final byDay = CalendarAggregator.groupByDay(events);
    cache?.addAll(byDay);
    return events;
  }

  Future<void> _openEvent(CalendarEvent event) async {
    switch (event.sourceType) {
      case CalendarSourceType.dailyNote:
        await widget.openDailyNote(event.date);
      case CalendarSourceType.externalIcs:
        await _showExternalEventDialog(event);
      case CalendarSourceType.task:
      case CalendarSourceType.frontmatter:
        final path = event.noteRelativePath;
        if (path != null && path.isNotEmpty) {
          await widget.openNote(path, line: event.lineNumber);
        }
    }
  }

  Future<void> _reschedule(CalendarEvent event, DateTime newDate) async {
    if (!event.isReschedulable) return;
    final note = _controller.snapshot.notes
        .where((item) => item.id == event.noteId)
        .firstOrNull;
    if (note == null) return;
    final updated = CalendarEventWriter.reschedule(note, event, newDate);
    if (updated == null) {
      _snack(AppLocalizations.of(context)!.calendarMoveFailed);
      return;
    }
    await _controller.saveNoteById(note.id, updated, exitEditMode: false);
    if (mounted) {
      setState(() => _selectedDate = calendarDateOnly(newDate));
    }
  }

  Future<void> _completeTask(CalendarEvent event) async {
    final l10n = AppLocalizations.of(context)!;
    final note = _controller.snapshot.notes
        .where((item) => item.id == event.noteId)
        .firstOrNull;
    if (note == null) return;
    final updated = CalendarEventWriter.completeTask(note, event);
    if (updated == null) {
      _snack(l10n.calendarCompleteFailed);
      return;
    }
    await _controller.saveNoteById(note.id, updated, exitEditMode: false);
  }

  void _snack(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showQuickAddDialog() async {
    final result = await showDialog<_QuickAddResult>(
      context: context,
      builder: (_) => _QuickAddDialog(initialDate: _selectedDate),
    );
    if (result == null) return;
    await _applyQuickAdd(result);
  }

  Future<void> _applyQuickAdd(_QuickAddResult result) async {
    final l10n = AppLocalizations.of(context)!;
    if (result.isTask) {
      await _appendTask(
        _selectedDate,
        result.title,
        hour: result.hour,
        minute: result.minute,
      );
      _snack(l10n.calendarQuickAddTaskAdded);
      return;
    }
    await _controller.createNote(
      title: result.title,
      folder: _controller.defaultNewNoteFolder,
      initialBody: CalendarEventWriter.buildContextNote(
        title: result.title,
        date: _selectedDate,
        type: result.template,
        hour: result.hour,
        minute: result.minute,
      ),
      openDrawer: false,
      select: false,
    );
    _snack(l10n.calendarQuickAddNoteCreated);
  }

  Future<void> _appendTask(
    DateTime date,
    String title, {
    int? hour,
    int? minute,
  }) async {
    final folder = _controller.dailyFolder.trim();
    final dateStr = calendarDateKey(date);
    final relPath = folder.isEmpty ? '$dateStr.md' : '$folder/$dateStr.md';
    final existing = _controller.snapshot.notes
        .where((note) => note.relativePath == relPath)
        .firstOrNull;
    if (existing != null) {
      final updated = CalendarEventWriter.appendTaskLine(
        existing.rawContent,
        title: title,
        date: date,
        hour: hour,
        minute: minute,
      );
      await _controller.saveNoteById(existing.id, updated, exitEditMode: false);
      return;
    }
    final initial = CalendarEventWriter.appendTaskLine(
      '# $dateStr\n\n',
      title: title,
      date: date,
      hour: hour,
      minute: minute,
    );
    await _controller.createNote(
      title: dateStr,
      folder: folder,
      initialBody: initial,
      openDrawer: false,
      select: false,
    );
  }

  Future<void> _showExternalEventDialog(CalendarEvent event) async {
    final l10n = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    final dateLabel = material.formatFullDate(event.date);
    final timeLabel = event.allDay
        ? l10n.calendarAllDay
        : calendarTimeKey(event.start);
    final create = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          event.title,
          style: AppTheme.heading(size: AppTokens.textSection),
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$dateLabel · $timeLabel',
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
                if (event.calendarName.isNotEmpty) ...[
                  const SizedBox(height: AppTokens.space2),
                  Text(
                    '${l10n.calendarEventDialogCalendar}: ${event.calendarName}',
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ],
                if (event.location.isNotEmpty) ...[
                  const SizedBox(height: AppTokens.space1),
                  Text(
                    '${l10n.calendarEventDialogLocation}: ${event.location}',
                    style: AppTheme.ui(size: AppTokens.textMeta),
                  ),
                ],
                if (event.description.isNotEmpty) ...[
                  const SizedBox(height: AppTokens.space3),
                  Text(
                    event.description,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.close),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.calendarEventDialogCreateNote),
          ),
        ],
      ),
    );
    if (create != true) return;
    await _controller.createNote(
      title: event.title,
      folder: _controller.defaultNewNoteFolder,
      initialBody: CalendarEventWriter.buildContextNote(
        title: event.title,
        date: event.date,
        type: 'event',
        hour: event.allDay ? null : event.start.hour,
        minute: event.allDay ? null : event.start.minute,
        body: [
          if (event.location.isNotEmpty)
            '${l10n.calendarEventDialogLocation}: ${event.location}',
          if (event.description.isNotEmpty) event.description,
        ].join('\n\n'),
      ),
      openDrawer: false,
      select: false,
    );
  }

  Future<void> _exportIcs() async {
    final l10n = AppLocalizations.of(context)!;
    final store = _store;
    if (store == null) {
      _snack(l10n.calendarExportFailed);
      return;
    }
    try {
      final aggregator = CalendarAggregator(
        dailyFolder: _controller.dailyFolder,
      );
      final events = aggregator.build(
        _controller.snapshot.notes,
        externalEvents: _externalEvents,
      );
      final content = await (_service ?? CalendarService(store: store))
          .exportIcs(events.where((event) => !event.isReadOnly).toList());
      final path = await store.writeExport(content);
      _snack(l10n.calendarExportDone(path));
    } catch (_) {
      _snack(l10n.calendarExportFailed);
    }
  }

  Future<void> _showSourcesDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _SourcesDialog(
        service: _service,
        initialSubscriptions: _subscriptions,
        onChanged: _reloadSources,
      ),
    );
  }

  Future<void> _openMobileDaySheet(DateTime day) async {
    final byDay = <String, List<CalendarEvent>>{};
    _eventsFor(day, day, byDay);
    final events = byDay[calendarDateKey(day)] ?? const <CalendarEvent>[];
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTokens.surface,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxHeight: 620),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space4,
            AppTokens.space4,
            AppTokens.space4,
            AppTokens.space5,
          ),
          child: _buildDayPanel(sheetContext, day, events),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    final compact = MediaQuery.sizeOf(context).width < 820;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final range = _visibleRange();
        final byDay = <String, List<CalendarEvent>>{};
        final events = _eventsFor(range.start, range.end, byDay);
        final selectedEvents =
            byDay[calendarDateKey(_selectedDate)] ?? const <CalendarEvent>[];
        return Material(
          key: const ValueKey('calendar-view'),
          color: AppTokens.canvas,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildToolbar(context, l10n, material, compact),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: AppTokens.borderSubtle,
                        width: 0.75,
                      ),
                    ),
                  ),
                  child: compact
                      ? _buildModeBody(
                          context,
                          l10n,
                          material,
                          events,
                          byDay,
                          true,
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _buildModeBody(
                                context,
                                l10n,
                                material,
                                events,
                                byDay,
                                false,
                              ),
                            ),
                            Container(
                              width: 300,
                              decoration: BoxDecoration(
                                color: AppTokens.surface,
                                border: Border(
                                  left: BorderSide(
                                    color: AppTokens.borderSubtle,
                                    width: 0.75,
                                  ),
                                ),
                              ),
                              child: _buildDayPanel(
                                context,
                                _selectedDate,
                                selectedEvents,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildToolbar(
    BuildContext context,
    AppLocalizations l10n,
    MaterialLocalizations material,
    bool compact,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) => _buildToolbarContent(
        context,
        l10n,
        material,
        compact || constraints.maxWidth < 1080,
      ),
    );
  }

  Widget _buildToolbarContent(
    BuildContext context,
    AppLocalizations l10n,
    MaterialLocalizations material,
    bool compact,
  ) {
    final nav = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LocusIconButton(
          tooltip: l10n.calendarPrevious,
          icon: LucideIcons.chevronLeft,
          onPressed: _onPrev,
        ),
        TextButton(onPressed: _onToday, child: Text(l10n.calendarToday)),
        LocusIconButton(
          tooltip: l10n.calendarNext,
          icon: LucideIcons.chevronRight,
          onPressed: _onNext,
        ),
      ],
    );
    final title = Text(
      _headerTitle(material),
      key: const ValueKey('calendar-header-title'),
      style: AppTheme.ui(size: AppTokens.textSection, weight: FontWeight.w600),
    );
    final modeSwitch = LocusSegmentedSwitch<CalendarViewMode>(
      selected: _mode,
      onChanged: (mode) => setState(() => _mode = mode),
      segments: [
        (
          value: CalendarViewMode.month,
          label: l10n.calendarViewMonth,
          icon: LucideIcons.calendarDays,
        ),
        (
          value: CalendarViewMode.week,
          label: l10n.calendarViewWeek,
          icon: LucideIcons.columns3,
        ),
        (
          value: CalendarViewMode.agenda,
          label: l10n.calendarViewAgenda,
          icon: LucideIcons.list,
        ),
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.tonalIcon(
          key: const ValueKey('calendar-add-button'),
          onPressed: _showQuickAddDialog,
          icon: const Icon(LucideIcons.plus, size: AppTokens.iconXs),
          label: Text(compact ? l10n.calendarAdd : l10n.calendarAdd),
        ),
        const SizedBox(width: AppTokens.space1),
        LocusIconButton(
          tooltip: l10n.calendarSources,
          icon: LucideIcons.calendarSync,
          onPressed: _showSourcesDialog,
        ),
        LocusIconButton(
          tooltip: l10n.calendarExportIcs,
          icon: LucideIcons.download,
          onPressed: _exportIcs,
        ),
      ],
    );
    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTokens.space3,
          AppTokens.space2,
          AppTokens.space3,
          AppTokens.space2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: title),
                LocusIconButton(
                  tooltip: l10n.calendarSources,
                  icon: LucideIcons.calendarSync,
                  onPressed: _showSourcesDialog,
                ),
                LocusIconButton(
                  tooltip: l10n.calendarExportIcs,
                  icon: LucideIcons.download,
                  onPressed: _exportIcs,
                ),
                LocusIconButton(
                  key: const ValueKey('calendar-add-button'),
                  tooltip: l10n.calendarAdd,
                  icon: LucideIcons.plus,
                  onPressed: _showQuickAddDialog,
                ),
              ],
            ),
            const SizedBox(height: AppTokens.space1),
            Wrap(
              spacing: AppTokens.space2,
              runSpacing: AppTokens.space1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [nav, modeSwitch],
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space5,
        AppTokens.space2,
        AppTokens.space4,
        AppTokens.space2,
      ),
      child: Row(
        children: [
          title,
          const SizedBox(width: AppTokens.space4),
          nav,
          const Spacer(),
          modeSwitch,
          const SizedBox(width: AppTokens.space4),
          actions,
        ],
      ),
    );
  }

  Widget _buildModeBody(
    BuildContext context,
    AppLocalizations l10n,
    MaterialLocalizations material,
    List<CalendarEvent> events,
    Map<String, List<CalendarEvent>> byDay,
    bool compact,
  ) {
    switch (_mode) {
      case CalendarViewMode.month:
        return _buildMonthView(context, l10n, material, byDay, compact);
      case CalendarViewMode.week:
        return _buildWeekView(context, l10n, material, byDay, compact);
      case CalendarViewMode.agenda:
        return _buildAgendaView(context, l10n, material, events);
    }
  }

  Widget _buildMonthView(
    BuildContext context,
    AppLocalizations l10n,
    MaterialLocalizations material,
    Map<String, List<CalendarEvent>> byDay,
    bool compact,
  ) {
    final leading = _anchorMonth.weekday - 1;
    final gridStart = addCalendarDays(_anchorMonth, -leading);
    final weekdays = material.narrowWeekdays;
    return Column(
      children: [
        SizedBox(
          height: 30,
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Center(
                    child: Text(
                      weekdays[(i + 1) % 7],
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Column(
            children: [
              for (var week = 0; week < 6; week++)
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var weekday = 0; weekday < 7; weekday++)
                        Expanded(
                          child: _buildMonthCell(
                            context,
                            l10n,
                            addCalendarDays(gridStart, week * 7 + weekday),
                            byDay,
                            compact,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMonthCell(
    BuildContext context,
    AppLocalizations l10n,
    DateTime date,
    Map<String, List<CalendarEvent>> byDay,
    bool compact,
  ) {
    final key = calendarDateKey(date);
    final dayEvents = byDay[key] ?? const <CalendarEvent>[];
    final isToday = isSameCalendarDay(date, _now);
    final isSelected = isSameCalendarDay(date, _selectedDate);
    final inMonth = date.month == _anchorMonth.month;
    return DragTarget<CalendarEvent>(
      onWillAcceptWithDetails: (details) =>
          details.data.isReschedulable &&
          !isSameCalendarDay(details.data.date, date),
      onAcceptWithDetails: (details) =>
          unawaited(_reschedule(details.data, date)),
      builder: (context, candidates, _) {
        final highlight = candidates.isNotEmpty;
        return Padding(
          padding: EdgeInsets.all(compact ? 1 : 2),
          child: Material(
            color: highlight || isSelected
                ? AppTokens.activeBg
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            child: InkWell(
              key: ValueKey('calendar-day-$key'),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              onTap: () => _selectDate(date),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  border: Border.all(
                    color: isSelected
                        ? AppTokens.accentPrimary.withValues(alpha: 0.55)
                        : Colors.transparent,
                    width: 0.75,
                  ),
                ),
                padding: EdgeInsets.all(compact ? 3 : 5),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final maxChips = constraints.maxHeight >= 92
                        ? 3
                        : constraints.maxHeight >= 58
                        ? 2
                        : 1;
                    final visible = dayEvents.take(maxChips).toList();
                    final remaining = dayEvents.length - visible.length;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              alignment: Alignment.center,
                              decoration: isToday
                                  ? BoxDecoration(
                                      color: AppTokens.accentPrimary,
                                      shape: BoxShape.circle,
                                    )
                                  : null,
                              child: Text(
                                '${date.day}',
                                style: AppTheme.ui(
                                  size: AppTokens.textKicker,
                                  weight: isToday
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: isToday
                                      ? AppTokens.accentOnPrimary
                                      : inMonth
                                      ? AppTokens.inkSecondary
                                      : AppTokens.inkMuted.withValues(
                                          alpha: 0.65,
                                        ),
                                  tabular: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        if (dayEvents.isNotEmpty)
                          Expanded(
                            child: ClipRect(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final event in visible)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 2),
                                      child: _buildGridEventChip(
                                        event,
                                        key,
                                        compact,
                                      ),
                                    ),
                                  if (remaining > 0)
                                    Text(
                                      '+$remaining',
                                      style: AppTheme.ui(
                                        size: 9,
                                        color: AppTokens.inkMuted,
                                        tabular: true,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildGridEventChip(CalendarEvent event, String dayKey, bool compact) {
    final chip = Container(
      key: ValueKey('calendar-event-${event.id}-$dayKey'),
      height: 16,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppTokens.elevated.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(4),
        border: Border(left: BorderSide(color: _eventColor(event), width: 2)),
      ),
      child: Row(
        children: [
          Icon(_eventIcon(event), size: 9, color: _eventColor(event)),
          const SizedBox(width: 2),
          Expanded(
            child: Text(
              event.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.ui(
                size: 9.5,
                color: AppTokens.inkSecondary,
                weight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
    final tappable = InkWell(
      onTap: () => unawaited(_openEvent(event)),
      borderRadius: BorderRadius.circular(4),
      child: chip,
    );
    if (!event.isReschedulable) return tappable;
    return Draggable<CalendarEvent>(
      data: event,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(width: 150, child: chip),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: chip),
      child: tappable,
    );
  }

  Widget _buildWeekView(
    BuildContext context,
    AppLocalizations l10n,
    MaterialLocalizations material,
    Map<String, List<CalendarEvent>> byDay,
    bool compact,
  ) {
    final start = _weekStart;
    final days = List<DateTime>.generate(7, (i) => addCalendarDays(start, i));
    const gutter = 44.0;
    const hourHeight = 44.0;
    final allDayByDay = <String, List<CalendarEvent>>{};
    final timedByDay = <String, List<CalendarEvent>>{};
    for (final day in days) {
      final key = calendarDateKey(day);
      final list = byDay[key] ?? const <CalendarEvent>[];
      allDayByDay[key] = list.where((e) => e.allDay).toList(growable: false);
      timedByDay[key] = list.where((e) => !e.allDay).toList(growable: false);
    }
    final weekGrid = SizedBox(
      width: compact ? 780 : null,
      child: Column(
        children: [
          SizedBox(
            height: 44,
            child: Row(
              children: [
                const SizedBox(width: gutter),
                for (final day in days)
                  Expanded(
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            material.narrowWeekdays[day.weekday % 7],
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                          Text(
                            '${day.day}',
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: isSameCalendarDay(day, _now)
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSameCalendarDay(day, _now)
                                  ? AppTokens.accentPrimary
                                  : AppTokens.inkSecondary,
                              tabular: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: AppTokens.surface,
              border: Border(
                top: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
                bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: gutter,
                  child: Center(
                    child: Text(
                      l10n.calendarAllDay,
                      textAlign: TextAlign.center,
                      style: AppTheme.ui(size: 8.5, color: AppTokens.inkMuted),
                    ),
                  ),
                ),
                for (final day in days)
                  Expanded(
                    child: _weekDragTarget(
                      day,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: ClipRect(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final event
                                  in (allDayByDay[calendarDateKey(day)] ??
                                          const <CalendarEvent>[])
                                      .take(2))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 1),
                                  child: _buildGridEventChip(
                                    event,
                                    calendarDateKey(day),
                                    true,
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
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: _weekScrollController,
              child: SizedBox(
                height: 24 * hourHeight,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: gutter,
                      child: Stack(
                        children: [
                          for (var hour = 0; hour < 24; hour++)
                            Positioned(
                              top: hour * hourHeight,
                              right: 4,
                              child: Text(
                                '$hour:00',
                                style: AppTheme.ui(
                                  size: 9,
                                  color: AppTokens.inkMuted,
                                  tabular: true,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    for (final day in days)
                      Expanded(
                        child: _weekDragTarget(
                          day,
                          child: Stack(
                            children: [
                              for (var hour = 0; hour < 24; hour++)
                                Positioned(
                                  top: hour * hourHeight,
                                  left: 0,
                                  right: 0,
                                  child: Divider(
                                    height: 0.75,
                                    thickness: 0.75,
                                    color: AppTokens.borderSubtle,
                                  ),
                                ),
                              for (final event
                                  in (timedByDay[calendarDateKey(day)] ??
                                      const <CalendarEvent>[]))
                                _buildTimedEvent(event, day, hourHeight),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (compact) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: weekGrid,
      );
    }
    return weekGrid;
  }

  Widget _weekDragTarget(DateTime day, {required Widget child}) {
    return DragTarget<CalendarEvent>(
      onWillAcceptWithDetails: (details) =>
          details.data.isReschedulable &&
          !isSameCalendarDay(details.data.date, day),
      onAcceptWithDetails: (details) =>
          unawaited(_reschedule(details.data, day)),
      builder: (context, candidates, _) => DecoratedBox(
        decoration: BoxDecoration(
          color: candidates.isNotEmpty ? AppTokens.activeBg : null,
          border: Border(
            left: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
          ),
        ),
        child: child,
      ),
    );
  }

  Widget _buildTimedEvent(
    CalendarEvent event,
    DateTime day,
    double hourHeight,
  ) {
    final top = (event.start.hour + event.start.minute / 60) * hourHeight;
    final durationMinutes = event.end == null
        ? 45
        : event.end!.difference(event.start).inMinutes.clamp(20, 1440);
    final height = (durationMinutes / 60 * hourHeight).clamp(22.0, 500.0);
    final key = calendarDateKey(day);
    final block = Container(
      key: ValueKey('calendar-event-${event.id}-$key'),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: AppTokens.elevated.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(4),
        border: Border(left: BorderSide(color: _eventColor(event), width: 2)),
      ),
      child: Text(
        '${calendarTimeKey(event.start)} ${event.title}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppTheme.ui(
          size: 9.5,
          color: AppTokens.inkSecondary,
          weight: FontWeight.w500,
        ),
      ),
    );
    final tappable = InkWell(
      onTap: () => unawaited(_openEvent(event)),
      borderRadius: BorderRadius.circular(4),
      child: block,
    );
    final child = event.isReschedulable
        ? Draggable<CalendarEvent>(
            data: event,
            feedback: Material(
              color: Colors.transparent,
              child: SizedBox(width: 130, height: 30, child: block),
            ),
            childWhenDragging: Opacity(opacity: 0.35, child: block),
            child: tappable,
          )
        : tappable;
    return Positioned(
      top: top,
      left: 2,
      right: 2,
      height: height,
      child: child,
    );
  }

  Widget _buildAgendaView(
    BuildContext context,
    AppLocalizations l10n,
    MaterialLocalizations material,
    List<CalendarEvent> events,
  ) {
    final byDay = CalendarAggregator.groupByDay(events);
    final keys = byDay.keys.toList()..sort();
    if (keys.isEmpty) {
      return Center(
        child: Text(
          l10n.calendarAgendaEmpty,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkMuted,
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space4,
        AppTokens.space3,
        AppTokens.space4,
        AppTokens.space6,
      ),
      itemCount: keys.length,
      itemBuilder: (context, index) {
        final key = keys[index];
        final day = parseCalendarDate(key)!;
        final dayEvents = byDay[key] ?? const <CalendarEvent>[];
        return Padding(
          padding: const EdgeInsets.only(bottom: AppTokens.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.space2),
                child: Text(
                  material.formatFullDate(day),
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    weight: FontWeight.w600,
                    color: isSameCalendarDay(day, _now)
                        ? AppTokens.accentPrimary
                        : AppTokens.inkPrimary,
                  ),
                ),
              ),
              for (final event in dayEvents)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTokens.space1),
                  child: _buildEventTile(context, event, day, dense: false),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDayPanel(
    BuildContext context,
    DateTime day,
    List<CalendarEvent> events,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    return Column(
      key: const ValueKey('calendar-day-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space4,
            AppTokens.space4,
            AppTokens.space4,
            AppTokens.space2,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.calendarSelectedDay,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      material.formatFullDate(day),
                      style: AppTheme.ui(
                        size: AppTokens.textSection,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              LocusIconButton(
                tooltip: l10n.calendarAdd,
                icon: LucideIcons.plus,
                onPressed: _showQuickAddDialog,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
          child: OutlinedButton.icon(
            key: const ValueKey('calendar-open-daily-note'),
            onPressed: () => unawaited(widget.openDailyNote(day)),
            icon: const Icon(LucideIcons.calendarDays, size: AppTokens.iconXs),
            label: Text(l10n.calendarOpenDailyNote),
          ),
        ),
        const SizedBox(height: AppTokens.space2),
        Expanded(
          child: events.isEmpty
              ? Center(
                  child: Text(
                    l10n.calendarNoEvents,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    AppTokens.space3,
                    AppTokens.space1,
                    AppTokens.space3,
                    AppTokens.space5,
                  ),
                  itemCount: events.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.only(bottom: AppTokens.space1),
                    child: _buildEventTile(
                      context,
                      events[index],
                      day,
                      dense: true,
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildEventTile(
    BuildContext context,
    CalendarEvent event,
    DateTime day, {
    required bool dense,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final dayKey = calendarDateKey(day);
    final subtitleParts = <String>[
      if (!event.allDay) calendarTimeKey(event.start),
      _sourceLabel(l10n, event),
      if (event.propertyKey != null) event.propertyKey!,
    ];
    final tile = Material(
      color: AppTokens.elevated.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: InkWell(
        key: ValueKey('calendar-event-${event.id}-$dayKey'),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        onTap: () => unawaited(_openEvent(event)),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppTokens.space2,
            vertical: dense ? AppTokens.space2 : AppTokens.space2 + 2,
          ),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 28,
                decoration: BoxDecoration(
                  color: _eventColor(event),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              Icon(
                _eventIcon(event),
                size: AppTokens.iconXs,
                color: _eventColor(event),
              ),
              const SizedBox(width: AppTokens.space2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.sourceType == CalendarSourceType.dailyNote
                          ? l10n.calendarDailyNote
                          : event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: FontWeight.w500,
                      ),
                    ),
                    if (dense)
                      Text(
                        subtitleParts.join(' · '),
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
              if (event.sourceType == CalendarSourceType.task)
                LocusIconButton(
                  tooltip: l10n.calendarCompleteTask,
                  icon: LucideIcons.circleCheck,
                  compact: true,
                  onPressed: () => unawaited(_completeTask(event)),
                ),
            ],
          ),
        ),
      ),
    );
    if (!event.isReschedulable) return tile;
    return Draggable<CalendarEvent>(
      data: event,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(width: 220, height: 44, child: tile),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: tile),
      child: tile,
    );
  }

  String _sourceLabel(AppLocalizations l10n, CalendarEvent event) {
    return switch (event.sourceType) {
      CalendarSourceType.dailyNote => l10n.calendarDailyNote,
      CalendarSourceType.task => l10n.calendarTaskSource,
      CalendarSourceType.frontmatter => l10n.calendarFrontmatterSource,
      CalendarSourceType.externalIcs =>
        event.calendarName.isNotEmpty
            ? event.calendarName
            : l10n.calendarExternalSource,
    };
  }

  IconData _eventIcon(CalendarEvent event) {
    return switch (event.sourceType) {
      CalendarSourceType.dailyNote => LucideIcons.calendarDays,
      CalendarSourceType.task => LucideIcons.squareCheck,
      CalendarSourceType.frontmatter => LucideIcons.fileText,
      CalendarSourceType.externalIcs => LucideIcons.calendarSync,
    };
  }

  Color _eventColor(CalendarEvent event) {
    return switch (event.sourceType) {
      CalendarSourceType.task => AppTokens.accentPrimary,
      CalendarSourceType.dailyNote => AppTokens.inkMuted,
      CalendarSourceType.frontmatter => AppTokens.inkSecondary,
      CalendarSourceType.externalIcs => AppTokens.inkMuted,
    };
  }
}

class _QuickAddDialog extends StatefulWidget {
  const _QuickAddDialog({required this.initialDate});

  final DateTime initialDate;

  @override
  State<_QuickAddDialog> createState() => _QuickAddDialogState();
}

class _QuickAddDialogState extends State<_QuickAddDialog> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _timeController = TextEditingController();
  bool _isTask = true;
  String _template = 'note';
  bool _timeError = false;

  @override
  void dispose() {
    _titleController.dispose();
    _timeController.dispose();
    super.dispose();
  }

  void _submit(AppLocalizations l10n) {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;
    final rawTime = _timeController.text.trim();
    int? hour;
    int? minute;
    if (rawTime.isNotEmpty) {
      final match = RegExp(r'^(\d{1,2})[:.](\d{2})$').firstMatch(rawTime);
      final h = int.tryParse(match?.group(1) ?? '');
      final m = int.tryParse(match?.group(2) ?? '');
      if (match == null ||
          h == null ||
          m == null ||
          h < 0 ||
          h > 23 ||
          m < 0 ||
          m > 59) {
        setState(() => _timeError = true);
        return;
      }
      hour = h;
      minute = m;
    }
    Navigator.of(context).pop(
      _QuickAddResult(
        title: title,
        isTask: _isTask,
        template: _template,
        hour: hour,
        minute: minute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      title: Text(
        l10n.calendarQuickAddTitle,
        style: AppTheme.heading(size: AppTokens.textSection),
      ),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                MaterialLocalizations.of(context)
                    .formatFullDate(widget.initialDate),
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              Row(
                children: [
                  LocusPillChip(
                    key: const ValueKey('calendar-quick-add-task'),
                    label: l10n.calendarQuickAddTask,
                    icon: LucideIcons.squareCheck,
                    selected: _isTask,
                    onTap: () => setState(() => _isTask = true),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  LocusPillChip(
                    key: const ValueKey('calendar-quick-add-note'),
                    label: l10n.calendarQuickAddNote,
                    icon: LucideIcons.fileText,
                    selected: !_isTask,
                    onTap: () => setState(() => _isTask = false),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.space3),
              TextField(
                key: const ValueKey('calendar-quick-add-title'),
                controller: _titleController,
                autofocus: true,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  labelText: l10n.calendarQuickAddTitleLabel,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              TextField(
                key: const ValueKey('calendar-quick-add-time'),
                controller: _timeController,
                style: AppTheme.ui(size: AppTokens.textMeta, tabular: true),
                keyboardType: TextInputType.datetime,
                decoration: InputDecoration(
                  labelText: l10n.calendarQuickAddTime,
                  errorText: _timeError ? l10n.calendarQuickAddTime : null,
                ),
              ),
              if (!_isTask) ...[
                const SizedBox(height: AppTokens.space3),
                Row(
                  children: [
                    Text(
                      l10n.calendarQuickAddType,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.inkSecondary,
                      ),
                    ),
                    const SizedBox(width: AppTokens.space3),
                    Expanded(
                      child: DropdownButton<String>(
                        value: _template,
                        isExpanded: true,
                        dropdownColor: AppTokens.overlay,
                        items: [
                          DropdownMenuItem(
                            value: 'note',
                            child: Text(l10n.calendarTemplateNote),
                          ),
                          DropdownMenuItem(
                            value: 'lecture',
                            child: Text(l10n.calendarTemplateLecture),
                          ),
                          DropdownMenuItem(
                            value: 'meeting',
                            child: Text(l10n.calendarTemplateMeeting),
                          ),
                          DropdownMenuItem(
                            value: 'exam',
                            child: Text(l10n.calendarTemplateExam),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => _template = value ?? 'note'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const ValueKey('calendar-quick-add-save'),
          onPressed: () => _submit(l10n),
          child: Text(l10n.calendarQuickAddSave),
        ),
      ],
    );
  }
}

class _SourcesDialog extends StatefulWidget {
  const _SourcesDialog({
    required this.service,
    required this.initialSubscriptions,
    required this.onChanged,
  });

  final CalendarService? service;
  final List<CalendarSubscription> initialSubscriptions;
  final Future<void> Function() onChanged;

  @override
  State<_SourcesDialog> createState() => _SourcesDialogState();
}

class _SourcesDialogState extends State<_SourcesDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();
  late List<CalendarSubscription> _subscriptions;
  bool _busy = false;
  String _message = '';

  @override
  void initState() {
    super.initState();
    _subscriptions = widget.initialSubscriptions;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final store = widget.service?.store;
    final subs = store == null
        ? const <CalendarSubscription>[]
        : await store.loadSubscriptions();
    await widget.onChanged();
    if (!mounted) return;
    setState(() => _subscriptions = subs);
  }

  Future<void> _refreshOne(CalendarSubscription sub) async {
    final service = widget.service;
    if (service == null) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _message = '';
    });
    final result = await service.refreshSubscription(sub.id);
    await _reload();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = result.isOk
          ? l10n.calendarSubscriptionRefreshed(result.eventCount)
          : l10n.calendarSubscriptionRefreshError(result.error ?? '');
    });
  }

  Future<void> _remove(CalendarSubscription sub) async {
    final service = widget.service;
    if (service == null) return;
    final l10n = AppLocalizations.of(context)!;
    await service.removeSubscription(sub.id);
    await _reload();
    if (!mounted) return;
    setState(() => _message = l10n.calendarSubscriptionRemoved);
  }

  Future<void> _add() async {
    final service = widget.service;
    if (service == null) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      final sub = await service.addSubscription(
        name: _nameController.text,
        url: _urlController.text,
      );
      final result = await service.refreshSubscription(sub.id);
      await _reload();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _nameController.clear();
        _urlController.clear();
        _message = result.isOk
            ? l10n.calendarSubscriptionAdded
            : l10n.calendarSubscriptionRefreshError(result.error ?? '');
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = err is ArgumentError
            ? l10n.calendarSubscriptionInvalidUrl
            : err.toString();
      });
    }
  }

  Future<void> _refreshAll() async {
    final service = widget.service;
    if (service == null) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _message = '';
    });
    final results = await service.refreshAll();
    await _reload();
    if (!mounted) return;
    setState(() {
      _busy = false;
      final failed = results.where((result) => !result.isOk).length;
      final total = results.fold<int>(
        0,
        (sum, result) => sum + result.eventCount,
      );
      _message = failed > 0
          ? l10n.calendarSubscriptionRefreshError('$failed/${results.length}')
          : l10n.calendarSubscriptionRefreshed(total);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final service = widget.service;
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      title: Text(
        l10n.calendarSources,
        style: AppTheme.heading(size: AppTokens.textSection),
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.calendarNoSourcesHint,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              if (service == null)
                Text(
                  l10n.calendarSubscriptionRealVaultHint,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkSecondary,
                  ),
                )
              else ...[
                Text(
                  l10n.calendarSubscriptions,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    weight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppTokens.space2),
                if (_subscriptions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppTokens.space2),
                    child: Text(
                      l10n.calendarSubscriptionEmpty,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                for (final sub in _subscriptions)
                  Container(
                    margin: const EdgeInsets.only(bottom: AppTokens.space2),
                    padding: const EdgeInsets.all(AppTokens.space3),
                    decoration: BoxDecoration(
                      color: AppTokens.surface,
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      border: Border.all(
                        color: AppTokens.borderSubtle,
                        width: 0.75,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sub.name,
                                style: AppTheme.ui(
                                  size: AppTokens.textMeta,
                                  weight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                sub.url,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.ui(
                                  size: AppTokens.textKicker,
                                  color: AppTokens.inkMuted,
                                ),
                              ),
                              if (sub.lastError != null)
                                Text(
                                  l10n.calendarSubscriptionRefreshError(
                                    sub.lastError!,
                                  ),
                                  style: AppTheme.ui(
                                    size: AppTokens.textKicker,
                                    color: AppTokens.signalRec,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        LocusIconButton(
                          tooltip: l10n.calendarSubscriptionRefresh,
                          icon: LucideIcons.refreshCw,
                          compact: true,
                          onPressed: _busy ? null : () => _refreshOne(sub),
                        ),
                        LocusIconButton(
                          tooltip: l10n.calendarSubscriptionRemove,
                          icon: LucideIcons.trash2,
                          compact: true,
                          destructive: true,
                          onPressed: _busy ? null : () => _remove(sub),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: AppTokens.space2),
                Text(
                  l10n.calendarAddSubscription,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    weight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppTokens.space2),
                TextField(
                  key: const ValueKey('calendar-subscription-name'),
                  controller: _nameController,
                  style: AppTheme.ui(size: AppTokens.textMeta),
                  decoration: InputDecoration(
                    labelText: l10n.calendarSubscriptionName,
                  ),
                ),
                const SizedBox(height: AppTokens.space2),
                TextField(
                  key: const ValueKey('calendar-subscription-url'),
                  controller: _urlController,
                  style: AppTheme.ui(size: AppTokens.textMeta),
                  decoration: InputDecoration(
                    labelText: l10n.calendarSubscriptionUrl,
                  ),
                ),
                const SizedBox(height: AppTokens.space2),
                Row(
                  children: [
                    FilledButton(
                      onPressed: _busy ? null : _add,
                      child: Text(l10n.calendarAddSubscription),
                    ),
                    const SizedBox(width: AppTokens.space2),
                    TextButton(
                      onPressed: _busy ? null : _refreshAll,
                      child: Text(l10n.calendarSubscriptionRefreshAll),
                    ),
                  ],
                ),
                if (_message.isNotEmpty) ...[
                  const SizedBox(height: AppTokens.space2),
                  Text(
                    _message,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}

class _QuickAddResult {
  const _QuickAddResult({
    required this.title,
    required this.isTask,
    required this.template,
    this.hour,
    this.minute,
  });

  final String title;
  final bool isTask;
  final String template;
  final int? hour;
  final int? minute;
}
