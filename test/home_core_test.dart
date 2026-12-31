import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/home_heatmap.dart';
import 'package:locus/core/home_model.dart';
import 'package:locus/core/insights_store.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/module.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/vault/models.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

NoteDocument _note({
  required String id,
  required String path,
  required String raw,
  DateTime? modifiedAt,
}) {
  final body = raw.replaceFirst(RegExp(r'^---\r?\n[\s\S]*?\r?\n---\r?\n?'), '');
  return NoteDocument(
    id: id,
    title: p.basenameWithoutExtension(path),
    relativePath: path,
    absolutePath: path,
    rawContent: raw,
    body: body,
    modifiedAt: modifiedAt ?? DateTime(2026, 12, 30, 10),
  );
}

class _DummyHomeModule extends LocusModule {
  const _DummyHomeModule();

  @override
  String get id => 'dummy-home';

  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => 'Dummy';
  @override
  IconData get icon => Icons.widgets;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerHomeWidget(
      HomeWidgetContribution(
        id: 'dummy_widget',
        moduleId: id,
        icon: Icons.widgets,
        titleBuilder: (l10n) => 'Dummy widget',
        builder: (context, l10n, config, onConfigChanged) =>
            const SizedBox.shrink(),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('HomeLayout', () {
    test('default layout has the five core widgets and valid spans', () {
      final layout = HomeLayout.defaultLayout();
      expect(layout.columns, 3);
      expect(layout.widgets.map((w) => w.type), [
        'heatmap',
        'calendar',
        'rss_highlights',
        'recent_bookmarks',
        'quick_capture',
      ]);
      expect(layout.widgetById('w_heatmap')!.span, 2);
      expect(layout.widgets.every((w) => w.span >= 1 && w.span <= 3), isTrue);
    });

    test(
      'JSON round-trip preserves order, hidden state and unknown config',
      () {
        final layout = HomeLayout.defaultLayout()
          ..addWidget('tasks', span: 2, config: <String, dynamic>{'limit': 7})
          ..updateWidget('w_calendar', hidden: true)
          ..moveWidget(0, 2);
        final restored = HomeLayout.decode(layout.encode());
        expect(restored.columns, 3);
        expect(restored.widgets.length, layout.widgets.length);
        expect(
          restored.widgets.map((w) => w.id).toList(),
          layout.widgets.map((w) => w.id).toList(),
        );
        expect(restored.widgetById('w_calendar')!.hidden, isTrue);
        final tasks = restored.widgets.where((w) => w.type == 'tasks').single;
        expect(tasks.span, 2);
        expect(tasks.config['limit'], 7);
      },
    );

    test(
      'corrupt JSON falls back to defaults and unknown types are skipped',
      () {
        expect(HomeLayout.decode('{not-json').widgets.length, 5);
        final layout = HomeLayout.fromJson(<String, dynamic>{
          'version': 1,
          'columns': 9,
          'widgets': [
            {'id': 'a', 'type': 'heatmap', 'span': 99},
            {'id': 'b', 'type': 'unknown_widget'},
            {'id': 'a', 'type': 'calendar'},
          ],
        });
        expect(layout.columns, HomeLayout.maxColumns);
        // Unknown plugin widget types are preserved for later re-enable;
        // duplicate ids are skipped.
        expect(layout.widgets.length, 2);
        expect(layout.widgets.first.type, 'heatmap');
        expect(layout.widgets.first.span, HomeLayout.maxColumns);
        expect(layout.widgets.last.type, 'unknown_widget');
      },
    );

    test('add, update, move and remove semantics', () {
      final layout = HomeLayout.defaultLayout();
      final added = layout.addWidget('tasks', span: 2);
      expect(layout.widgets.last.id, added.id);
      expect(layout.addWidget('tasks').id, isNot(added.id));
      expect(layout.updateWidget(added.id, span: 1, hidden: true), isTrue);
      expect(layout.widgetById(added.id)!.hidden, isTrue);
      final idsBefore = layout.widgets.map((w) => w.id).toList();
      expect(layout.moveWidget(0, layout.widgets.length - 1), isTrue);
      expect(layout.widgets.last.id, idsBefore.first);
      expect(layout.widgets.first.id, idsBefore[1]);
      expect(layout.removeWidget(added.id), isTrue);
      expect(layout.widgetById(added.id), isNull);
    });
  });

  group('InsightsStore', () {
    test('records activity, persists JSONL and computes streaks', () async {
      final dir = Directory.systemTemp.createTempSync('locus_insights_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final now = DateTime(2026, 12, 30, 10, 30);
      final store = InsightsStore(
        vaultRoot: dir.path,
        deviceId: 'abc123',
        clock: () => now,
      );
      addTearDown(store.dispose);
      await store.record(
        created: 1,
        edited: 2,
        wordsAdded: 120,
        links: 3,
        tasksDone: 1,
        relationType: 'dayanak',
        moduleKey: 'pdf_hl',
        moduleDelta: 2,
        at: now,
      );
      expect(store.days.length, 1);
      final today = store.forDate(now)!;
      expect(today.created, 1);
      expect(today.edited, 2);
      expect(today.wordsAdded, 120);
      expect(today.links, 3);
      expect(today.tasksDone, 1);
      expect(today.relations['dayanak'], 1);
      expect(today.modules['pdf_hl'], 2);
      expect(today.activityUnits, 8);
      expect(today.hourly[10], 8);
      expect(store.currentStreak, 1);
      expect(store.activeDays, 1);

      // Previous day extends the streak.
      await store.record(edited: 1, at: DateTime(2026, 12, 29, 9));
      expect(store.currentStreak, 2);
      expect(store.longestStreak, 2);
      await store.flush();
      final file = File(p.join(dir.path, '.locus', 'insights', 'abc123.jsonl'));
      expect(file.existsSync(), isTrue);
      final lines = file.readAsLinesSync().where((l) => l.trim().isNotEmpty);
      expect(lines.length, 2);
      final decoded = lines.map((l) => jsonDecode(l) as Map<String, dynamic>);
      expect(
        decoded.any((d) => d['d'] == '2026-12-30' && d['cr'] == 1),
        isTrue,
      );

      final reloaded = InsightsStore(
        vaultRoot: dir.path,
        deviceId: 'abc123',
        clock: () => now,
      );
      addTearDown(reloaded.dispose);
      await reloaded.load();
      expect(reloaded.forDate(now)!.edited, 2);
      expect(reloaded.forDate(DateTime(2026, 12, 29))!.edited, 1);
      expect(reloaded.currentStreak, 2);
    });

    test('merges synced device files and skips corrupt lines', () async {
      final dir = Directory.systemTemp.createTempSync('locus_insights_merge_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final insightsDir = Directory(p.join(dir.path, '.locus', 'insights'))
        ..createSync(recursive: true);
      File(p.join(insightsDir.path, 'dev001.jsonl')).writeAsStringSync(
        '${jsonEncode({
          'd': '2026-12-30',
          'h': [0, 0, 0, 0, 0, 0, 0, 0, 0, 2],
          'cr': 2,
          'ed': 1,
          'wa': 50,
          'rel': {'dayanak': 1},
        })}\nnot-json\n',
      );
      File(p.join(insightsDir.path, 'dev002.jsonl')).writeAsStringSync(
        '${jsonEncode({
          'd': '2026-12-30',
          'h': [0, 0, 0, 0, 0, 0, 0, 0, 0, 3],
          'cr': 1,
          'ed': 4,
          'wa': 25,
          'tk': 2,
        })}\n',
      );
      final store = InsightsStore(
        vaultRoot: dir.path,
        deviceId: 'dev001',
        clock: () => DateTime(2026, 12, 30, 12),
      );
      addTearDown(store.dispose);
      await store.load();
      final day = store.forDate(DateTime(2026, 12, 30))!;
      expect(day.created, 3);
      expect(day.edited, 5);
      expect(day.wordsAdded, 75);
      expect(day.links, 0);
      expect(day.tasksDone, 2);
      expect(day.relations['dayanak'], 1);
      expect(day.hourly[9], 5);
    });

