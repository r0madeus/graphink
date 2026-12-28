import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/app.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/theme/app_tokens.dart';
import 'package:graphink/theme/graphink_palette.dart';
import 'package:graphink/ui/file_explorer.dart';
import 'package:graphink/ui/graph_canvas.dart';
import 'package:graphink/ui/mobile_tab_switcher.dart';
import 'package:graphink/ui/note_drawer.dart';
import 'package:graphink/vault/vault_preferences.dart';

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  tearDown(() {
    AppTokens.setPalette(GraphinkPalette.neomodernDark);
  });

  testWidgets(
    'dense folder with 1000 notes uses lazy ListView.builder and opens smoothly on phone',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('graphink_dense_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dense = Directory('${dir.path}/Dense')..createSync(recursive: true);
      for (var i = 0; i < 1000; i++) {
        File('${dense.path}/Note_${i.toString().padLeft(4, '0')}.md')
            .writeAsStringSync('# Note $i\n\nBody $i\n');
      }

      final prefs = VaultPreferences(
        fileOverride: File('${dir.path}/.prefs.json'),
      );
      final controller = WorkspaceController(preferences: prefs);
      await tester.runAsync(() => controller.openVaultDirectory(dir.path));

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        GraphinkApp(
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
        GraphinkApp(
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
        GraphinkApp(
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
