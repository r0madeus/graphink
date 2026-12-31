import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/platform_window_chrome.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/workspace/workspace_components.dart';

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  Future<List<MethodCall>> pumpDesktopWithChannel(WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformWindowChrome.channel, (call) async {
          calls.add(call);
          if (call.method == 'isMaximized') return false;
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformWindowChrome.channel, null),
    );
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
    calls.clear();
    return calls;
  }

  testWidgets('double-clicking empty title bar area maximizes the window', (
    tester,
  ) async {
    final calls = await pumpDesktopWithChannel(tester);
    final strip = find.byType(WorkspaceTabStrip);
    final stripRect = tester.getRect(strip);
    final rightToggle = tester.getRect(find.byTooltip('Toggle right sidebar'));
    // Empty drag region immediately left of the right-sidebar toggle.
    final point = Offset(rightToggle.left - 40, stripRect.center.dy);
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(point);
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), contains('toggleMaximize'));
  });

  testWidgets('dragging empty title bar area starts native window drag', (
    tester,
  ) async {
    final calls = await pumpDesktopWithChannel(tester);
    final strip = find.byType(WorkspaceTabStrip);
    final stripRect = tester.getRect(strip);
    final rightToggle = tester.getRect(find.byTooltip('Toggle right sidebar'));
    final point = Offset(rightToggle.left - 40, stripRect.center.dy);
    await tester.dragFrom(point, const Offset(0, 24));
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), contains('startDrag'));
  });

  testWidgets('window control hover gives immediate visual feedback', (
    tester,
  ) async {
    await pumpDesktopWithChannel(tester);
    final close = find.byKey(const ValueKey('window-close'));
    final closeRect = tester.getRect(close);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: closeRect.center);
    await tester.pump();
    await mouse.moveTo(closeRect.center);
    await tester.pumpAndSettle();
    final icon = tester.widget<Icon>(
      find.descendant(of: close, matching: find.byType(Icon)),
    );
    expect(icon.color, Colors.white);
  });

  testWidgets('new tab button sits right after the last tab', (tester) async {
    await pumpDesktopWithChannel(tester);
    final plus = find.byKey(const ValueKey('workspace-new-tab'));
    expect(plus, findsOneWidget);
    Finder tabContainers() => find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('workspace-tab-'),
    );
    expect(tabContainers(), findsWidgets);
    final plusBefore = tester.getRect(plus);
    final lastBefore = tester.getRect(tabContainers().last);
    expect(plusBefore.left - lastBefore.right, inInclusiveRange(0, 12));

    await tester.tap(plus);
    await tester.pumpAndSettle();
    final plusAfter = tester.getRect(plus);
    final lastAfter = tester.getRect(tabContainers().last);
    expect(plusAfter.left, greaterThan(plusBefore.left));
    expect(plusAfter.left - lastAfter.right, inInclusiveRange(0, 12));
  });
}
