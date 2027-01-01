import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/theme/app_tokens.dart';
import 'package:locus/ui/motion_primitives.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('Motion primitives', () {
    test('AppTokens.duration respects reducedMotion', () {
      expect(
        AppTokens.duration(AppTokens.motionPanel, reducedMotion: false),
        AppTokens.motionPanel,
      );
      expect(
        AppTokens.duration(AppTokens.motionPanel, reducedMotion: true),
        Duration.zero,
      );
    });

    testWidgets('AnimatedOverlayTransition shows and dismisses modal cleanly', (
      WidgetTester tester,
    ) async {
      var dismissed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnimatedOverlayTransition(
              visible: true,
              onDismiss: () => dismissed = true,
              child: const Text('Modal Body'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Modal Body'), findsOneWidget);

      // Tap outside center modal to dismiss via backdrop.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(dismissed, isTrue);
    });

    testWidgets('AnimatedSidebarHost collapses width to 0 when hidden', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                AnimatedSidebarHost(
                  visible: true,
                  width: 240,
                  child: Text('Sidebar Content'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sidebar Content'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                AnimatedSidebarHost(
                  visible: false,
                  width: 240,
                  child: Text('Sidebar Content'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sidebar Content'), findsNothing);
    });
  });

  group('Obsidian desktop & mobile polish', () {
    testWidgets(
      'desktop shell uses AnimatedSidebarHost, AnimatedOverlayTransition and centered NoteDrawer',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final tmpDir = Directory.systemTemp.createTempSync('locus_ux_desk_');
        addTearDown(() => tmpDir.deleteSync(recursive: true));
        final controller = WorkspaceController(
          preferences: VaultPreferences(
            fileOverride: File(p.join(tmpDir.path, 'prefs.json')),
          ),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          LocusApp(
            controller: controller,
            locale: const Locale('en'),
            enableAmbientMotion: false,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AnimatedSidebarHost), findsNWidgets(2));
        expect(find.byType(AnimatedOverlayTransition), findsOneWidget);

        // Open Settings overlay and verify animated modal mounts cleanly.
        controller.openOverlay(WorkspaceOverlay.settings);
        await tester.pumpAndSettle();
        expect(find.text('Settings'), findsWidgets);

        controller.closeOverlay();
        await tester.pumpAndSettle();

        // Select a note -> opens NoteDrawer in tab.
        controller.selectNode('constitution');
        await tester.pumpAndSettle();
        expect(find.byType(NoteDrawer), findsOneWidget);
      },
    );

    testWidgets(
      'phone shell uses AnimatedEdgeDrawer for sidebars and full-height note sheet',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final tmpDir = Directory.systemTemp.createTempSync('locus_ux_mob_');
        addTearDown(() => tmpDir.deleteSync(recursive: true));
        final controller = WorkspaceController(
          preferences: VaultPreferences(
            fileOverride: File(p.join(tmpDir.path, 'prefs.json')),
          ),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          LocusApp(
            controller: controller,
            locale: const Locale('en'),
            enableAmbientMotion: false,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AnimatedEdgeDrawer), findsAtLeastNWidgets(2));
        expect(
          find.byKey(const ValueKey<String>('mobile-header-left')),
          findsOneWidget,
        );

        controller.selectNode('constitution');
        await tester.pumpAndSettle();
        expect(find.byType(NoteDrawer), findsOneWidget);
      },
    );
  });
}
