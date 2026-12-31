import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livemd_flutter/livemd_flutter.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/theme/app_tokens.dart';
import 'package:locus/ui/file_explorer.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/ui/workspace/workspace_components.dart';
import 'package:locus/ui/workspace/workspace_sidebars.dart';

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  Future<WorkspaceController> pumpDesktop(WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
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
    return controller;
  }

  testWidgets(
    'K28: unified desktop top bar removes legacy pills and ribbon duplicates',
    (tester) async {
      final controller = await pumpDesktop(tester);

      expect(find.text('Locus'), findsNothing);
      expect(find.byTooltip('Show note'), findsNothing);
      expect(find.byTooltip('Hide note'), findsNothing);

      final ribbon = find.byType(WorkspaceRibbon);
      expect(ribbon, findsOneWidget);
      for (final removed in const [
        'Files',
        'Search',
        'Bookmarks',
        'Plugins',
        'Manage vaults',
        'Toggle right sidebar',
        'Relation query',
      ]) {
        expect(
          find.descendant(of: ribbon, matching: find.byTooltip(removed)),
          findsNothing,
          reason: 'ribbon should not duplicate $removed',
        );
      }
      for (final kept in const [
        'Toggle left sidebar',
        'Quick switcher',
        'Command palette',
        'Graph view',
        'Settings',
      ]) {
        expect(
          find.descendant(of: ribbon, matching: find.byTooltip(kept)),
          findsOneWidget,
          reason: 'ribbon keeps $kept',
        );
      }

      // Exactly one right-sidebar toggle (in the tab bar) and one panelRight.
      expect(find.byTooltip('Toggle right sidebar'), findsOneWidget);
      expect(find.byTooltip('Minimize'), findsOneWidget);
      expect(find.byTooltip('Maximize'), findsOneWidget);
      expect(find.byKey(const ValueKey('window-drag-handle')), findsOneWidget);

      // Graph search + filters live only inside the graph canvas.
      expect(find.byTooltip('View & filters'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.hintText == 'Search notes… (Ctrl+K)',
        ),
        findsOneWidget,
      );

      controller.selectNode('constitution');
      await tester.pumpAndSettle();
      expect(find.byTooltip('View & filters'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.hintText == 'Search notes… (Ctrl+K)',
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'K28: tab close button is pinned to the right and active tab merges with canvas',
    (tester) async {
      final controller = await pumpDesktop(tester);
      controller.selectNode('constitution');
      await tester.pumpAndSettle();

      final tabTitle = find.descendant(
        of: find.byType(WorkspaceTabStrip),
        matching: find.text('Constitution'),
      );
      expect(tabTitle, findsOneWidget);
      final tabContainer = find.ancestor(
        of: tabTitle,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('workspace-tab-'),
        ),
      );
      expect(tabContainer, findsOneWidget);
      final tabRect = tester.getRect(tabContainer);
      expect(tabRect.width, lessThanOrEqualTo(204));

      final close = find.descendant(
        of: tabContainer,
        matching: find.byTooltip('Close tab'),
      );
      expect(close, findsOneWidget);
      final closeRect = tester.getRect(close);
      expect(tabRect.right - closeRect.right, lessThan(18));

      final decoration =
          tester.widget<Container>(tabContainer).decoration! as BoxDecoration;
      expect(
        decoration.borderRadius,
        BorderRadius.vertical(top: Radius.circular(AppTokens.radiusSm)),
      );
      final border = decoration.border! as Border;
      expect(border.bottom, BorderSide.none);
    },
  );

  testWidgets(
    'K28: left sidebar action bars stay centered and footer hosts vault/settings',
    (tester) async {
      await pumpDesktop(tester);
      await tester.tap(find.byTooltip('Toggle left sidebar'));
      await tester.pumpAndSettle();

      final sidebar = find.byType(WorkspaceLeftSidebar);
      expect(sidebar, findsOneWidget);
      expect(find.byType(FileExplorerSidebar), findsOneWidget);
      final sidebarRect = tester.getRect(sidebar);
      final centerX = sidebarRect.center.dx;

      double avgCenterX(String a, String b) {
        final ra = tester.getRect(find.byTooltip(a));
        final rb = tester.getRect(find.byTooltip(b));
        return (ra.center.dx + rb.center.dx) / 2;
      }

      // Sidebar Files/Search/Bookmarks tab bar.
      expect((avgCenterX('Files', 'Bookmarks') - centerX).abs(), lessThan(4.0));
      // File explorer action bar.
      expect((avgCenterX('New note', 'Trash') - centerX).abs(), lessThan(4.0));

      // Vault switcher + settings footer.
      expect(
        find.descendant(of: sidebar, matching: find.byTooltip('Manage vaults')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sidebar, matching: find.byTooltip('Settings')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'K28: note view uses a 36px header, scrolling H1, calm edit toggle and consistent empty hint',
    (tester) async {
      final controller = await pumpDesktop(tester);
      controller.selectNode('constitution');
      await tester.pumpAndSettle();

      expect(find.byType(NoteDrawer), findsOneWidget);
      final header = find.byKey(const ValueKey('note-view-header'));
      expect(header, findsOneWidget);
      expect(tester.getSize(header).height, 36);
      final drawerRect = tester.getRect(find.byType(NoteDrawer));
      final headerRect = tester.getRect(header);
      expect(headerRect.width, closeTo(drawerRect.width, 1));
      expect(find.byTooltip('Edit'), findsOneWidget);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Save'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(NoteDrawer),
          matching: find.byTooltip('Expand panel'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(NoteDrawer),
          matching: find.byTooltip('Close'),
        ),
        findsNothing,
      );

      // H1 scrolls away with the reading document.
      final title = find.byKey(const ValueKey('note-reader-title'));
      expect(title, findsOneWidget);
      final beforeTop = tester.getTopLeft(title).dy;
      final readerList = find.descendant(
        of: find.byType(NoteDrawer),
        matching: find.byType(Scrollable),
      );
      await tester.drag(readerList.first, const Offset(0, -320));
      await tester.pumpAndSettle();
      final scrollState = tester.state<ScrollableState>(readerList.first);
      expect(scrollState.position.pixels, greaterThan(100));
      if (title.evaluate().isNotEmpty) {
        expect(tester.getTopLeft(title).dy, lessThan(beforeTop - 20));
      }

      // Enter edit mode: no external bottom padding; inner content keeps
      // breathing room and uses the editing placeholder.
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      expect(controller.isEditing, isTrue);
      expect(find.byKey(const ValueKey('note-editor-title')), findsOneWidget);
      final liveFinder = find.byType(LiveMarkdownEditor);
      expect(liveFinder, findsOneWidget);
      final live = tester.widget<LiveMarkdownEditor>(liveFinder);
      final outerPadding = live.padding.resolve(TextDirection.ltr);
      expect(outerPadding.top, 0);
      expect(outerPadding.bottom, 0);
      expect(outerPadding.left, greaterThan(0));
      final contentPadding = live.editorDecoration!.contentPadding!.resolve(
        TextDirection.ltr,
      );
      expect(contentPadding.bottom, 120);
      expect(contentPadding.top, greaterThan(80));
      expect(live.editorDecoration!.hintText, 'Start writing…');

      // Mode toggle returns to reading (auto-save).
      await tester.tap(find.byTooltip('Reading'));
      await tester.pumpAndSettle();
      expect(controller.isEditing, isFalse);
      expect(find.byTooltip('Edit'), findsOneWidget);
    },
  );

  testWidgets(
    'K28: status bar is docked full-width along the bottom without repeating vault/note names',
    (tester) async {
      final controller = await pumpDesktop(tester);
      controller.selectNode('constitution');
      await tester.pumpAndSettle();

      final status = find.byType(WorkspaceStatusBar);
      expect(status, findsOneWidget);
      final rect = tester.getRect(status);
      expect(rect.width, greaterThan(700));
      expect(rect.right, closeTo(1440, 1));
      expect(rect.bottom, closeTo(900, 1));
      expect(rect.height, closeTo(AppTokens.statusBarHeight, 1));

      final inside = find.descendant(of: status, matching: find.byType(Text));
      final labels = tester
          .widgetList<Text>(inside)
          .map((t) => t.data ?? '')
          .join(' ');
      expect(labels, contains('backlinks'));
      expect(labels, contains('words'));
      expect(labels, isNot(contains('Constitution')));
      expect(labels, isNot(contains('Demo Vault')));
      expect(labels, isNot(contains('RSS')));
      expect(find.text('RSS'), findsNothing);
    },
  );
}
