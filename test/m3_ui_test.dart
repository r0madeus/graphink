import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/context_panel.dart';
import 'package:locus/ui/file_explorer.dart';
import 'package:locus/ui/palette_overlay.dart';
import 'package:locus/ui/search_overlay.dart';
import 'package:locus/ui/settings_screen.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

Future<WorkspaceController> _pumpSample(WidgetTester tester) async {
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
  return controller;
}

Future<WorkspaceController> _pumpDiskVault(WidgetTester tester) async {
  final tempDir = Directory.systemTemp.createTempSync('locus_ui_');
  addTearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });
  Directory(p.join(tempDir.path, 'Hukuk')).createSync(recursive: true);
  File(p.join(tempDir.path, 'Hukuk', 'Anayasa.md')).writeAsStringSync('''---
title: Anayasa
tags: [hukuk/anayasa]
status: taslak
---
# Anayasa

İstisna hâli ve kuvvetler ayrılığı ilkesi.

Dayanak: [[Kanun]].
''');
  File(p.join(tempDir.path, 'Hukuk', 'Kanun.md')).writeAsStringSync('''---
title: Kanun
tags: [hukuk]
---
# Kanun

[[Anayasa]] ve yargı düzeni.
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
  await tester.pumpWidget(
    LocusApp(
      controller: controller,
      locale: const Locale('en'),
      enableAmbientMotion: false,
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _invokePaletteCommand(WidgetTester tester, String query) async {
  await tester.tap(find.byTooltip('Command palette'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).last, query);
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
  await tester.tap(find.text(query).last);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

Future<void> _openMenuItem(WidgetTester tester, String label) async {
  switch (label) {
    case 'Files':
      if (find.byType(FileExplorerSidebar).evaluate().isEmpty) {
        await tester.tap(find.byTooltip('Toggle left sidebar'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('Files'));
      await tester.pumpAndSettle();
    case 'Quick switcher':
      await tester.tap(find.byTooltip('Quick switcher'));
      await tester.pumpAndSettle();
    case 'Command palette':
      await tester.tap(find.byTooltip('Command palette'));
      await tester.pumpAndSettle();
    case 'Settings':
      await tester.tap(find.byTooltip('Settings').first);
      await tester.pumpAndSettle();
    case 'Note panels':
      await _invokePaletteCommand(tester, 'Toggle note panels');
    case 'Search in vault':
      await _invokePaletteCommand(tester, 'Search in vault');
    default:
      throw ArgumentError('Unknown menu item: $label');
  }
}

void _setDesktopSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 820);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  testWidgets('file explorer browses a disk vault and opens notes', (
    tester,
  ) async {
    _setDesktopSize(tester);
    final controller = await _pumpDiskVault(tester);
    await _openMenuItem(tester, 'Files');
    expect(find.byType(FileExplorerSidebar), findsOneWidget);
    expect(find.text('Anayasa'), findsWidgets);
    expect(find.text('Kanun'), findsWidgets);
    await tester.tap(find.text('Anayasa').last);
    await tester.pumpAndSettle();
    expect(controller.selectedNode?.note?.relativePath, 'Hukuk/Anayasa.md');
    expect(find.byTooltip('Edit'), findsOneWidget);
  });

  testWidgets(
    'note panels show properties, tags and local graph on sample vault',
    (tester) async {
      _setDesktopSize(tester);
      final controller = await _pumpSample(tester);
      controller.selectNode('constitution');
      await tester.pumpAndSettle();

      await _openMenuItem(tester, 'Note panels');
      expect(find.byType(ContextPanelOverlay), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.text('Backlinks'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(ContextPanelOverlay),
          matching: find.text('Properties'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('title'), findsWidgets);
      expect(find.text('Constitution'), findsWidgets);
      await tester.tap(find.text('title').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Anayasa');
      await tester.tap(find.text('Save').last);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(controller.selectedNode!.note!.title, 'Anayasa');

      await tester.tap(find.text('Add property').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('add-property-key')),
        'status',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('add-property-value')),
        'taslak',
      );
      await tester.tap(find.text('Save').last);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(controller.selectedNode!.note!.frontmatter['status'], 'taslak');

      await tester.tap(find.text('Tags'));
      await tester.pumpAndSettle();
      expect(find.text('#constitutional'), findsWidgets);
      await tester.tap(find.text('Local graph').last);
      await tester.pumpAndSettle();
      expect(find.text('Hierarchy of Norms'), findsWidgets);

      controller.closeOverlay();
      await tester.pumpAndSettle();
      await _openMenuItem(tester, 'Settings');
      expect(find.byType(SettingsOverlay), findsOneWidget);
      expect(find.text('Settings'), findsWidgets);
      controller.closeOverlay();
      await tester.pumpAndSettle();
    },
  );

  testWidgets('quick switcher, global search and command palette work', (
    tester,
  ) async {
    _setDesktopSize(tester);
    final controller = await _pumpSample(tester);

    await _openMenuItem(tester, 'Quick switcher');
    expect(find.byType(PaletteOverlay), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Constitution');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Constitution'), findsWidgets);
    await tester.tap(find.text('Constitution').last);
    await tester.pumpAndSettle();
    expect(controller.selectedNode?.note?.relativePath, 'Constitution.md');

    await _openMenuItem(tester, 'Search in vault');
    expect(find.byType(GlobalSearchOverlay), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Supreme');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.textContaining('Supreme'), findsWidgets);
    controller.closeOverlay();
    await tester.pumpAndSettle();

    await _openMenuItem(tester, 'Command palette');
    expect(find.byType(PaletteOverlay), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Open settings');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open settings').last);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsOverlay), findsOneWidget);
    controller.closeOverlay();
    await tester.pumpAndSettle();
  });

  testWidgets('editor find bar and version history dialog are available', (
    tester,
  ) async {
    _setDesktopSize(tester);
    final controller = await _pumpSample(tester);
    controller.selectNode('constitution');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options').last);
    await tester.pumpAndSettle();
    expect(find.text('Find in note'), findsOneWidget);
    await tester.tap(find.text('Find in note'));
    await tester.pumpAndSettle();
    expect(find.text('Replace'), findsOneWidget);
    expect(find.text('Replace all'), findsOneWidget);
    await tester.tap(find.byTooltip('More options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Version history').first);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('Version history'), findsOneWidget);
    expect(find.text('No saved versions yet'), findsOneWidget);
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();
  });

  testWidgets('phone layout renders overlays without overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = await _pumpSample(tester);
    controller.openOverlay(WorkspaceOverlay.quickSwitcher);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.byType(PaletteOverlay), findsOneWidget);
    expect(tester.takeException(), isNull);
    controller.openOverlay(WorkspaceOverlay.settings);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsOverlay), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('daily note and bookmark commands run from the palette', (
    tester,
  ) async {
    _setDesktopSize(tester);
    final controller = await _pumpSample(tester);

    await _openMenuItem(tester, 'Command palette');
    await tester.enterText(
      find.byType(TextField).last,
      "Open today's daily note",
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Open today's daily note").last);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    final todayTitle = controller.snapshot.notes
        .map((note) => note.title)
        .firstWhere((title) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(title));
    expect(todayTitle, isNotEmpty);
    expect(controller.selectedNode?.note?.folder, 'Günlük');

    await _openMenuItem(tester, 'Command palette');
    await tester.enterText(
      find.byType(TextField).last,
      'Bookmark / remove bookmark',
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bookmark / remove bookmark').last);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(controller.bookmarkPaths, isNotEmpty);
  });
}
