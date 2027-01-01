import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:locus/app.dart';
import 'package:locus/core/calendar/calendar_aggregator.dart';
import 'package:locus/core/calendar/calendar_ics.dart';
import 'package:locus/core/calendar/calendar_models.dart';
import 'package:locus/core/calendar/calendar_service.dart';
import 'package:locus/core/calendar/calendar_store.dart';
import 'package:locus/core/calendar/calendar_writer.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/vault/markdown_parser.dart';
import 'package:locus/vault/models.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

NoteDocument _note(String path, String raw) {
  return const MarkdownNoteParser().parse(
    rawContent: raw,
    relativePath: path,
    absolutePath: '/tmp/$path',
    modifiedAt: DateTime(2027, 1, 1),
  );
}

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('CalendarAggregator', () {
    test('merges daily notes, dated tasks and frontmatter date fields', () {
      final notes = <NoteDocument>[
        _note('Günlük/2027-01-05.md', '# 2027-01-05\n'),
        _note('Hukuk/Anayasa.md', '''---
date: 2027-01-10
exam_date: 2027-01-12 14:30
created: 2027-01-01
---
# Anayasa

- [ ] Ödev teslim due:: 2027-01-07
- [ ] Sınav 📅 2027-01-08 10:15
- [x] Biten 📅 2027-01-09
'''),
      ];
      const aggregator = CalendarAggregator();
      final events = aggregator.build(notes);

      expect(
        events.where((e) => e.sourceType == CalendarSourceType.dailyNote),
        hasLength(1),
      );
      final tasks = events
          .where((e) => e.sourceType == CalendarSourceType.task)
          .toList();
      expect(tasks, hasLength(2));
      expect(tasks.first.title, 'Ödev teslim');
      expect(tasks.first.allDay, isTrue);
      expect(tasks.first.lineNumber, 8);
      expect(tasks.last.allDay, isFalse);
      expect(calendarTimeKey(tasks.last.start), '10:15');

      final frontmatter = events
          .where((e) => e.sourceType == CalendarSourceType.frontmatter)
          .toList();
      expect(frontmatter, hasLength(2));
      expect(
        frontmatter.map((e) => e.propertyKey),
        containsAll(['date', 'exam_date']),
      );
      expect(
        frontmatter.firstWhere((e) => e.propertyKey == 'exam_date').allDay,
        isFalse,
      );
      expect(events.any((e) => e.title == 'Biten'), isFalse);

      final range = aggregator.eventsInRange(
        notes,
        DateTime(2027, 1, 7),
        DateTime(2027, 1, 10),
      );
      expect(range, hasLength(3));
      final grouped = CalendarAggregator.groupByDay(events);
      expect(grouped['2027-01-12']!.single.propertyKey, 'exam_date');
    });

    test('expands recurring external events in a date range', () {
      final external = CalendarEvent(
        id: 'ics:sub:1',
        title: 'Ders',
        start: DateTime(2027, 1, 11, 9, 30),
        end: DateTime(2027, 1, 11, 10, 30),
        allDay: false,
        sourceType: CalendarSourceType.externalIcs,
        subscriptionId: 'sub',
        recurrence: const CalendarRecurrence(
          freq: CalendarRecurrenceFreq.weekly,
          interval: 1,
          count: 3,
        ),
      );
      const aggregator = CalendarAggregator();
      final events = aggregator.eventsInRange(
        const <NoteDocument>[],
        DateTime(2027, 1, 1),
        DateTime(2027, 1, 31),
        externalEvents: <CalendarEvent>[external],
      );
      expect(events.map((e) => calendarDateKey(e.start)).toList(), [
        '2027-01-11',
        '2027-01-18',
        '2027-01-25',
      ]);
      expect(
        events.every((e) => e.start.hour == 9 && e.start.minute == 30),
        isTrue,
      );
    });
  });

  group('CalendarEventWriter', () {
    NoteDocument planNote() => _note('Görevler.md', '''---
date: 2027-01-10
title: Plan
---
# Plan

- [ ] Ödev teslim due:: 2027-01-07 14:30
- [ ] Sınav 📅 2027-01-08
''');

    test('reschedules tasks preserving time and frontmatter dates', () {
      final note = planNote();
      final task = CalendarAggregator()
          .build(<NoteDocument>[note])
          .firstWhere(
            (e) => e.sourceType == CalendarSourceType.task && !e.allDay,
          );
      final updatedTask = CalendarEventWriter.reschedule(
        note,
        task,
        DateTime(2027, 1, 20),
      )!;
      expect(updatedTask, contains('due:: 2027-01-20 14:30'));
      expect(updatedTask, contains('📅 2027-01-08'));

      final field = CalendarAggregator()
          .build(<NoteDocument>[note])
          .firstWhere((e) => e.sourceType == CalendarSourceType.frontmatter);
      final updatedField = CalendarEventWriter.reschedule(
        note,
        field,
        DateTime(2027, 2, 2),
      )!;
      expect(updatedField, contains('2027-02-02'));
      expect(updatedField, isNot(contains('2027-01-10')));
      expect(updatedField, contains('title: Plan'));
    });

    test('completes tasks and appends quick-add content safely', () {
      final note = planNote();
      final task = CalendarAggregator()
          .build(<NoteDocument>[note])
          .firstWhere(
            (e) => e.sourceType == CalendarSourceType.task && e.allDay,
          );
      final completed = CalendarEventWriter.completeTask(note, task)!;
      expect(completed, contains('- [x] Sınav 📅 2027-01-08'));

      final appended = CalendarEventWriter.appendTaskLine(
        '# 2027-01-21\n\n',
        title: 'Yeni görev',
        date: DateTime(2027, 1, 21),
        hour: 9,
        minute: 5,
      );
      expect(appended, contains('- [ ] Yeni görev due:: 2027-01-21 09:05'));

      final contextNote = CalendarEventWriter.buildContextNote(
        title: 'Hukuk Dersi',
        date: DateTime(2027, 1, 22),
        type: 'lecture',
        hour: 14,
        minute: 0,
      );
      expect(contextNote, contains('date: 2027-01-22'));
      expect(contextNote, contains('time: 14:00'));
      expect(contextNote, contains('type: lecture'));
    });
  });

  group('IcsCodec and CalendarService', () {
    test('parses all-day, timed and recurring VEVENT entries', () {
      const ics = '''BEGIN:VCALENDAR\r
VERSION:2.0\r
BEGIN:VEVENT\r
UID:all-day-1\r
DTSTART;VALUE=DATE:20270110\r
SUMMARY;LANGUAGE=tr:Ders\\, Giriş\r
END:VEVENT\r
BEGIN:VEVENT\r
UID:timed-1\r
DTSTART:20270111T093000\r
DTEND:20270111T103000\r
SUMMARY:Toplantı\r
DESCRIPTION:Satır 1\\nSatır 2\r
RRULE:FREQ=WEEKLY;INTERVAL=1;COUNT=3\r
END:VEVENT\r
END:VCALENDAR\r
''';
      final events = IcsCodec.parse(
        ics,
        subscriptionId: 'sub1',
        calendarName: 'Okul',
      );
      expect(events, hasLength(2));
      expect(events.first.allDay, isTrue);
      expect(events.first.title, 'Ders, Giriş');
      expect(events.first.calendarName, 'Okul');
      final timed = events.last;
      expect(timed.allDay, isFalse);
      expect(timed.start, DateTime(2027, 1, 11, 9, 30));
      expect(timed.description, contains('\n'));
      expect(timed.recurrence?.freq, CalendarRecurrenceFreq.weekly);

      final built = IcsCodec.build(
        events,
        calendarName: 'Locus',
        now: () => DateTime.utc(2027, 1, 1),
      );
      expect(built, contains('BEGIN:VCALENDAR'));
      expect(built, contains('DTSTART;VALUE=DATE:20270110'));
      expect(built, contains('RRULE:FREQ=WEEKLY;COUNT=3'));
      final roundTrip = IcsCodec.parse(built, subscriptionId: 'sub1');
      expect(roundTrip, hasLength(2));
    });

    test('fetches, caches, handles 304 and removes subscriptions', () async {
      final dir = Directory.systemTemp.createTempSync('locus_calendar_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final store = CalendarStore(vaultPath: dir.path);
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        if (request.url.toString() != 'https://okul.test/feed.ics') {
          return http.Response('not found', 404);
        }
        if (request.headers['If-None-Match'] == '"v1"') {
          return http.Response('', 304);
        }
        return http.Response(
          '''BEGIN:VCALENDAR\r
VERSION:2.0\r
BEGIN:VEVENT\r
UID:u1\r
DTSTART;VALUE=DATE:20270110\r
SUMMARY:Program\r
END:VEVENT\r
END:VCALENDAR\r
''',
          200,
          headers: <String, String>{'etag': '"v1"'},
        );
      });
      final service = CalendarService(
        store: store,
        httpClient: client,
        clock: () => DateTime.utc(2027, 1, 1),
      );
      addTearDown(service.dispose);
      final sub = await service.addSubscription(
        name: 'Okul',
        url: 'https://okul.test/feed.ics',
      );
      final first = await service.refreshSubscription(sub.id);
      expect(first.isOk, isTrue);
      expect(first.eventCount, 1);
      final cached = await store.loadAllCachedEvents();
      expect(cached.single.title, 'Program');
      expect(cached.single.sourceType, CalendarSourceType.externalIcs);

      final second = await service.refreshSubscription(sub.id);
      expect(second.notModified, isTrue);
      expect(requests, 2);
      await service.removeSubscription(sub.id);
      expect(await store.loadSubscriptions(), isEmpty);
      expect(await store.loadAllCachedEvents(), isEmpty);
    });
  });

  group('Calendar UI', () {
    Future<void> waitFor(
      WidgetTester tester,
      bool Function() condition, {
      int attempts = 80,
    }) async {
      for (var i = 0; i < attempts; i++) {
        if (condition()) return;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<WorkspaceController> pumpCalendarVault(
      WidgetTester tester, {
      Size size = const Size(1360, 900),
    }) async {
      final dir = Directory.systemTemp.createTempSync('locus_calendar_ui_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final today = calendarDateOnly(DateTime.now());
      final todayKey = calendarDateKey(today);
      final tomorrowKey = calendarDateKey(addCalendarDays(today, 1));
      final dailyFile = File(p.join(dir.path, 'Günlük', '$todayKey.md'));
      dailyFile.parent.createSync(recursive: true);
      dailyFile.writeAsStringSync(
        '# $todayKey\n\n- [ ] Bugünkü görev 📅 $todayKey\n',
      );
      File(p.join(dir.path, 'Sinav.md')).writeAsStringSync(
        '---\ndate: $tomorrowKey\ntitle: Sınav Notu\n---\n# Sınav Notu\n\nHazırlık.\n',
      );
      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(dir.path, '.prefs.json')),
        ),
      );
      addTearDown(controller.dispose);
      await tester.runAsync(() => controller.openVaultDirectory(dir.path));
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        LocusApp(
          controller: controller,
          locale: const Locale('en'),
          enableAmbientMotion: false,
        ),
      );
      await tester.pumpAndSettle();
      if (size.width < 600) {
        // Modules finish loading asynchronously; wait for the Home module.
        await tester.tap(
          find.byKey(const ValueKey<String>('mobile-header-left')),
        );
        await tester.pumpAndSettle();
        for (var i = 0; i < 20; i++) {
          if (find.text('Home').evaluate().isNotEmpty) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pumpAndSettle();
        }
        expect(find.text('Home'), findsWidgets);
        await tester.tap(find.text('Home').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        for (var i = 0; i < 30; i++) {
          final hasDay = find
              .byWidgetPredicate(
                (widget) =>
                    widget.key is ValueKey<String> &&
                    (widget.key as ValueKey<String>).value.startsWith(
                      'home-calendar-day-',
                    ),
              )
              .evaluate()
              .isNotEmpty;
          if (hasDay) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 150));
        }
      } else {
        for (var i = 0; i < 30; i++) {
          if (find.byTooltip('Calendar').evaluate().isNotEmpty) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pumpAndSettle();
        }
        expect(find.byTooltip('Calendar'), findsWidgets);
      }
      return controller;
    }

    testWidgets('month view shows sources, day panel and quick add task', (
      tester,
    ) async {
      final controller = await pumpCalendarVault(tester);
      await tester.tap(find.byTooltip('Calendar').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calendar-view')), findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-day-panel')), findsOneWidget);
      expect(find.textContaining('Bugünkü görev'), findsWidgets);
      expect(find.textContaining('Sınav Notu'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('calendar-add-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('calendar-quick-add-title')),
        'Yeni görev',
      );
      await tester.tap(find.byKey(const ValueKey('calendar-quick-add-save')));
      await tester.pumpAndSettle();
      final todayKey = calendarDateKey(DateTime.now());
      final daily = File(
        p.join(controller.snapshot.rootPath, 'Günlük', '$todayKey.md'),
      );
      await waitFor(
        tester,
        () =>
            daily.existsSync() &&
            daily.readAsStringSync().contains('Yeni görev'),
      );
      expect(daily.readAsStringSync(), contains('Yeni görev'));
      await tester.runAsync(() => controller.reloadCurrentVault());
      await tester.pumpAndSettle();
      expect(find.textContaining('Yeni görev'), findsWidgets);
    });

    testWidgets('agenda mode and task completion update the timeline', (
      tester,
    ) async {
      final controller = await pumpCalendarVault(tester);
      await tester.tap(find.byTooltip('Calendar').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agenda'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bugünkü görev'), findsWidgets);
      await tester.tap(find.byTooltip('Mark task complete').first);
      await tester.pumpAndSettle();
      final todayKey = calendarDateKey(DateTime.now());
      final daily = File(
        p.join(controller.snapshot.rootPath, 'Günlük', '$todayKey.md'),
      );
      await waitFor(
        tester,
        () =>
            daily.existsSync() &&
            daily.readAsStringSync().contains('- [x] Bugünkü görev'),
      );
      expect(daily.readAsStringSync(), contains('- [x] Bugünkü görev'));
    });

    testWidgets('home mini calendar opens the full calendar at tapped day', (
      tester,
    ) async {
      await pumpCalendarVault(tester);
      await tester.tap(find.byTooltip('Home').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final today = DateTime.now();
      final key = ValueKey('home-calendar-day-${calendarDateKey(today)}');
      expect(find.byKey(key), findsOneWidget);
      await tester.tap(find.byKey(key));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const ValueKey('calendar-view')), findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-day-panel')), findsOneWidget);
      expect(find.textContaining('Bugünkü görev'), findsWidgets);
    });

    testWidgets('dragging a task to another day rewrites its due date', (
      tester,
    ) async {
      final controller = await pumpCalendarVault(tester);
      await tester.tap(find.byTooltip('Calendar').first);
      await tester.pumpAndSettle();
      final today = calendarDateOnly(DateTime.now());
      final todayKey = calendarDateKey(today);
      final tomorrowKey = calendarDateKey(addCalendarDays(today, 1));
      final source = find.descendant(
        of: find.byKey(ValueKey('calendar-day-$todayKey')),
        matching: find.textContaining('Bugünkü görev'),
      );
      expect(source, findsOneWidget);
      final target = find.byKey(ValueKey('calendar-day-$tomorrowKey'));
      final gesture = await tester.startGesture(tester.getCenter(source));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.moveTo(tester.getCenter(target));
      await tester.pump(const Duration(milliseconds: 200));
      await gesture.up();
      await tester.pumpAndSettle();
      final daily = File(
        p.join(controller.snapshot.rootPath, 'Günlük', '$todayKey.md'),
      );
      await waitFor(
        tester,
        () =>
            daily.existsSync() &&
            daily.readAsStringSync().contains('📅 $tomorrowKey'),
      );
      expect(daily.readAsStringSync(), contains('📅 $tomorrowKey'));
    });

    testWidgets(
      'week view and compact phone calendar render without overflow',
      (tester) async {
        await pumpCalendarVault(tester);
        await tester.tap(find.byTooltip('Calendar').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Week'));
        await tester.pumpAndSettle();
        expect(find.text('All day'), findsOneWidget);
        expect(find.textContaining('Bugünkü görev'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('compact phone calendar opens day sheet and switches modes', (
      tester,
    ) async {
      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await pumpCalendarVault(tester, size: const Size(390, 844));
      final now = DateTime.now();
      final homeDay = find.byKey(
        ValueKey('home-calendar-day-${calendarDateKey(now)}'),
      );
      await tester.ensureVisible(homeDay);
      await settle();
      await tester.tap(homeDay);
      await settle();
      expect(find.byKey(const ValueKey('calendar-view')), findsOneWidget);
      final dayKey = calendarDateKey(DateTime(now.year, now.month, 15));
      await tester.tap(find.byKey(ValueKey('calendar-day-$dayKey')));
      await settle();
      expect(find.byKey(const ValueKey('calendar-day-panel')), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(
        tester.element(find.byKey(const ValueKey('calendar-day-panel'))),
      ).pop();
      await settle();
      await tester.tap(find.text('Today'));
      await settle();
      await tester.tap(find.text('Agenda'));
      await settle();
      expect(find.textContaining('Bugünkü görev'), findsWidgets);
      await tester.tap(find.text('Week'));
      await settle();
      expect(tester.takeException(), isNull);
    });
  });
}
