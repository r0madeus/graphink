import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../bridge/generated/api/syndication_api.dart' as syndication_bridge;
import 'calendar_models.dart';

/// iCalendar (RFC 5545) reader/writer facade. VEVENT parsing and serialization
/// (unfolding, property parameters, date fields, escaping/folding) run in the
/// Rust core; recurrence parsing uses the shared calendar model.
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
    final parsed = syndication_bridge.icsParse(
      raw: raw,
      subscriptionId: subscriptionId,
      calendarName: calendarName,
    );
    final events = <CalendarEvent>[];
    for (final data in parsed) {
      final rrule = data.rrule;
      events.add(
        CalendarEvent(
          id: data.id,
          title: data.title,
          start: _toDateTime(data.start),
          end: data.end == null ? null : _toDateTime(data.end!),
          allDay: data.allDay,
          sourceType: CalendarSourceType.externalIcs,
          description: data.description,
          location: data.location,
          subscriptionId: data.subscriptionId,
          calendarName: data.calendarName,
          recurrence: rrule == null || rrule.isEmpty
              ? null
              : CalendarRecurrence.parseRRule(rrule),
        ),
      );
    }
    events.sort((a, b) => a.start.compareTo(b.start));
    return events;
  }

  static DateTime _toDateTime(syndication_bridge.IcsDateData data) {
    if (data.isDateOnly) {
      return DateTime(data.year, data.month, data.day);
    }
    if (data.isUtc) {
      return DateTime.utc(
        data.year,
        data.month,
        data.day,
        data.hour,
        data.minute,
        data.second,
      ).toLocal();
    }
    return DateTime(
      data.year,
      data.month,
      data.day,
      data.hour,
      data.minute,
      data.second,
    );
  }

  static syndication_bridge.IcsDateData _toData(DateTime date) {
    return syndication_bridge.IcsDateData(
      year: date.year,
      month: date.month,
      day: date.day,
      hour: date.hour,
      minute: date.minute,
      second: date.second,
      isUtc: false,
      isDateOnly: false,
    );
  }

  static String build(
    List<CalendarEvent> events, {
    String calendarName = 'Locus',
    DateTime Function()? now,
  }) {
    final stamp = now?.call() ?? DateTime.now().toUtc();
    final buildEvents = <syndication_bridge.IcsBuildEvent>[];
    for (final event in events) {
      if (event.sourceType == CalendarSourceType.dailyNote) continue;
      buildEvents.add(
        syndication_bridge.IcsBuildEvent(
          id: event.id,
          title: event.title,
          start: _toData(event.start),
          end: event.end == null ? null : _toData(event.end!),
          allDay: event.allDay,
          description: event.description,
          location: event.location,
          rrule: event.recurrence?.toRRule(),
        ),
      );
    }
    return syndication_bridge.icsBuild(
      events: buildEvents,
      calendarName: calendarName,
      stampUtc: _icsUtc(stamp),
    );
  }

  static String _icsDate(DateTime date) {
    String pad(int value, int width) => value.toString().padLeft(width, '0');
    return '${pad(date.year, 4)}${pad(date.month, 2)}${pad(date.day, 2)}';
  }

  static String _icsUtc(DateTime date) {
    final utc = date.toUtc();
    String pad(int value) => value.toString().padLeft(2, '0');
    return '${_icsDate(utc)}T${pad(utc.hour)}${pad(utc.minute)}${pad(utc.second)}Z';
  }
}
