import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  testWidgets(
    'NoteDrawer flushes pending unsaved edits when app lifecycle pauses',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('locus_lifecycle_flush_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final noteFile = File(p.join(dir.path, 'Draft.md'));
      noteFile.writeAsStringSync('# Draft\n\nInitial text.\n');

      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(dir.path, 'prefs.json')),
        ),
      );
      addTearDown(controller.dispose);
      await tester.runAsync(() async {
        await controller.openVaultDirectory(dir.path);
      });
      final noteId = controller.snapshot.notes
          .firstWhere((n) => n.relativePath == 'Draft.md')
          .id;
      controller.selectNode(noteId, openDrawer: true);
      controller.setEditing(true);

      final drawerKey = GlobalKey<NoteDrawerState>();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: AnimatedBuilder(
              animation: controller,
              builder: (context, _) => NoteDrawer(
                key: drawerKey,
                controller: controller,
                width: 640,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Source mode and enter text without waiting for the 900 ms
      // autosave debounce timer.
      drawerKey.currentState!.toolbarToggleMode();
      await tester.pump();
      final sourceField = find.byWidgetPredicate(
        (widget) => widget is TextField && widget.expands,
      );
      expect(sourceField, findsOneWidget);
      await tester.enterText(sourceField, '# Draft\n\nSaved on pause.');
      await tester.pump();

      // Simulate OS backgrounding (Android/desktop lifecycle pause).
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await drawerKey.currentState?.pendingFlush;
      });
      await tester.pump();

      expect(noteFile.readAsStringSync(), contains('Saved on pause.'));
      expect(tester.takeException(), isNull);
    },
  );
}
