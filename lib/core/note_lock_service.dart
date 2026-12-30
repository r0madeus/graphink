import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

class NoteLockException implements Exception {
  const NoteLockException(this.code);

  final String code;

  bool get wrongPassword => code == 'wrong_password';

  @override
  String toString() => 'NoteLockException($code)';
}

/// Self-contained per-note encryption envelope stored inside the `.md` file.
///
/// While locked the file frontmatter contains lock metadata (`locus_locked`,
/// KDF salt/iterations, AES-GCM nonce) and the body holds only the Base64
/// ciphertext. Unlocking restores the original Markdown exactly.
class NoteLockService {
  NoteLockService._();

  static const String lockedFlag = 'locus_locked';
  static const int defaultIterations = 60000;
  static const int _version = 1;

  static final RegExp _frontmatter = RegExp(
    r'^---\r?\n([\s\S]*?)\r?\n(?:---|\.\.\.)(?:\r?\n|$)',
  );

  static bool isLocked(String rawContent) {
    final match = _frontmatter.firstMatch(rawContent);
    if (match == null) return false;
    final fm = match.group(1) ?? '';
    return RegExp(
      r'^\s*locus_locked\s*:\s*true\s*$',
      caseSensitive: false,
      multiLine: true,
    ).hasMatch(fm);
  }

  static String? frontmatterValue(String rawContent, String key) {
    final match = _frontmatter.firstMatch(rawContent);
    if (match == null) return null;
    final fm = match.group(1) ?? '';
    final pattern = RegExp(
      '^\\s*${RegExp.escape(key)}\\s*:\\s*(.*)\$',
      caseSensitive: false,
      multiLine: true,
    );
    final m = pattern.firstMatch(fm);
    if (m == null) return null;
    return m.group(1)?.trim();
  }

  static String _extractPayload(String rawContent) {
    final match = _frontmatter.firstMatch(rawContent);
    var body = match == null ? rawContent : rawContent.substring(match.end);
    final lines = body
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .where((line) => !line.startsWith('<!--'))
        .toList(growable: false);
    return lines.join();
  }

  static String lock(
    String rawContent,
    String password, {
    int iterations = defaultIterations,
  }) {
    if (password.isEmpty) {
      throw const NoteLockException('empty_password');
    }
    if (isLocked(rawContent)) return rawContent;
    final random = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    final nonce = Uint8List.fromList(
      List<int>.generate(12, (_) => random.nextInt(256)),
    );
    final key = _deriveKey(password, salt, iterations);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(true, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));
    final ciphertext = cipher.process(
      Uint8List.fromList(utf8.encode(rawContent)),
    );
    final envelope =
        '''---
$lockedFlag: true
locus_lock_version: $_version
locus_lock_kdf: pbkdf2-sha256
locus_lock_iterations: $iterations
locus_lock_salt: ${base64Encode(salt)}
locus_lock_nonce: ${base64Encode(nonce)}
---
<!-- locus-locked: encrypted note payload -->
${base64Encode(ciphertext)}
''';
    return envelope;
  }

  static String unlock(String lockedContent, String password) {
    if (!isLocked(lockedContent)) {
      throw const NoteLockException('not_locked');
    }
    final iterations = int.tryParse(
      frontmatterValue(lockedContent, 'locus_lock_iterations') ?? '',
    );
    if (iterations == null || iterations < 1000 || iterations > 500000) {
      throw const NoteLockException('corrupt');
    }
    final saltB64 = frontmatterValue(lockedContent, 'locus_lock_salt');
    final nonceB64 = frontmatterValue(lockedContent, 'locus_lock_nonce');
    if (saltB64 == null || nonceB64 == null) {
      throw const NoteLockException('corrupt');
    }
    final Uint8List salt;
    final Uint8List nonce;
    final Uint8List ciphertext;
    try {
      salt = base64Decode(saltB64);
      nonce = base64Decode(nonceB64);
      ciphertext = base64Decode(_extractPayload(lockedContent));
    } catch (_) {
      throw const NoteLockException('corrupt');
    }
    if (salt.length < 8 || nonce.length != 12 || ciphertext.length < 16) {
      throw const NoteLockException('corrupt');
    }
    final key = _deriveKey(password, salt, iterations);
    try {
      final cipher = GCMBlockCipher(AESEngine())
        ..init(
          false,
          AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)),
        );
      final plain = cipher.process(ciphertext);
      return utf8.decode(plain);
    } catch (_) {
      throw const NoteLockException('wrong_password');
    }
  }

  static Uint8List _deriveKey(String password, Uint8List salt, int iterations) {
    final derivator = KeyDerivator('SHA-256/HMAC/PBKDF2')
      ..init(Pbkdf2Parameters(salt, iterations, 32));
    return derivator.process(Uint8List.fromList(utf8.encode(password)));
  }
}
