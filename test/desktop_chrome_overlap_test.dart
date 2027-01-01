import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/state/workspace_session.dart';
import 'package:locus/ui/workspace/workspace_sidebars.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  testWidgets('desktop left sidebar shows the vault name only once', (
    tester,
  ) async {
    final outer = Directory.systemTemp.createTempSync('locus_sidebar_');
    addTearDown(() => outer.deleteSync(recursive: true));
    final vault = Directory(p.join(outer.path, 'kerterizname'))
      ..createSync(recursive: true);
    File(p.join(vault.path, 'Note.md')).writeAsStringSync('# Note\n');
    final controller = WorkspaceController(
      preferences: VaultPreferences(
        fileOverride: File(p.join(outer.path, '.prefs.json')),
      ),
    );
    addTearDown(controller.dispose);
    await tester.runAsync(() => controller.openVaultDirectory(vault.path));
    final session = WorkspaceSession();
    addTearDown(session.dispose);
    await session.load(rootPath: vault.path, isSample: false);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 700,
            child: Builder(
              builder: (context) => WorkspaceLeftSidebar(
                controller: controller,
                session: session,
                l10n: AppLocalizations.of(context)!,
                onOpenVault: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('kerterizname'), findsOneWidget);
  });

  testWidgets('desktop graph stats pill and zoom controls do not overlap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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
    final stats = find.textContaining('notes ·');
    final zoom = find.textContaining('%');
    expect(stats, findsOneWidget);
    expect(zoom, findsWidgets);
    final statsRect = tester.getRect(stats);
    final zoomRect = tester.getRect(zoom.first);
    expect(statsRect.overlaps(zoomRect), isFalse);
  });


  testWidgets('phone graph zoom controls clear the floating action pill', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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
    final zoom = find.byTooltip('Zoom in');
    final tabs = find.byKey(const ValueKey<String>('mobile-tabs-pill'));
    final fab = find.byKey(const ValueKey<String>('mobile-new-note-fab'));
    expect(zoom, findsOneWidget);
    expect(tabs, findsOneWidget);
    expect(fab, findsOneWidget);
    final zoomRect = tester.getRect(zoom);
    expect(zoomRect.overlaps(tester.getRect(tabs)), isFalse);
    expect(zoomRect.overlaps(tester.getRect(fab)), isFalse);
  });

  testWidgets('tablet graph stats pill clears zoom and floating actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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
    final stats = find.textContaining('notes ·');
    final zoom = find.byTooltip('Zoom in');
    final tabs = find.byKey(const ValueKey<String>('mobile-tabs-pill'));
    final fab = find.byKey(const ValueKey<String>('mobile-new-note-fab'));
    expect(stats, findsOneWidget);
    expect(zoom, findsOneWidget);
    expect(tabs, findsOneWidget);
    expect(fab, findsOneWidget);
    final statsRect = tester.getRect(stats);
    expect(statsRect.overlaps(tester.getRect(zoom)), isFalse);
    expect(statsRect.overlaps(tester.getRect(tabs)), isFalse);
    expect(statsRect.overlaps(tester.getRect(fab)), isFalse);
  });
}
