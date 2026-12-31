import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/l10n/app_localizations.dart';

import 'dart:io';

import 'package:locus/core/rss/rss_models.dart';
import 'package:locus/core/rss/rss_store.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/home/home_widgets.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;
import 'package:locus/ui/home/home_view.dart';
import 'package:locus/ui/note_drawer.dart';

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  Future<WorkspaceController> pumpHome(WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = WorkspaceController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      LocusApp(
        controller: controller,
        locale: const Locale('en'),
        enableAmbientMotion: false,
      ),
    );
    await tester.pumpAndSettle();
    // Open Home via the ribbon action.
    await tester.tap(find.byTooltip('Home').first);
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('Home opens with core widgets and responsive grid', (
    tester,
  ) async {
    final controller = await pumpHome(tester);
    expect(find.byType(HomeView), findsOneWidget);
    expect(find.text('Writing heatmap'), findsOneWidget);
    expect(find.text('Calendar'), findsOneWidget);
    expect(find.text('RSS highlights'), findsOneWidget);
    expect(find.text('Recent & bookmarks'), findsOneWidget);
    expect(find.text('Quick capture'), findsOneWidget);
    expect(controller.homeLayout.widgets.length, 5);
  });

  testWidgets('Edit mode can add, configure, hide and reset widgets', (
    tester,
  ) async {
    final controller = await pumpHome(tester);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Add widget'), findsOneWidget);
    await tester.tap(find.text('Add widget'));
    await tester.pumpAndSettle();
    expect(find.text('Open tasks'), findsOneWidget);
    await tester.tap(find.text('Open tasks'));
    await tester.pumpAndSettle();
    expect(controller.homeLayout.widgets.any((w) => w.type == 'tasks'), isTrue);

    // Heatmap settings -> change weeks.
    await tester.tap(find.byTooltip('Widget settings').first);
    await tester.pumpAndSettle();
    expect(find.text('Weeks shown'), findsOneWidget);
    final weeksField = find.widgetWithText(TextField, '26');
    await tester.enterText(weeksField, '12');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(controller.homeLayout.widgetById('w_heatmap')!.config['weeks'], 12);

    // Hide the first visible widget.
    await tester.tap(find.byTooltip('Hide widget').first);
    await tester.pumpAndSettle();
    expect(controller.homeLayout.widgetById('w_heatmap')!.hidden, isTrue);

    // Reset to defaults.
    await tester.tap(find.text('Reset to defaults'));
    await tester.pumpAndSettle();
    expect(controller.homeLayout.widgets.length, 5);
    expect(controller.homeLayout.widgetById('w_heatmap')!.hidden, isFalse);
    expect(
      controller.homeLayout.widgets.any((w) => w.type == 'tasks'),
      isFalse,
    );
  });

  testWidgets('Quick capture writes to Inbox without leaving Home', (
    tester,
  ) async {
    final controller = await pumpHome(tester);
    final field = find.widgetWithText(TextField, 'Capture something quickly…');
    expect(field, findsOneWidget);
    await tester.enterText(field, 'Fikir: yeni bolum');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(HomeView), findsOneWidget);
    final inbox = controller.snapshot.notes
        .where((n) => n.title == 'Inbox')
        .firstOrNull;
    expect(inbox, isNotNull);
    expect(inbox!.rawContent, contains('Fikir: yeni bolum'));
  });

  testWidgets('Opening a note from Home replaces the Home tab', (tester) async {
    final controller = await pumpHome(tester);
    final sorted = List.of(controller.snapshot.notes)
      ..sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    final target = sorted.first;
    final titleInHome = find.descendant(
      of: find.byType(HomeView),
      matching: find.text(target.title),
    );
    expect(titleInHome, findsWidgets);
    await tester.ensureVisible(titleInHome.first);
    await tester.pumpAndSettle();
    await tester.tap(titleInHome.first);
    await tester.pumpAndSettle();
    expect(find.byType(HomeView), findsNothing);
    expect(find.byType(NoteDrawer), findsWidgets);
    expect(controller.selectedNode?.note?.relativePath, target.relativePath);
  });

  testWidgets('Daily note action from Home opens a daily note', (tester) async {
    final controller = await pumpHome(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(HomeView),
        matching: find.text('Daily note'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HomeView), findsNothing);
    final now = DateTime.now();
    final dateStr =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    expect(controller.selectedNode?.note?.title, dateStr);
  });

  testWidgets('Edit mode supports drag reorder between cards', (tester) async {
    final controller = await pumpHome(tester);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final before = controller.homeLayout.widgets.map((w) => w.id).toList();
    final handle = find.byTooltip('Drag to reorder').first;
    final target = find.byKey(const ValueKey('home-widget-w_calendar'));
    await tester.ensureVisible(handle);
    await tester.pumpAndSettle();
    final start = tester.getCenter(handle);
    final end = tester.getCenter(target);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveTo(end);
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();
    final after = controller.homeLayout.widgets.map((w) => w.id).toList();
    expect(after, isNot(before));
    expect(
      after.indexOf('w_heatmap'),
      greaterThan(before.indexOf('w_heatmap')),
    );
  });

  testWidgets('second-stage widgets can be added and render cleanly', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    for (final title in ['Open tasks', 'Vault pulse', 'Concept spotlight']) {
      await tester.tap(find.text('Add widget'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }
    expect(find.text('Open tasks'), findsOneWidget);
    expect(find.text('Vault pulse'), findsOneWidget);
    expect(find.text('Concept spotlight'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RSS highlight requests opening the reader at that article', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('locus_home_rss_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File(p.join(dir.path, 'Not.md')).writeAsStringSync('# Not\n');
    final store = RssStore(vaultPath: dir.path, deviceId: 'test01');
    final controller = WorkspaceController(
      preferences: VaultPreferences(
        fileOverride: File(p.join(dir.path, 'prefs.json')),
      ),
      insightsDeviceIdOverride: 'test01',
    );
    addTearDown(controller.dispose);
    await tester.runAsync(() async {
      await store.saveFeeds([
        const RssFeed(
          id: 'feed1',
          title: 'Günlük Akış',
          url: 'https://example.com/feed.xml',
        ),
      ]);
      await store.saveFeedItems('feed1', [
        RssItem(
          id: 'item1',
          feedId: 'feed1',
          title: 'Önemli Başlık',
          url: 'https://example.com/a',
          publishedAt: DateTime.now(),
        ),
      ]);
      await controller.openVaultDirectory(dir.path);
    });
    final host = HomeWidgetHost(
      controller: controller,
      openNote: (path, {newTab = false}) {},
      openDailyNote: (_) async {},
      openNewNote: () {},
      openVaultHealth: () {},
      openActiveRecall: () {},
      openGraph: (_) {},
      openRss: () {},
    );
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: RssHighlightsHomeWidget(
              host: host,
              config: const <String, dynamic>{'limit': 5},
            ),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Önemli Başlık'), findsOneWidget);
    await tester.tap(find.text('Önemli Başlık'));
    await tester.pump();
    expect(controller.pendingRssItemId, 'item1');
    expect(controller.rssInitialItemId, 'item1');
  });

  testWidgets('Home content anchors to the top of the tab area', (
    tester,
  ) async {
    await pumpHome(tester);
    final titleY = tester
        .getTopLeft(
          find.descendant(
            of: find.byType(HomeView),
            matching: find.text('Home'),
          ),
        )
        .dy;
    expect(titleY, lessThan(160));
  });
}
