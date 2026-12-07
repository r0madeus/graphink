import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import 'markdown_parser.dart';
import 'models.dart';

/// Scans a local folder of Markdown notes into a [VaultSnapshot].
///
/// Runs parsing in a background isolate so large Obsidian vaults never jank the
/// UI thread, while skipping hidden/system directories like `.obsidian` and
/// `.git` as well as patterns declared in `.obsidian/app.json`
/// (`userIgnoreFilters`).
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

  /// Scans [rootPath] inside a background [Isolate].
  Future<VaultSnapshot> scan(String rootPath) {
    return Isolate.run(() => scanSync(rootPath));
  }

  /// Reads Obsidian's `.obsidian/app.json` `userIgnoreFilters` (if present)
  /// and compiles them into [RegExp] matchers.
  static List<RegExp> loadObsidianIgnoreFilters(String rootPath) {
    final appJson = File(p.join(rootPath, '.obsidian', 'app.json'));
    if (!appJson.existsSync()) return const <RegExp>[];
    try {
      final decoded = jsonDecode(appJson.readAsStringSync());
      if (decoded is! Map<String, dynamic>) return const <RegExp>[];
      final rawFilters = decoded['userIgnoreFilters'];
      if (rawFilters is! List) return const <RegExp>[];
      final matchers = <RegExp>[];
      for (final item in rawFilters) {
        if (item is! String) continue;
        final trimmed = item.trim();
        if (trimmed.isEmpty) continue;
        try {
          matchers.add(RegExp(trimmed, caseSensitive: false));
        } catch (_) {
          // Treat invalid regex strings as literal path prefixes.
          matchers.add(RegExp(RegExp.escape(trimmed), caseSensitive: false));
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
    // Check directory segments (all except the final filename).
    for (var i = 0; i < segments.length - 1; i++) {
      final seg = segments[i];
      if (seg.startsWith('.') || ignoredDirectories.contains(seg)) {
        return true;
      }
    }
    return false;
  }

  /// Synchronous scan entry point (also used directly in unit tests).
  static VaultSnapshot scanSync(String rootPath) {
    final rootDir = Directory(rootPath);
    if (!rootDir.existsSync()) {
      throw FileSystemException('Vault directory does not exist', rootPath);
    }

    final ignoreFilters = loadObsidianIgnoreFilters(rootPath);
    const parser = MarkdownNoteParser();
    final notes = <NoteDocument>[];

    void walk(Directory dir) {
      List<FileSystemEntity> entries;
      try {
        entries = dir.listSync(followLinks: false);
      } catch (_) {
        return;
      }

      for (final entity in entries) {
        final name = p.basename(entity.path);
        if (entity is Directory) {
          if (name.startsWith('.') || ignoredDirectories.contains(name)) {
            continue;
          }
          final relDir =
              p.relative(entity.path, from: rootDir.path).replaceAll('\\', '/');
          if (_matchesIgnoreFilters('$relDir/', ignoreFilters) ||
              _matchesIgnoreFilters(relDir, ignoreFilters)) {
            continue;
          }
          walk(entity);
        } else if (entity is File && name.toLowerCase().endsWith('.md')) {
          try {
            final relative = p.relative(entity.path, from: rootDir.path);
            final posixRel = relative.replaceAll('\\', '/');
            if (_matchesIgnoreFilters(posixRel, ignoreFilters)) {
              continue;
            }
            final content = entity.readAsStringSync();
            final stat = entity.statSync();
            notes.add(
              parser.parse(
                rawContent: content,
                relativePath: relative,
                absolutePath: entity.path,
                modifiedAt: stat.modified,
              ),
            );
          } catch (_) {
            // Skip unreadable or non-UTF8 files rather than aborting the vault.
          }
        }
      }
    }

    walk(rootDir);
    notes.sort((a, b) => a.relativePath.compareTo(b.relativePath));

    return VaultSnapshot(
      rootPath: rootDir.path,
      name: p.basename(rootDir.path),
      notes: notes,
      scannedAt: DateTime.now(),
    );
  }

  /// Parses a single Markdown file at [absolutePath] inside [rootPath] for
  /// incremental file-watcher updates. Returns `null` if the file no longer
  /// exists, is outside/ignored, or cannot be read.
  Future<NoteDocument?> parseSingleFile({
    required String rootPath,
    required String absolutePath,
  }) async {
    final file = File(absolutePath);
    if (!await file.exists()) return null;
    if (!absolutePath.toLowerCase().endsWith('.md')) return null;

    final relative = p.relative(absolutePath, from: rootPath);
    final posixRel = relative.replaceAll('\\', '/');
    if (posixRel.startsWith('..') || _isPathInHiddenOrIgnoredDir(posixRel)) {
      return null;
    }
    final ignoreFilters = loadObsidianIgnoreFilters(rootPath);
    if (_matchesIgnoreFilters(posixRel, ignoreFilters)) return null;

    try {
      final content = await file.readAsString();
      final stat = await file.stat();
      const parser = MarkdownNoteParser();
      return parser.parse(
        rawContent: content,
        relativePath: relative,
        absolutePath: absolutePath,
        modifiedAt: stat.modified,
      );
    } catch (_) {
      return null;
    }
  }

  /// Writes updated Markdown [content] back to disk and returns the re-parsed
  /// [NoteDocument].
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

    final file = File(note.absolutePath);
    await file.writeAsString(content);
    final stat = await file.stat();
    const parser = MarkdownNoteParser();
    return parser.parse(
      rawContent: content,
      relativePath: note.relativePath,
      absolutePath: note.absolutePath,
      modifiedAt: stat.modified,
    );
  }

  /// Watches [rootPath] for Markdown edits and emits debounced batches of
  /// affected absolute `.md` file paths for incremental re-indexing.
  Stream<Set<String>> watchVaultPaths(
    String rootPath, {
    Duration debounce = const Duration(milliseconds: 350),
  }) {
    final controller = StreamController<Set<String>>.broadcast();
    final pendingPaths = <String>{};
    Timer? timer;
    StreamSubscription<FileSystemEvent>? sub;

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

    controller.onListen = () {
      try {
        sub = Directory(rootPath).watch(recursive: true).listen((event) {
          final path = event.path;
          if (!path.toLowerCase().endsWith('.md')) return;
          if (path.contains('/.obsidian/') ||
              path.contains('\\.obsidian\\') ||
              path.contains('/.git/') ||
              path.contains('\\.git\\') ||
              path.contains('/.trash/') ||
              path.contains('\\.trash\\')) {
            return;
          }
          schedule(path);
          if (event is FileSystemMoveEvent && event.destination != null) {
            final dest = event.destination!;
            if (dest.toLowerCase().endsWith('.md')) {
              schedule(dest);
            }
          }
        });
      } catch (_) {
        // Watching may be unsupported on some platforms; manual refresh still works.
      }
    };

    controller.onCancel = () async {
      timer?.cancel();
      pendingPaths.clear();
      await sub?.cancel();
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
