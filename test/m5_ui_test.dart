import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/local_graph.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/ui/relation_query.dart';

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  testWidgets('note view shows local mini graph and relation query works', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 820);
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
    controller.selectNode('constitution');
    await tester.pumpAndSettle();
    // Connections + local graph live at the quiet footer below the note body.
    await tester.drag(find.byType(NoteDrawer), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.byType(LocalMiniGraph), findsOneWidget);

    controller.openOverlay(WorkspaceOverlay.relationQuery);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.byType(RelationQueryOverlay), findsOneWidget);
    expect(find.textContaining('relations'), findsWidgets);
    expect(find.text('State of Emergency'), findsWidgets);

    // Back closes the overlay first.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(controller.overlay, WorkspaceOverlay.none);

    // Can open again and filter by qualified relations.
    controller.openOverlay(WorkspaceOverlay.relationQuery);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.byType(RelationQueryOverlay), findsOneWidget);
    controller.closeOverlay();
    await tester.pumpAndSettle();
  });
}
