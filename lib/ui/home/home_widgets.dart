import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/calendar/calendar_aggregator.dart';
import '../../core/calendar/calendar_models.dart';
import '../../core/calendar/calendar_store.dart';
import '../../core/home_heatmap.dart';
import '../../core/insights_store.dart';
import '../../core/rss_home_loader.dart';
import '../../l10n/app_localizations.dart';
import '../../state/workspace_controller.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';

/// Shell callbacks passed to Home widgets so they can open notes/views without
/// knowing about the workspace session internals.
class HomeWidgetHost {
  const HomeWidgetHost({
    required this.controller,
    required this.openNote,
    required this.openDailyNote,
    required this.openNewNote,
    required this.openVaultHealth,
    required this.openActiveRecall,
    required this.openGraph,
    required this.openRss,
    this.openCalendar,
  });

  final WorkspaceController controller;
  final void Function(String path, {bool newTab}) openNote;
  final Future<void> Function(DateTime date) openDailyNote;
  final VoidCallback openNewNote;
  final VoidCallback openVaultHealth;
  final VoidCallback openActiveRecall;
  final void Function(String? path) openGraph;
  final VoidCallback openRss;
  final void Function(DateTime date)? openCalendar;
}

/// Shared card settings widgets (compact inputs used in the Home edit dialog).
class HomeNumberSetting extends StatefulWidget {
  const HomeNumberSetting({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    super.key,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  State<HomeNumberSetting> createState() => _HomeNumberSettingState();
}

class _HomeNumberSettingState extends State<HomeNumberSetting> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.value}',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _commit(String raw) {
    final parsed = int.tryParse(raw.trim());
    final value = (parsed ?? widget.value).clamp(widget.min, widget.max);
    _controller.text = '$value';
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.space3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.label,
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
          SizedBox(
            width: 88,
            child: TextField(
              controller: _controller,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: AppTheme.ui(size: AppTokens.textMeta, tabular: true),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: AppTokens.space2,
                ),
              ),
              onSubmitted: _commit,
              onEditingComplete: () => _commit(_controller.text),
            ),
          ),
        ],
      ),
    );
  }
}

class HomeChoiceSetting extends StatelessWidget {
  const HomeChoiceSetting({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    super.key,
  });

