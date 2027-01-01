import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/mobile_markdown_gamepad.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/ui/workspace/note_properties.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:livemd_flutter/livemd_flutter.dart';
import 'package:path/path.dart' as p;

Future<WorkspaceController> _pumpPhoneVault(
  WidgetTester tester, {
  required Map<String, String> files,
}) async {
  final dir = Directory.systemTemp.createTempSync('locus_mobile_ui_');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  for (final entry in files.entries) {
    final file = File(p.join(dir.path, entry.key));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(entry.value);
  }
  final controller = WorkspaceController(
    preferences: VaultPreferences(
      fileOverride: File(p.join(dir.path, '.prefs.json')),
    ),
  );
  addTearDown(controller.dispose);
  await tester.runAsync(() => controller.openVaultDirectory(dir.path));
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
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

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  testWidgets('phone reading uses Obsidian chrome and avoids duplicate titles', (
    tester,
  ) async {
    final controller = await _pumpPhoneVault(
      tester,
      files: {
        '40 Archive/Thinking.md':
            '---\ntags: [gemini]\n---\n# Thinking Clearly\n\nBody paragraph.\n',
      },
    );
    await tester.runAsync(() async {
      await controller.openNoteByPath(
        '40 Archive/Thinking.md',
        openDrawer: true,
      );
      controller.setEditing(false);
    });
    await tester.pumpAndSettle();

    expect(find.byType(NoteDrawer), findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-header-left')), findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-header-more')), findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-header-right')), findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-header-breadcrumb')), findsNothing);
    // Body H1 is the title; the external title block is suppressed.
    expect(find.byKey(const ValueKey('note-reader-title')), findsNothing);
    expect(
      find.descendant(
        of: find.byType(NoteDrawer),
        matching: find.text('Thinking Clearly'),
      ),
      findsOneWidget,
    );
    // Properties card and tag strip are hidden on phones.
    expect(find.byType(NotePropertiesPanel), findsNothing);
    expect(find.text('#gemini'), findsNothing);
    // Obsidian floating pill + FAB instead of a full-width bottom bar.
    expect(find.byKey(const ValueKey('mobile-tabs-pill')), findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-new-note-fab')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('mobile_editor_toolbar')),
      findsNothing,
    );
  });

  testWidgets('phone note without body H1 shows the inline title once', (
    tester,
  ) async {
    final controller = await _pumpPhoneVault(
      tester,
      files: {
        'Note.md':
            'Ders: Anayasa Hukuku\n\n> [!warning] Exam traps\n> Baraj %7.\n',
      },
    );
    await tester.runAsync(() async {
      await controller.openNoteByPath('Note.md', openDrawer: true);
      controller.setEditing(false);
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('note-reader-title')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(NoteDrawer),
        matching: find.text('Note'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('phone edit mode uses floating formatting pill and more menu toggles', (
    tester,
  ) async {
    final controller = await _pumpPhoneVault(
      tester,
      files: {'Note.md': '# Note Title\n\nEditable body.\n'},
    );
    await tester.runAsync(() async {
      await controller.openNoteByPath('Note.md', openDrawer: true);
      controller.setEditing(true);
    });
    await tester.pumpAndSettle();
    expect(find.byType(LiveMarkdownEditor), findsOneWidget);
    expect(find.byType(MobileMarkdownGamepad), findsOneWidget);
    expect(
      find.byKey(const ValueKey('mobile-editor-toolbar-pill')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('mobile-editor-toolbar-dismiss')),
      findsOneWidget,
    );
    // Floating reading actions disappear while editing.
    expect(find.byKey(const ValueKey('mobile-new-note-fab')), findsNothing);
    expect(find.byKey(const ValueKey('mobile-tabs-pill')), findsNothing);
    // External editor title overlay is suppressed when the body has an H1.
    expect(find.byKey(const ValueKey('note-editor-title')), findsNothing);

    // Switch to reading from the overflow menu.
    await tester.tap(find.byKey(const ValueKey('mobile-header-more')));
    await tester.pumpAndSettle();
    expect(find.text('Reading'), findsOneWidget);
    await tester.tap(find.text('Reading'));
    await tester.pumpAndSettle();
    expect(controller.isEditing, isFalse);
    expect(find.byKey(const ValueKey('mobile-new-note-fab')), findsOneWidget);

    // And back to editing from the same menu.
    await tester.tap(find.byKey(const ValueKey('mobile-header-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(controller.isEditing, isTrue);
  });
}
