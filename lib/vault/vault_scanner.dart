import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../core/bridge/generated/api/vault_api.dart' as rust;
import '../core/locus_core.dart';
import 'markdown_parser.dart';
import 'models.dart';
import 'note_mapper.dart';

/// Vault scanning, watching and writes through the native Rust vault core.
///
/// The Rust core owns the filesystem adapter, ignore filters, Markdown parser,
/// persisted SQLite metadata/FTS index and atomic writes. This class exposes
/// the Dart-facing API used by [WorkspaceController].
class VaultScanner {
  const VaultScanner();

  /// Scans [rootPath] via the native core, synchronizes the persistent index
  /// and returns the parsed [VaultSnapshot].
  Future<VaultSnapshot> scan(String rootPath) async {
    final core = await LocusCore.ensureInitialized();
    final normalizedRoot = p.normalize(rootPath);
    final info = await core.openVault(normalizedRoot);
    final parsedNotes = await core.syncVaultNotes(info.vaultId);
    final notes = <NoteDocument>[];
    for (final parsed in parsedNotes) {
      try {
        final absolutePath = p.joinAll(<String>[
          normalizedRoot,
          ...parsed.path.split('/'),
        ]);
        notes.add(noteFromParsed(parsed, absolutePath: absolutePath));
      } catch (_) {
        // Skip malformed entries rather than aborting the vault.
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

  /// Re-parses a single Markdown file inside [rootPath] for incremental
  /// watcher updates and refreshes its index rows. Returns `null` if the file
  /// no longer exists, is outside/ignored, or cannot be read.
  Future<NoteDocument?> parseSingleFile({
    required String rootPath,
    required String absolutePath,
  }) async {
    final normalizedRoot = p.normalize(rootPath);
    final normPath = p.normalize(absolutePath);
    if (!normPath.toLowerCase().endsWith('.md')) return null;
    final relative = p.relative(normPath, from: normalizedRoot);
    final posixRel = relative.replaceAll('\\', '/');
    if (posixRel.startsWith('..')) return null;

    final core = await LocusCore.ensureInitialized();
    try {
      final vaultId = await core.ensureVaultId(normalizedRoot);
      final parsed = await core.refreshNote(vaultId, posixRel);
      if (parsed == null) return null;
      return noteFromParsed(parsed, absolutePath: normPath);
    } catch (_) {
      return null;
    }
  }

  /// Persists updated Markdown [content] through the native atomic write path,
  /// refreshes the index and returns the re-parsed [NoteDocument].
  Future<NoteDocument> saveNote({
    required NoteDocument note,
    required String content,
    String? expectedRawContent,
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
    final core = await LocusCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(rootPath);
    final posixRel = note.relativePath.replaceAll('\\', '/');
    final expectedSha = sha256
        .convert(utf8.encode(expectedRawContent ?? note.rawContent))
        .toString();
    final writeResult = await core.writeNote(
      vaultId,
      path: posixRel,
      content: content,
      expectedSha256: expectedSha,
    );
    if (writeResult.status == rust.WriteStatus.conflict) {
      String? externalContent;
      try {
        final diskRead = await core.readText(vaultId, posixRel);
        externalContent = diskRead.content;
      } catch (_) {
        externalContent = null;
      }
      throw NoteSaveConflictException(
        baseContent: expectedRawContent ?? note.rawContent,
        localContent: content,
        externalContent: externalContent,
      );
    }
    final parsed = await core.refreshNote(vaultId, posixRel);
    if (parsed == null) {
      const parser = MarkdownNoteParser();
      return parser.parse(
        rawContent: content,
        relativePath: posixRel,
        absolutePath: note.absolutePath,
        modifiedAt: DateTime.now(),
      );
    }
    return noteFromParsed(parsed, absolutePath: note.absolutePath);
  }

  /// Creates a new note file through the native create operation. Existing
  /// files are never overwritten (`AlreadyExists` is treated as a no-op).
  Future<bool> createNoteFile({
    required String rootPath,
    required String relativePath,
    required String content,
  }) async {
    final core = await LocusCore.ensureInitialized();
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

  /// Lists all folders in the vault tree (including empty folders).
  Future<List<String>> listFolders(String rootPath) async {
    final core = await LocusCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(p.normalize(rootPath));
    final entries = await core.listTree(vaultId);
    return entries
        .where((entry) => entry.kind == rust.FileKind.folder)
        .map((entry) => entry.path)
        .toList(growable: false);
  }

  Future<void> renameEntry(
    String rootPath, {
    required String oldRelativePath,
    required String newRelativePath,
    bool updateLinks = true,
  }) async {
    final core = await LocusCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(p.normalize(rootPath));
    await core.renameEntry(
      vaultId,
      oldPath: oldRelativePath,
      newPath: newRelativePath,
      updateLinks: updateLinks,
    );
  }

  Future<String> moveToTrash(String rootPath, String relativePath) async {
    final core = await LocusCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(p.normalize(rootPath));
    final result = await core.moveToTrash(vaultId, relativePath);
    return result.trashPath;
  }

  Future<void> deletePermanently(String rootPath, String relativePath) async {
    final core = await LocusCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(p.normalize(rootPath));
    await core.deletePermanently(vaultId, relativePath);
  }

  Future<void> restoreFromTrash(
    String rootPath,
    String trashPath, {
    String? targetPath,
  }) async {
    final core = await LocusCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(p.normalize(rootPath));
    await core.restoreFromTrash(vaultId, trashPath, targetPath: targetPath);
  }

  Future<void> createFolder(String rootPath, String relativePath) async {
    final core = await LocusCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(p.normalize(rootPath));
    await core.createFolder(vaultId, relativePath);
  }

  Future<List<String>> listTrash(String rootPath) async {
    final core = await LocusCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(p.normalize(rootPath));
    return core.listTrash(vaultId);
  }

  Future<List<rust.RecoveryEntry>> listRecovery(
    String rootPath,
    String relativePath,
  ) async {
    final core = await LocusCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(p.normalize(rootPath));
    return core.listRecovery(vaultId, relativePath.replaceAll('\\', '/'));
  }

  Future<String> readRecovery(
    String rootPath,
    String relativePath,
    String snapshotId,
  ) async {
    final core = await LocusCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(p.normalize(rootPath));
    return core.readRecovery(
      vaultId,
      relativePath.replaceAll('\\', '/'),
      snapshotId,
    );
  }

  Future<void> restoreRecovery(
    String rootPath,
    String relativePath,
    String snapshotId,
  ) async {
    final core = await LocusCore.ensureInitialized();
    final vaultId = await core.ensureVaultId(p.normalize(rootPath));
    await core.restoreRecovery(
      vaultId,
      relativePath.replaceAll('\\', '/'),
      snapshotId,
    );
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
        final core = await LocusCore.ensureInitialized();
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

/// Thrown when the note on disk changed since it was loaded.
class NoteSaveConflictException implements Exception {
  const NoteSaveConflictException({
    this.baseContent,
    this.localContent,
    this.externalContent,
  });

  final String? baseContent;
  final String? localContent;
  final String? externalContent;
}
