import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/app.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/core/workspace_layout.dart' show SplitAxis;
import 'package:graphink/core/workspace_v2.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/theme/app_theme.dart';
import 'package:graphink/theme/app_tokens.dart';
import 'package:graphink/theme/graphink_palette.dart';
import 'package:graphink/theme/graphink_theme_extension.dart';
import 'package:graphink/ui/file_explorer.dart';
import 'package:graphink/ui/note_drawer.dart';
import 'package:graphink/vault/vault_preferences.dart';

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  tearDown(() {
    AppTokens.setPalette(GraphinkPalette.neomodernDark);
  });

  group('GraphinkThemeExtension', () {
    test('attached to AppTheme.fromPalette and interpolates smoothly', () {
      final darkTheme = AppTheme.fromPalette(GraphinkPalette.neomodernDark);
      final lightTheme = AppTheme.fromPalette(GraphinkPalette.paperLight);
      final darkExt = darkTheme.extension<GraphinkThemeExtension>();
      final lightExt = lightTheme.extension<GraphinkThemeExtension>();
      expect(darkExt, isNotNull);
      expect(lightExt, isNotNull);
      expect(darkExt!.palette.id, GraphinkPalette.neomodernDark.id);

      final mid = darkExt.lerp(lightExt, 0.5);
      expect(mid.palette.canvas, isNot(equals(darkExt.palette.canvas)));
      expect(mid.palette.canvas, isNot(equals(lightExt!.palette.canvas)));
    });
  });

  group('WorkspaceV2State.splitPaneWithTab', () {
    test('splits same pane when it has multiple tabs', () {
      final state = WorkspaceV2State.initial(includeGraph: true);
      final pane = state.activeLeaf;
      final noteTab = state.openNote('notes/alpha.md');
      expect(pane.tabs.length, 2);

      state.splitPaneByMovingTab(
        pane.id,
        noteTab.id,
        pane.id,
        SplitAxis.horizontal,
      );
      expect(state.leaves.length, 2);
      expect(state.activeLeaf.activeTab?.notePath, 'notes/alpha.md');
    });

    test('no-ops when dragging the only tab of a pane onto itself', () {
      final state = WorkspaceV2State.initial(includeGraph: true);
      final pane = state.activeLeaf;
      state.splitPaneByMovingTab(
        pane.id,
        pane.tabs.first.id,
        pane.id,
        SplitAxis.vertical,
      );
      expect(state.leaves.length, 1);
    });
  });

  group('Obsidian FileExplorer & Heading Folding', () {
    testWidgets('nested folders render once without duplication', (
      tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('graphink_tree_');
      addTearDown(() => dir.deleteSync(recursive: true));
      Directory('${dir.path}/Hukuk/Borclar').createSync(recursive: true);
      File('${dir.path}/RootNote.md').writeAsStringSync('# Root\n\nBody\n');
      File('${dir.path}/Hukuk/Anayasa.md')
          .writeAsStringSync('# Anayasa\n\n## Bolum 1\nGizli metin\n\n## Bolum 2\nDiger\n');
      File('${dir.path}/Hukuk/Borclar/Sozlesme.md')
          .writeAsStringSync('# Sozlesme\n\nMetin\n');

      final prefs = VaultPreferences(
        fileOverride: File('${dir.path}/.prefs.json'),
      );
      final controller = WorkspaceController(preferences: prefs);
      await tester.runAsync(() => controller.openVaultDirectory(dir.path));
      controller.setSidebarOpen(true);

      tester.view.physicalSize = const Size(1280, 820);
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

      final explorer = find.byType(FileExplorerSidebar);
      expect(explorer, findsOneWidget);
      // Folders start collapsed by default; nested "Borclar" is hidden until expanded.
      expect(
        find.descendant(of: explorer, matching: find.text('Borclar')),
        findsNothing,
      );
      await tester.tap(
        find.descendant(of: explorer, matching: find.text('Hukuk')),
      );
      await tester.pumpAndSettle();
      // Nested folder "Borclar" must appear exactly once, not duplicated at root.
      expect(
        find.descendant(of: explorer, matching: find.text('Borclar')),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(of: explorer, matching: find.text('Borclar')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: explorer, matching: find.text('Sozlesme')),
        findsOneWidget,
      );

      // Open Anayasa and test heading folding in reading view.
      await tester.tap(
        find.descendant(of: explorer, matching: find.text('Anayasa')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NoteDrawer), findsOneWidget);
      expect(controller.isEditing, isTrue);
      controller.setEditing(false);
      await tester.pumpAndSettle();
      expect(find.textContaining('Gizli metin'), findsOneWidget);

      // Tap heading "Bolum 1" to fold its content while keeping "Bolum 2".
      await tester.tap(find.text('Bolum 1'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Gizli metin'), findsNothing);
      expect(find.text('Bolum 2'), findsOneWidget);

      // Tap again to unfold.
      await tester.tap(find.text('Bolum 1'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Gizli metin'), findsOneWidget);
    });
  });
}
