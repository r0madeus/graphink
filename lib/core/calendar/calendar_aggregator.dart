import '../../vault/models.dart';
import '../task_reminders.dart';
import 'calendar_models.dart';

/// Builds a single calendar timeline from daily notes, dated tasks,
/// frontmatter date properties and cached external ICS subscriptions.
class CalendarAggregator {
  const CalendarAggregator({
    this.dailyFolder = 'Günlük',
    this.dateKeys = defaultDateKeys,
    this.includeDailyNotes = true,
    this.includeTasks = true,
    this.includeFrontmatter = true,
  });

  static const List<String> defaultDateKeys = <String>[
    'date',
    'due',
    'due_date',
    'deadline',
    'exam_date',
    'teslim',
    'start_date',
    'end_date',
    'sinav',
    'sinav_tarihi',
  ];

  static const Set<String> _ignoredDateKeys = <String>{
    'created',
    'updated',
    'modified',
    'last_modified',
  };

  final String dailyFolder;
  final List<String> dateKeys;
  final bool includeDailyNotes;
  final bool includeTasks;
  final bool includeFrontmatter;

  List<CalendarEvent> build(
    List<NoteDocument> notes, {
    List<CalendarEvent> externalEvents = const <CalendarEvent>[],
  }) {
    final events = <CalendarEvent>[];
    final normalizedDailyFolder = dailyFolder
        .trim()
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'^/+|/+$'), '');
    final normalizedKeys = dateKeys
        .map((key) => key.trim().toLowerCase())
        .where((key) => key.isNotEmpty && !_ignoredDateKeys.contains(key))
        .toSet();

    for (final note in notes) {
      final dailyDate = _dailyNoteDate(note, normalizedDailyFolder);
      if (includeDailyNotes && dailyDate != null) {
        events.add(
          CalendarEvent(
            id: 'daily:${note.id}',
            title: note.title,
            start: dailyDate,
            allDay: true,
            sourceType: CalendarSourceType.dailyNote,
            noteId: note.id,
            noteRelativePath: note.relativePath,
            description: note.folder,
          ),
        );
      }

      if (includeTasks) {
        final lineOffset = _bodyLineOffset(note);
        for (final reminder in TaskReminderParser.parseNote(note)) {
          final allDay = !reminder.hasExplicitTime;
          final start = allDay
              ? calendarDateOnly(reminder.dueAt)
              : reminder.dueAt;
          final rawLine = reminder.lineNumber + lineOffset;
          events.add(
            CalendarEvent(
              id: 'task:${note.id}:$rawLine:${calendarDateKey(start)}:${calendarTimeKey(start)}',
              title: reminder.text,
              start: start,
              allDay: allDay,
              sourceType: CalendarSourceType.task,
              noteId: note.id,
              noteRelativePath: note.relativePath,
              lineNumber: rawLine,
            ),
          );
        }
      }

      if (includeFrontmatter && normalizedKeys.isNotEmpty) {
        for (final entry in note.frontmatter.entries) {
          final key = entry.key.trim();
          final lower = key.toLowerCase();
          if (!normalizedKeys.contains(lower)) continue;
          final values = entry.value is List
              ? (entry.value as List<dynamic>)
              : <dynamic>[entry.value];
          var part = 0;
          for (final value in values) {
            part++;
            final parsed = _parseFrontmatterDate(value);
            if (parsed == null) continue;
            events.add(
              CalendarEvent(
                id: 'frontmatter:${note.id}:$lower:$part:${calendarDateKey(parsed)}',
                title: note.title,
                start: parsed,
                allDay: parsed.hour == 0 && parsed.minute == 0,
                sourceType: CalendarSourceType.frontmatter,
                noteId: note.id,
                noteRelativePath: note.relativePath,
                propertyKey: key,
              ),
            );
          }
        }
      }
    }

    events.addAll(externalEvents);
    events.sort(compareCalendarEvents);
    return events;
  }

  /// Returns event occurrences intersecting [from]..[to] (inclusive days).
  List<CalendarEvent> eventsInRange(
    List<NoteDocument> notes,
    DateTime from,
    DateTime to, {
    List<CalendarEvent> externalEvents = const <CalendarEvent>[],
  }) {
    final base = build(notes, externalEvents: externalEvents);
    final expanded = <CalendarEvent>[];
    for (final event in base) {
      expanded.addAll(event.occurrencesBetween(from, to));
    }
    expanded.sort(compareCalendarEvents);
    return expanded;
  }

  static int compareCalendarEvents(CalendarEvent a, CalendarEvent b) {
    final byStart = a.start.compareTo(b.start);
    if (byStart != 0) return byStart;
    if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
    final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
    if (byTitle != 0) return byTitle;
    return a.id.compareTo(b.id);
  }

  static Map<String, List<CalendarEvent>> groupByDay(
    Iterable<CalendarEvent> events,
  ) {
    final map = <String, List<CalendarEvent>>{};
    for (final event in events) {
      final first = calendarDateOnly(event.start);
      final last = event.end == null || event.allDay == false
          ? calendarDateOnly(event.end ?? event.start)
          : calendarDateOnly(event.end!);
      var cursor = first;
      // For timed events ending exactly at midnight, do not paint next day.
      final inclusiveLast =
          event.end != null &&
              !event.allDay &&
              event.end!.hour == 0 &&
              event.end!.minute == 0 &&
              event.end!.second == 0 &&
              last.isAfter(first)
          ? calendarDateOnly(addCalendarDays(last, -1))
          : last;
      for (var guard = 0; guard < 370; guard++) {
        final key = calendarDateKey(cursor);
        map.putIfAbsent(key, () => <CalendarEvent>[]).add(event);
        if (!cursor.isBefore(inclusiveLast) ||
            cursor.isAtSameMomentAs(inclusiveLast)) {
          break;
        }
        cursor = addCalendarDays(cursor, 1);
      }
    }
    for (final list in map.values) {
      list.sort(compareCalendarEvents);
    }
    return map;
  }

  /// Maps body-relative line numbers back to raw file lines. Rust's body can
  /// start with blank lines after frontmatter is stripped; anchoring on the
  /// first non-empty body line handles both cases without guessing frontmatter
  /// shape.
  static int _bodyLineOffset(NoteDocument note) {
    final raw = note.rawContent.replaceAll('\r\n', '\n');
    final body = note.body.replaceAll('\r\n', '\n');
    final trimmedBody = body.replaceFirst(RegExp(r'^\n+'), '');
    if (trimmedBody.isEmpty) return 0;
    final idx = raw.indexOf(trimmedBody);
    if (idx < 0) return 0;
    final rawLineIndex = '\n'.allMatches(raw.substring(0, idx)).length;
    final leadingBlankLines = body.length - trimmedBody.length;
    return rawLineIndex - leadingBlankLines;
  }

  static DateTime? _dailyNoteDate(NoteDocument note, String folder) {
    final normalized = note.relativePath.replaceAll('\\', '/');
    final prefix = folder.isEmpty ? '' : '$folder/';
    if (!normalized.startsWith(prefix)) return null;
    final rest = normalized.substring(prefix.length);
    if (rest.contains('/')) return null;
    if (!rest.toLowerCase().endsWith('.md')) return null;
    return parseCalendarDate(rest.substring(0, rest.length - 3));
  }

  static DateTime? _parseFrontmatterDate(Object? raw) {
    if (raw is DateTime) return raw;
    if (raw == null) return null;
    final value = raw.toString().trim();
    if (value.isEmpty) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?')
        .firstMatch(value);
    if (match == null) return null;
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year == null || month == null || day == null) return null;
    final hour = int.tryParse(match.group(4) ?? '') ?? 0;
    final minute = int.tryParse(match.group(5) ?? '') ?? 0;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    final date = DateTime(year, month, day, hour, minute);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }
}
