import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/deep_link_service.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  test('DeepLinkService parses locus URIs and rejects others', () {
    final open = DeepLinkService.parse(
      'locus://open?file=Hukuk%2FAnayasa.md',
    );
    expect(open, isNotNull);
    expect(open!.host, 'open');
    expect(open.queryParameters['file'], 'Hukuk/Anayasa.md');
    expect(DeepLinkService.parse('https://example.com'), isNull);
    expect(DeepLinkService.parse('locus://'), isNull);
    expect(
      DeepLinkService.parse('  locus://search?query=test  ')?.host,
      'search',
    );
  });

  test('WorkspaceController handles open, search and new deep links', () async {
    final tempDir = await Directory.systemTemp.createTemp('locus_m5_');
    addTearDown(() => tempDir.delete(recursive: true));
    await Directory(p.join(tempDir.path, 'Hukuk')).create();
    await File(p.join(tempDir.path, 'Hukuk', 'Anayasa.md'))
        .writeAsString('# Anayasa\n\nİstisna metni.\n');
    final prefs = VaultPreferences(
      fileOverride: File(p.join(tempDir.path, 'prefs.json')),
    );
    final controller = WorkspaceController(preferences: prefs);
    addTearDown(controller.dispose);
    await controller.openVaultDirectory(tempDir.path);

    await controller.handleDeepLink(
      Uri.parse('locus://open?file=Hukuk%2FAnayasa.md'),
    );
    expect(controller.selectedNode?.note?.relativePath, 'Hukuk/Anayasa.md');

    await controller.handleDeepLink(
      Uri.parse('locus://search?query=istisna'),
    );
    expect(controller.overlay, WorkspaceOverlay.globalSearch);
    expect(controller.takePendingSearchQuery(), 'istisna');
    controller.closeOverlay();

    await controller.handleDeepLink(
      Uri.parse(
        'locus://new?title=Yeni%20Not&folder=Hukuk&content=%23%20Yeni',
      ),
    );
    expect(
      await File(p.join(tempDir.path, 'Hukuk', 'Yeni Not.md')).exists(),
      isTrue,
    );
    expect(controller.selectedNode?.note?.relativePath, 'Hukuk/Yeni Not.md');

    final controller2 = WorkspaceController(preferences: prefs);
    addTearDown(controller2.dispose);
    await controller2.handleDeepLink(
      Uri.parse(
        'locus://open?vault=${Uri.encodeQueryComponent(tempDir.path)}&file=Hukuk%2FAnayasa.md',
      ),
    );
    expect(controller2.snapshot.rootPath, tempDir.path);
    expect(controller2.selectedNode?.note?.relativePath, 'Hukuk/Anayasa.md');
  });
}
