import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/workspace_layout.dart' show SplitAxis;
import 'package:locus/core/workspace_v2.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/state/workspace_session.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/ui/workspace/workspace_components.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('WorkspaceV2State', () {
    test('opens notes, splits panes, moves tabs and serializes', () {
      final state = WorkspaceV2State.initial();
      expect(state.leaves.length, 1);
      expect(state.activeLeaf.activeTab?.kind, WorkspaceViewKind.graph);

      state.openView(WorkspaceViewKind.search);
      expect(state.activeLeaf.tabs.length, 2);
      final noteTab = state.openNote('Hukuk/Anayasa.md');
      expect(noteTab.kind, WorkspaceViewKind.note);
      expect(state.activeLeaf.tabs.length, 3);

      final firstPaneId = state.activeLeaf.id;
      final secondPaneId = state.splitPane(
        firstPaneId,
        SplitAxis.horizontal,
        notePath: 'Hukuk/Anayasa.md',
      );
      expect(state.leaves.length, 2);
      expect(state.activeLeaf.id, secondPaneId);
      expect(state.activeLeaf.tabs.single.notePath, 'Hukuk/Anayasa.md');

      final moved = state.leaves
          .firstWhere((leaf) => leaf.id == firstPaneId)
          .tabs
          .firstWhere((tab) => tab.kind == WorkspaceViewKind.search);
      state.moveTab(firstPaneId, moved.id, secondPaneId);
      expect(
        state.leaves
            .firstWhere((leaf) => leaf.id == secondPaneId)
            .tabs
            .any((tab) => tab.id == moved.id),
        isTrue,
      );

      final decoded = WorkspaceV2State.decode(state.encode());
      expect(decoded.leaves.length, 2);
      expect(decoded.root, isA<WorkspacePaneSplitV2>());
      expect(decoded.leaves.expand((leaf) => leaf.tabs).length, 4);
    });

    test('corrupt or legacy workspace data falls back to a fresh state', () {
      final broken = WorkspaceV2State.decode('{not json');
      expect(broken.leaves.length, 1);
      expect(broken.activeLeaf.activeTab?.kind, WorkspaceViewKind.graph);
      final legacy = WorkspaceV2State.decode(
        '{"version":1,"root":{"kind":"leaf"}}',
      );
      expect(legacy.leaves.length, 1);
    });

    test('closing the last tab of a split pane collapses it cleanly', () {
      final state = WorkspaceV2State.initial();
      final firstPaneId = state.activeLeaf.id;
      final secondPaneId = state.splitPane(
        firstPaneId,
        SplitAxis.vertical,
        notePath: 'A.md',
      );
      final secondLeaf = state.paneById(secondPaneId)!;
      state.closeTab(secondPaneId, secondLeaf.tabs.single.id);
      expect(state.leaves.length, 1);
      expect(state.activePaneId, firstPaneId);
    });
  });

  group('WorkspaceSession', () {
    test('persists layout in the vault sidecar and reloads it', () async {
      final dir = await Directory.systemTemp.createTemp('locus_ws2_');
      addTearDown(() => dir.delete(recursive: true));
      final session = WorkspaceSession();
      addTearDown(session.dispose);
      await session.load(rootPath: dir.path, isSample: false);
      expect(session.state.activeLeaf.activeTab?.kind, WorkspaceViewKind.graph);
      session.openView(WorkspaceViewKind.search);
      session.setLeftSection(WorkspaceLeftSection.search);
      session.toggleRightSidebar(visible: true);
      session.setRightPanel(WorkspaceRightPanel.outline);
      await session.flush();

      final file = File(p.join(dir.path, '.locus', 'workspace.json'));
      expect(file.existsSync(), isTrue);

      final restored = WorkspaceSession();
      addTearDown(restored.dispose);
      await restored.load(rootPath: dir.path, isSample: false);
      expect(restored.state.activeLeaf.tabs.length, 2);
      expect(
        restored.state.activeLeaf.tabs.any(
          (tab) => tab.kind == WorkspaceViewKind.search,
        ),
        isTrue,
      );
      expect(restored.state.leftSidebarVisible, isTrue);
      expect(restored.state.leftSidebarSection, WorkspaceLeftSection.search);
      expect(restored.state.rightSidebarVisible, isTrue);
      expect(restored.state.rightSidebarPanel, WorkspaceRightPanel.outline);
    });

    test(
      'corrupt persisted workspace falls back without losing notes',
      () async {
        final dir = await Directory.systemTemp.createTemp('locus_ws2_bad_');
        addTearDown(() => dir.delete(recursive: true));
        final locus = Directory(p.join(dir.path, '.locus'))
          ..createSync(recursive: true);
        File(p.join(locus.path, 'workspace-v2.json')).writeAsStringSync('{bad');
        final session = WorkspaceSession();
        addTearDown(session.dispose);
        await session.load(rootPath: dir.path, isSample: false);
        expect(session.state.leaves.length, 1);
      },
    );
  });

  testWidgets('desktop shell renders ribbon, tabs, sidebars and note tab', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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

    expect(find.byType(WorkspaceRibbon), findsOneWidget);
    expect(find.byType(WorkspaceTabStrip), findsOneWidget);
    // The floating status pill appears on note tabs (RSS unread is 0 here).
    expect(find.byType(WorkspaceStatusBar), findsNothing);
    expect(find.text('Graph view'), findsOneWidget);
    expect(find.byType(NoteDrawer), findsNothing);

    // Left sidebar tabs open the search section; the ribbon no longer
    // duplicates Files/Search/Bookmarks.
    expect(find.byTooltip('Files'), findsNothing);
    expect(find.byTooltip('Bookmarks'), findsNothing);
    await tester.tap(find.byTooltip('Toggle left sidebar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Search notes…'), findsOneWidget);

    // Selecting a note opens a note tab next to the graph tab.
    controller.selectNode('constitution');
    await tester.pumpAndSettle();
    expect(find.byType(NoteDrawer), findsOneWidget);
    expect(find.text('Constitution'), findsWidgets);
    expect(find.byType(WorkspaceStatusBar), findsOneWidget);

    // Switching back to graph hides the note view without closing the tab.
    await tester.tap(find.text('Graph view').first);
    await tester.pumpAndSettle();
    expect(find.byType(NoteDrawer), findsNothing);
    expect(find.text('Constitution'), findsWidgets);

    // Switching back to the note tab restores it.
    await tester.tap(find.text('Constitution').first);
    await tester.pumpAndSettle();
    expect(find.byType(NoteDrawer), findsOneWidget);
  });
}
