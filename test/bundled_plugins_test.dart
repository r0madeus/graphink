import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/bundled_plugins.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/vault/vault_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  test('all 7 bundled API v2 plugins install, load, and execute cleanly', () async {
    final dir = Directory.systemTemp.createTempSync('graphink_bundled_test_');
    addTearDown(() => dir.deleteSync(recursive: true));

    File('${dir.path}/Borclar.md').writeAsStringSync('''# Borclar Hukuku

TBK m. 49 uyarinca haksiz fiil sorumlulugu.
Yargıtay 4. HD 2023/120 E. karari onemlidir.

Haksiz fiil zamanaşımı:: 2 yıl ve her halde 10 yıl

[[OlmayanNot]]
''');
    File('${dir.path}/Yetim.md').writeAsStringSync('# Yetim\n\nBaglantisiz not.\n');

    final prefs = VaultPreferences(
      fileOverride: File('${dir.path}/.prefs.json'),
    );
    final controller = WorkspaceController(preferences: prefs);
    addTearDown(controller.dispose);
    await controller.openVaultDirectory(dir.path);

    expect(BundledPlugins.catalog.length, 7);

    // Install and enable every bundled plugin through the real Rust QuickJS host.
    for (final meta in BundledPlugins.catalog) {
      final installed = await BundledPlugins.installToVault(meta.id, controller);
      expect(installed, isNotNull, reason: 'Failed to install ${meta.id}');
      expect(installed!.id, meta.id);

      final enabled = await controller.setPluginEnabled(
        meta.id,
        true,
        permissions: installed.permissions,
      );
      expect(enabled, isNotNull, reason: 'Failed to enable ${meta.id}');
      expect(enabled!.enabled, isTrue, reason: '${meta.id} not enabled');
      expect(
        enabled.error,
        isNull,
        reason: '${meta.id} runtime error: ${enabled.error}',
      );
    }

    // 1. law-linker: detects TBK m. 49 and Yargıtay 4. HD on active note.
    await controller.pluginSetEditorState(
      path: 'Borclar.md',
      content: File('${dir.path}/Borclar.md').readAsStringSync(),
      selectionStart: 0,
      selectionEnd: 9,
    );
    final lawRes = jsonDecode(
      await controller.invokePluginCommand('law-linker', 'scan-note'),
    ) as Map<String, dynamic>;
    expect(lawRes['ok'], isTrue);
    expect((lawRes['value'] as Map)['count'], greaterThanOrEqualTo(2));

    // 2. smart-cards: renders ```olay code block into declarative table schema.
    final card = await controller.pluginRenderCodeBlock(
      'olay',
      'Taraflar: A vs B\nDayanak: TBK m. 49\n',
    );
    expect(card, isNotNull);
    expect(card!.pluginId, 'smart-cards');
    expect(card.schemaJson, contains('Olay Analiz Kartı'));
    expect(card.schemaJson, contains('TBK m. 49'));

    // 3. flashcards-srs: scans "soru:: cevap" cards.
    final srsRes = jsonDecode(
      await controller.invokePluginCommand('flashcards-srs', 'scan'),
    ) as Map<String, dynamic>;
    expect(srsRes['ok'], isTrue);
    expect((srsRes['value'] as Map)['total'], 1);
    expect((srsRes['value'] as Map)['due'], 1);

    // 4. vault-hygiene: detects 1 broken link and 1+ orphan.
    final hygRes = jsonDecode(
      await controller.invokePluginCommand('vault-hygiene', 'audit'),
    ) as Map<String, dynamic>;
    expect(hygRes['ok'], isTrue);
    expect((hygRes['value'] as Map)['broken'], 1);
    expect((hygRes['value'] as Map)['orphans'], greaterThanOrEqualTo(1));

    // 5. focus-meter: counts words and updates status bar.
    final focusRes = jsonDecode(
      await controller.invokePluginCommand('focus-meter', 'status'),
    ) as Map<String, dynamic>;
    expect(focusRes['ok'], isTrue);
    expect((focusRes['value'] as Map)['words'], greaterThan(5));

    // 6. quick-templates: inserts template at cursor.
    final tplRes = jsonDecode(
      await controller.invokePluginCommand('quick-templates', 'insert-case'),
    ) as Map<String, dynamic>;
    expect(tplRes['ok'], isTrue);
    expect((tplRes['value'] as Map)['inserted'], 'caseCard');

    // 7. calibre-bridge: loaded with settings & right-sidebar view.
    final all = await controller.listPlugins();
    final calibre = all.firstWhere((p) => p.id == 'calibre-bridge');
    expect(calibre.views.any((v) => v.id == 'calibre'), isTrue);
    expect(calibre.settingsSchemaJson, contains('serverUrl'));
  });
}
