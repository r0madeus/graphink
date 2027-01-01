import 'dart:io';

import 'package:path/path.dart' as p;

import 'bridge/generated/api/security_api.dart' as security_bridge;
import 'locus_core.dart';

/// Encrypted, per-vault local secret storage for plugin/RSS tokens.
///
/// Secrets are stored AES-256-GCM encrypted in `.locus/secrets.enc`. The
/// random 256-bit key lives in `.locus/secrets.key` (chmod 600 where the OS
/// supports it). This is an offline, local-first fallback until a native OS
/// keyring integration is added; the key never leaves the vault directory.
/// Encryption and file I/O are handled by the Rust core.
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

  Future<String?> read(String key) async {
    _ensureVault();
    if (!LocusCore.isInitialized) {
      await LocusCore.ensureInitialized();
    }
    return security_bridge.secretStoreRead(vaultRoot: rootPath, key: key);
  }

  Future<void> write(String key, String value) async {
    _ensureVault();
    if (!LocusCore.isInitialized) {
      await LocusCore.ensureInitialized();
    }
    security_bridge.secretStoreWrite(
      vaultRoot: rootPath,
      key: key,
      value: value,
    );
  }

  Future<void> delete(String key) async {
    _ensureVault();
    if (!LocusCore.isInitialized) {
      await LocusCore.ensureInitialized();
    }
    security_bridge.secretStoreDelete(vaultRoot: rootPath, key: key);
  }

  Future<Set<String>> keys() async {
    _ensureVault();
    if (!LocusCore.isInitialized) {
      await LocusCore.ensureInitialized();
    }
    final result = security_bridge.secretStoreKeys(vaultRoot: rootPath);
    return result.toSet();
  }

  Future<void> clear() async {
    _ensureVault();
    if (!LocusCore.isInitialized) {
      await LocusCore.ensureInitialized();
    }
    security_bridge.secretStoreClear(vaultRoot: rootPath);
  }
}
