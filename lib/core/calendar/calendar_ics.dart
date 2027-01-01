import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'calendar_models.dart';

/// Minimal, dependency-free iCalendar (RFC 5545) reader/writer for Locus.
/// Supports VEVENT, all-day/timed dates, description/location, UID and simple
/// DAILY/WEEKLY/MONTHLY/YEARLY RRULEs. Unknown properties are ignored safely.
class IcsCodec {
  IcsCodec._();

  static String subscriptionIdForUrl(String url) {
    final digest = sha1.convert(utf8.encode(url.trim())).toString();
    return digest.substring(0, 12);
  }

  static List<CalendarEvent> parse(
    String raw, {
    required String subscriptionId,
    String calendarName = '',
  }) {
    final events = <CalendarEvent>[];
    final lines = _unfold(raw);
    Map<String, List<_IcsProperty>>? current;
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final upper = trimmed.toUpperCase();
      if (upper == 'BEGIN:VEVENT') {
        current = <String, List<_IcsProperty>>{};
        continue;
      }
      if (upper == 'END:VEVENT') {
        if (current != null) {
          final event = _parseEvent(
            current,
            subscriptionId: subscriptionId,
            calendarName: calendarName,
          );
          if (event != null) events.add(event);
        }
        current = null;
        continue;
      }
      if (current == null) continue;
      final prop = _parsePropertyLine(trimmed);
      if (prop == null) continue;
      current.putIfAbsent(prop.name, () => <_IcsProperty>[]).add(prop);
    }
    events.sort((a, b) => a.start.compareTo(b.start));
    return events;
  }

  static CalendarEvent? _parseEvent(
    Map<String, List<_IcsProperty>> props, {
    required String subscriptionId,
    required String calendarName,
  }) {
    final dtStartProp = props['DTSTART']?.firstOrNull;
    if (dtStartProp == null) return null;
    final startRaw = dtStartProp.value.trim();
    final isDateOnly =
        dtStartProp.params['VALUE']?.toUpperCase() == 'DATE' ||
        (startRaw.length == 8 && !startRaw.contains('T'));
    final start = parseIcsDateTime(startRaw, allDayHint: isDateOnly);
    if (start == null) return null;

    final dtEndProp = props['DTEND']?.firstOrNull;
    final end = dtEndProp == null
        ? null
        : parseIcsDateTime(
            dtEndProp.value,
            allDayHint:
                isDateOnly ||
                dtEndProp.params['VALUE']?.toUpperCase() == 'DATE',
          );

    final uid = props['UID']?.firstOrNull?.value.trim();
    final title = _unescapeText(
      props['SUMMARY']?.firstOrNull?.value.trim() ?? '',
    );
    final description = _unescapeText(
      props['DESCRIPTION']?.firstOrNull?.value.trim() ?? '',
    );
    final location = _unescapeText(
      props['LOCATION']?.firstOrNull?.value.trim() ?? '',
    );
    final rrule = props['RRULE']?.firstOrNull?.value.trim();
    final idSource = (uid == null || uid.isEmpty)
        ? '$startRaw|$title|$description'
        : uid;
    final uidHash = sha1.convert(utf8.encode(idSource)).toString();
    return CalendarEvent(
      id: 'ics:$subscriptionId:${uidHash.substring(0, 16)}',
      title: title.isEmpty ? '(untitled)' : title,
      start: isDateOnly ? calendarDateOnly(start) : start,
      end: end == null
          ? null
          : isDateOnly
          ? calendarDateOnly(end)
          : end,
      allDay: isDateOnly,
      sourceType: CalendarSourceType.externalIcs,
      description: description,
      location: location,
      subscriptionId: subscriptionId,
      calendarName: calendarName,
      recurrence: rrule == null || rrule.isEmpty
          ? null
          : CalendarRecurrence.parseRRule(rrule),
    );
  }

  static String build(
    List<CalendarEvent> events, {
    String calendarName = 'Locus',
    DateTime Function()? now,
  }) {
    final stamp = (now?.call() ?? DateTime.now().toUtc());
    final lines = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Locus//Calendar//EN',
      'CALSCALE:GREGORIAN',
      'METHOD:PUBLISH',
      'X-WR-CALNAME:${_escapeText(calendarName)}',
    ];
    for (final event in events) {
      if (event.sourceType == CalendarSourceType.dailyNote) continue;
      lines
        ..add('BEGIN:VEVENT')
        ..add('UID:${_escapeText(event.id)}')
        ..add('DTSTAMP:${_icsUtc(stamp)}')
        ..add(
          event.allDay
              ? 'DTSTART;VALUE=DATE:${_icsDate(event.start)}'
              : 'DTSTART:${_icsLocal(event.start)}',
        );
      final end = event.end;
      if (end != null) {
        lines.add(
          event.allDay
              ? 'DTEND;VALUE=DATE:${_icsDate(end)}'
              : 'DTEND:${_icsLocal(end)}',
        );
      } else if (!event.allDay) {
        lines.add(
          'DTEND:${_icsLocal(event.start.add(const Duration(hours: 1)))}',
        );
      }
      lines
        ..add('SUMMARY:${_escapeText(event.title)}')
        ..addIf(
          event.description.isNotEmpty,
          'DESCRIPTION:${_escapeText(event.description)}',
        )
        ..addIf(
          event.location.isNotEmpty,
          'LOCATION:${_escapeText(event.location)}',
        );
      if (event.recurrence != null) {
        lines.add('RRULE:${event.recurrence!.toRRule()}');
      }
      lines.add('END:VEVENT');
    }
    lines.add('END:VCALENDAR');
    return '${lines.map(_foldLine).join('\r\n')}\r\n';
  }

  static List<String> _unfold(String raw) {
    final unified = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final output = <String>[];
    for (final line in unified.split('\n')) {
      if ((line.startsWith(' ') || line.startsWith('\t')) &&
          output.isNotEmpty) {
        output[output.length - 1] += line.substring(1);
      } else {
        output.add(line);
      }
    }
    return output;
  }

  static _IcsProperty? _parsePropertyLine(String line) {
    final idx = line.indexOf(':');
    if (idx <= 0) return null;
    final head = line.substring(0, idx);
    final value = line.substring(idx + 1);
    final parts = head.split(';');
    final name = parts.first.trim().toUpperCase();
    if (name.isEmpty) return null;
    final params = <String, String>{};
    for (final part in parts.skip(1)) {
      final eq = part.indexOf('=');
      if (eq <= 0) continue;
      params[part.substring(0, eq).trim().toUpperCase()] = part
          .substring(eq + 1)
          .trim()
          .replaceAll('"', '');
    }
    return _IcsProperty(name: name, params: params, value: value);
  }

  static String _icsDate(DateTime date) {
    String pad(int value, int width) => value.toString().padLeft(width, '0');
    return '${pad(date.year, 4)}${pad(date.month, 2)}${pad(date.day, 2)}';
  }

  static String _icsLocal(DateTime date) {
    String pad(int value) => value.toString().padLeft(2, '0');
    return '${_icsDate(date)}T${pad(date.hour)}${pad(date.minute)}${pad(date.second)}';
  }

  static String _icsUtc(DateTime date) {
    final utc = date.toUtc();
    return '${_icsLocal(utc)}Z';
  }

  static String _escapeText(String raw) => raw
      .replaceAll('\\', '\\\\')
      .replaceAll('\r\n', '\\n')
      .replaceAll('\n', '\\n')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,');

  static String _unescapeText(String raw) => raw
      .replaceAll('\\n', '\n')
      .replaceAll('\\N', '\n')
      .replaceAll('\\,', ',')
      .replaceAll('\\;', ';')
      .replaceAll('\\\\', '\\');

  static String _foldLine(String line) {
    if (line.length <= 75) return line;
    final buffer = StringBuffer();
    var remaining = line;
    var first = true;
    while (remaining.length > (first ? 75 : 74)) {
      final take = first ? 75 : 74;
      buffer.write(first ? '' : '\r\n ');
      buffer.write(remaining.substring(0, take));
      remaining = remaining.substring(take);
      first = false;
    }
    if (remaining.isNotEmpty) {
      buffer.write(first ? '' : '\r\n ');
      buffer.write(remaining);
    }
    return buffer.toString();
  }
}

class _IcsProperty {
  const _IcsProperty({
    required this.name,
    required this.params,
    required this.value,
  });

  final String name;
  final Map<String, String> params;
  final String value;
}

extension _StringListIcs on List<String> {
  void addIf(bool condition, String value) {
    if (condition) add(value);
  }
}
