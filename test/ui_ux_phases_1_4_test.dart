import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/workspace_layout.dart';
import 'package:locus/core/workspace_v2.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/state/workspace_session.dart';
import 'package:locus/ui/search_overlay.dart';

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('Phases 1-4 UI/UX regression tests', () {
    test('GlobalSearchOverlay.highlightTerms skips negated terms and operators', () {
      expect(
        GlobalSearchOverlay.highlightTerms(
          'constitutional -emergency tag:law path:notes OR rights',
        ),
        <String>['constitutional', 'rights'],
      );
      expect(
        GlobalSearchOverlay.highlightTerms('-excluded /regex/ "phrase" (group)'),
        isEmpty,
      );
    });

    test('WorkspaceSession protects pinned tabs and replaces unpinned note tabs in-place', () {
      final session = WorkspaceSession();
      final leaf = session.state.activeLeaf;
      final t1 = session.openNote('Alpha.md', paneId: leaf.id);
      expect(leaf.tabs.where((t) => t.kind == WorkspaceViewKind.note).length, 1);

      // Navigating to another note in the same pane replaces the unpinned note tab in-place.
      final t2 = session.openNote('Beta.md', paneId: leaf.id);
      expect(t2.id, t1.id);
      expect(t2.notePath, 'Beta.md');
      expect(leaf.tabs.where((t) => t.kind == WorkspaceViewKind.note).length, 1);

      // Pinning protects the tab from regular closeTab and forces new opens into a new tab.
      session.togglePin(leaf.id, t2.id);
      expect(t2.pinned, isTrue);
      session.closeTab(leaf.id, t2.id);
      expect(leaf.tabs.any((t) => t.id == t2.id), isTrue);

      final t3 = session.openNote('Gamma.md', paneId: leaf.id);
      expect(t3.id, isNot(t2.id));
      expect(leaf.tabs.where((t) => t.kind == WorkspaceViewKind.note).length, 2);

      // Force close still closes a pinned tab.
      session.closeTab(leaf.id, t2.id, force: true);
      expect(leaf.tabs.any((t) => t.id == t2.id), isFalse);
      session.dispose();
    });

    test('WorkspaceSession supports duplicateTab, closeOtherTabs, and splitPaneWithTab', () {
      final session = WorkspaceSession();
      final leaf = session.state.activeLeaf;
      final n1 = session.openNote('One.md', paneId: leaf.id, inNewTab: true);
      final n2 = session.openNote('Two.md', paneId: leaf.id, inNewTab: true);
      final dup = session.duplicateTab(leaf.id, n2.id);
      expect(dup, isNotNull);
      expect(dup!.notePath, 'Two.md');
      expect(leaf.tabs.length, greaterThanOrEqualTo(4));

      session.closeOtherTabs(leaf.id, n1.id);
      expect(leaf.tabs.length, 1);
      expect(leaf.tabs.single.id, n1.id);

      session.splitPaneWithTab(leaf.id, SplitAxis.horizontal, n1);
      expect(session.state.leaves.length, 2);
      session.dispose();
    });

    test('setSelectedNoteProperty preserves edit mode instead of inverting it', () async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);
      controller.selectNode('constitution', editing: false);
      expect(controller.isEditing, isFalse);

      await controller.setSelectedNoteProperty('status', 'active');
      expect(controller.isEditing, isFalse);

      controller.setEditing(true);
      expect(controller.isEditing, isTrue);
      await controller.setSelectedNoteProperty('priority', 'high');
      expect(controller.isEditing, isTrue);
    });

    testWidgets('Overlay receives Esc dismiss and fontScale inside WorkspaceShell', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = WorkspaceController();
      addTearDown(controller.dispose);
      controller.setFontScale(1.25);

      await tester.pumpWidget(
        LocusApp(
          controller: controller,
          locale: const Locale('en'),
          enableAmbientMotion: false,
        ),
      );
      await tester.pumpAndSettle();

      controller.openOverlay(WorkspaceOverlay.globalSearch);
      await tester.pumpAndSettle();
      expect(find.byType(GlobalSearchOverlay), findsOneWidget);

      // Verify fontScale is propagated into the overlay subtree.
      final overlayContext = tester.element(find.byType(GlobalSearchOverlay));
      expect(
        MediaQuery.textScalerOf(overlayContext).scale(14),
        closeTo(17.5, 0.01),
      );

      // Pressing Esc dismisses the overlay.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(controller.overlay, WorkspaceOverlay.none);
      expect(find.byType(GlobalSearchOverlay), findsNothing);
    });
  });
}
