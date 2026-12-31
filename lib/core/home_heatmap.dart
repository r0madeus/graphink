import 'dart:math' as math;

import '../vault/models.dart';
import 'insights_store.dart';

/// One cell of the contribution heatmap.
class HeatmapDay {
  const HeatmapDay({
    required this.date,
    required this.dateKey,
    required this.units,
    required this.level,
    required this.notes,
    required this.insights,
  });

  final DateTime date;
  final String dateKey;
  final int units;
  final int level; // 0..4
  final List<NoteDocument> notes;
  final InsightsDay? insights;

  bool get isFuture => false;
}

/// Computed heatmap model: displayed weeks, intensity levels and streak stats.
class HeatmapModel {
  HeatmapModel({
    required this.days,
    required this.weeks,
    required this.weekStart,
    required this.today,
    required this.activeDays,
    required this.currentStreak,
    required this.longestStreak,
    required this.thisWeekUnits,
    required this.totalUnits,
  });

  final List<HeatmapDay> days;

  /// Number of week columns (7 rows each), oldest first.
  final int weeks;

  /// Monday of the first displayed week.
  final DateTime weekStart;

  final DateTime today;
  final int activeDays;
  final int currentStreak;
  final int longestStreak;
  final int thisWeekUnits;
  final int totalUnits;

  int get maxUnits => days.fold<int>(0, (max, d) => math.max(max, d.units));

  HeatmapDay? dayFor(DateTime date) {
    final key = InsightsStore.dateKey(date);
    for (final day in days) {
      if (day.dateKey == key) return day;
    }
    return null;
  }

  static int levelForUnits(int units) {
    if (units <= 0) return 0;
    if (units <= 1) return 1;
    if (units <= 3) return 2;
    if (units <= 6) return 3;
    return 4;
  }

  /// Builds the heatmap for [weeks] trailing weeks ending with the current
  /// week, merging real note modification dates with anonymous insights.
  static HeatmapModel build({
    required List<NoteDocument> notes,
    required Map<String, InsightsDay> insights,
    DateTime? now,
    int weeks = 26,
  }) {
    final todayRaw = now ?? DateTime.now();
    final today = InsightsStore.dateOnly(todayRaw);
    final safeWeeks = weeks.clamp(4, 53);
    final weekStart = today.subtract(
      Duration(days: today.weekday - 1 + (safeWeeks - 1) * 7),
    );

    final notesByDay = <String, List<NoteDocument>>{};
    for (final note in notes) {
      final key = InsightsStore.dateKey(note.modifiedAt.toLocal());
      notesByDay.putIfAbsent(key, () => <NoteDocument>[]).add(note);
    }
    for (final list in notesByDay.values) {
      list.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    }

    final days = <HeatmapDay>[];
    for (var offset = 0; offset < safeWeeks * 7; offset++) {
      final date = weekStart.add(Duration(days: offset));
      final key = InsightsStore.dateKey(date);
      final insight = insights[key];
      final dayNotes = notesByDay[key] ?? const <NoteDocument>[];
      final insightUnits = insight?.activityUnits ?? 0;
      final units = math.max(insightUnits, dayNotes.length);
      days.add(
        HeatmapDay(
          date: date,
          dateKey: key,
          units: units,
          level: levelForUnits(units),
          notes: dayNotes,
          insights: insight,
        ),
      );
    }

    // Activity map across all known days (notes + insights) for all-time stats.
    final allUnits = <String, int>{};
    for (final entry in insights.entries) {
      final units = entry.value.activityUnits;
      if (units > 0) allUnits[entry.key] = units;
    }
    for (final entry in notesByDay.entries) {
      final existing = allUnits[entry.key] ?? 0;
      allUnits[entry.key] = math.max(existing, entry.value.length);
    }

    final activeDates =
        allUnits.keys
            .map(InsightsStore.parseDateKey)
            .whereType<DateTime>()
            .toList()
          ..sort();
    var longest = 0;
    var run = 0;
    DateTime? previous;
    for (final date in activeDates) {
      if (previous != null && date.difference(previous).inDays == 1) {
        run++;
      } else {
        run = 1;
      }
      if (run > longest) longest = run;
      previous = date;
    }
    var current = 0;
    var cursor = today;
    if ((allUnits[InsightsStore.dateKey(cursor)] ?? 0) <= 0) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    while ((allUnits[InsightsStore.dateKey(cursor)] ?? 0) > 0) {
      current++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    final monday = today.subtract(Duration(days: today.weekday - 1));
    var thisWeek = 0;
    for (
      var day = monday;
      !day.isAfter(today);
      day = day.add(const Duration(days: 1))
    ) {
      thisWeek += allUnits[InsightsStore.dateKey(day)] ?? 0;
    }

    final total = allUnits.values.fold<int>(0, (sum, v) => sum + v);
    return HeatmapModel(
      days: days,
      weeks: safeWeeks,
      weekStart: weekStart,
      today: today,
      activeDays: allUnits.length,
      currentStreak: current,
      longestStreak: longest,
      thisWeekUnits: thisWeek,
      totalUnits: total,
    );
  }

  /// Notes updated on [date] (used by the day detail list).
  static List<NoteDocument> notesOnDate(
    List<NoteDocument> notes,
    DateTime date,
  ) {
    final key = InsightsStore.dateKey(date);
    final result = notes
        .where(
          (note) => InsightsStore.dateKey(note.modifiedAt.toLocal()) == key,
        )
        .toList(growable: false);
    result.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return result;
  }
}

/// Pure helpers for open-task widgets and quick toggling in Markdown source.
class HomeTaskOps {
  HomeTaskOps._();

  static final RegExp _openTask = RegExp(
    r'^(\s*[-*+]\s+)\[ \]\s+(.*)$',
    multiLine: true,
  );

  static List<({String notePath, int line, String text})> openTasks(
    List<NoteDocument> notes, {
    int limit = 5,
  }) {
    final out = <({String notePath, int line, String text})>[];
    for (final note in notes) {
      final lines = note.rawContent.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final match = _openTask.firstMatch(lines[i]);
        if (match == null) continue;
        final text = match.group(2)?.trim() ?? '';
        if (text.isEmpty) continue;
        out.add((notePath: note.relativePath, line: i + 1, text: text));
        if (out.length >= limit) return out;
      }
    }
    return out;
  }

  static String? toggleTaskAtLine(
    String rawContent,
    int oneBasedLine, {
    required bool completed,
  }) {
    final lines = rawContent.split('\n');
    final index = oneBasedLine - 1;
    if (index < 0 || index >= lines.length) return null;
    final line = lines[index];
    final openPattern = RegExp(r'^(\s*[-*+]\s+)\[ \]\s+(.*)$');
    final donePattern = RegExp(r'^(\s*[-*+]\s+)\[[xX]\]\s+(.*)$');
    String? updated;
    if (completed) {
      final m = openPattern.firstMatch(line);
      if (m == null) return null;
      updated = '${m.group(1)}[x] ${m.group(2)}';
    } else {
      final m = donePattern.firstMatch(line);
      if (m == null) return null;
      updated = '${m.group(1)}[ ] ${m.group(2)}';
    }
    lines[index] = updated;
    return lines.join('\n');
  }

  static int countCompletedTasks(String markdown) {
    return RegExp(
      r'^\s*[-*+]\s+\[[xX]\]\s+',
      multiLine: true,
    ).allMatches(markdown).length;
  }

  static int countWords(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 0;
    return RegExp(r'\S+').allMatches(trimmed).length;
  }
}
