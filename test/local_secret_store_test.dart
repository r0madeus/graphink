import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/local_secret_store.dart';

void main() {
  test('LocalSecretStore encrypts, updates and deletes secrets', () async {
    final dir = Directory.systemTemp.createTempSync('locus_secrets_');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    final store = LocalSecretStore(dir.path);
    expect(await store.read('rss.token'), isNull);
    expect(await store.keys(), isEmpty);

    await store.write('rss.token', 'super-secret-token-123');
    await store.write('calibre.key', 'another-secret');
    expect(await store.read('rss.token'), 'super-secret-token-123');
    expect(await store.read('calibre.key'), 'another-secret');
    expect(await store.keys(), {'rss.token', 'calibre.key'});

    final raw = store.dataFile.readAsStringSync();
    expect(raw, isNot(contains('super-secret-token-123')));
    expect(raw, isNot(contains('another-secret')));
    expect(store.keyFile.existsSync(), isTrue);
    if (!Platform.isWindows) {
      final stat = store.keyFile.statSync();
      expect(stat.mode & 0x1FF, 0x180); // 0600
    }

    await store.delete('calibre.key');
    expect(await store.read('calibre.key'), isNull);
    expect(await store.read('rss.token'), 'super-secret-token-123');

    await store.clear();
    expect(await store.keys(), isEmpty);
  });
}
