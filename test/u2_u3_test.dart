import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/file_explorer.dart';
import 'package:locus/ui/vault_manager.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  testWidgets('note view shows inline properties and edits them', (
    tester,
  ) async {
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
    controller.selectNode('constitution');
    await tester.pumpAndSettle();

    expect(find.text('Add property'), findsOneWidget);
    await tester.tap(find.text('title'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Anayasa');
    await tester.tap(find.text('Save').last);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(controller.selectedNode!.note!.title, 'Anayasa');
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('ribbon opens the vault manager and file explorer sort menu', (
    tester,
  ) async {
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

    // Vault switcher + settings now live in the left sidebar footer.
    if (find.byType(FileExplorerSidebar).evaluate().isEmpty) {
      await tester.tap(find.byTooltip('Toggle left sidebar'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Manage vaults').first);
    await tester.pumpAndSettle();
    // The footer now opens the compact vault switcher popup first.
    await tester.tap(find.text('Manage vaults').last);
    await tester.pumpAndSettle();
    expect(find.byType(VaultManagerOverlay), findsOneWidget);
    expect(find.text('Create new vault'), findsOneWidget);
    expect(find.text('Open folder as vault'), findsOneWidget);
    controller.closeOverlay();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Files'));
    await tester.pumpAndSettle();
    expect(find.byType(FileExplorerSidebar), findsOneWidget);
    await tester.tap(find.byTooltip('Change sort order'));
    await tester.pumpAndSettle();
    expect(find.text('Name (A to Z)'), findsOneWidget);
  });

  test(
    'vault manager operations create, rename, move and remove vaults',
    () async {
      final base = await Directory.systemTemp.createTemp('locus_vaults_');
      addTearDown(() => base.delete(recursive: true));
      final prefs = VaultPreferences(
        fileOverride: File(p.join(base.path, 'prefs.json')),
      );
      final controller = WorkspaceController(preferences: prefs);
      addTearDown(controller.dispose);

      // Create a vault.
      final created = await controller.createVault(base.path, 'Kasa Bir');
      expect(created, isTrue);
      final firstPath = p.join(base.path, 'Kasa Bir');
      expect(controller.snapshot.rootPath, firstPath);
      expect(Directory(firstPath).existsSync(), isTrue);
      expect(controller.recentVaultPaths, contains(firstPath));
      // Creating the same name again must fail cleanly.
      expect(await controller.createVault(base.path, 'Kasa Bir'), isFalse);

      // Add a note and duplicate it.
      await testerRunAsync(() async {
        await controller.createNote(
          title: 'Not',
          folder: '',
          initialBody: '# Not\n',
        );
        final notePath = controller.snapshot.notes.single.relativePath;
        final duplicate = await controller.duplicateNote(notePath);
        expect(duplicate, isNotNull);
        expect(File(p.join(firstPath, duplicate!)).existsSync(), isTrue);
      });

      // Rename active vault.
      expect(await controller.renameVault(firstPath, 'Kasa Iki'), isTrue);
      final renamedPath = p.join(base.path, 'Kasa Iki');
      expect(controller.snapshot.rootPath, renamedPath);
      expect(Directory(renamedPath).existsSync(), isTrue);
      expect(Directory(firstPath).existsSync(), isFalse);
      expect(controller.recentVaultPaths, contains(renamedPath));

      // Move active vault into a subfolder.
      final newParent = p.join(base.path, 'Taşınan');
      expect(await controller.moveVault(renamedPath, newParent), isTrue);
      final movedPath = p.join(newParent, 'Kasa Iki');
      expect(controller.snapshot.rootPath, movedPath);
      expect(Directory(movedPath).existsSync(), isTrue);

      // Remove from recent list only.
      await controller.removeRecentVault(movedPath);
      expect(controller.recentVaultPaths, isNot(contains(movedPath)));
      expect(Directory(movedPath).existsSync(), isTrue);
    },
  );
}

Future<T> testerRunAsync<T>(Future<T> Function() body) => body();
