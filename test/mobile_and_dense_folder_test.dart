import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/theme/app_tokens.dart';
import 'package:locus/theme/locus_palette.dart';
import 'package:locus/ui/file_explorer.dart';
import 'package:locus/ui/graph_canvas.dart';
import 'package:locus/ui/mobile_tab_switcher.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/vault/vault_preferences.dart';

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  tearDown(() {
    AppTokens.setPalette(LocusPalette.neomodernDark);
  });

  testWidgets(
    'dense folder with 1000 notes uses lazy ListView.builder and opens smoothly on phone',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('locus_dense_');
      final dense = Directory('${dir.path}/Dense')..createSync(recursive: true);
      for (var i = 0; i < 1000; i++) {
        File('${dense.path}/Note_${i.toString().padLeft(4, '0')}.md')
            .writeAsStringSync('# Note $i\n\nBody $i\n');
      }

      final prefs = VaultPreferences(
        fileOverride: File('${dir.path}/.prefs.json'),
      );
      final controller = WorkspaceController(preferences: prefs);
      addTearDown(() async {
        controller.dispose();
        // Give the Rust watcher a moment to release its handle before deleting
        // the temp vault, and retry transient ENOTEMPTY races.
        for (var attempt = 0; attempt < 5 && dir.existsSync(); attempt++) {
          try {
            dir.deleteSync(recursive: true);
          } on FileSystemException {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        }
      });
      await tester.runAsync(() => controller.openVaultDirectory(dir.path));

      tester.view.physicalSize = const Size(390, 844);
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

      // Open note full-screen on phone: GraphCanvas must NOT be mounted behind it.
      await tester.runAsync(
        () => controller.openNoteByPath('Dense/Note_0000.md', openDrawer: true),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NoteDrawer), findsOneWidget);
      expect(find.byType(GraphCanvas), findsNothing);

      // Open left drawer with 1000-note folder: only visible rows are built
      // (lazy virtualization), NOT all 1000 rows!
      await tester.tap(find.byTooltip('Toggle left sidebar'));
      await tester.pumpAndSettle();
      expect(find.byType(FileExplorerSidebar), findsOneWidget);
      // Verify lazy virtualization: Note_0999 is far off-screen and NOT built.
      expect(find.text('Note_0999'), findsNothing);
      expect(find.text('Note_0000'), findsWidgets);
    },
  );

  testWidgets(
    'mobile tab button opens full-screen Chrome-style 2-column grid tab switcher',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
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

      // Open full-screen Chrome-style tab switcher from bottom nav bar.
      await tester.tap(find.byTooltip('Tabs'));
      await tester.pumpAndSettle();

      expect(find.byType(MobileTabSwitcherScreen), findsOneWidget);
      expect(find.byType(GridView), findsOneWidget);
      expect(find.text('Open tabs'), findsOneWidget);

      // Tapping "+" creates a new tab and closes the switcher.
      await tester.tap(find.byTooltip('New tab'));
      await tester.pumpAndSettle();
      expect(find.byType(MobileTabSwitcherScreen), findsNothing);
    },
  );

  testWidgets(
    'mobile Left Drawer holds module switcher & settings while note overflow menu stays note-scoped',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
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

      // Open a note and verify top-right overflow menu is scoped to note actions.
      controller.selectNode('constitution');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Version history'), findsOneWidget);
      expect(find.text('Bookmark / remove bookmark'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);
      expect(find.text('Plugins'), findsNothing);

      // Dismiss menu and open Left Drawer to verify module switcher + utility footer.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Toggle left sidebar'));
      await tester.pumpAndSettle();

      expect(find.text('Quick notes'), findsOneWidget);
      expect(find.text('RSS Reader'), findsOneWidget);
      expect(find.byTooltip('Plugins'), findsOneWidget);
      expect(find.byTooltip('Settings'), findsOneWidget);
    },
  );
}