  final String label;
  final String value;
  final List<({String value, String label})> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.space3),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: AppTheme.ui(size: AppTokens.textMeta)),
          ),
          Wrap(
            spacing: AppTokens.space1,
            children: [
              for (final option in options)
                InkWell(
                  onTap: () => onChanged(option.value),
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space2,
                      vertical: AppTokens.space1 + 2,
                    ),
                    decoration: BoxDecoration(
                      color: option.value == value
                          ? AppTokens.activeBg
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      border: Border.all(
                        color: option.value == value
                            ? AppTokens.accentPrimary.withValues(alpha: 0.4)
                            : AppTokens.borderSubtle,
                      ),
                    ),
                    child: Text(
                      option.label,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        weight: option.value == value
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: option.value == value
                            ? AppTokens.accentPrimary
                            : AppTokens.inkSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 1. Writing heatmap (`heatmap`) — GitHub-style contribution grid backed by
/// note modification dates + anonymous local insights.
class HeatmapHomeWidget extends StatefulWidget {
  const HeatmapHomeWidget({
    required this.host,
    required this.config,
    super.key,
  });

  final HomeWidgetHost host;
  final Map<String, dynamic> config;

  @override
  State<HeatmapHomeWidget> createState() => _HeatmapHomeWidgetState();
}

class _HeatmapHomeWidgetState extends State<HeatmapHomeWidget> {
  DateTime? _selectedDay;

  int get _weeks {
    final raw = widget.config['weeks'];
    final parsed = raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}');
    return (parsed ?? 26).clamp(4, 53);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.host.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.insights]),
      builder: (context, _) {
        final today = InsightsStore.dateOnly(DateTime.now());
        final model = HeatmapModel.build(
          notes: controller.snapshot.notes,
          insights: controller.insights.days,
          now: today,
          weeks: _weeks,
        );
        final selected = _selectedDay == null
            ? model.dayFor(today)
            : model.dayFor(_selectedDay!) ?? model.dayFor(today);
        return LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 520;
            final effectiveWeeks = compact
                ? math.min(model.weeks, 16)
                : model.weeks;
            final cell = compact ? 11.0 : 13.0;
            final gap = compact ? 3.0 : 3.5;
            // Show the most recent weeks when compact.
            final startWeek = model.weeks - effectiveWeeks;
            final visibleDays = <HeatmapDay>[];
            for (var week = startWeek; week < model.weeks; week++) {
              for (var day = 0; day < 7; day++) {
                final index = week * 7 + day;
                if (index >= 0 && index < model.days.length) {
                  visibleDays.add(model.days[index]);
                }
              }
            }
            final weekdayLabels = MaterialLocalizations.of(context)
                .narrowWeekdays;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: AppTokens.space5,
                  runSpacing: AppTokens.space2,
                  children: [
                    _stat(
                      l10n.homeHeatmapStreakLabel,
                      l10n.homeHeatmapDaysValue(model.currentStreak),
                    ),
                    _stat(
                      l10n.homeHeatmapActiveLabel,
                      l10n.homeHeatmapDaysValue(model.activeDays),
                    ),
                    _stat(l10n.homeHeatmapWeekLabel, '${model.thisWeekUnits}'),
                  ],
                ),
                const SizedBox(height: AppTokens.space3),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        children: [
                          for (var row = 0; row < 7; row++)
                            SizedBox(
                              height: cell + gap,
                              width: 22,
                              child: row.isEven
                                  ? Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        weekdayLabels[(row + 1) % 7],
                                        style: AppTheme.ui(
                                          size: 9,
                                          color: AppTokens.inkMuted,
                                        ),
                                      ),
                                    )
                                  : null,
                            ),
                        ],
                      ),
                      const SizedBox(width: AppTokens.space1),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var w = 0; w < effectiveWeeks; w++)
                            Column(
                              children: [
                                for (var d = 0; d < 7; d++)
                                  Padding(
                                    padding: EdgeInsets.only(
                                      right: gap,
                                      bottom: gap,
                                    ),
                                    child: _heatCell(
                                      l10n,
                                      model.days[(startWeek + w) * 7 + d],
                                      cell,
                                      selected?.dateKey,
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppTokens.space3),
                Container(
                  padding: const EdgeInsets.only(top: AppTokens.space3),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: AppTokens.borderSubtle,
                        width: 0.75,
                      ),
                    ),
                  ),
                  child: _buildDayDetail(l10n, selected, model),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _stat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w700,
            tabular: true,
          ),
        ),
        Text(
          label,
          style: AppTheme.ui(
            size: AppTokens.textKicker,
            color: AppTokens.inkMuted,
          ),
        ),
      ],
    );
  }

  Widget _heatCell(
    AppLocalizations l10n,
    HeatmapDay day,
    double size,
    String? selectedKey,
  ) {
    final isFuture = day.date.isAfter(InsightsStore.dateOnly(DateTime.now()));
    final alpha = switch (day.level) {
      1 => 0.20,
      2 => 0.42,
      3 => 0.68,
      4 => 0.95,
      _ => 0.0,
    };
    final color = day.level == 0
        ? AppTokens.elevated
        : AppTokens.accentPrimary.withValues(alpha: alpha);
    final selected = day.dateKey == selectedKey;
    return Tooltip(
      message: isFuture
          ? day.dateKey
          : l10n.homeHeatmapTooltip(day.dateKey, day.notes.length),
      waitDuration: const Duration(milliseconds: 250),
      child: InkWell(
        onTap: isFuture ? null : () => setState(() => _selectedDay = day.date),
        borderRadius: BorderRadius.circular(3),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: selected
                  ? AppTokens.inkPrimary
                  : AppTokens.borderSubtle.withValues(alpha: 0.65),
              width: selected ? 1.2 : 0.5,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDayDetail(
    AppLocalizations l10n,
    HeatmapDay? day,
    HeatmapModel model,
  ) {
    if (day == null) {
      return Text(
        l10n.homeHeatmapNoActivity,
        style: AppTheme.ui(
          size: AppTokens.textKicker,
          color: AppTokens.inkMuted,
        ),
      );
    }
    final notes = day.notes;
    final insight = day.insights;
    final hasInsight = insight != null && insight.activityUnits > 0;
    if (notes.isEmpty && !hasInsight) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            day.dateKey,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              weight: FontWeight.w600,
              color: AppTokens.inkSecondary,
            ),
          ),
          const SizedBox(height: AppTokens.space1),
          Text(
            l10n.homeHeatmapNoActivity,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              color: AppTokens.inkMuted,
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              day.dateKey,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: AppTokens.inkSecondary,
                tabular: true,
              ),
            ),
            const SizedBox(width: AppTokens.space2),
            Text(
              l10n.homeHeatmapNotesTitle(notes.length),
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
            if (insight != null && insight.wordsAdded > 0) ...[
              const SizedBox(width: AppTokens.space2),
              Text(
                l10n.homeHeatmapWords(insight.wordsAdded),
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                  tabular: true,
                ),
              ),
            ],
          ],
        ),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: AppTokens.space2),
          for (final note in notes.take(5))
            InkWell(
              onTap: () => widget.host.openNote(note.relativePath),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: AppTokens.space1 + 1,
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.fileText,
                      size: AppTokens.iconXs,
                      color: AppTokens.inkMuted,
                    ),
                    const SizedBox(width: AppTokens.space2),
                    Expanded(
                      child: Text(
                        note.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkPrimary,
                        ),
                      ),
                    ),
                    if (note.folder.isNotEmpty)
                      Text(
                        note.folder,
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
            ),
          if (notes.length > 5)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '+${notes.length - 5}',
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// 2. Compact monthly calendar linked to daily notes and dated entries.
class CalendarHomeWidget extends StatefulWidget {
  const CalendarHomeWidget({required this.host, super.key});

