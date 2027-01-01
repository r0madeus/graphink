import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:pointycastle/export.dart';

/// Encrypted, per-vault local secret storage for plugin/RSS tokens.
///
/// Secrets are stored AES-256-GCM encrypted in `.locus/secrets.enc`. The
/// random 256-bit key lives in `.locus/secrets.key` (chmod 600 where the OS
/// supports it). This is an offline, local-first fallback until a native OS
/// keyring integration is added; the key never leaves the vault directory.
class LocalSecretStore {
  LocalSecretStore(this.rootPath);

  final String rootPath;

  File get keyFile => File(p.join(rootPath, '.locus', 'secrets.key'));
  File get dataFile => File(p.join(rootPath, '.locus', 'secrets.enc'));

  void _ensureVault() {
    if (rootPath.trim().isEmpty) {
      throw StateError('No vault is open');
    }
  }

  Uint8List _loadOrCreateKey() {
    _ensureVault();
    if (keyFile.existsSync()) {
      final raw = base64Decode(keyFile.readAsStringSync().trim());
      if (raw.length == 32) return Uint8List.fromList(raw);
    }
    final random = Random.secure();
    final key = Uint8List.fromList(
      List<int>.generate(32, (_) => random.nextInt(256)),
    );
    keyFile.parent.createSync(recursive: true);
    keyFile.writeAsStringSync(base64Encode(key), flush: true);
    try {
      if (!Platform.isWindows) {
        Process.runSync('chmod', <String>['600', keyFile.path]);
      }
    } catch (_) {}
    return key;
  }

  String _encrypt(String plaintext, Uint8List key) {
    final random = Random.secure();
    final nonce = Uint8List.fromList(
      List<int>.generate(12, (_) => random.nextInt(256)),
    );
    final cipher = GCMBlockCipher(AESEngine())
      ..init(true, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));
    final ciphertext = cipher.process(
      Uint8List.fromList(utf8.encode(plaintext)),
    );
    return base64Encode(Uint8List.fromList(<int>[...nonce, ...ciphertext]));
  }

  String _decrypt(String encoded, Uint8List key) {
    final raw = base64Decode(encoded);
    if (raw.length < 12 + 16) {
      throw const FormatException('Invalid encrypted secret payload');
    }
    final nonce = Uint8List.fromList(raw.sublist(0, 12));
    final ciphertext = Uint8List.fromList(raw.sublist(12));
    final cipher = GCMBlockCipher(AESEngine())
      ..init(false, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));
    final plain = cipher.process(ciphertext);
    return utf8.decode(plain);
  }

  Map<String, String> _readMap() {
    _ensureVault();
    if (!dataFile.existsSync()) return <String, String>{};
    try {
      final key = _loadOrCreateKey();
      final envelope = jsonDecode(dataFile.readAsStringSync());
      if (envelope is! Map<String, dynamic>) return <String, String>{};
      if (envelope['version'] != 1 || envelope['payload'] is! String) {
        return <String, String>{};
      }
      final decoded = _decrypt(envelope['payload'] as String, key);
      final data = jsonDecode(decoded);
      if (data is! Map) return <String, String>{};
      return <String, String>{
        for (final entry in data.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
    } catch (_) {
      return <String, String>{};
    }
  }

  void _writeMap(Map<String, String> values) {
    _ensureVault();
    final key = _loadOrCreateKey();
    final encoded = _encrypt(jsonEncode(values), key);
    dataFile.parent.createSync(recursive: true);
    final envelope = const JsonEncoder.withIndent('  ').convert(
      <String, dynamic>{'version': 1, 'payload': encoded},
    );
    final tmp = File(
      '${dataFile.path}.tmp-${DateTime.now().microsecondsSinceEpoch}',
    );
    tmp.writeAsStringSync('$envelope\n', flush: true);
    try {
      if (dataFile.existsSync()) dataFile.deleteSync();
      tmp.renameSync(dataFile.path);
    } catch (_) {
      tmp.writeAsStringSync('$envelope\n', flush: true);
      if (tmp.existsSync()) {
        try {
          tmp.deleteSync();
        } catch (_) {}
      }
    }
  }

  Future<String?> read(String key) async => _readMap()[key];

  Future<void> write(String key, String value) async {
    final map = _readMap();
    map[key] = value;
    _writeMap(map);
  }

  Future<void> delete(String key) async {
    final map = _readMap();
    if (map.remove(key) == null) return;
    _writeMap(map);
  }

  Future<Set<String>> keys() async => _readMap().keys.toSet();

  Future<void> clear() async {
    if (dataFile.existsSync()) dataFile.deleteSync();
  }
}
