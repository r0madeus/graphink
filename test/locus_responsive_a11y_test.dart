import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/app_text_scaler.dart';
import 'package:locus/ui/note_drawer.dart';

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  test('AppTextScaler combines system and in-app scaling with safe clamp', () {
    const combined = AppTextScaler(
      system: TextScaler.linear(1.5),
      userScale: 1.2,
    );
    expect(combined.scale(10), closeTo(18.0, 0.001));

    const clamped = AppTextScaler(
      system: TextScaler.linear(2.0),
      userScale: 1.35,
      maxScale: 2.0,
    );
    expect(clamped.scale(10), closeTo(20.0, 0.001));

    const low = AppTextScaler(
      system: TextScaler.linear(1.0),
      userScale: 0.5,
      minScale: 0.85,
    );
    expect(low.scale(10), closeTo(8.5, 0.001));
  });

  testWidgets('phone honors system text scaling without overflow', (
    WidgetTester tester,
  ) async {
    final controller = WorkspaceController();
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      LocusApp(
        controller: controller,
        locale: const Locale('en'),
        enableAmbientMotion: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Floating canvas actions use 44px touch targets on the mobile shell.
    final floatingAction = tester.getSize(
      find.byTooltip('New note (Ctrl+N)'),
    );
    expect(floatingAction.width, greaterThanOrEqualTo(44));
    expect(floatingAction.height, greaterThanOrEqualTo(44));

    await tester.tap(find.byTooltip('Show note'));
    await tester.pumpAndSettle();
    expect(find.byType(NoteDrawer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Turkish phone shell renders without overflow', (
    WidgetTester tester,
  ) async {
    final controller = WorkspaceController();
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      LocusApp(
        controller: controller,
        locale: const Locale('tr'),
        enableAmbientMotion: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('landscape phone keeps full-screen phone note layout', (
    WidgetTester tester,
  ) async {
    final controller = WorkspaceController();
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(740, 360);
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
    await tester.tap(find.byTooltip('Show note'));
    await tester.pumpAndSettle();
    expect(find.byType(NoteDrawer), findsOneWidget);
    expect(tester.getSize(find.byType(NoteDrawer)).width, 740);
    expect(tester.takeException(), isNull);
  });
}
