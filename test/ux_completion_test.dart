import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/app.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/core/workspace_layout.dart' show WorkspaceLayout;
import 'package:graphink/core/workspace_v2.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/state/workspace_session.dart';
import 'package:graphink/ui/file_explorer.dart';
import 'package:graphink/vault/vault_preferences.dart';
import 'package:livemd_flutter/livemd_flutter.dart';
import 'package:path/path.dart' as p;

Future<WorkspaceController> _pumpDiskVault(WidgetTester tester) async {
  final tempDir = Directory.systemTemp.createTempSync('graphink_ux_');
  addTearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });
  Directory(p.join(tempDir.path, 'Hukuk')).createSync(recursive: true);
  File(p.join(tempDir.path, 'Hukuk', 'Anayasa.md'))
      .writeAsStringSync('''# Anayasa

Callout testi.
''');
  File(p.join(tempDir.path, 'Hukuk', 'Kanun.md')).writeAsStringSync('''# Kanun

İkinci not.
''');
  File(p.join(tempDir.path, 'Test.md')).writeAsStringSync('''# Test

> [!tip] Tip title
> Callout body

- [ ] Task one

![[Embedded]]
''');
  File(p.join(tempDir.path, 'Embedded.md')).writeAsStringSync('''# Embedded

Embedded body.
''');
  final controller = WorkspaceController(
    preferences: VaultPreferences(
      fileOverride: File(p.join(tempDir.path, 'prefs.json')),
    ),
  );
  addTearDown(controller.dispose);
  await tester.runAsync(() async {
    await controller.openVaultDirectory(tempDir.path);
  });
  return controller;
}

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  test('legacy workspace v1 migrates to v2 workspace.json', () async {
    final dir = await Directory.systemTemp.createTemp('graphink_mig_');
    addTearDown(() => dir.delete(recursive: true));
    final graphink = Directory(p.join(dir.path, '.graphink'))
      ..createSync(recursive: true);
    final legacy = WorkspaceLayout.empty()
      ..openNote('Hukuk/Anayasa.md')
      ..openNote('Hukuk/Kanun.md');
    File(p.join(graphink.path, 'workspace.json'))
        .writeAsStringSync(legacy.encode());
    final session = WorkspaceSession();
    addTearDown(session.dispose);
    await session.load(rootPath: dir.path, isSample: false);
    expect(session.hadSavedState, isTrue);
    expect(
      session.state.leaves
          .expand((leaf) => leaf.tabs)
          .any(
            (tab) =>
                tab.kind == WorkspaceViewKind.note &&
                tab.notePath == 'Hukuk/Anayasa.md',
          ),
      isTrue,
    );
    await session.flush();
    final migrated = File(p.join(graphink.path, 'workspace.json'))
        .readAsStringSync();
    expect(migrated, contains('"version": 2'));
  });

  test(
    'session supports new tab, right split, stacked tabs and pinned note',
    () async {
      final dir = await Directory.systemTemp.createTemp('graphink_ws2_extra_');
      addTearDown(() => dir.delete(recursive: true));
      final session = WorkspaceSession();
      addTearDown(session.dispose);
      await session.load(rootPath: dir.path, isSample: false);
      session.openNoteInNewTab('A.md');
      session.openNoteInNewTab('B.md');
      expect(
        session.state.activeLeaf.tabs
            .where((tab) => tab.kind == WorkspaceViewKind.note)
            .length,
        2,
      );
      final newPane = session.openNoteToRight('C.md');
      expect(session.state.leaves.length, 2);
      expect(session.state.activePaneId, newPane);
      session.toggleStacked(session.state.activeLeaf.id);
      expect(session.state.activeLeaf.stacked, isTrue);
      session.setPinnedSidebarNote('A.md');
      expect(session.state.pinnedSidebarNotePath, 'A.md');
      expect(session.state.rightSidebarVisible, isTrue);
      await session.flush();
      final restored = WorkspaceSession();
      addTearDown(restored.dispose);
      await restored.load(rootPath: dir.path, isSample: false);
      expect(restored.state.leaves.any((leaf) => leaf.stacked), isTrue);
      expect(restored.state.pinnedSidebarNotePath, 'A.md');
    },
  );

  test('permanent delete behavior removes entries without trash', () async {
    final base = await Directory.systemTemp.createTemp('graphink_del_');
    addTearDown(() => base.delete(recursive: true));
    final prefs = VaultPreferences(
      fileOverride: File(p.join(base.path, 'prefs.json')),
    );
    final controller = WorkspaceController(preferences: prefs);
    addTearDown(controller.dispose);
    await controller.openVaultDirectory(base.path);
    await controller.createNote(
      title: 'Silinecek',
      folder: '',
      initialBody: '# Silinecek\n',
    );
    await controller.setTrashBehavior(TrashBehavior.permanent);
    await controller.setConfirmDelete(false);
    final notePath = controller.snapshot.notes.single.relativePath;
    await controller.deleteEntry(notePath);
    expect(controller.snapshot.notes, isEmpty);
    expect(File(p.join(base.path, notePath)).existsSync(), isFalse);
    expect(controller.trashBehavior, TrashBehavior.permanent);
    expect(controller.confirmDelete, isFalse);
  });

  testWidgets(
    'editor switches Live Preview / Source and provides slash commands',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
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
      controller.selectNode('constitution');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.byType(LiveMarkdownEditor), findsOneWidget);

      await tester.tap(find.byTooltip('More options').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Source').first);
      await tester.pumpAndSettle();
      expect(find.byType(LiveMarkdownEditor), findsNothing);
      final field = find.byType(TextField).last;
      await tester.enterText(field, '/');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.text('Heading 1'), findsOneWidget);
      await tester.tap(find.text('Heading 1'));
      await tester.pumpAndSettle();
      final widget = tester.widget<TextField>(field);
      expect(widget.controller!.text, startsWith('# '));

      await tester.tap(find.byTooltip('More options').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Live Preview').first);
      await tester.pumpAndSettle();
      expect(find.byType(LiveMarkdownEditor), findsOneWidget);
    },
  );

  testWidgets(
    'reading view renders callouts, embedded notes and toggles tasks',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = await _pumpDiskVault(tester);
      await tester.pumpWidget(
        GraphinkApp(
          controller: controller,
          locale: const Locale('en'),
          enableAmbientMotion: false,
        ),
      );
      await tester.pumpAndSettle();
      final testNote = controller.graph.nodes.values.firstWhere(
        (node) => node.note?.relativePath == 'Test.md',
      );
      await tester.runAsync(() async {
        await controller.openNoteByPath('Test.md', openDrawer: true);
        controller.setEditing(false);
      });
      await tester.pumpAndSettle();
      expect(testNote.note, isNotNull);
      expect(find.text('Callout body'), findsOneWidget);
      expect(find.text('Tip title'), findsOneWidget);
      expect(find.text('Embedded body.'), findsOneWidget);
      expect(find.text('Task one'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey<String>('reading-task-5')));
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pumpAndSettle();
      expect(
        controller.selectedNode!.note!.rawContent,
        contains('- [x] Task one'),
      );
    },
  );

  testWidgets('file explorer supports multi-select bulk bar', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = await _pumpDiskVault(tester);
    await tester.pumpWidget(
      GraphinkApp(
        controller: controller,
        locale: const Locale('en'),
        enableAmbientMotion: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FileExplorerSidebar), findsOneWidget);
    final explorer = find.byType(FileExplorerSidebar);
    await tester.tap(
      find.descendant(of: explorer, matching: find.byTooltip('Expand all')),
    );
    await tester.pumpAndSettle();
    final anayasa = find.descendant(
      of: explorer,
      matching: find.text('Anayasa'),
    );
    final kanun = find.descendant(of: explorer, matching: find.text('Kanun'));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.tap(anayasa.last);
    await tester.pump();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(kanun.last);
    await tester.pump();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.tap(find.byTooltip('Move selected to trash'));
    await tester.pumpAndSettle();
    expect(find.textContaining('silinsin mi'), findsNothing);
    expect(find.textContaining('Delete'), findsWidgets);
  });
}
