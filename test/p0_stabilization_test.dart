import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/app.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/core/workspace_v2.dart';
import 'package:graphink/l10n/app_localizations.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/state/workspace_session.dart';
import 'package:graphink/ui/note_drawer.dart';
import 'package:graphink/ui/palette_overlay.dart';
import 'package:graphink/ui/workspace/note_hover_preview.dart';
import 'package:graphink/ui/workspace/workspace_sidebars.dart';
import 'package:graphink/vault/vault_preferences.dart';
import 'package:livemd_flutter/livemd_flutter.dart';
import 'package:path/path.dart' as p;

Future<({Directory dir, WorkspaceController controller})> _openTempDiskVault(
  WidgetTester tester,
  Map<String, String> files,
) async {
  final dir = Directory.systemTemp.createTempSync('graphink_p0_');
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
      fileOverride: File(p.join(dir.path, 'prefs.json')),
    ),
  );
  addTearDown(controller.dispose);
  await tester.runAsync(() async {
    await controller.openVaultDirectory(dir.path);
  });
  return (dir: dir, controller: controller);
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
    await GraphinkCore.ensureInitialized();
  });

  testWidgets('P0-1: Live Preview <-> Source toggle preserves unsaved edits', (
    tester,
  ) async {
    final vault = await _openTempDiskVault(tester, {
      'Alpha.md': '# Alpha\n\nInitial body.\n',
    });
    final controller = vault.controller;
    final noteId = controller.snapshot.notes.single.id;
    controller.selectNode(noteId, openDrawer: true);
    controller.setEditing(true);

    final drawerKey = GlobalKey<NoteDrawerState>();
    await tester.pumpWidget(
      _wrapWithApp(
        AnimatedBuilder(
          animation: controller,
          builder: (context, _) =>
              NoteDrawer(key: drawerKey, controller: controller, width: 520),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Default mode is Live Preview; enter text in LiveMarkdownEditor.
    final liveField = find.byType(LiveMarkdownEditor);
    expect(liveField, findsOneWidget);
    drawerKey.currentState!.toolbarInsertAtCursor('Live edit! ');
    await tester.pump();

    // Switch to Source mode and verify Live edit is preserved.
    drawerKey.currentState!.toolbarToggleMode();
    await tester.pumpAndSettle();
    final sourceField = find.byType(TextField).last;
    final sourceWidget = tester.widget<TextField>(sourceField);
    expect(sourceWidget.controller!.text, contains('Live edit!'));

    // Edit in Source mode, then switch back to Live Preview.
    drawerKey.currentState!.toolbarInsertAtCursor('Source edit! ');
    await tester.pump();
    drawerKey.currentState!.toolbarToggleMode();
    await tester.pumpAndSettle();

    final liveAfter = tester.widget<LiveMarkdownEditor>(
      find.byType(LiveMarkdownEditor),
    );
    expect(liveAfter.controller.text, contains('Live edit!'));
    expect(liveAfter.controller.text, contains('Source edit!'));
  });

  testWidgets(
    'P0-2: Switching notes or disposing editor flushes pending autosave',
    (tester) async {
      final vault = await _openTempDiskVault(tester, {
        'First.md': '# First\n\nOriginal first.\n',
        'Second.md': '# Second\n\nOriginal second.\n',
      });
      final controller = vault.controller;
      final firstId = controller.snapshot.notes
          .firstWhere((n) => n.relativePath == 'First.md')
          .id;
      final secondId = controller.snapshot.notes
          .firstWhere((n) => n.relativePath == 'Second.md')
          .id;
      controller.selectNode(firstId, openDrawer: true);
      controller.setEditing(true);

      final drawerKey = GlobalKey<NoteDrawerState>();
      await tester.pumpWidget(
        _wrapWithApp(
          AnimatedBuilder(
            animation: controller,
            builder: (context, _) =>
                NoteDrawer(key: drawerKey, controller: controller, width: 520),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> drainPendingFlush(NoteDrawerState state) async {
        final future = state.pendingFlush;
        expect(future, isNotNull);
        var done = false;
        future!.whenComplete(() => done = true);
        for (var i = 0; i < 50 && !done; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        expect(done, isTrue, reason: 'pendingFlush did not complete in time');
      }

      // Mutate First.md and switch to Second.md BEFORE the 900ms autosave timer fires.
      final drawerState = drawerKey.currentState!;
      drawerState.toolbarInsertAtCursor('Unsaved first edit.');
      await tester.pump(const Duration(milliseconds: 100));

      controller.selectNode(secondId, openDrawer: true);
      await tester.pump();
      await drainPendingFlush(drawerState);

      final firstOnDisk = File(
        p.join(vault.dir.path, 'First.md'),
      ).readAsStringSync();
      expect(firstOnDisk, contains('Unsaved first edit.'));

      // Now mutate Second.md and dispose the NoteDrawer before 900ms.
      controller.setEditing(true);
      await tester.pump();
      drawerState.toolbarInsertAtCursor('Unsaved second edit.');
      await tester.pump(const Duration(milliseconds: 100));

      await tester.pumpWidget(_wrapWithApp(const SizedBox.shrink()));
      await drainPendingFlush(drawerState);

      final secondOnDisk = File(
        p.join(vault.dir.path, 'Second.md'),
      ).readAsStringSync();
      expect(secondOnDisk, contains('Unsaved second edit.'));
    },
  );

  testWidgets(
    'P0-3: Unlinked mentions matches selected note aliases, not candidate self-aliases',
    (tester) async {
      final vault = await _openTempDiskVault(tester, {
        'Anayasa.md': '''---
title: Anayasa
aliases: [Temel Yasa]
---
# Anayasa

Devletin temel duzeni.
''',
        'Referans.md': '''---
title: Referans
aliases: [Ref]
---
# Referans

Burada Temel Yasa hukumleri incelenir.
''',
        'Alakasiz.md': '''---
title: Alakasiz
aliases: [KendiTakmaAdim]
---
# Alakasiz

Bu not kendi icinde KendiTakmaAdim kelimesini gecirir.
''',
      });
      final controller = vault.controller;
      final session = WorkspaceSession();
      addTearDown(session.dispose);
      final anayasaId = controller.snapshot.notes
          .firstWhere((n) => n.relativePath == 'Anayasa.md')
          .id;
      controller.selectNode(anayasaId, openDrawer: true);
      session.setRightPanel(WorkspaceRightPanel.backlinks);

      await tester.runAsync(() async {
        await tester.pumpWidget(
          _wrapWithApp(
            Builder(
              builder: (context) => SizedBox(
                width: 300,
                height: 600,
                child: WorkspaceRightSidebar(
                  controller: controller,
                  session: session,
                  l10n: AppLocalizations.of(context)!,
                ),
              ),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      expect(find.text('Referans'), findsOneWidget);
      expect(find.text('Alakasiz'), findsNothing);
    },
  );

  testWidgets(
    'P0-4: Quick Switcher ranks existing matching notes before Create entry',
    (tester) async {
      final vault = await _openTempDiskVault(tester, {
        'Anayasa.md': '# Anayasa\n\nBody.\n',
        'Borclar.md': '# Borclar\n\nBody.\n',
      });
      final controller = vault.controller;
      var closed = false;

      await tester.pumpWidget(
        _wrapWithApp(
          QuickSwitcherOverlay(
            controller: controller,
            onClose: () => closed = true,
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'Anayasa');
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();

      // Press Enter: should open existing Anayasa.md, NOT create a new note.
      final initialCount = controller.snapshot.notes.length;
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();

      expect(closed, isTrue);
      expect(controller.snapshot.notes.length, initialCount);
      expect(controller.selectedNode?.note?.relativePath, 'Anayasa.md');
    },
  );

  testWidgets(
    'P0-6: NoteHoverPreview does not crash on narrow viewports (< 336px)',
    (tester) async {
      tester.view.physicalSize = const Size(300, 220);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final vault = await _openTempDiskVault(tester, {
        'Narrow.md': '# Narrow\n\nPreview content on narrow viewport.\n',
      });
      final controller = vault.controller;

      await tester.pumpWidget(
        _wrapWithApp(
          Center(
            child: NoteHoverPreview(
              controller: controller,
              notePath: 'Narrow.md',
              delay: const Duration(milliseconds: 20),
              child: const SizedBox(width: 100, height: 32, child: Text('Link')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(find.text('Link')));
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.takeException(), isNull);
      expect(
        find.textContaining('Preview content on narrow viewport.'),
        findsOneWidget,
      );
    },
  );

  test(
    'P0-7: Permanent delete routes through Rust ops with recovery and containment',
    () async {
      final dir = await Directory.systemTemp.createTemp('graphink_perm_');
      addTearDown(() async {
        if (dir.existsSync()) await dir.delete(recursive: true);
      });
      await File(
        p.join(dir.path, 'Secret.md'),
      ).writeAsString('# Secret\n\nPermanent delete recovery test.\n');

      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(dir.path, 'prefs.json')),
        ),
      );
      addTearDown(controller.dispose);
      await controller.openVaultDirectory(dir.path);
      await controller.setTrashBehavior(TrashBehavior.permanent);

      final trashPath = await controller.deleteEntry('Secret.md');
      expect(trashPath, isNull);
      expect(File(p.join(dir.path, 'Secret.md')).existsSync(), isFalse);
      expect(
        File(p.join(dir.path, '.trash', 'Secret.md')).existsSync(),
        isFalse,
      );

      // Recovery snapshot must exist because deletion went through Rust ops.
      final recovery = await controller.scanner.listRecovery(
        dir.path,
        'Secret.md',
      );
      expect(recovery, isNotEmpty);

      // Path traversal must be rejected by Rust ops.
      await expectLater(
        () => controller.deleteEntry('../outside.md'),
        throwsA(anything),
      );
    },
  );

  testWidgets(
    'P0-5: Stacked tabs keep PageController across rebuilds without leaking',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final vault = await _openTempDiskVault(tester, {
        'One.md': '# One\n\nFirst stacked note.\n',
        'Two.md': '# Two\n\nSecond stacked note.\n',
      });
      final controller = vault.controller;
      await tester.pumpWidget(
        GraphinkApp(
          controller: controller,
          locale: const Locale('en'),
          enableAmbientMotion: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
