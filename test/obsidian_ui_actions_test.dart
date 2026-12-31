import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/workspace/workspace_components.dart';

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  Future<WorkspaceController> pumpDesktop(WidgetTester tester) async {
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

  testWidgets('status bar shows chars and opens file statistics dialog', (
    tester,
  ) async {
    final controller = await pumpDesktop(tester);
    controller.selectNode('constitution');
    await tester.pumpAndSettle();

    final status = find.byType(WorkspaceStatusBar);
    expect(status, findsOneWidget);
    final labels = tester
        .widgetList<Text>(
          find.descendant(of: status, matching: find.byType(Text)),
        )
        .map((t) => t.data ?? '')
        .join(' ');
    expect(labels, contains('words'));
    expect(labels, contains('chars'));

    await tester.tap(find.byKey(const ValueKey('status-note-stats')));
    await tester.pumpAndSettle();
    expect(find.text('File statistics'), findsOneWidget);
    expect(find.text('Words'), findsOneWidget);
    expect(find.text('Characters'), findsOneWidget);
    expect(find.text('Reading time'), findsOneWidget);
    expect(find.text('Path'), findsOneWidget);
  });

  testWidgets('vault footer opens compact vault switcher popup', (
    tester,
  ) async {
    await pumpDesktop(tester);
    await tester.tap(find.byTooltip('Toggle left sidebar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Manage vaults'));
    await tester.pumpAndSettle();
    expect(find.text('Open folder…'), findsWidgets);
    expect(find.text('Manage vaults'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
  });

  testWidgets('tab dropdown exposes tabs and quick actions with one tab', (
    tester,
  ) async {
    final controller = await pumpDesktop(tester);
    expect(find.byTooltip('Tab options'), findsOneWidget);
    await tester.tap(find.byTooltip('Tab options'));
    await tester.pumpAndSettle();
    expect(find.text('Bookmark tabs…'), findsOneWidget);
    expect(find.text('Close all tabs'), findsOneWidget);
    expect(find.text('Stack tabs'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    controller.selectNode('constitution');
    await tester.pumpAndSettle();
    final path = controller.selectedNode!.note!.relativePath;
    await tester.tap(find.byTooltip('Tab options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bookmark tabs…'));
    await tester.pumpAndSettle();
    expect(controller.isBookmarked(path), isTrue);
  });

  testWidgets('note menu has stats, icon, copy path and file actions', (
    tester,
  ) async {
    final controller = await pumpDesktop(tester);
    controller.selectNode('constitution');
    await tester.pumpAndSettle();
    final path = controller.selectedNode!.note!.relativePath;

    await tester.tap(find.byTooltip('More options').last);
    await tester.pumpAndSettle();
    expect(find.text('File statistics'), findsOneWidget);
    expect(find.text('Change note icon'), findsOneWidget);
    expect(find.text('Copy relative path'), findsOneWidget);
    expect(find.text('Copy absolute path'), findsOneWidget);
    expect(find.text('Open in linked view'), findsOneWidget);
    expect(find.text('Show in explorer'), findsOneWidget);

    await tester.tap(find.text('Change note icon'));
    await tester.pumpAndSettle();
    expect(find.text('Choose note icon'), findsOneWidget);
    await tester.tap(find.text('⭐'));
    await tester.pumpAndSettle();
    expect(controller.noteIconFor(path), '⭐');
  });
}
