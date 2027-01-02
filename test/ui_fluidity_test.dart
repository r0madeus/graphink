import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livemd_flutter/livemd_flutter.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

Future<WorkspaceController> _openLongNoteVault(WidgetTester tester) async {
  final dir = Directory.systemTemp.createTempSync('locus_ui_fluidity_');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  final body = StringBuffer('# Long note\n\n');
  for (var i = 0; i < 40; i++) {
    body.writeln('## Section $i\n\nParagraph body for section $i.\n');
  }
  File(p.join(dir.path, 'Long.md')).writeAsStringSync(body.toString());
  final controller = WorkspaceController(
    preferences: VaultPreferences(
      fileOverride: File(p.join(dir.path, 'prefs.json')),
    ),
  );
  addTearDown(controller.dispose);
  await tester.runAsync(() async {
    await controller.openVaultDirectory(dir.path);
  });
  return controller;
}

Widget _wrapWithApp(Widget child) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  testWidgets('long note reader builds markdown sections lazily', (
    tester,
  ) async {
    final controller = await _openLongNoteVault(tester);
    final noteId = controller.snapshot.notes
        .firstWhere((note) => note.relativePath == 'Long.md')
        .id;
    controller.selectNode(noteId, openDrawer: true);
    controller.setEditing(false);
    await tester.pumpWidget(
      _wrapWithApp(
        AnimatedBuilder(
          animation: controller,
          builder: (context, _) =>
              NoteDrawer(controller: controller, width: 520),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final initialBodies = find.byType(MarkdownBody).evaluate().length;
    expect(initialBodies, greaterThan(0));
    expect(initialBodies, lessThan(20));
    expect(find.text('Section 39'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Section 39'),
      600,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 60,
    );
    await tester.pumpAndSettle();
    expect(find.text('Section 39'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'large note opens in Source mode automatically and allows Live Preview opt-in',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('locus_large_note_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final largeBody = StringBuffer('# Very Large Note\n\n');
      while (largeBody.length <
          NoteDrawerState.largeNoteLivePreviewThreshold + 2000) {
        largeBody.writeln(
          'Hukuk normları ve kavramsal bağlantılar üzerine uzun bir paragraf metni.',
        );
      }
      File(p.join(dir.path, 'Huge.md')).writeAsStringSync(largeBody.toString());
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
          .firstWhere((note) => note.relativePath == 'Huge.md')
          .id;
      controller.selectNode(noteId, openDrawer: true);
      controller.setEditing(true);

      await tester.pumpWidget(
        _wrapWithApp(
          AnimatedBuilder(
            animation: controller,
            builder: (context, _) =>
                NoteDrawer(controller: controller, width: 640),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('large-note-source-banner')),
        findsOneWidget,
      );
      expect(find.byType(LiveMarkdownEditor), findsNothing);
      expect(find.byType(TextField), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('large-note-enable-live')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('large-note-source-banner')),
        findsNothing,
      );
      expect(find.byType(LiveMarkdownEditor), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
