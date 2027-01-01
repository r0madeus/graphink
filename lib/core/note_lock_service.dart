import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';

import 'bridge/generated/api/security_api.dart' as security_bridge;
import 'locus_core.dart';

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
/// ciphertext. Unlocking restores the original Markdown exactly. All crypto
/// (PBKDF2-HMAC-SHA256 + AES-256-GCM) runs in the Rust core on a worker pool.
class NoteLockService {
  NoteLockService._();

  static const String lockedFlag = 'locus_locked';
  static const int defaultIterations = 60000;

  static final RegExp _frontmatter = RegExp(
    r'^---\r?\n([\s\S]*?)\r?\n(?:---|\.\.\.)(?:\r?\n|$)',
  );

  static const List<String> _errorCodes = <String>[
    'empty_password',
    'not_locked',
    'corrupt',
    'wrong_password',
  ];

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

  static NoteLockException _mapError(AnyhowException error) {
    final message = error.message;
    for (final code in _errorCodes) {
      if (message.contains(code)) return NoteLockException(code);
    }
    return NoteLockException(message.trim());
  }

  static Future<String> lock(
    String rawContent,
    String password, {
    int iterations = defaultIterations,
  }) async {
    if (password.isEmpty) {
      throw const NoteLockException('empty_password');
    }
    if (isLocked(rawContent)) return rawContent;
    if (!LocusCore.isInitialized) {
      await LocusCore.ensureInitialized();
    }
    try {
      return await security_bridge.lockNote(
        rawContent: rawContent,
        password: password,
        iterations: iterations,
      );
    } on AnyhowException catch (error) {
      throw _mapError(error);
    }
  }

  static Future<String> unlock(String lockedContent, String password) async {
    if (!isLocked(lockedContent)) {
      throw const NoteLockException('not_locked');
    }
    if (!LocusCore.isInitialized) {
      await LocusCore.ensureInitialized();
    }
    try {
      return await security_bridge.unlockNote(
        lockedContent: lockedContent,
        password: password,
      );
    } on AnyhowException catch (error) {
      throw _mapError(error);
    }
  }
}
