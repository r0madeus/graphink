import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  test('WorkspaceController slices isolate overlay, display, and content notifications', () async {
    final dir = await Directory.systemTemp.createTemp('locus_shell_slices_');
    addTearDown(() => dir.delete(recursive: true));
    await File(p.join(dir.path, 'Not.md')).writeAsString('# Not\nMerhaba\n');
    final prefs = VaultPreferences(
      fileOverride: File(p.join(dir.path, 'prefs.json')),
    );
    final controller = WorkspaceController(preferences: prefs);
    addTearDown(controller.dispose);
    await controller.openVaultDirectory(dir.path);

    var overlayTicks = 0;
    var displayTicks = 0;
    var contentTicks = 0;
    var statusTicks = 0;

    controller.overlayListenable.addListener(() => overlayTicks += 1);
    controller.displayListenable.addListener(() => displayTicks += 1);
    controller.shellContentListenable.addListener(() => contentTicks += 1);
    controller.statusBarListenable.addListener(() => statusTicks += 1);

    // Pure overlay toggles must only notify overlayListenable.
    controller.openOverlay(WorkspaceOverlay.commandPalette);
    expect(overlayTicks, 1);
    expect(displayTicks, 0);
    expect(contentTicks, 0);
    expect(statusTicks, 0);

    controller.openSearchOverlay(query: 'hukuk');
    expect(overlayTicks, 2);
    expect(displayTicks, 0);
    expect(contentTicks, 0);
    expect(statusTicks, 0);

    controller.openVaultHealthCenter();
    expect(overlayTicks, 3);
    expect(displayTicks, 0);
    expect(contentTicks, 0);
    expect(statusTicks, 0);

    controller.closeOverlay();
    expect(overlayTicks, 4);
    expect(displayTicks, 0);
    expect(contentTicks, 0);
    expect(statusTicks, 0);

    // Non-overlay content mutations must not trigger overlay or display slices.
    controller.setSearchQuery('test');
    expect(overlayTicks, 4);
    expect(displayTicks, 0);
    expect(contentTicks, 1);
    expect(statusTicks, 1);

    // Display changes must notify displayListenable without touching overlay.
    await controller.setFontScale(1.15);
    expect(overlayTicks, 4);
    expect(displayTicks, 1);

    await controller.setReducedMotion(true);
    expect(overlayTicks, 4);
    expect(displayTicks, 2);
  });
}
