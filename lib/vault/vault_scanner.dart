import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import 'markdown_parser.dart';
import 'models.dart';

/// Scans a local folder of Markdown notes into a [VaultSnapshot].
///
/// Runs parsing in a background isolate so large Obsidian vaults never jank the
/// UI thread, while skipping hidden/system directories like `.obsidian` and `.git`.
class VaultScanner {
  const VaultScanner();

  static const Set<String> ignoredDirectories = <String>{
    '.obsidian',
    '.git',
    '.trash',
    '.smart-env',
    'node_modules',
  };

  /// Scans [rootPath] inside a background [Isolate].
  Future<VaultSnapshot> scan(String rootPath) {
    return Isolate.run(() => scanSync(rootPath));
  }

  /// Synchronous scan entry point (also used directly in unit tests).
  static VaultSnapshot scanSync(String rootPath) {
    final rootDir = Directory(rootPath);
    if (!rootDir.existsSync()) {
      throw FileSystemException('Vault directory does not exist', rootPath);
    }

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
          walk(entity);
        } else if (entity is File && name.toLowerCase().endsWith('.md')) {
          try {
            final content = entity.readAsStringSync();
            final stat = entity.statSync();
            final relative = p.relative(entity.path, from: rootDir.path);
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

  /// Watches [rootPath] for Markdown edits and emits debounced notifications.
  Stream<void> watchVault(
    String rootPath, {
    Duration debounce = const Duration(milliseconds: 350),
  }) {
    final controller = StreamController<void>.broadcast();
    Timer? timer;
    StreamSubscription<FileSystemEvent>? sub;

    void schedule() {
      timer?.cancel();
      timer = Timer(debounce, () {
        if (!controller.isClosed) {
          controller.add(null);
        }
      });
    }

    controller.onListen = () {
      try {
        sub = Directory(rootPath).watch(recursive: true).listen((event) {
          final path = event.path;
          if (!path.toLowerCase().endsWith('.md')) return;
          if (path.contains('/.obsidian/') || path.contains('\\.obsidian\\')) {
            return;
          }
          schedule();
        });
      } catch (_) {
        // Watching may be unsupported on some platforms; manual refresh still works.
      }
    };

    controller.onCancel = () async {
      timer?.cancel();
      await sub?.cancel();
    };

    return controller.stream;
  }
}