    test('in-memory sample store works without disk writes', () async {
      final now = DateTime(2026, 12, 30);
      final store = InsightsStore(
        vaultRoot: '',
        deviceId: 'sample',
        clock: () => now,
      );
      addTearDown(store.dispose);
      await store.record(created: 1, wordsAdded: 10, at: now);
      expect(store.forDate(now)!.created, 1);
      expect(store.isPersistent, isFalse);
      await store.flush();
      await store.reset();
      expect(store.forDate(now)!.created, 0);
    });
  });

  group('HeatmapModel', () {
    test('maps note dates + insights to levels and streaks', () {
      final today = DateTime(2026, 12, 30, 12);
      final notes = [
        _note(
          id: 'a',
          path: 'A.md',
          raw: '# A',
          modifiedAt: DateTime(2026, 12, 30, 9),
        ),
        _note(
          id: 'b',
          path: 'B.md',
          raw: '# B',
          modifiedAt: DateTime(2026, 12, 30, 10),
        ),
        _note(
          id: 'c',
          path: 'C.md',
          raw: '# C',
          modifiedAt: DateTime(2026, 12, 29, 10),
        ),
        _note(
          id: 'd',
          path: 'D.md',
          raw: '# D',
          modifiedAt: DateTime(2026, 12, 27, 10),
        ),
      ];
      final insights = <String, InsightsDay>{
        '2026-12-30': InsightsDay(dateKey: '2026-12-30', edited: 7),
        '2026-12-28': InsightsDay(dateKey: '2026-12-28', edited: 1),
        '2026-12-27': InsightsDay(dateKey: '2026-12-27', edited: 1),
      };
      final model = HeatmapModel.build(
        notes: notes,
        insights: insights,
        now: today,
        weeks: 8,
      );
      expect(model.days.length, 56);
      expect(model.weekStart.weekday, DateTime.monday);
      final todayCell = model.dayFor(today)!;
      expect(todayCell.units, 7);
      expect(todayCell.level, 4);
      expect(todayCell.notes.length, 2);
      expect(model.dayFor(DateTime(2026, 12, 29))!.level, 1);
      expect(model.dayFor(DateTime(2026, 12, 28))!.level, 1);
      expect(model.dayFor(DateTime(2026, 12, 27))!.units, 1);
      expect(model.currentStreak, 4);
      expect(model.longestStreak, 4);
      expect(model.activeDays, 4);
      expect(HeatmapModel.levelForUnits(0), 0);
      expect(HeatmapModel.levelForUnits(2), 2);
      expect(HeatmapModel.levelForUnits(5), 3);
      expect(HeatmapModel.notesOnDate(notes, DateTime(2026, 12, 30)).length, 2);
    });
  });

  group('HomeTaskOps', () {
    test('finds open tasks with raw file lines and toggles them safely', () {
      const raw = '''---
title: Plan
---
# Plan

- [ ] Odev teslim
- [x] Bitti
  - [ ] Alt gorev
''';
      final note = _note(id: 'plan', path: 'Plan.md', raw: raw);
      final tasks = HomeTaskOps.openTasks([note]);
      expect(tasks.map((t) => t.text), ['Odev teslim', 'Alt gorev']);
      expect(tasks.first.line, 6);
      expect(HomeTaskOps.countCompletedTasks(raw), 1);
      final updated = HomeTaskOps.toggleTaskAtLine(raw, 6, completed: true);
      expect(updated, contains('- [x] Odev teslim'));
      expect(HomeTaskOps.countCompletedTasks(updated!), 2);
      expect(
        HomeTaskOps.toggleTaskAtLine(updated, 99, completed: true),
        isNull,
      );
      expect(HomeTaskOps.countWords(' bir iki\nüç '), 3);
    });
  });

  group('Controller home persistence & insights wiring', () {
    test('persists home.json and records note activity', () async {
      final dir = Directory.systemTemp.createTempSync('locus_home_ctrl_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final noteFile = File(p.join(dir.path, 'Not.md'))
        ..writeAsStringSync('# Not\n\nMerhaba dunya.\n');
      final prefs = VaultPreferences(
        fileOverride: File(p.join(dir.path, 'prefs.json')),
      );
      final controller = WorkspaceController(
        preferences: prefs,
        insightsDeviceIdOverride: 'test01',
      );
      addTearDown(controller.dispose);
      await controller.openVaultDirectory(dir.path);
      expect(controller.homeLayout.widgets.length, 5);
      expect(controller.openHomeOnStartup, isFalse);

      final layout = controller.homeLayout;
      layout.addWidget('vault_health', span: 1);
      layout.updateWidget('w_heatmap', span: 3);
      await controller.updateHomeLayout(layout);
      final homeFile = File(p.join(dir.path, '.locus', 'home.json'));
      expect(homeFile.existsSync(), isTrue);
      expect(homeFile.readAsStringSync(), contains('vault_health'));

      await controller.setOpenHomeOnStartup(true);
      await controller.setHomeForNewTab(true);

      final controller2 = WorkspaceController(
        preferences: prefs,
        insightsDeviceIdOverride: 'test02',
      );
      addTearDown(controller2.dispose);
      await controller2.openVaultDirectory(dir.path);
      expect(
        controller2.homeLayout.widgets.any((w) => w.type == 'vault_health'),
        isTrue,
      );
      expect(controller2.homeLayout.widgetById('w_heatmap')!.span, 3);
      expect(controller2.openHomeOnStartup, isTrue);
      expect(controller2.homeForNewTab, isTrue);

      await controller.openNoteByPath('Not.md', openDrawer: true);
      final noteId = controller.selectedNode!.note!.id;
      await controller.saveNoteById(
        noteId,
        '# Not\n\nMerhaba dunya, bu bir guncelleme.\n',
        exitEditMode: false,
      );
      final today = controller.insights.forDate(DateTime.now())!;
      expect(today.opened, greaterThanOrEqualTo(1));
      expect(today.edited, greaterThanOrEqualTo(1));
      expect(today.wordsAdded, greaterThan(0));
      await controller.insights.flush();
      final insightFile = File(
        p.join(dir.path, '.locus', 'insights', 'test01.jsonl'),
      );
      expect(insightFile.existsSync(), isTrue);
      expect(
        insightFile.readAsStringSync(),
        contains(InsightsStore.dateKey(DateTime.now())),
      );
      expect(noteFile.existsSync(), isTrue);
    });
  });

  test('module disable cleans up contributed Home widgets', () async {
    final registry = ModuleRegistry();
    await registry.load(const <LocusModule>[_DummyHomeModule()]);
    expect(registry.homeWidgets.map((w) => w.id), ['dummy_widget']);
    await registry.setEnabled('dummy-home', false);
    expect(registry.homeWidgets, isEmpty);
    await registry.setEnabled('dummy-home', true);
    expect(registry.homeWidgets.map((w) => w.id), ['dummy_widget']);
    await registry.unloadAll();
    expect(registry.homeWidgets, isEmpty);
  });

  test(
    'vault preferences creates stable anonymous insights device id',
    () async {
      final dir = Directory.systemTemp.createTempSync('locus_prefs_id_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final prefs = VaultPreferences(
        fileOverride: File(p.join(dir.path, 'prefs.json')),
      );
      final first = await prefs.loadOrCreateInsightsDeviceId();
      expect(RegExp(r'^[a-z0-9]{6}$').hasMatch(first), isTrue);
      final second = await prefs.loadOrCreateInsightsDeviceId();
      expect(second, first);
      final raw = File(p.join(dir.path, 'prefs.json')).readAsStringSync();
      expect(raw, contains(first));
    },
  );

  test('plugin home.registerWidget registers a home-location view', () async {
    final dir = Directory.systemTemp.createTempSync('locus_plugin_home_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File(p.join(dir.path, 'Not.md')).writeAsStringSync('# Not\n');
    final pluginDir = Directory(
      p.join(dir.path, '.locus', 'plugins', 'home-card'),
    )..createSync(recursive: true);
    File(p.join(pluginDir.path, 'locus-plugin.json')).writeAsStringSync('''{
  "id": "home-card",
  "name": "Home Card",
  "version": "1.0.0",
  "apiVersion": 2,
  "description": "Adds a Home widget.",
  "author": "Test",
  "main": "main.js",
  "permissions": ["views"]
}''');
    File(p.join(pluginDir.path, 'main.js')).writeAsStringSync('''
locus.home.registerWidget('stats', 'Stats', {
  type: 'column',
  children: [{ type: 'text', text: 'Hello Home' }]
});
''');
    final core = await LocusCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(dir.path);
    var plugins = await core.listPlugins(vaultId);
    expect(plugins, hasLength(1));
    final enabled = await core.setPluginEnabled(
      vaultId,
      'home-card',
      true,
      permissions: plugins.single.permissions,
    );
    expect(enabled.loaded, isTrue, reason: enabled.error);
    expect(enabled.views, hasLength(1));
    expect(enabled.views.single.id, 'stats');
    expect(enabled.views.single.location, 'home');
    expect(enabled.views.single.title, 'Stats');
  });
}