  final HomeWidgetHost host;

  @override
  State<CalendarHomeWidget> createState() => _CalendarHomeWidgetState();
}

class _CalendarHomeWidgetState extends State<CalendarHomeWidget> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);
  String _boundRoot = '';
  List<CalendarEvent> _externalEvents = const <CalendarEvent>[];

  @override
  void initState() {
    super.initState();
    widget.host.controller.addListener(_onControllerChanged);
    _reloadExternal(widget.host.controller.snapshot.rootPath, false);
  }

  @override
  void dispose() {
    widget.host.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    final root = widget.host.controller.snapshot.rootPath;
    if (root != _boundRoot) {
      _reloadExternal(root, true);
    }
  }

  Future<void> _reloadExternal(String root, bool notify) async {
    _boundRoot = root;
    final isSample = widget.host.controller.snapshot.isSample;
    if (root.isEmpty || isSample) {
      if (notify && mounted) {
        setState(() => _externalEvents = const <CalendarEvent>[]);
      } else {
        _externalEvents = const <CalendarEvent>[];
      }
      return;
    }
    final events = await CalendarStore(vaultPath: root).loadAllCachedEvents();
    if (!mounted || _boundRoot != root) return;
    if (notify) {
      setState(() => _externalEvents = events);
    } else {
      _externalEvents = events;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.host.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.insights]),
      builder: (context, _) {
        final material = MaterialLocalizations.of(context);
        final firstWeekday = _month.weekday; // 1 = Monday
        final leading = firstWeekday - 1;
        final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
        final gridStart = addCalendarDays(_month, -leading);
        final gridEnd = addCalendarDays(gridStart, 41);
        final aggregator = CalendarAggregator(
          dailyFolder: controller.dailyFolder,
        );
        final events = aggregator.eventsInRange(
          controller.snapshot.notes,
          gridStart,
          gridEnd,
          externalEvents: _externalEvents,
        );
        final byDay = CalendarAggregator.groupByDay(events);
        final today = calendarDateOnly(DateTime.now());
        final narrow = material.narrowWeekdays;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    material.formatMonthYear(_month),
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
                _calNav(
                  tooltip: l10n.homeCalendarPrevMonth,
                  icon: LucideIcons.chevronLeft,
                  onTap: () => setState(() {
                    _month = DateTime(_month.year, _month.month - 1, 1);
                  }),
                ),
                _calNav(
                  tooltip: l10n.calendarToday,
                  icon: LucideIcons.calendarDays,
                  onTap: () => setState(() {
                    final now = DateTime.now();
                    _month = DateTime(now.year, now.month, 1);
                  }),
                ),
                _calNav(
                  tooltip: l10n.homeCalendarNextMonth,
                  icon: LucideIcons.chevronRight,
                  onTap: () => setState(() {
                    _month = DateTime(_month.year, _month.month + 1, 1);
                  }),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.space2),
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Center(
                      child: Text(
                        narrow[(i + 1) % 7],
                        style: AppTheme.ui(
                          size: 9.5,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppTokens.space1),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: leading + daysInMonth,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 2,
                crossAxisSpacing: 2,
                childAspectRatio: 1.0,
              ),
              itemBuilder: (context, index) {
                if (index < leading) return const SizedBox.shrink();
                final day = index - leading + 1;
                final date = DateTime(_month.year, _month.month, day);
                final key = calendarDateKey(date);
                final isToday = date == today;
                final dayEvents = byDay[key] ?? const <CalendarEvent>[];
                final markers = _markerTypes(dayEvents);
                final openCalendar = widget.host.openCalendar;
                return Tooltip(
                  message: l10n.homeCalendarDayTooltip(key),
                  child: InkWell(
                    key: ValueKey('home-calendar-day-$key'),
                    onTap: () {
                      if (openCalendar != null) {
                        openCalendar(date);
                      } else {
                        unawaited(widget.host.openDailyNote(date));
                      }
                    },
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isToday
                            ? AppTokens.activeBg
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Text(
                            '$day',
                            style: AppTheme.ui(
                              size: 11.5,
                              weight: isToday
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isToday
                                  ? AppTokens.accentPrimary
                                  : AppTokens.inkSecondary,
                              tabular: true,
                            ),
                          ),
                          if (markers.isNotEmpty)
                            Positioned(
                              bottom: 3,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final source in markers)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 1,
                                      ),
                                      child: Container(
                                        width: 3,
                                        height: 3,
                                        decoration: BoxDecoration(
                                          color: _markerColor(source),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  List<CalendarSourceType> _markerTypes(List<CalendarEvent> events) {
    final order = <CalendarSourceType>[
      CalendarSourceType.task,
      CalendarSourceType.frontmatter,
      CalendarSourceType.externalIcs,
      CalendarSourceType.dailyNote,
    ];
    final present = events.map((event) => event.sourceType).toSet();
    return order.where(present.contains).take(3).toList(growable: false);
  }

  Color _markerColor(CalendarSourceType source) {
    return switch (source) {
      CalendarSourceType.task => AppTokens.accentPrimary,
      CalendarSourceType.frontmatter => AppTokens.inkSecondary,
      CalendarSourceType.externalIcs => AppTokens.inkMuted,
      CalendarSourceType.dailyNote => AppTokens.borderStrong,
    };
  }

  Widget _calNav({
    required String tooltip,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: AppTokens.iconXs, color: AppTokens.inkMuted),
        ),
      ),
    );
  }
}

/// 3. Recent notes & bookmarks (`recent_bookmarks`) in one card.
class RecentBookmarksHomeWidget extends StatefulWidget {
  const RecentBookmarksHomeWidget({
    required this.host,
    required this.config,
    super.key,
  });

  final HomeWidgetHost host;
  final Map<String, dynamic> config;

  @override
  State<RecentBookmarksHomeWidget> createState() =>
      _RecentBookmarksHomeWidgetState();
}

class _RecentBookmarksHomeWidgetState extends State<RecentBookmarksHomeWidget> {
  int _tab = 0;

  int get _limit {
    final raw = widget.config['limit'];
    final parsed = raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}');
    return (parsed ?? 6).clamp(3, 12);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.host.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final byPath = <String, dynamic>{
          for (final note in controller.snapshot.notes) note.relativePath: note,
        };
        final recent = <String>[];
        for (final path in controller.recentNotePaths) {
          if (byPath.containsKey(path) && !recent.contains(path)) {
            recent.add(path);
          }
          if (recent.length >= _limit) break;
        }
        if (recent.length < _limit) {
          final sorted = List.of(controller.snapshot.notes)
            ..sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
          for (final note in sorted) {
            if (!recent.contains(note.relativePath)) {
              recent.add(note.relativePath);
            }
            if (recent.length >= _limit) break;
          }
        }
        final bookmarks = controller.bookmarkPaths
            .where(byPath.containsKey)
            .take(_limit)
            .toList(growable: false);
        final paths = _tab == 0 ? recent : bookmarks;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _tabChip(l10n.homeRecentTabRecent, _tab == 0, () {
                  setState(() => _tab = 0);
                }),
                const SizedBox(width: AppTokens.space1),
                _tabChip(l10n.homeRecentTabBookmarks, _tab == 1, () {
                  setState(() => _tab = 1);
                }),
              ],
            ),
            const SizedBox(height: AppTokens.space2),
            if (paths.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppTokens.space3),
                child: Text(
                  _tab == 0 ? l10n.homeRecentEmpty : l10n.homeBookmarksEmpty,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
              )
            else
              for (final path in paths) _noteRow(context, byPath[path], path),
          ],
        );
      },
    );
  }

  Widget _tabChip(String label, bool active, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      hoverColor: AppTokens.hoverBg,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space2,
          vertical: AppTokens.space1 + 1,
        ),
        decoration: BoxDecoration(
          color: active ? AppTokens.activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        child: Text(
          label,
          style: AppTheme.ui(
            size: AppTokens.textKicker,
            weight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? AppTokens.accentPrimary : AppTokens.inkSecondary,
          ),
        ),
      ),
    );
  }

  Widget _noteRow(BuildContext context, dynamic note, String path) {
    final title = note?.title?.toString() ?? path.split('/').last;
    final folder = note?.folder?.toString() ?? '';
    return InkWell(
      onTap: () {
        final keyboard = HardwareKeyboard.instance;
        final newTab = keyboard.isControlPressed || keyboard.isMetaPressed;
        widget.host.openNote(path, newTab: newTab);
      },
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      hoverColor: AppTokens.hoverBg,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Icon(
              LucideIcons.fileText,
              size: AppTokens.iconXs,
              color: AppTokens.inkMuted,
            ),
            const SizedBox(width: AppTokens.space2),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  weight: FontWeight.w500,
                ),
              ),
            ),
            if (folder.isNotEmpty)
              Text(
                folder,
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
    );
  }
}

