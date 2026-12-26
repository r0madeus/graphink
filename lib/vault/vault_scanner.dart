import 'dart:async';
import 'dart:convert';

import 'package:path/path.dart' as p;

import '../core/bridge/generated/api/vault_api.dart' as rust;
import '../core/graphink_core.dart';
import 'markdown_parser.dart';
import 'models.dart';

/// Scans a local folder of Markdown notes into a [VaultSnapshot] through the
/// native Rust vault core (filesystem adapter, ignore filters, watcher and
/// atomic writes live in Rust; Markdown parsing is still in Dart until the
/// parser moves to Rust in M2).
class VaultScanner {
  const VaultScanner();

  static const Set<String> ignoredDirectories = <String>{
    '.obsidian',
    '.graphink',
    '.git',
    '.trash',
    '.smart-env',
    'node_modules',
  };

  /// Scans [rootPath] via the native core and parses Markdown notes.
  Future<VaultSnapshot> scan(String rootPath) async {
    final core = await GraphinkCore.ensureInitialized();
    final normalizedRoot = p.normalize(rootPath);
    final info = await core.openVault(normalizedRoot);
    final files = await core.readMarkdownFiles(info.vaultId);
    const parser = MarkdownNoteParser();
    final notes = <NoteDocument>[];
    for (final file in files) {
      try {
        final absolutePath = p.joinAll(<String>[
          normalizedRoot,
          ...file.path.split('/'),
        ]);
        notes.add(
          parser.parse(
            rawContent: file.content,
            relativePath: file.path,
            absolutePath: absolutePath,
            modifiedAt: DateTime.fromMillisecondsSinceEpoch(
              file.mtimeMs.toInt(),
            ),
          ),
        );
      } catch (_) {
        // Skip unreadable or non-UTF8 files rather than aborting the vault.
      }
    }
    notes.sort((a, b) => a.relativePath.compareTo(b.relativePath));
    return VaultSnapshot(
      rootPath: normalizedRoot,
      name: p.basename(normalizedRoot),
      notes: notes,
      scannedAt: DateTime.now(),
    );
  }

  /// Loads Obsidian's `.obsidian/app.json` `userIgnoreFilters` through the
  /// native core and compiles them with Obsidian semantics (slash-wrapped
  /// entries are case-insensitive regexes, others are prefix matches).
  Future<List<RegExp>> loadObsidianIgnoreFilters(String rootPath) async {
    final core = await GraphinkCore.ensureInitialized();
    try {
      final vaultId = await core.ensureVaultId(rootPath);
      final result = await core.readText(vaultId, '.obsidian/app.json');
      final decoded = jsonDecode(result.content);
      if (decoded is! Map<String, dynamic>) return const <RegExp>[];
      final rawFilters = decoded['userIgnoreFilters'];
      if (rawFilters is! List) return const <RegExp>[];
      final matchers = <RegExp>[];
      for (final item in rawFilters) {
        if (item is! String) continue;
        final trimmed = item.trim();
        if (trimmed.isEmpty) continue;
        if (trimmed.length >= 2 &&
            trimmed.startsWith('/') &&
            trimmed.endsWith('/')) {
          try {
            matchers.add(
              RegExp(
                trimmed.substring(1, trimmed.length - 1),
                caseSensitive: false,
              ),
            );
          } catch (_) {
            matchers.add(
              RegExp('^${RegExp.escape(trimmed)}', caseSensitive: false),
            );
          }
        } else {
          matchers.add(
            RegExp('^${RegExp.escape(trimmed)}', caseSensitive: false),
          );
        }
      }
      return matchers;
    } catch (_) {
      return const <RegExp>[];
    }
  }

  static bool _matchesIgnoreFilters(
    String posixRelative,
    List<RegExp> filters,
  ) {
    for (final filter in filters) {
      if (filter.hasMatch(posixRelative)) return true;
    }
    return false;
  }

  static bool _isPathInHiddenOrIgnoredDir(String posixRelative) {
    final segments = posixRelative.split('/');
    for (var i = 0; i < segments.length - 1; i++) {
      final seg = segments[i];
      if (seg.startsWith('.') || ignoredDirectories.contains(seg)) {
        return true;
      }
    }
    return false;
  }

