import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/app.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/note_drawer.dart';

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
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
      LocusApp(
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

  Future<void> openNotePanel(
    WidgetTester tester,
    WorkspaceController controller,
  ) async {
    controller.selectNode('constitution');
    await tester.pumpAndSettle();
  }

  group('LocusApp widget tests', () {
    testWidgets(
      'opens calm full-bleed canvas with unified top bar and graph-only filters',
      (WidgetTester tester) async {
        final controller = WorkspaceController();
        addTearDown(controller.dispose);

        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          LocusApp(
            controller: controller,
            locale: const Locale('en'),
            enableAmbientMotion: false,
          ),
        );
        await tester.pumpAndSettle();

        // Old top-left Locus pill and duplicate top-right pill are gone.
        expect(find.text('Locus'), findsNothing);
        expect(find.byTooltip('New note (Ctrl+N)'), findsNothing);
        expect(find.byTooltip('Show note'), findsNothing);
        expect(find.byTooltip('View & filters'), findsOneWidget);
        expect(find.textContaining('notes ·'), findsOneWidget);
        expect(find.byTooltip('Quick switcher'), findsOneWidget);
        expect(find.byTooltip('Command palette'), findsOneWidget);
        expect(find.byTooltip('Toggle right sidebar'), findsOneWidget);
        expect(find.text('View & filters'), findsNothing);

        // Drawer and View popover start closed so the graph fills the screen.
        expect(find.byType(NoteDrawer), findsNothing);

        // Graph filters are available from the graph toolbar.
        await openViewPopover(tester);
        expect(find.text('View & filters'), findsOneWidget);
      },
    );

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
      await openViewPopover(tester);
      expect(controller.occlusionMode, OcclusionMode.off);

      // Off -> Hide titles
      await tester.tap(find.text('Study mode: Off'));
      await tester.pumpAndSettle();

      expect(controller.occlusionMode, OcclusionMode.nodeLabels);
      expect(find.text('Study: Hide titles'), findsOneWidget);

      // Hide titles -> Hide links
      await tester.tap(find.text('Study: Hide titles'));
      await tester.pumpAndSettle();

      expect(controller.occlusionMode, OcclusionMode.relationLabels);
      expect(find.text('Study: Hide links'), findsOneWidget);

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

      // Close popover, open the note, then hide both titles and links so the
      // current note's own reveals are cleared.
      await tester.tap(find.byTooltip('View & filters'));
      await tester.pumpAndSettle();
      await openNotePanel(tester, controller);
      controller.setOcclusionMode(OcclusionMode.both);
      await tester.pumpAndSettle();
      expect(controller.occlusionMode, OcclusionMode.both);
      expect(find.text('••••••'), findsWidgets);
      final noteScroll = find
          .descendant(
            of: find.byType(NoteDrawer),
            matching: find.byType(Scrollable),
          )
          .first;
      for (var i = 0; i < 6 && find.text('[ ??? ]').evaluate().isEmpty; i++) {
        await tester.drag(noteScroll, const Offset(0, -420));
        await tester.pumpAndSettle();
      }
      expect(find.text('[ ??? ]'), findsWidgets);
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

      // Selecting a note opens its tab.
      await openNotePanel(tester, controller);
      expect(controller.isDrawerOpen, isTrue);
      expect(find.byType(NoteDrawer), findsOneWidget);

      // Enter edit mode via the calm View Header toggle.
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      expect(controller.isEditing, isTrue);
      expect(find.byTooltip('Reading'), findsOneWidget);

      // Exit edit mode via the same toggle (auto-save flushes).
      await tester.tap(find.byTooltip('Reading'));
      await tester.pumpAndSettle();
      expect(controller.isEditing, isFalse);
      expect(find.byTooltip('Edit'), findsOneWidget);

      // Close the note tab; the graph tab stays and the note view closes.
      await tester.tap(find.byTooltip('Close tab').last);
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

      if (find.byTooltip('New note').evaluate().isEmpty) {
        await tester.tap(find.byTooltip('Toggle left sidebar'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('New note').last);
      await tester.pumpAndSettle();

      expect(find.text('New note'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField).last,
        'Separation of Powers',
      );
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();

      expect(controller.graph.nodeCount, initialNodes + 1);
      expect(controller.selectedNode?.label, 'Separation of Powers');
      expect(controller.isDrawerOpen, isTrue);
      expect(controller.isEditing, isTrue);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    });

    testWidgets(
      'adds a typed link inline from NoteDrawer Connections section',
      (WidgetTester tester) async {
        final controller = WorkspaceController();
        addTearDown(controller.dispose);

        await pumpDesktopApp(tester, controller: controller);
        await openNotePanel(tester, controller);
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
      },
    );

    testWidgets(
      'renders phone layout (360x740) with floating pills and bottom-sheet drawer without overflow',
      (WidgetTester tester) async {
        final controller = WorkspaceController();
        addTearDown(controller.dispose);

        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          LocusApp(
            controller: controller,
            locale: const Locale('en'),
            enableAmbientMotion: false,
          ),
        );
        await tester.pumpAndSettle();

        expect(controller.isDrawerOpen, isFalse);
        expect(find.byType(NoteDrawer), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('mobile-header-left')),
          findsOneWidget,
        );

        // Open View & filters popover on phone and switch to Focus.
        await openViewPopover(tester);
        await tester.tap(find.text('Focus'));
        await tester.pumpAndSettle();
        expect(controller.viewMode, GraphViewMode.lens);

        // Close popover and open Note bottom sheet.
        await tester.tap(find.byTooltip('View & filters'));
        await tester.pumpAndSettle();
        await openNotePanel(tester, controller);
        expect(controller.isDrawerOpen, isTrue);
        expect(find.byType(NoteDrawer), findsOneWidget);

        // Close drawer, open global search overlay, and close it.
        controller.toggleDrawer();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Search'));
        await tester.pumpAndSettle();
        expect(controller.overlay, WorkspaceOverlay.globalSearch);
        controller.closeOverlay();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('mobile-header-left')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'renders tablet layout (768x1024) with floating pills and overlay drawer without overflow',
      (WidgetTester tester) async {
        final controller = WorkspaceController();
        addTearDown(controller.dispose);

        tester.view.physicalSize = const Size(768, 1024);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          LocusApp(
            controller: controller,
            locale: const Locale('en'),
            enableAmbientMotion: false,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('mobile-header-left')),
          findsOneWidget,
        );
        expect(find.byType(NoteDrawer), findsNothing);

        await openNotePanel(tester, controller);
        expect(find.byType(NoteDrawer), findsOneWidget);

        controller.toggleDrawer();
        await tester.pumpAndSettle();
        expect(find.byType(NoteDrawer), findsNothing);
      },
    );

    testWidgets(
      'hides YAML frontmatter in editor, triggers [[ autocomplete, and auto-saves',
      (WidgetTester tester) async {
        final controller = WorkspaceController();
        addTearDown(controller.dispose);

        await pumpDesktopApp(tester, controller: controller);
        await openNotePanel(tester, controller);

        // Enter edit mode: YAML frontmatter should be hidden by default.
        await tester.tap(find.byTooltip('Edit'));
        await tester.pumpAndSettle();

        final editorField = find.byType(TextField).last;
        final initialText = tester
            .widget<TextField>(editorField)
            .controller!
            .text;
        expect(initialText.startsWith('---'), isFalse);

        // Quick-insert `[[` via Insert sheet triggers live concept autocomplete strip.
        await tester.tap(find.byTooltip('More options').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Insert'));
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
      },
    );

    testWidgets(
      'toggles Near/Wide in Focus mode, Connect mode, and removes/retypes relations',
      (WidgetTester tester) async {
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
      },
    );

    testWidgets(
      'supports edge qualification notes, inverse labels, and #tag context slicing',
      (WidgetTester tester) async {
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
        final adminTag = find.text('#administrative');
        await tester.ensureVisible(adminTag);
        await tester.pumpAndSettle();
        await tester.tap(adminTag);
        await tester.pumpAndSettle();

        expect(controller.activeTag, 'administrative');
        expect(controller.visibleEdges.length, lessThan(totalEdges));

        await tester.ensureVisible(adminTag);
        await tester.pumpAndSettle();
        await tester.tap(adminTag);
        await tester.pumpAndSettle();
        expect(controller.activeTag, isNull);
        expect(controller.visibleEdges.length, totalEdges);
      },
    );
  });
}