/// 4. RSS highlights (`rss_highlights`) — starred or unread latest items.
class RssHighlightsHomeWidget extends StatefulWidget {
  const RssHighlightsHomeWidget({
    required this.host,
    required this.config,
    super.key,
  });

  final HomeWidgetHost host;
  final Map<String, dynamic> config;

  @override
  State<RssHighlightsHomeWidget> createState() =>
      _RssHighlightsHomeWidgetState();
}

class _RssHighlightsHomeWidgetState extends State<RssHighlightsHomeWidget> {
  int _reloadTick = 0;
  Future<List<RssHomeHighlight>>? _highlightsFuture;
  String _highlightsKey = '';

  int get _limit {
    final raw = widget.config['limit'];
    final parsed = raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}');
    return (parsed ?? 5).clamp(3, 10);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.host.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final root = controller.snapshot.rootPath;
        if (controller.snapshot.isSample || root.trim().isEmpty) {
          return Text(
            l10n.homeRssEmpty,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              color: AppTokens.inkMuted,
            ),
          );
        }
        final key =
            'rss-home-$root-${controller.snapshot.scannedAt.millisecondsSinceEpoch}-$_reloadTick';
        if (_highlightsKey != key || _highlightsFuture == null) {
          _highlightsKey = key;
          _highlightsFuture = loadRssHighlights(rootPath: root, limit: _limit);
        }
        return FutureBuilder<List<RssHomeHighlight>>(
          key: ValueKey(key),
          future: _highlightsFuture,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
              );
            }
            final items = snapshot.data!;
            if (items.isEmpty) {
              return Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.homeRssEmpty,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.host.openRss,
                    child: Text(l10n.homeRssOpen),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in items)
                  InkWell(
                    onTap: () {
                      controller.requestOpenRssItem(item.id);
                      setState(() => _reloadTick++);
                    },
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    hoverColor: AppTokens.hoverBg,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              item.starred ? LucideIcons.star : LucideIcons.rss,
                              size: AppTokens.iconXs,
                              color: item.starred
                                  ? AppTokens.accentPrimary
                                  : AppTokens.inkMuted,
                            ),
                          ),
                          const SizedBox(width: AppTokens.space2),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.ui(
                                    size: AppTokens.textMeta,
                                    weight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  item.date == null
                                      ? item.feed
                                      : '${item.feed} · ${item.date!.year.toString().padLeft(4, '0')}-${item.date!.month.toString().padLeft(2, '0')}-${item.date!.day.toString().padLeft(2, '0')}',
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
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: AppTokens.space1),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: widget.host.openRss,
                    child: Text(l10n.homeRssOpen),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// 5. Quick capture (`quick_capture`) — writes to Inbox or today's daily note