  /// Parses a single Markdown file inside [rootPath] for incremental
  /// file-watcher updates. Returns `null` if the file no longer exists, is
  /// outside/ignored, or cannot be read.
  Future<NoteDocument?> parseSingleFile({
    required String rootPath,
    required String absolutePath,
  }) async {
    final normalizedRoot = p.normalize(rootPath);
    final normPath = p.normalize(absolutePath);
    if (!normPath.toLowerCase().endsWith('.md')) return null;
    final relative = p.relative(normPath, from: normalizedRoot);
    final posixRel = relative.replaceAll('\\', '/');
    if (posixRel.startsWith('..') || _isPathInHiddenOrIgnoredDir(posixRel)) {
      return null;
    }
    final ignoreFilters = await loadObsidianIgnoreFilters(normalizedRoot);
    if (_matchesIgnoreFilters(posixRel, ignoreFilters)) return null;

    final core = await GraphinkCore.ensureInitialized();
    try {
      final vaultId = await core.ensureVaultId(normalizedRoot);
      final result = await core.readText(vaultId, posixRel);
      const parser = MarkdownNoteParser();
      return parser.parse(
        rawContent: result.content,
        relativePath: posixRel,
        absolutePath: normPath,
        modifiedAt: DateTime.fromMillisecondsSinceEpoch(result.mtimeMs.toInt()),
      );
    } catch (_) {
      return null;
    }
  }

  /// Persists updated Markdown [content] through the native atomic write path
  /// and returns the re-parsed [NoteDocument].
  Future<NoteDocument> saveNote({
    required NoteDocument note,
    required String content,
  }) async {
    if (note.isInMemory) {
      const parser = MarkdownNoteParser();
      return parser.parse(
        rawContent: content,
        relativePath: note.relativePath,
        absolutePath: '',
        modifiedAt: DateTime.now(),
      );
    }

    final rootPath = _rootForNote(note);
    final core = await GraphinkCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(rootPath);
    final result = await core.writeNote(
      vaultId,
      path: note.relativePath.replaceAll('\\', '/'),
      content: content,
    );
    const parser = MarkdownNoteParser();
    return parser.parse(
      rawContent: content,
      relativePath: note.relativePath,
      absolutePath: note.absolutePath,
      modifiedAt: DateTime.fromMillisecondsSinceEpoch(
        result.entry.mtimeMs.toInt(),
      ),
    );
  }

  /// Creates a new note file through the native create operation. Existing
  /// files are never overwritten (`AlreadyExists` is treated as a no-op).
  Future<bool> createNoteFile({
    required String rootPath,
    required String relativePath,
    required String content,
  }) async {
    final core = await GraphinkCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(p.normalize(rootPath));
    try {
      await core.createNote(
        vaultId,
        path: relativePath.replaceAll('\\', '/'),
        content: content,
      );
      return true;
    } catch (err) {
      if (err.toString().contains('AlreadyExists')) return false;
      rethrow;
    }
  }

  static String _rootForNote(NoteDocument note) {
    var root = p.dirname(p.normalize(note.absolutePath));
    final parts = note.relativePath.replaceAll('\\', '/').split('/');
    for (var i = 1; i < parts.length; i++) {
      root = p.dirname(root);
    }
    return root;
  }

  /// Watches [rootPath] through the native reconciling watcher and emits
  /// debounced batches of affected absolute `.md` file paths.
  Stream<Set<String>> watchVaultPaths(
    String rootPath, {
    Duration debounce = const Duration(milliseconds: 350),
  }) {
    final normalizedRoot = p.normalize(rootPath);
    final controller = StreamController<Set<String>>.broadcast();
    final pendingPaths = <String>{};
    Timer? timer;
    StreamSubscription<rust.VaultEvent>? subscription;

    void schedule(String path) {
      pendingPaths.add(path);
      timer?.cancel();
      timer = Timer(debounce, () {
        if (!controller.isClosed && pendingPaths.isNotEmpty) {
          final batch = Set<String>.unmodifiable(pendingPaths);
          pendingPaths.clear();
          controller.add(batch);
        }
      });
    }

    Future<void> start() async {
      try {
        final core = await GraphinkCore.ensureInitialized();
        final vaultId = await core.ensureVaultId(normalizedRoot);
        if (controller.isClosed) return;
        subscription = core.watchVault(vaultId).listen((event) {
          if (event.kind != rust.VaultEventKind.fileCreated &&
              event.kind != rust.VaultEventKind.fileModified &&
              event.kind != rust.VaultEventKind.fileDeleted) {
            return;
          }
          if (event.path.isEmpty || !event.path.toLowerCase().endsWith('.md')) {
            return;
          }
          final absolutePath = p.joinAll(<String>[
            normalizedRoot,
            ...event.path.split('/'),
          ]);
          schedule(absolutePath);
        }, onError: (_) {});
      } catch (_) {
        // Watching may be unsupported on some platforms; manual refresh still works.
      }
    }

    controller.onListen = () {
      unawaited(start());
    };
    controller.onCancel = () async {
      timer?.cancel();
      pendingPaths.clear();
      await subscription?.cancel();
      subscription = null;
    };
    return controller.stream;
  }

  /// Watches [rootPath] for Markdown edits and emits debounced notifications.
  Stream<void> watchVault(
    String rootPath, {
    Duration debounce = const Duration(milliseconds: 350),
  }) {
    return watchVaultPaths(rootPath, debounce: debounce).map((_) {});
  }
}
