import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/app.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/ui/note_drawer.dart';

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  Future<void> pumpDesktopApp(
    WidgetTester tester, {
    WorkspaceController? controller,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      GraphinkApp(
        controller: controller,
        locale: locale,
        enableAmbientMotion: false,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openViewPopover(WidgetTester tester) async {
    await tester.tap(find.byTooltip('View & filters'));
    await tester.pumpAndSettle();
  }

  Future<void> openNotePanel(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Show note'));
    await tester.pumpAndSettle();
  }

  group('GraphinkApp widget tests', () {
    testWidgets('opens calm full-bleed canvas with floating pills, vault menu, and language switcher', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        GraphinkApp(controller: controller, enableAmbientMotion: false),
      );
      await tester.pumpAndSettle();

      expect(find.text('Graphink'), findsOneWidget);
      expect(find.byTooltip('New note (Ctrl+N)'), findsOneWidget);
      expect(find.byTooltip('View & filters'), findsOneWidget);
      expect(find.byTooltip('Show note'), findsOneWidget);
      expect(find.textContaining('notes ·'), findsOneWidget);

      // Drawer and View popover start closed so the graph fills the screen.
      expect(find.byType(NoteDrawer), findsNothing);
      expect(find.text('View & filters'), findsNothing);

      // Vault menu opens on tapping Graphink pill and switches live to Turkish.
      await tester.tap(find.text('Graphink'));
      await tester.pumpAndSettle();
      expect(find.text('Demo Vault · Constitutional Concepts'), findsOneWidget);
      expect(find.text('Open folder…'), findsOneWidget);
      expect(find.text('Türkçe'), findsOneWidget);

      await tester.tap(find.text('Türkçe'));
      await tester.pumpAndSettle();

      expect(controller.locale, const Locale('tr'));
      expect(find.byTooltip('Görünüm ve filtreler'), findsOneWidget);
      expect(find.textContaining('not ·'), findsOneWidget);
    });

    testWidgets('switches to Focus mode from View & filters popover', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      expect(controller.viewMode, GraphViewMode.network);

      await openViewPopover(tester);
      expect(find.text('View & filters'), findsOneWidget);

      await tester.tap(find.text('Focus'));
      await tester.pumpAndSettle();

      expect(controller.viewMode, GraphViewMode.lens);
      expect(find.textContaining('Focus ·'), findsOneWidget);
    });

    testWidgets('cycles Study mode and masks titles and links in drawer', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      await openNotePanel(tester);
      await openViewPopover(tester);
      expect(controller.occlusionMode, OcclusionMode.off);

      // Off -> Hide titles
      await tester.tap(find.text('Study mode: Off'));
      await tester.pumpAndSettle();

      expect(controller.occlusionMode, OcclusionMode.nodeLabels);
      expect(find.text('Study: Hide titles'), findsOneWidget);
      expect(find.text('••••••'), findsWidgets);

      // Hide titles -> Hide links
      await tester.tap(find.text('Study: Hide titles'));
      await tester.pumpAndSettle();

      expect(controller.occlusionMode, OcclusionMode.relationLabels);
      expect(find.text('Study: Hide links'), findsOneWidget);
      expect(find.text('[ ??? ]'), findsWidgets);

      // Hide links -> Hide all
      await tester.tap(find.text('Study: Hide links'));
      await tester.pumpAndSettle();

      expect(controller.occlusionMode, OcclusionMode.both);
      expect(find.text('Study: Hide all'), findsOneWidget);

      // Hide all -> Off
      await tester.tap(find.text('Study: Hide all'));
      await tester.pumpAndSettle();

      expect(controller.occlusionMode, OcclusionMode.off);
      expect(find.text('Study mode: Off'), findsOneWidget);
    });

    testWidgets('toggles relation filter chips inside View & filters popover', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      final totalEdges = controller.graph.edgeCount;
      expect(controller.visibleEdges.length, totalEdges);

      await openViewPopover(tester);

      final exceptionChip = find.text('Exception').first;
      await tester.tap(exceptionChip);
      await tester.pumpAndSettle();

      expect(controller.activeRelationTypes, {'exception'});
      expect(controller.visibleEdges.length, lessThan(totalEdges));
      expect(
        controller.visibleEdges.every((e) => e.rawType == 'exception'),
        isTrue,
      );

      await tester.tap(find.text('All').last);
      await tester.pumpAndSettle();

      expect(controller.activeRelationTypes, isEmpty);
      expect(controller.visibleEdges.length, totalEdges);
    });

    testWidgets('toggles note drawer and edit mode', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      expect(find.byType(NoteDrawer), findsNothing);
      expect(controller.isEditing, isFalse);

      // Open note drawer.
      await openNotePanel(tester);
      expect(controller.isDrawerOpen, isTrue);
      expect(find.byType(NoteDrawer), findsOneWidget);

      // Enter edit mode.
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      expect(controller.isEditing, isTrue);
      expect(find.text('Save'), findsOneWidget);

      // Exit edit mode.
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(controller.isEditing, isFalse);
      expect(find.text('Edit'), findsOneWidget);

      // Close note drawer via floating toggle.
      await tester.tap(find.byTooltip('Hide note'));
      await tester.pumpAndSettle();

      expect(controller.isDrawerOpen, isFalse);
      expect(find.byType(NoteDrawer), findsNothing);
    });

    testWidgets('creates a new note via New note dialog', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      final initialNodes = controller.graph.nodeCount;

      await tester.tap(find.byTooltip('New note (Ctrl+N)'));
      await tester.pumpAndSettle();

      expect(find.text('New note'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField).last,
        'Separation of Powers',
      );
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(controller.graph.nodeCount, initialNodes + 1);
      expect(controller.selectedNode?.label, 'Separation of Powers');
      expect(controller.isDrawerOpen, isTrue);
      expect(controller.isEditing, isTrue);
    });

    testWidgets('adds a typed link inline from NoteDrawer Connections section', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      await openNotePanel(tester);
      final initialEdges = controller.graph.edgeCount;

      await tester.scrollUntilVisible(
        find.text('Add link'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(NoteDrawer),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('Add link'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Note title'),
        'Natural Law',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(controller.graph.edgeCount, greaterThan(initialEdges));
      expect(controller.graph.findNodeByQuery('Natural Law'), isNotNull);
    });

    testWidgets('renders phone layout (360x740) with floating pills and bottom-sheet drawer without overflow', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        GraphinkApp(
          controller: controller,
          locale: const Locale('en'),
          enableAmbientMotion: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.isDrawerOpen, isFalse);
      expect(find.byType(NoteDrawer), findsNothing);
      expect(find.text('Graphink'), findsOneWidget);

      // Open View & filters popover on phone and switch to Focus.
      await openViewPopover(tester);
      await tester.tap(find.text('Focus'));
      await tester.pumpAndSettle();
      expect(controller.viewMode, GraphViewMode.lens);

      // Close popover and open Note bottom sheet.
      await tester.tap(find.byTooltip('View & filters'));
      await tester.pumpAndSettle();
      await openNotePanel(tester);
      expect(controller.isDrawerOpen, isTrue);
      expect(find.byType(NoteDrawer), findsOneWidget);

      // Close drawer, open global search overlay, and close it.
      controller.toggleDrawer();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search notes'));
      await tester.pumpAndSettle();
      expect(controller.overlay, WorkspaceOverlay.globalSearch);
      controller.closeOverlay();
      await tester.pumpAndSettle();
      expect(find.text('Graphink'), findsOneWidget);
    });

    testWidgets('renders tablet layout (768x1024) with floating pills and overlay drawer without overflow', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        GraphinkApp(
          controller: controller,
          locale: const Locale('en'),
          enableAmbientMotion: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Graphink'), findsOneWidget);
      expect(find.byType(NoteDrawer), findsNothing);

      await openNotePanel(tester);
      expect(find.byType(NoteDrawer), findsOneWidget);

      controller.toggleDrawer();
      await tester.pumpAndSettle();
      expect(find.byType(NoteDrawer), findsNothing);
    });

    testWidgets('hides YAML frontmatter in editor, triggers [[ autocomplete, and auto-saves', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      await openNotePanel(tester);

      // Expand panel width via header toggle.
      await tester.tap(find.byTooltip('Expand panel'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Restore panel size'), findsOneWidget);

      // Enter edit mode: YAML frontmatter should be hidden by default.
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      final editorField = find.byType(TextField).last;
      final initialText =
          tester.widget<TextField>(editorField).controller!.text;
      expect(initialText.startsWith('---'), isFalse);

      // Quick-insert `[[` via Insert sheet triggers live concept autocomplete strip.
      await tester.tap(find.byTooltip('More options').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Insert...'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('[[Link]]'));
      await tester.pumpAndSettle();
      expect(find.text('Link →'), findsOneWidget);

      // Auto-save fires after 900ms debounce while staying in edit mode and
      // preserving original YAML frontmatter.
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pumpAndSettle();

      expect(controller.isEditing, isTrue);
      expect(
        controller.selectedNode!.note!.rawContent.startsWith('---'),
        isTrue,
      );
      expect(
        controller.selectedNode!.note!.rawContent.contains('[['),
        isTrue,
      );
    });

    testWidgets('toggles Near/Wide in Focus mode, Connect mode, and removes/retypes relations', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      await openViewPopover(tester);

      // Switch to Focus mode and toggle Near -> Wide.
      await tester.tap(find.text('Focus'));
      await tester.pumpAndSettle();
      expect(find.text('Near'), findsOneWidget);

      await tester.tap(find.text('Near'));
      await tester.pumpAndSettle();
      expect(controller.lensDepth, 2);
      expect(find.text('Wide'), findsOneWidget);

      // Toggle Connect Mode via popover button.
      await tester.tap(find.text('Connect notes (L)'));
      await tester.pumpAndSettle();
      expect(controller.isLinkMode, isTrue);
      expect(
        find.text('Drag from one note to another to link'),
        findsOneWidget,
      );

      // Add, retype, and remove an outgoing relation cleanly.
      final sourceId = controller.selectedNodeId!;
      await controller.addTypedRelation(
        sourceId: sourceId,
        relationType: 'basis',
        targetTitle: 'Social Contract',
      );
      await tester.pumpAndSettle();

      final addedEdge = controller.graph.outgoing[sourceId]!.firstWhere(
        (e) =>
            controller.graph.nodes[e.targetId]?.label == 'Social Contract' &&
            e.rawType == 'basis',
      );

      await controller.retypeRelation(addedEdge, 'exception');
      await tester.pumpAndSettle();
      final retypedEdge = controller.graph.outgoing[sourceId]!.firstWhere(
        (e) =>
            controller.graph.nodes[e.targetId]?.label == 'Social Contract' &&
            e.rawType == 'exception',
      );
      expect(retypedEdge.rawType, 'exception');

      await controller.removeRelation(retypedEdge);
      await tester.pumpAndSettle();
      final stillPresent = controller.graph.outgoing[sourceId]!.any(
        (e) => controller.graph.nodes[e.targetId]?.label == 'Social Contract',
      );
      expect(stillPresent, isFalse);
    });

    testWidgets('supports edge qualification notes, inverse labels, and #tag context slicing', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);

      final constitutionEdge = controller.graph.edges.firstWhere(
        (e) => e.rawType == 'exception' && e.note != null,
      );
      expect(constitutionEdge.note, contains('core rights'));
      expect(constitutionEdge.inverseDisplayLabel, 'limits');

      await openViewPopover(tester);
      final totalEdges = controller.visibleEdges.length;
      await tester.tap(find.text('#administrative'));
      await tester.pumpAndSettle();

      expect(controller.activeTag, 'administrative');
      expect(controller.visibleEdges.length, lessThan(totalEdges));

      await tester.tap(find.text('#administrative'));
      await tester.pumpAndSettle();
      expect(controller.activeTag, isNull);
      expect(controller.visibleEdges.length, totalEdges);
    });
  });
}