/// without navigating away from Home.
class QuickCaptureHomeWidget extends StatefulWidget {
  const QuickCaptureHomeWidget({
    required this.host,
    required this.config,
    super.key,
  });

  final HomeWidgetHost host;
  final Map<String, dynamic> config;

  @override
  State<QuickCaptureHomeWidget> createState() => _QuickCaptureHomeWidgetState();
}

class _QuickCaptureHomeWidgetState extends State<QuickCaptureHomeWidget> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _saving = false;
  String? _notice;

  String get _target =>
      (widget.config['target']?.toString().trim().toLowerCase() == 'daily')
      ? 'daily'
      : 'inbox';

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _saving) return;
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.host.controller;
    setState(() {
      _saving = true;
      _notice = null;
    });
    try {
      final now = DateTime.now();
      final hh = now.hour.toString().padLeft(2, '0');
      final mm = now.minute.toString().padLeft(2, '0');
      final line = '- [$hh:$mm] $text\n';
      if (_target == 'daily') {
        final dateStr =
            '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        final folder = controller.dailyFolder.trim();
        final rel = folder.isEmpty ? '$dateStr.md' : '$folder/$dateStr.md';
        final existing = controller.snapshot.notes
            .where((n) => n.relativePath == rel)
            .firstOrNull;
        if (existing != null) {
          final base = existing.rawContent.endsWith('\n')
              ? existing.rawContent
              : '${existing.rawContent}\n';
          await controller.saveNoteById(
            existing.id,
            '$base$line',
            exitEditMode: false,
          );
        } else {
          await controller.createNote(
            title: dateStr,
            folder: folder,
            initialBody: '# $dateStr\n\n$line',
            openDrawer: false,
            select: false,
          );
        }
      } else {
        final existing = controller.snapshot.notes
            .where((n) => n.relativePath == 'Inbox.md')
            .firstOrNull;
        if (existing != null) {
          final base = existing.rawContent.endsWith('\n')
              ? existing.rawContent
              : '${existing.rawContent}\n';
          await controller.saveNoteById(
            existing.id,
            '$base$line',
            exitEditMode: false,
          );
        } else {
          await controller.createNote(
            title: 'Inbox',
            folder: '',
            initialBody: '# Inbox\n\n$line',
            openDrawer: false,
            select: false,
          );
        }
      }
      if (!mounted) return;
      _controller.clear();
      setState(() {
        _saving = false;
        _notice = _target == 'daily'
            ? l10n.homeCaptureSavedDaily
            : l10n.homeCaptureSavedInbox;
      });
      _focus.requestFocus();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _notice = '$err';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                enabled: !_saving,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => unawaited(_submit()),
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  hintText: l10n.homeCaptureHint,
                  isDense: true,
                  prefixIcon: const Icon(
                    LucideIcons.zap,
                    size: AppTokens.iconXs,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppTokens.space2),
            IconButton(
              tooltip: l10n.homeCaptureSubmit,
              onPressed: _saving ? null : () => unawaited(_submit()),
              icon: const Icon(LucideIcons.arrowRight, size: AppTokens.iconSm),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.space1),
        Row(
          children: [
            Text(
              _target == 'daily'
                  ? l10n.homeCaptureTargetDaily
                  : l10n.homeCaptureTargetInbox,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
            if (_notice != null) ...[
              const SizedBox(width: AppTokens.space2),
              Expanded(
                child: Text(
                  _notice!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.accentPrimary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// 6. Open tasks (`tasks`) — Rust `task-todo:` search or local fallback.
class OpenTasksHomeWidget extends StatefulWidget {
  const OpenTasksHomeWidget({
    required this.host,
    required this.config,
    super.key,
  });

  final HomeWidgetHost host;
  final Map<String, dynamic> config;

  @override
  State<OpenTasksHomeWidget> createState() => _OpenTasksHomeWidgetState();
}

class _OpenTasksHomeWidgetState extends State<OpenTasksHomeWidget> {
  int _revision = 0;

  int get _limit {
    final raw = widget.config['limit'];
    final parsed = raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}');
    return (parsed ?? 5).clamp(3, 10);
  }

  Future<List<({String notePath, String noteTitle, int line, String text})>>
  _loadTasks() async {
    final controller = widget.host.controller;
    if (!controller.snapshot.isSample) {
      try {
        final results = await controller.searchNotes(
          'task-todo:',
          limit: _limit * 3,
        );
        final byPath = <String, String>{
          for (final note in controller.snapshot.notes)
            note.relativePath: note.title,
        };
        final out =
            <({String notePath, String noteTitle, int line, String text})>[];
        for (final hit in results.hits) {
          final cleaned = hit.lineText
              .replaceAll(RegExp(r'^\s*[-*+]\s+\[ \]\s+'), '')
              .trim();
          if (cleaned.isEmpty) continue;
          out.add((
            notePath: hit.path,
            noteTitle: byPath[hit.path] ?? hit.title,
            line: hit.line,
            text: cleaned,
          ));
          if (out.length >= _limit) break;
        }
        if (out.isNotEmpty) return out;
      } catch (_) {
        // Fall through to local scan below.
      }
    }
    final local = HomeTaskOps.openTasks(
      controller.snapshot.notes,
      limit: _limit,
    );
    return local
        .map((task) {
          final note = controller.snapshot.notes
              .where((n) => n.relativePath == task.notePath)
              .firstOrNull;
          return (
            notePath: task.notePath,
            noteTitle: note?.title ?? task.notePath,
            line: task.line,
            text: task.text,
          );
        })
        .toList(growable: false);
  }

  Future<void> _complete(String notePath, int line) async {
    final controller = widget.host.controller;
    final note = controller.snapshot.notes
        .where((n) => n.relativePath == notePath)
        .firstOrNull;
    if (note == null) return;
    final updated = HomeTaskOps.toggleTaskAtLine(
      note.rawContent,
      line,
      completed: true,
    );
    if (updated == null) return;
    setState(() => _revision++);
    await controller.saveNoteById(note.id, updated, exitEditMode: false);
    if (mounted) setState(() => _revision++);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.host.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return FutureBuilder<
          List<({String notePath, String noteTitle, int line, String text})>
        >(
          key: ValueKey(
            'tasks-${controller.snapshot.scannedAt.millisecondsSinceEpoch}-$_revision',
          ),
          future: _loadTasks(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
              );
            }
            final tasks = snapshot.data!;
            if (tasks.isEmpty) {
              return Text(
                l10n.homeTasksEmpty,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final task in tasks)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InkWell(
                          onTap: () =>
                              unawaited(_complete(task.notePath, task.line)),
                          borderRadius: BorderRadius.circular(4),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              LucideIcons.square,
                              size: AppTokens.iconSm,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppTokens.space1),
                        Expanded(
                          child: InkWell(
                            onTap: () => widget.host.openNote(task.notePath),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    task.text,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.ui(
                                      size: AppTokens.textMeta,
                                      color: AppTokens.inkPrimary,
                                    ),
                                  ),
                                  Text(
                                    task.noteTitle,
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
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

/// 7. Vault pulse (`vault_health`) — notes, broken links, orphan count.
class VaultPulseHomeWidget extends StatelessWidget {
  const VaultPulseHomeWidget({required this.host, super.key});

  final HomeWidgetHost host;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = host.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final graph = controller.graph;
        final notes = controller.snapshot.notes;
        final broken = graph.nodes.values.where((n) => n.isGhost).length;
        var orphans = 0;
        for (final note in notes) {
          final id =
              graph.findNodeByQuery(note.relativePath) ??
              graph.findNodeByQuery(note.title);
          if (id == null) continue;
          final incoming = graph.incoming[id]?.length ?? 0;
          final outgoing = graph.outgoing[id]?.length ?? 0;
          if (incoming == 0 && outgoing == 0) orphans++;
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: _pulseStat(
                    l10n.homeVaultHealthNotes,
                    '${notes.length}',
                    LucideIcons.fileText,
                  ),
                ),
                Expanded(
                  child: _pulseStat(
                    l10n.homeVaultHealthBroken,
                    '$broken',
                    LucideIcons.unlink,
                    alert: broken > 0,
                  ),
                ),
                Expanded(
                  child: _pulseStat(
                    l10n.homeVaultHealthOrphans,
                    '$orphans',
                    LucideIcons.circleDashed,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.space2),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: host.openVaultHealth,
                icon: const Icon(
                  LucideIcons.shieldCheck,
                  size: AppTokens.iconXs,
                ),
                label: Text(l10n.homeVaultHealthOpen),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _pulseStat(
    String label,
    String value,
    IconData icon, {
    bool alert = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(
              icon,
              size: AppTokens.iconXs,
              color: alert ? AppTokens.signalRec : AppTokens.inkMuted,
            ),
            const SizedBox(width: AppTokens.space1 + 2),
            Text(
              value,
              style: AppTheme.ui(
                size: AppTokens.textSection,
                weight: FontWeight.w700,
                tabular: true,
                color: alert ? AppTokens.signalRec : AppTokens.inkPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.ui(
            size: AppTokens.textKicker,
            color: AppTokens.inkMuted,
          ),
        ),
      ],
    );
  }
}

/// 8. Concept spotlight (`concept_spotlight`) — a deterministic connected
/// concept for the day with graph and Active Recall shortcuts.
class ConceptSpotlightHomeWidget extends StatelessWidget {
  const ConceptSpotlightHomeWidget({required this.host, super.key});

  final HomeWidgetHost host;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = host.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final candidates = controller.snapshot.notes.where((note) {
          final id =
              controller.graph.findNodeByQuery(note.relativePath) ??
              controller.graph.findNodeByQuery(note.title);
          if (id == null) return false;
          final incoming = controller.graph.incoming[id]?.length ?? 0;
          final outgoing = controller.graph.outgoing[id]?.length ?? 0;
          return incoming + outgoing > 0;
        }).toList()..sort((a, b) => a.relativePath.compareTo(b.relativePath));
        if (candidates.isEmpty) {
          return Text(
            l10n.homeConceptEmpty,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              color: AppTokens.inkMuted,
            ),
          );
        }
        final now = DateTime.now();
        final dayOfYear = now.difference(DateTime(now.year, 1, 1)).inDays + 1;
        final seed = now.year * 1000 + dayOfYear * 31 + now.month;
        final note = candidates[seed % candidates.length];
        final id =
            controller.graph.findNodeByQuery(note.relativePath) ??
            controller.graph.findNodeByQuery(note.title);
        final incoming = id == null
            ? const <dynamic>[]
            : controller.graph.incoming[id] ?? const <dynamic>[];
        final outgoing = id == null
            ? const <dynamic>[]
            : controller.graph.outgoing[id] ?? const <dynamic>[];
        final totalLinks = incoming.length + outgoing.length;
        var basis = 0;
        var exception = 0;
        for (final edge in [...incoming, ...outgoing]) {
          final type = (edge.rawType ?? '').toString().toLowerCase();
          if (type.contains('dayanak') || type.contains('basis')) basis++;
          if (type.contains('istisna') || type.contains('exception')) {
            exception++;
          }
        }
        final summary = note.summary.trim();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => host.openNote(note.relativePath),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      note.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textBody,
                        weight: FontWeight.w600,
                      ),
                    ),
                    if (summary.isNotEmpty) ...[
                      const SizedBox(height: AppTokens.space1),
                      Text(
                        summary,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkSecondary,
                          height: 1.45,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppTokens.space2),
                    Wrap(
                      spacing: AppTokens.space3,
                      runSpacing: AppTokens.space1,
                      children: [
                        Text(
                          l10n.homeConceptLinks(totalLinks),
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkMuted,
                            tabular: true,
                          ),
                        ),
                        if (basis > 0)
                          Text(
                            '${l10n.homeConceptBasis}: $basis',
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                              tabular: true,
                            ),
                          ),
                        if (exception > 0)
                          Text(
                            '${l10n.homeConceptException}: $exception',
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkMuted,
                              tabular: true,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppTokens.space2),
            Wrap(
              spacing: AppTokens.space2,
              children: [
                TextButton.icon(
                  onPressed: () => host.openGraph(note.relativePath),
                  icon: const Icon(LucideIcons.network, size: AppTokens.iconXs),
                  label: Text(l10n.homeConceptGraph),
                ),
                TextButton.icon(
                  onPressed: host.openActiveRecall,
                  icon: const Icon(
                    LucideIcons.sparkles,
                    size: AppTokens.iconXs,
                  ),
                  label: Text(l10n.homeConceptRecall),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
