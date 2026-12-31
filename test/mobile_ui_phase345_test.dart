import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/note_preview.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/mobile_tab_switcher.dart';
import 'package:locus/ui/workspace_shell.dart';
import 'package:locus/ui/settings_screen.dart';
import 'package:locus/state/workspace_session.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/ui/workspace/workspace_sidebars.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('notePreviewText', () {
    test('strips markdown, wikilinks, images and raw file paths', () {
      const source = '''
---
title: Oyun Tasarımı
tags: [gemini]
---
# Başlık

> **Kaynak:** 'ham/kerterizname.md' ve RECTIFY_IMG_20261126_015804.jpg

- Madde **bir** ve [[Not|Etiket]] ve ![resim](attachments/a.png)
- `kod` ve ~~silinen~~ ve ==vurgu==
''';
      final preview = notePreviewText(source, maxLength: 200);
      expect(preview, isNot(contains('---')));
      expect(preview, isNot(contains('**')));
      expect(preview, isNot(contains('[[')));
      expect(preview, isNot(contains('![')));
      expect(preview, isNot(contains('```')));
      expect(preview, isNot(contains('title:')));
      expect(preview, contains('Kaynak:'));
      expect(preview, contains('Etiket'));
      expect(preview, contains('Madde bir'));
      expect(preview, contains('vurgu'));
    });

    test('truncates at a word boundary with an ellipsis', () {
      final preview = notePreviewText('kelime ' * 60, maxLength: 40);
      expect(preview.length, lessThanOrEqualTo(41));
      expect(preview.endsWith('…'), isTrue);
    });
  });

  testWidgets('tab switcher preview is clean and not duplicated', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('locus_mob_tabs_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final folder = Directory(p.join(dir.path, '30 Alanlar'))..createSync();
    Directory(p.join(dir.path, '.locus')).createSync();
    File(p.join(dir.path, '.locus', 'workspace.json')).writeAsStringSync(
      '{"version":2,"root":{"kind":"leaf","id":"pane_1","tabs":[{"id":"tab_note","kind":"note","notePath":"30 Alanlar/Oyun-Tasarimi.md"}],"activeTabId":"tab_note"},"activePaneId":"pane_1","leftSidebar":{"visible":false,"width":260.0,"section":"files"},"rightSidebar":{"visible":false,"width":280.0,"panel":"backlinks"},"ribbonVisible":true}',
    );
    File(p.join(folder.path, 'Oyun-Tasarimi.md')).writeAsStringSync(
      '''---
title: Oyun-Tasarimi
tags: [gemini]
---
Oyun Tasarımı > **Kaynak:** 'ham/kerterizname.md' ve RECTIFY_IMG_20261126_015804.jpg detayları.
''',
    );
    final prefs = VaultPreferences(
      fileOverride: File(p.join(dir.path, '.prefs.json')),
    );
    final controller = WorkspaceController(preferences: prefs);
    addTearDown(controller.dispose);
    await tester.runAsync(() async {
      await controller.openVaultDirectory(dir.path);
      await controller.openNoteByPath(
        '30 Alanlar/Oyun-Tasarimi.md',
        openDrawer: true,
      );
    });
    controller.setEditing(false);
    await tester.pumpWidget(
      LocusApp(
        controller: controller,
        locale: const Locale('en'),
        enableAmbientMotion: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tabs'));
    await tester.pumpAndSettle();
    final switcher = find.byType(MobileTabSwitcherScreen);
    expect(switcher, findsOneWidget);
    // Header shows the title once; the card body has a clean excerpt only.
    expect(
      find.descendant(of: switcher, matching: find.text('Oyun-Tasarimi')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: switcher, matching: find.textContaining('**')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: switcher,
        matching: find.textContaining('RECTIFY_IMG'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(of: switcher, matching: find.textContaining('ham/')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  test('mobile drawer width is full-screen on phones and capped on tablets', () {
    expect(mobileDrawerWidthFor(360), 360);
    expect(mobileDrawerWidthFor(412), 412);
    expect(mobileDrawerWidthFor(768), 360);
  });

  testWidgets('mobile left sidebar has a single vault row', (tester) async {
    final controller = WorkspaceController();
    addTearDown(controller.dispose);
    final session = WorkspaceSession();
    await session.load(rootPath: '', isSample: true);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 360,
            height: 800,
            child: Builder(
              builder: (context) => WorkspaceLeftSidebar(
                controller: controller,
                session: session,
                l10n: AppLocalizations.of(context)!,
                onOpenVault: () {},
                showMobileNavigation: true,
                onOpenView: (_) {},
                onOpenOverlay: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(WorkspaceLeftSidebar),
        matching: find.text('Locus'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone settings fill the screen and keep switches trailing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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
    final overlay = find.byType(SettingsOverlay);
    expect(overlay, findsOneWidget);
    final size = tester.getSize(overlay);
    expect(size.height, greaterThan(700));
    expect(size.width, greaterThan(320));
    final firstSwitch = find.byType(Switch).first;
    expect(tester.getCenter(firstSwitch).dx, greaterThan(260));
    // Disabled navigation arrows are hidden on the main phone chrome.
    controller.closeOverlay();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Back'), findsNothing);
    expect(find.byTooltip('Forward'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
