import 'dart:math' as math;

/// Origin of a calendar entry.
enum CalendarSourceType { dailyNote, task, frontmatter, externalIcs }

enum CalendarRecurrenceFreq { daily, weekly, monthly, yearly }

DateTime calendarDateOnly(DateTime date) =>
    DateTime(date.year, date.month, date.day);

String calendarDateKey(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year.toString().padLeft(4, '0')}-${two(date.month)}-${two(date.day)}';
}

String calendarTimeKey(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(date.hour)}:${two(date.minute)}';
}

DateTime? parseCalendarDate(String raw) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw.trim());
  if (match == null) return null;
  final year = int.tryParse(match.group(1)!);
  final month = int.tryParse(match.group(2)!);
  final day = int.tryParse(match.group(3)!);
  if (year == null || month == null || day == null) return null;
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

DateTime addCalendarDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

bool isSameCalendarDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

class CalendarRecurrence {
  const CalendarRecurrence({
    required this.freq,
    this.interval = 1,
    this.count,
    this.until,
    this.byWeekday = const <int>[],
  });

  final CalendarRecurrenceFreq freq;
  final int interval;
  final int? count;
  final DateTime? until;

  /// ISO weekdays (1 = Monday ... 7 = Sunday) for WEEKLY recurrence.
  final List<int> byWeekday;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'freq': freq.name,
    'interval': interval,
    if (count != null) 'count': count,
    if (until != null) 'until': until!.toIso8601String(),
    if (byWeekday.isNotEmpty) 'byWeekday': byWeekday,
  };

  factory CalendarRecurrence.fromJson(Map<String, dynamic> json) {
    final freqName = json['freq']?.toString() ?? 'daily';
    final freq = CalendarRecurrenceFreq.values.firstWhere(
      (value) => value.name == freqName,
      orElse: () => CalendarRecurrenceFreq.daily,
    );
    final rawUntil = json['until']?.toString();
    return CalendarRecurrence(
      freq: freq,
      interval: ((json['interval'] as num?)?.toInt() ?? 1).clamp(1, 999),
      count: (json['count'] as num?)?.toInt(),
      until: rawUntil == null ? null : DateTime.tryParse(rawUntil),
      byWeekday: (json['byWeekday'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<num>()
          .map((value) => value.toInt())
          .where((value) => value >= 1 && value <= 7)
          .toList(growable: false),
    );
  }

  String toRRule() {
    final parts = <String>['FREQ=${freq.name.toUpperCase()}'];
    if (interval > 1) parts.add('INTERVAL=$interval');
    if (count != null) parts.add('COUNT=$count');
    if (until != null) {
      final u = until!;
      String two(int value) => value.toString().padLeft(2, '0');
      parts.add(
        'UNTIL=${u.year.toString().padLeft(4, '0')}${two(u.month)}${two(u.day)}T${two(u.hour)}${two(u.minute)}${two(u.second)}Z',
      );
    }
    if (byWeekday.isNotEmpty) {
      const names = <String>['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
      parts.add(
        'BYDAY=${byWeekday.map((day) => names[(day - 1) % 7]).join(',')}',
      );
    }
    return parts.join(';');
  }

  static CalendarRecurrence? parseRRule(String raw) {
    final parts = <String, String>{};
    for (final token in raw.trim().split(';')) {
      final idx = token.indexOf('=');
      if (idx <= 0) continue;
      parts[token.substring(0, idx).toUpperCase()] = token
          .substring(idx + 1)
          .trim();
    }
    final freqRaw = parts['FREQ']?.toUpperCase();
    final freq = switch (freqRaw) {
      'DAILY' => CalendarRecurrenceFreq.daily,
      'WEEKLY' => CalendarRecurrenceFreq.weekly,
      'MONTHLY' => CalendarRecurrenceFreq.monthly,
      'YEARLY' => CalendarRecurrenceFreq.yearly,
      _ => null,
    };
    if (freq == null) return null;
    const weekdayMap = <String, int>{
      'MO': 1,
      'TU': 2,
      'WE': 3,
      'TH': 4,
      'FR': 5,
      'SA': 6,
      'SU': 7,
    };
    final byDay = (parts['BYDAY'] ?? '')
        .split(',')
        .map((token) => weekdayMap[token.trim().toUpperCase()])
        .whereType<int>()
        .toList(growable: false);
    DateTime? until;
    final untilRaw = parts['UNTIL']?.trim();
    if (untilRaw != null && untilRaw.isNotEmpty) {
      until = parseIcsDateTime(untilRaw, allDayHint: !untilRaw.contains('T'));
    }
    return CalendarRecurrence(
      freq: freq,
      interval: (int.tryParse(parts['INTERVAL'] ?? '1') ?? 1).clamp(1, 999),
      count: int.tryParse(parts['COUNT'] ?? ''),
      until: until,
      byWeekday: byDay,
    );
  }
}

DateTime? parseIcsDateTime(String raw, {bool allDayHint = false}) {
  final value = raw.trim();
  if (value.isEmpty) return null;
  if (value.length == 8 && RegExp(r'^\d{8}$').hasMatch(value)) {
    final year = int.tryParse(value.substring(0, 4));
    final month = int.tryParse(value.substring(4, 6));
    final day = int.tryParse(value.substring(6, 8));
    if (year == null || month == null || day == null) return null;
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }
  final match = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z)?$')
      .firstMatch(value);
  if (match == null) return null;
  final year = int.tryParse(match.group(1)!);
  final month = int.tryParse(match.group(2)!);
  final day = int.tryParse(match.group(3)!);
  final hour = int.tryParse(match.group(4)!);
  final minute = int.tryParse(match.group(5)!);
  final second = int.tryParse(match.group(6)!);
  if (year == null ||
      month == null ||
      day == null ||
      hour == null ||
      minute == null ||
      second == null) {
    return null;
  }
  final isUtc = match.group(7) == 'Z';
  final date = isUtc
      ? DateTime.utc(year, month, day, hour, minute, second)
      : DateTime(year, month, day, hour, minute, second);
  return isUtc ? date.toLocal() : date;
}

/// One unified calendar entry from local notes/tasks/frontmatter or ICS.
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.start,
    this.end,
    this.allDay = true,
    required this.sourceType,
    this.noteId,
    this.noteRelativePath,
    this.lineNumber,
    this.propertyKey,
    this.description = '',
    this.location = '',
    this.subscriptionId,
    this.calendarName = '',
    this.recurrence,
  });

  final String id;
  final String title;
  final DateTime start;
  final DateTime? end;
  final bool allDay;
  final CalendarSourceType sourceType;
  final String? noteId;
  final String? noteRelativePath;
  final int? lineNumber;
  final String? propertyKey;
  final String description;
  final String location;
  final String? subscriptionId;
  final String calendarName;
  final CalendarRecurrence? recurrence;

  DateTime get date => calendarDateOnly(start);
  DateTime get endDate => calendarDateOnly(end ?? start);
  bool get isReadOnly => sourceType == CalendarSourceType.externalIcs;
  bool get isReschedulable =>
      sourceType == CalendarSourceType.task ||
      sourceType == CalendarSourceType.frontmatter;
  bool get hasExplicitTime => !allDay;

  CalendarEvent copyWith({
    String? id,
    String? title,
    DateTime? start,
    DateTime? end,
    bool? allDay,
    CalendarSourceType? sourceType,
    String? noteId,
    String? noteRelativePath,
    int? lineNumber,
    String? propertyKey,
    String? description,
    String? location,
    String? subscriptionId,
    String? calendarName,
    CalendarRecurrence? recurrence,
  }) {
    return CalendarEvent(
      id: id ?? this.id,
      title: title ?? this.title,
      start: start ?? this.start,
      end: end ?? this.end,
      allDay: allDay ?? this.allDay,
      sourceType: sourceType ?? this.sourceType,
      noteId: noteId ?? this.noteId,
      noteRelativePath: noteRelativePath ?? this.noteRelativePath,
      lineNumber: lineNumber ?? this.lineNumber,
      propertyKey: propertyKey ?? this.propertyKey,
      description: description ?? this.description,
      location: location ?? this.location,
      subscriptionId: subscriptionId ?? this.subscriptionId,
      calendarName: calendarName ?? this.calendarName,
      recurrence: recurrence ?? this.recurrence,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'start': start.toIso8601String(),
    if (end != null) 'end': end!.toIso8601String(),
    'allDay': allDay,
    'sourceType': sourceType.name,
    if (noteId != null) 'noteId': noteId,
    if (noteRelativePath != null) 'noteRelativePath': noteRelativePath,
    if (lineNumber != null) 'lineNumber': lineNumber,
    if (propertyKey != null) 'propertyKey': propertyKey,
    if (description.isNotEmpty) 'description': description,
    if (location.isNotEmpty) 'location': location,
    if (subscriptionId != null) 'subscriptionId': subscriptionId,
    if (calendarName.isNotEmpty) 'calendarName': calendarName,
    if (recurrence != null) 'recurrence': recurrence!.toJson(),
  };

  factory CalendarEvent.fromJson(Map<String, dynamic> json) {
    final sourceName = json['sourceType']?.toString() ?? 'externalIcs';
    final source = CalendarSourceType.values.firstWhere(
      (value) => value.name == sourceName,
      orElse: () => CalendarSourceType.externalIcs,
    );
    final rawStart = json['start']?.toString();
    final rawEnd = json['end']?.toString();
    final rawRecurrence = json['recurrence'];
    return CalendarEvent(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      start: DateTime.parse(rawStart!),
      end: rawEnd == null ? null : DateTime.tryParse(rawEnd),
      allDay: json['allDay'] == true,
      sourceType: source,
      noteId: json['noteId']?.toString(),
      noteRelativePath: json['noteRelativePath']?.toString(),
      lineNumber: (json['lineNumber'] as num?)?.toInt(),
      propertyKey: json['propertyKey']?.toString(),
      description: json['description']?.toString() ?? '',
      location: json['location']?.toString() ?? '',
      subscriptionId: json['subscriptionId']?.toString(),
      calendarName: json['calendarName']?.toString() ?? '',
      recurrence: rawRecurrence is Map<String, dynamic>
          ? CalendarRecurrence.fromJson(rawRecurrence)
          : null,
    );
  }

  bool isOnDay(DateTime day) {
    final d = calendarDateOnly(day);
    final first = calendarDateOnly(start);
    if (d.isBefore(first)) return false;
    final last = _inclusiveEndDay();
    return !d.isAfter(last);
  }

  DateTime _inclusiveEndDay() {
    final endValue = end;
    if (endValue == null) return date;
    if (allDay) {
      final endDay = calendarDateOnly(endValue);
      return endDay.isAfter(date)
          ? calendarDateOnly(addCalendarDays(endDay, -1))
          : date;
    }
    if (endValue.isAfter(start)) {
      final endDay = calendarDateOnly(endValue);
      if (endValue.hour == 0 && endValue.minute == 0 && endValue.second == 0) {
        return calendarDateOnly(addCalendarDays(endDay, -1));
      }
      return endDay;
    }
    return date;
  }

  /// Expands this event (including simple RRULE recurrences) within [from, to].
  List<CalendarEvent> occurrencesBetween(DateTime from, DateTime to) {
    final rangeStart = calendarDateOnly(from);
    final rangeEnd = calendarDateOnly(to);
    final recurrence = this.recurrence;
    if (recurrence == null) {
      if (rangeEnd.isBefore(date) || rangeStart.isAfter(_inclusiveEndDay())) {
        return const <CalendarEvent>[];
      }
      return <CalendarEvent>[this];
    }

    final results = <CalendarEvent>[];
    final baseDay = calendarDateOnly(start);
    final duration = end?.difference(start);
    final interval = math.max(1, recurrence.interval);
    final maxCount = recurrence.count ?? 10000;
    final until = recurrence.until == null
        ? null
        : calendarDateOnly(recurrence.until!);
    var produced = 0;

    void addOccurrence(DateTime day) {
      produced++;
      if (!day.isBefore(rangeStart) && !day.isAfter(rangeEnd)) {
        final shifted = DateTime(
          day.year,
          day.month,
          day.day,
          start.hour,
          start.minute,
          start.second,
        );
        results.add(
          copyWith(
            start: shifted,
            end: duration == null ? null : shifted.add(duration),
          ),
        );
      }
    }

    bool pastLimits(DateTime day) {
      if (day.isAfter(rangeEnd)) return true;
      if (until != null && day.isAfter(until)) return true;
      return produced >= maxCount;
    }

    switch (recurrence.freq) {
      case CalendarRecurrenceFreq.daily:
        var step = 0;
        while (true) {
          final day = addCalendarDays(baseDay, interval * step);
          if (pastLimits(day)) break;
          addOccurrence(day);
          step++;
          if (step > 20000) break;
        }
      case CalendarRecurrenceFreq.weekly:
        if (recurrence.byWeekday.isEmpty) {
          var step = 0;
          while (true) {
            final day = addCalendarDays(baseDay, 7 * interval * step);
            if (pastLimits(day)) break;
            addOccurrence(day);
            step++;
            if (step > 20000) break;
          }
        } else {
          var day = baseDay;
          for (var guard = 0; guard < 20000; guard++) {
            if (pastLimits(day)) break;
            final weekIndex = day.difference(baseDay).inDays ~/ 7;
            if (weekIndex % interval == 0 &&
                recurrence.byWeekday.contains(day.weekday)) {
              addOccurrence(day);
            }
            day = addCalendarDays(day, 1);
          }
        }
      case CalendarRecurrenceFreq.monthly:
        var step = 0;
        while (true) {
          final totalMonths =
              baseDay.year * 12 + (baseDay.month - 1) + interval * step;
          final year = totalMonths ~/ 12;
          final month = totalMonths % 12 + 1;
          final lastDay = DateTime(year, month + 1, 0).day;
          final candidate = DateTime(
            year,
            month,
            math.min(baseDay.day, lastDay),
          );
          if (candidate.month != month) break;
          if (pastLimits(candidate)) break;
          if (lastDay >= baseDay.day) addOccurrence(candidate);
          step++;
          if (step > 5000) break;
        }
      case CalendarRecurrenceFreq.yearly:
        var step = 0;
        while (true) {
          final year = baseDay.year + interval * step;
          final lastDay = DateTime(year, baseDay.month + 1, 0).day;
          final candidate = DateTime(
            year,
            baseDay.month,
            math.min(baseDay.day, lastDay),
          );
          if (candidate.month != baseDay.month) break;
          if (pastLimits(candidate)) break;
          if (lastDay >= baseDay.day) addOccurrence(candidate);
          step++;
          if (step > 5000) break;
        }
    }
    return results;
  }
}
