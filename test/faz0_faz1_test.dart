import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/file_viewer_registry.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/pdf_viewer_view.dart';
import 'package:locus/ui/quick_notes_board.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  setUp(() {
    registerBuiltInFileViewers();
  });

  test('FileViewerRegistry resolves extensions and strips #fragments', () {
    final reg = FileViewerRegistry();
    registerBuiltInFileViewers(reg);

    expect(reg.canOpen('Docs/Constitution.pdf'), isTrue);
    expect(reg.canOpen('Docs/Constitution.PDF#page=14'), isTrue);
    expect(reg.canOpen('Notes/Intro.md'), isFalse);
    expect(
      FileViewerRegistry.stripFragment('Docs/Constitution.pdf#page=14'),
      'Docs/Constitution.pdf',
    );
    expect(
      FileViewerRegistry.extractFragment('Docs/Constitution.pdf#page=14'),
      'page=14',
    );
    expect(PdfViewerView.parsePageFragment('page=14'), 14);
    expect(PdfViewerView.parsePageFragment('7'), 7);
    expect(PdfViewerView.parsePageFragment(null), 1);
  });

  testWidgets(
    'Faz 0: Settings Editor tab exposes Default view for notes toggle',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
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
      await tester.tap(find.text('Editor'));
      await tester.pumpAndSettle();

      expect(find.text('Default view for notes'), findsOneWidget);
      expect(controller.defaultEditMode, isTrue);

      await tester.tap(find.text('Reading view'));
      await tester.pumpAndSettle();
      expect(controller.defaultEditMode, isFalse);
    },
  );

  testWidgets(
    'Faz 1: QuickNotesBoardView creates Markdown cards and toggles inline checklists',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('locus_keep_');
      addTearDown(() => dir.deleteSync(recursive: true));
      Directory(p.join(dir.path, 'Inbox')).createSync(recursive: true);
      File(p.join(dir.path, 'Inbox', 'Errands.md')).writeAsStringSync(
        '---\npinned: true\ncolor: amber\n---\n- [ ] Buy coffee\n- [ ] Read chapter 3\n',
      );

      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(dir.path, '.prefs.json')),
        ),
      );
      addTearDown(controller.dispose);
      await tester.runAsync(() => controller.openVaultDirectory(dir.path));

      String? opened;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: QuickNotesBoardView(
              controller: controller,
              onOpenNote: (path) => opened = path,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pinned'), findsOneWidget);
      expect(find.text('Errands'), findsOneWidget);
      expect(find.text('Buy coffee'), findsOneWidget);

      // Toggle checklist item directly on the card.
      await tester.runAsync(() async {
        await tester.tap(find.text('Buy coffee'));
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pumpAndSettle();
      expect(
        File(p.join(dir.path, 'Inbox', 'Errands.md')).readAsStringSync(),
        contains('- [x] Buy coffee'),
      );

      // Expand Keep-style bottom composer and create a new plain .md card.
      await tester.tap(find.text('Take a note...'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(1), 'Lecture Idea');
      await tester.enterText(find.byType(TextField).at(2), 'Compare articles');
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();

      expect(find.text('Lecture Idea'), findsOneWidget);
      expect(
        File(p.join(dir.path, 'Inbox', 'Lecture Idea.md')).existsSync(),
        isTrue,
      );
      expect(opened, isNull);
    },
  );

  testWidgets(
    'Faz 1: PdfViewerView opens in-vault PDF with #page=N routing and page count',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('locus_pdf_');
      addTearDown(() => dir.deleteSync(recursive: true));
      // Minimal valid-structure 2-page PDF text fixture for cross-platform tests.
      File(p.join(dir.path, 'Manual.pdf')).writeAsStringSync(
        '%PDF-1.4\n'
        '1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n'
        '2 0 obj << /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >> endobj\n'
        '3 0 obj << /Type /Page /Parent 2 0 R >> endobj\n'
        '4 0 obj << /Type /Page /Parent 2 0 R >> endobj\n'
        '(Locus PDF Sample Text) Tj\n'
        '%%EOF\n',
      );

      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(dir.path, '.prefs.json')),
        ),
      );
      addTearDown(controller.dispose);
      await tester.runAsync(() => controller.openVaultDirectory(dir.path));

      // Verify openNoteByPath routes .pdf#page=2 to FileViewerRegistry.
      await tester.runAsync(
        () => controller.openNoteByPath('Manual.pdf#page=2'),
      );
      expect(controller.pendingFileOpenPath, 'Manual.pdf');
      expect(controller.pendingFileOpenFragment, 'page=2');

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: PdfViewerView(
                controller: controller,
                relativePath: 'Manual.pdf',
                initialPage: 2,
              ),
            ),
          ),
        );
        for (var attempt = 0; attempt < 40; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await tester.pump();
          if (find.textContaining('Locus PDF Sample Text').evaluate().isNotEmpty) {
            break;
          }
        }
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Manual.pdf'), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.textContaining('Locus PDF Sample Text'), findsOneWidget);
    },
  );
}
