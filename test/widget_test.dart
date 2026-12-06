import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/app.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/ui/note_drawer.dart';

void main() {
  Future<void> pumpDesktopApp(
    WidgetTester tester, {
    WorkspaceController? controller,
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(GraphinkApp(controller: controller));
    await tester.pumpAndSettle();
  }

  group('GraphinkApp widget tests', () {
    testWidgets('renders demo vault and displays top bar controls', (
      WidgetTester tester,
    ) async {
      await pumpDesktopApp(tester);

      expect(find.text('GRAPHINK'), findsOneWidget);
      expect(find.text('Open Vault'), findsOneWidget);
      expect(find.text('Network'), findsOneWidget);
      expect(find.text('Context Lens'), findsOneWidget);
      expect(find.text('Recall: Off'), findsOneWidget);
      expect(
        find.text('Demo Vault · Constitutional Concepts'),
        findsOneWidget,
      );
      expect(find.byType(NoteDrawer), findsOneWidget);
    });

    testWidgets('switches to Context Lens mode', (WidgetTester tester) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      expect(controller.viewMode, GraphViewMode.network);

      await tester.tap(find.text('Context Lens'));
      await tester.pumpAndSettle();

      expect(controller.viewMode, GraphViewMode.lens);
      expect(find.textContaining('CONTEXT LENS ·'), findsOneWidget);
    });

    testWidgets('cycles Recall mode and masks concept labels', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      expect(controller.occlusionMode, OcclusionMode.off);

      // Off -> Nodes
      await tester.tap(find.text('Recall: Off'));
      await tester.pumpAndSettle();

      expect(controller.occlusionMode, OcclusionMode.nodeLabels);
      expect(find.text('Recall: Nodes'), findsOneWidget);
      expect(find.text('••••••'), findsWidgets);

      // Nodes -> Edges
      await tester.tap(find.text('Recall: Nodes'));
      await tester.pumpAndSettle();

      expect(controller.occlusionMode, OcclusionMode.relationLabels);
      expect(find.text('Recall: Edges'), findsOneWidget);
      expect(find.text('[ ??? ]'), findsWidgets);

      // Edges -> All
      await tester.tap(find.text('Recall: Edges'));
      await tester.pumpAndSettle();

      expect(controller.occlusionMode, OcclusionMode.both);
      expect(find.text('Recall: All'), findsOneWidget);

      // All -> Off
      await tester.tap(find.text('Recall: All'));
      await tester.pumpAndSettle();

      expect(controller.occlusionMode, OcclusionMode.off);
      expect(find.text('Recall: Off'), findsOneWidget);
    });

    testWidgets('toggles relation filter chips', (WidgetTester tester) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      final totalEdges = controller.graph.edgeCount;
      expect(controller.visibleEdges.length, totalEdges);

      // Tap the `exception` chip in the filter bar (first matching chip).
      final exceptionChip = find.text('exception').first;
      await tester.tap(exceptionChip);
      await tester.pumpAndSettle();

      expect(controller.activeRelationTypes, {'exception'});
      expect(controller.visibleEdges.length, lessThan(totalEdges));
      expect(
        controller.visibleEdges.every((e) => e.rawType == 'exception'),
        isTrue,
      );

      // Tap `all` chip to clear filters.
      await tester.tap(find.text('all'));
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
      expect(find.byType(NoteDrawer), findsOneWidget);
      expect(controller.isEditing, isFalse);

      // Enter edit mode.
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      expect(controller.isEditing, isTrue);
      expect(find.text('MARKDOWN SOURCE'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      // Exit edit mode.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(controller.isEditing, isFalse);
      expect(find.text('Edit'), findsOneWidget);

      // Close note drawer via top bar toggle tooltip.
      await tester.tap(find.byTooltip('Hide note drawer'));
      await tester.pumpAndSettle();

      expect(controller.isDrawerOpen, isFalse);
      expect(find.byType(NoteDrawer), findsNothing);

      // Re-open note drawer.
      await tester.tap(find.byTooltip('Show note drawer'));
      await tester.pumpAndSettle();

      expect(controller.isDrawerOpen, isTrue);
      expect(find.byType(NoteDrawer), findsOneWidget);
    });

    testWidgets('creates a new concept note via New Note dialog', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      final initialNodes = controller.graph.nodeCount;

      await tester.tap(find.text('New Note'));
      await tester.pumpAndSettle();

      expect(find.text('NEW CONCEPT NOTE'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField).last,
        'Separation of Powers',
      );
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(controller.graph.nodeCount, initialNodes + 1);
      expect(controller.selectedNode?.label, 'Separation of Powers');
      expect(controller.isEditing, isTrue);
    });

    testWidgets('adds a typed relation inline from NoteDrawer', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);
      final initialEdges = controller.graph.edgeCount;

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Target concept'),
        'Natural Law',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(controller.graph.edgeCount, greaterThan(initialEdges));
      expect(controller.graph.findNodeByQuery('Natural Law'), isNotNull);
    });

    testWidgets('renders phone layout (360x740) with bottom bar and bottom-sheet drawer without overflow', (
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

      await tester.pumpWidget(GraphinkApp(controller: controller));
      await tester.pumpAndSettle();

      // Phone starts with drawer closed so full graph canvas is visible.
      expect(controller.isDrawerOpen, isFalse);
      expect(find.byType(NoteDrawer), findsNothing);

      // Bottom instrument bar controls are present.
      expect(find.text('Network'), findsOneWidget);
      expect(find.text('Recall'), findsOneWidget);
      expect(find.text('Note'), findsOneWidget);
      expect(find.text('Fit'), findsOneWidget);

      // Toggle Lens mode via bottom bar.
      await tester.tap(find.text('Network'));
      await tester.pumpAndSettle();
      expect(controller.viewMode, GraphViewMode.lens);
      expect(find.text('Lens'), findsOneWidget);

      // Open Note bottom sheet via bottom bar.
      await tester.tap(find.text('Note'));
      await tester.pumpAndSettle();
      expect(controller.isDrawerOpen, isTrue);
      expect(find.byType(NoteDrawer), findsOneWidget);

      // Expand inline phone search bar and close it.
      await tester.tap(find.byTooltip('Search concepts'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close search'), findsOneWidget);
      await tester.tap(find.byTooltip('Close search'));
      await tester.pumpAndSettle();
      expect(find.text('GRAPHINK'), findsOneWidget);
    });

    testWidgets('renders tablet layout (768x1024) with compact top bar and overlay drawer without overflow', (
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

      await tester.pumpWidget(GraphinkApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.text('GRAPHINK'), findsOneWidget);
      expect(find.text('Vault'), findsOneWidget);
      expect(find.text('Net'), findsOneWidget);
      expect(find.text('Lens'), findsOneWidget);
      expect(find.byType(NoteDrawer), findsOneWidget);

      // Toggle drawer closed via top bar icon.
      await tester.tap(find.byTooltip('Hide note drawer'));
      await tester.pumpAndSettle();
      expect(find.byType(NoteDrawer), findsNothing);
    });

    testWidgets('hides YAML frontmatter in editor, triggers [[ autocomplete, and auto-saves', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);

      // Expand drawer width via header toggle.
      await tester.tap(find.byTooltip('Expand editor'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Restore size'), findsOneWidget);

      // Enter edit mode: YAML frontmatter should be hidden by default.
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      final editorField = find.byType(TextField).last;
      final initialText =
          tester.widget<TextField>(editorField).controller!.text;
      expect(initialText.startsWith('---'), isFalse);

      // Quick-insert `[[` triggers live concept autocomplete strip.
      await tester.tap(find.text('[[Link]]'));
      await tester.pumpAndSettle();
      expect(find.text('LINK →'), findsOneWidget);

      // Auto-save fires after 900ms debounce while staying in edit mode and
      // preserving original YAML frontmatter.
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pumpAndSettle();

      expect(controller.isEditing, isTrue);
      expect(find.text('SAVED'), findsOneWidget);
      expect(
        controller.selectedNode!.note!.rawContent.startsWith('---'),
        isTrue,
      );
    });

    testWidgets('toggles 1-HOP/2-HOP in Context Lens, Link mode, and removes/retypes relations', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await pumpDesktopApp(tester, controller: controller);

      // Switch to Context Lens and toggle 1-HOP -> 2-HOP.
      await tester.tap(find.text('Context Lens'));
      await tester.pumpAndSettle();
      expect(find.text('1-HOP'), findsOneWidget);

      await tester.tap(find.text('1-HOP'));
      await tester.pumpAndSettle();
      expect(controller.lensDepth, 2);
      expect(find.text('2-HOP'), findsOneWidget);

      // Toggle Link Mode via top bar button.
      await tester.tap(find.byTooltip('Drag node → node to link (L)'));
      await tester.pumpAndSettle();
      expect(controller.isLinkMode, isTrue);
      expect(find.text('LINK MODE · DRAG NODE → NODE'), findsOneWidget);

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

      // Verify SampleVault parsed trailing edge qualification notes cleanly.
      final constitutionEdge = controller.graph.edges.firstWhere(
        (e) => e.rawType == 'exception' && e.note != null,
      );
      expect(constitutionEdge.note, contains('core rights'));
      expect(constitutionEdge.inverseDisplayLabel, 'limits');

      // Filter by #administrative context tag chip in the filter bar.
      final totalEdges = controller.visibleEdges.length;
      await tester.tap(find.text('#administrative'));
      await tester.pumpAndSettle();

      expect(controller.activeTag, 'administrative');
      expect(controller.visibleEdges.length, lessThan(totalEdges));

      // Tapping again clears the context slice.
      await tester.tap(find.text('#administrative'));
      await tester.pumpAndSettle();
      expect(controller.activeTag, isNull);
      expect(controller.visibleEdges.length, totalEdges);
    });
  });
}
