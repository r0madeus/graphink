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
}
