import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/state/workspace_session.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/ui/workspace/workspace_layouts_overlay.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

Future<WorkspaceController> _pumpDiskVault(WidgetTester tester) async {
  final tempDir = Directory.systemTemp.createTempSync('locus_u4_');
  addTearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });
  File(p.join(tempDir.path, 'Gorev.md')).writeAsStringSync('''---
title: Görev Notu
status: Draft
duration: 3
tags: [hukuk]
---
# Görev Notu

- [ ] call Sam
- [x] email Alex

HappyCat burada.
''');
  File(p.join(tempDir.path, 'Diger.md')).writeAsStringSync('''---
title: Diğer
status: Published
---
# Diğer

Burada Anayasa hukuku ve happycat var.
''');
  final controller = WorkspaceController(
    preferences: VaultPreferences(
      fileOverride: File(p.join(tempDir.path, 'prefs.json')),
    ),
  );
  addTearDown(controller.dispose);
  await tester.runAsync(() async {
    await controller.openVaultDirectory(tempDir.path);
  });
  return controller;
}

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  test('Rust search operators work through the Dart controller', () async {
    final base = await Directory.systemTemp.createTemp('locus_ops_');
    addTearDown(() => base.delete(recursive: true));
    await File(p.join(base.path, 'A.md')).writeAsString('''---
status: Draft
duration: 3
---
# A

- [ ] call Sam
- [x] email Alex

HappyCat.
''');
    await File(p.join(base.path, 'B.md')).writeAsString('''---
status: Published
duration: 12
---
# B

- [ ] call Alex

happycat.
''');
    final controller = WorkspaceController(
      preferences: VaultPreferences(
        fileOverride: File(p.join(base.path, 'prefs.json')),
      ),
    );
    addTearDown(controller.dispose);
    await controller.openVaultDirectory(base.path);
    expect(
      (await controller.searchNotes('[status:Draft]')).hits.single.path,
      'A.md',
    );
    expect((await controller.searchNotes('[duration:<5]')).total, 1);
    expect((await controller.searchNotes('task-todo:call')).total, 2);
    expect((await controller.searchNotes('task-done:email')).total, 1);
    expect(
      (await controller.searchNotes('match-case:HappyCat')).hits.single.path,
      'A.md',
    );
    expect((await controller.searchNotes('content:(happycat)')).total, 2);
  });

  testWidgets('search sidebar supports explain, history and saved searches', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = await _pumpDiskVault(tester);
    await tester.pumpWidget(
      LocusApp(
        controller: controller,
        locale: const Locale('en'),
        enableAmbientMotion: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search').first);
    await tester.pumpAndSettle();
    final field = find.byType(TextField).first;
    await tester.runAsync(() async {
      await tester.enterText(field, 'task-todo:call');
      await Future<void>.delayed(const Duration(milliseconds: 450));
    });
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Gorev'), findsWidgets);
    await tester.tap(find.byTooltip('Explain search terms'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('How this query is read'), findsOneWidget);
    expect(find.textContaining('task-todo:call'), findsWidgets);
    await tester.tap(find.byTooltip('Bookmark search'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(field, '');
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Saved searches'), findsOneWidget);
  });

  testWidgets(
    'command palette pins/recent and quick switcher shows file menu',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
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
      await controller.togglePinnedCommand('settings.open');
      controller.openOverlay(WorkspaceOverlay.commandPalette);
      await tester.pumpAndSettle();
      expect(find.text('Open settings'), findsOneWidget);
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(controller.recentCommandIds, contains('settings.open'));
      controller.closeOverlay();
      await tester.pumpAndSettle();

      controller.openOverlay(WorkspaceOverlay.quickSwitcher);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('Open in new tab'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(controller.overlay, WorkspaceOverlay.none);
    },
  );

  testWidgets('settings categories navigate and persist editor default', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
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
    controller.openOverlay(WorkspaceOverlay.settings);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editor'));
    await tester.pumpAndSettle();
    expect(find.text('Default editing mode'), findsOneWidget);
    await tester.tap(find.text('Source'));
    await tester.pumpAndSettle();
    expect(controller.defaultLivePreview, isFalse);
    await tester.tap(find.text('Files & links'));
    await tester.pumpAndSettle();
    expect(find.text('Deleted files'), findsOneWidget);
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    expect(find.text('Neomodern Dark'), findsOneWidget);
    expect(find.text('Paper Light'), findsOneWidget);
  });

  testWidgets(
    'phone chrome exposes header, nav bar, tab switcher and editor toolbar',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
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
      expect(find.byTooltip('Tabs'), findsOneWidget);
      expect(find.byTooltip('New note'), findsOneWidget);
      expect(find.byTooltip('Search'), findsOneWidget);
      await tester.tap(find.byTooltip('Tabs'));
      await tester.pumpAndSettle();
      expect(find.text('Open tabs'), findsOneWidget);
      await tester.tap(find.byTooltip('Close').last);
      await tester.pumpAndSettle();

      controller.selectNode('constitution');
      await tester.pumpAndSettle();
      expect(find.byType(NoteDrawer), findsOneWidget);
      // Enter edit mode from the overflow menu, then switch to source mode.
      await tester.tap(find.byKey(const ValueKey('mobile-header-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mobile-header-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Source'));
      await tester.pumpAndSettle();
      expect(find.text('H1'), findsOneWidget);
      expect(find.byTooltip('Bold'), findsOneWidget);
      expect(find.byTooltip('Insert'), findsOneWidget);
      expect(find.byTooltip('Hide keyboard'), findsOneWidget);
    },
  );

  testWidgets('named workspace layouts save, load and delete', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = await _pumpDiskVault(tester);
    await tester.pumpWidget(
      LocusApp(
        controller: controller,
        locale: const Locale('en'),
        enableAmbientMotion: false,
      ),
    );
    await tester.pumpAndSettle();
    controller.openOverlay(WorkspaceOverlay.workspace);
    await tester.pumpAndSettle();
    expect(find.byType(WorkspaceLayoutsOverlay), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Okuma');
    await tester.tap(find.text('Save layout'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('Okuma'), findsOneWidget);
    await tester.tap(find.text('Load'));
    await tester.pumpAndSettle();
    expect(controller.overlay, WorkspaceOverlay.none);
  });

  test('named layout persists in workspaces.json', () async {
    final dir = await Directory.systemTemp.createTemp('locus_layouts_');
    addTearDown(() => dir.delete(recursive: true));
    final session = WorkspaceSession();
    addTearDown(session.dispose);
    await session.load(rootPath: dir.path, isSample: false);
    session.openNoteInNewTab('A.md');
    await session.saveNamedLayout('Yazma');
    final saved = await session.loadNamedLayouts();
    expect(saved.containsKey('Yazma'), isTrue);
    await session.deleteNamedLayout('Yazma');
    expect((await session.loadNamedLayouts()).containsKey('Yazma'), isFalse);
    await session.flush();
  });
}
