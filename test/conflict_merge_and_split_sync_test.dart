import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/bridge/generated/api/vault_api.dart' as rust;
import 'package:locus/core/locus_core.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/note_conflict_dialog.dart';

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('Rust 3-way merge (vaultMergeThreeWay)', () {
    test('auto-merges non-overlapping edits cleanly', () {
      const base = '# Anayasa\n\nMadde 1.\n\nMadde 2.\n';
      const local = '# Anayasa (Güncel)\n\nMadde 1.\n\nMadde 2.\n';
      const external = '# Anayasa\n\nMadde 1.\n\nMadde 2 (Harici).\n';

      final result = rust.vaultMergeThreeWay(
        base: base,
        local: local,
        external_: external,
      );
      expect(result.hasConflicts, isFalse);
      expect(result.conflictCount, 0);
      expect(
        result.merged,
        '# Anayasa (Güncel)\n\nMadde 1.\n\nMadde 2 (Harici).\n',
      );
    });

    test('isolates overlapping edits with standard conflict markers', () {
      const base = 'Satır 1\nSatır 2\nSatır 3\n';
      const local = 'Satır 1\nYerel sürüm\nSatır 3\n';
      const external = 'Satır 1\nDiskteki sürüm\nSatır 3\n';

      final result = rust.vaultMergeThreeWay(
        base: base,
        local: local,
        external_: external,
      );
      expect(result.hasConflicts, isTrue);
      expect(result.conflictCount, 1);
      expect(result.merged, contains('<<<<<<< Local'));
      expect(result.merged, contains('Yerel sürüm'));
      expect(result.merged, contains('======='));
      expect(result.merged, contains('Diskteki sürüm'));
      expect(result.merged, contains('>>>>>>> External'));
      expect(
        result.hunks.any((h) => h.kind == rust.MergeHunkKind.conflict),
        isTrue,
      );
    });
  });

  group('NoteConflictDialog', () {
    testWidgets('shows auto-merge CTA when edits do not overlap', (
      tester,
    ) async {
      NoteConflictResolution? resolution;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  resolution = await NoteConflictDialog.show(
                    context,
                    noteTitle: 'Demo',
                    baseContent: 'A\nB\nC\n',
                    localContent: 'A1\nB\nC\n',
                    externalContent: 'A\nB\nC2\n',
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Auto-merge'), findsOneWidget);
      await tester.tap(find.text('Auto-merge'));
      await tester.pumpAndSettle();

      expect(resolution?.choice, NoteConflictChoice.autoMerge);
      expect(resolution?.mergedContent, 'A1\nB\nC2\n');
    });

    testWidgets('shows conflict count and diff when edits overlap', (
      tester,
    ) async {
      NoteConflictResolution? resolution;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('tr'),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  resolution = await NoteConflictDialog.show(
                    context,
                    noteTitle: 'Hukuk Notu',
                    baseContent: 'Satır 1\nSatır 2\n',
                    localContent: 'Satır 1\nBenim\n',
                    externalContent: 'Satır 1\nDisk\n',
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('1 çakışan bölüm bulundu.'), findsOneWidget);
      expect(find.text('İşaretçilerle birleştir'), findsOneWidget);
      await tester.tap(find.text('Benim sürümümü koru'));
      await tester.pumpAndSettle();

      expect(resolution?.choice, NoteConflictChoice.keepLocal);
    });
  });

  group('WorkspaceController Split View live sync', () {
    test('publishes live draft and linked scroll fraction selectively', () {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      var draftEvents = 0;
      controller.liveNoteDraftListenable.addListener(() => draftEvents++);
      controller.publishLiveNoteDraft('n1', 'Notes/A.md', '# Live');
      expect(draftEvents, 1);
      expect(controller.liveNoteDraftListenable.value?.rawContent, '# Live');

      // Duplicate payload is ignored.
      controller.publishLiveNoteDraft('n1', 'Notes/A.md', '# Live');
      expect(draftEvents, 1);

      controller.clearLiveNoteDraft('n1');
      expect(controller.liveNoteDraftListenable.value, isNull);

      expect(controller.splitScrollSyncEnabled, isTrue);
      controller.publishSplitScrollFraction('Notes/A.md', 0.42);
      expect(
        controller.splitScrollPositionListenable.value?.fraction,
        closeTo(0.42, 0.001),
      );

      controller.toggleSplitScrollSync();
      expect(controller.splitScrollSyncEnabled, isFalse);
      controller.publishSplitScrollFraction('Notes/A.md', 0.90);
      // Ignored while scroll sync is disabled.
      expect(
        controller.splitScrollPositionListenable.value?.fraction,
        closeTo(0.42, 0.001),
      );
    });
  });
}
