import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/vault/vault_scanner.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  test('Rust plugin host bridges discovery, permissions, commands and views', () async {
    final tempDir = await Directory.systemTemp.createTemp('graphink_plugin_');
    addTearDown(() => tempDir.delete(recursive: true));
    await File(p.join(tempDir.path, 'Not.md')).writeAsString('# Not\n\nBir iki üç.\n');
    final pluginDir = Directory(p.join(tempDir.path, '.graphink', 'plugins', 'word-count'))
      ..createSync(recursive: true);
    await File(p.join(pluginDir.path, 'graphink-plugin.json')).writeAsString('''{
  "id": "word-count",
  "name": "Word Counter",
  "version": "1.0.0",
  "apiVersion": 1,
  "description": "Counts notes and words.",
  "author": "Graphink",
  "main": "main.js",
  "permissions": ["commands", "views", "notifications", "vault.read"]
}''');
    await File(p.join(pluginDir.path, 'main.js')).writeAsString('''
const notes = graphink.vault.list().filter((p) => p.endsWith('.md'));
let words = 0;
for (const path of notes) {
  words += graphink.vault.read(path).split(/\\s+/).filter(Boolean).length;
}
graphink.commands.register('count', 'Count words', () => {
  graphink.notify('total:' + words);
  return { notes: notes.length, words };
});
graphink.views.register('summary', 'Summary', {
  type: 'column',
  children: [
    { type: 'heading', text: 'Word Counter' },
    { type: 'text', text: String(words) + ' words' }
  ]
});
''');

    await const VaultScanner().scan(tempDir.path);
    final core = await GraphinkCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(tempDir.path);

    var plugins = await core.listPlugins(vaultId);
    expect(plugins, hasLength(1));
    expect(plugins.single.id, 'word-count');
    expect(plugins.single.loaded, isFalse);

    // Approval required before enabling.
    await expectLater(
      core.setPluginEnabled(vaultId, 'word-count', true),
      throwsA(anything),
    );
    final enabled = await core.setPluginEnabled(
      vaultId,
      'word-count',
      true,
      permissions: plugins.single.permissions,
    );
    expect(enabled.loaded, isTrue, reason: enabled.error);
    expect(enabled.commands.single.id, 'count');
    expect(enabled.views.single.id, 'summary');
    expect(enabled.views.single.schemaJson, contains('Word Counter'));

    final result = await core.invokePluginCommand(vaultId, 'word-count', 'count');
    expect(result, contains('"notes":1'));
    final events = await core.pluginDrainEvents(vaultId);
    expect(events.any((e) => e.kind == 'notification' && e.message.contains('total:')),
        isTrue);

    await core.pluginUiEvent(vaultId, 'word-count', 'summary', '{"type":"click"}');
    plugins = await core.reloadPlugins(vaultId);
    expect(plugins.single.loaded, isTrue);
    expect(plugins.single.commands, hasLength(1));

    final disabled = await core.setPluginEnabled(vaultId, 'word-count', false);
    expect(disabled.enabled, isFalse);
    expect(disabled.loaded, isFalse);
  });
}
