import 'dart:io';

import 'package:path/path.dart' as p;

import '../vault/models.dart';

/// Attachment reference analysis used by Vault Health and note deletion.
class VaultAttachmentHealth {
  VaultAttachmentHealth._();

  static final RegExp _embed = RegExp(r'!\[\[([^\[\]\r\n]+)\]\]');
  static final RegExp _wikilink = RegExp(r'\[\[([^\[\]\r\n]+)\]\]');
  static final RegExp _mdLink = RegExp(r'!?\[[^\]\r\n]*\]\(([^)\r\n]+)\)');

  static const Set<String> _ignoredDirs = <String>{
    '.git',
    '.locus',
    '.obsidian',
    '.trash',
    'node_modules',
  };

  static bool _isExternal(String href) {
    final lower = href.toLowerCase();
    return lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('data:') ||
        lower.startsWith('mailto:') ||
        lower.startsWith('locus://') ||
        lower.startsWith('graphink://') ||
        lower.startsWith('#');
  }

  static List<String> _referencedTargets(String rawContent) {
    final body = rawContent;
    final targets = <String>{};
    void add(String raw) {
      var value = raw.trim();
      if (value.isEmpty) return;
      if (value.startsWith('<') && value.contains('>')) {
        value = value.substring(1, value.indexOf('>')).trim();
      } else {
        final space = value.indexOf(RegExp(r'\s'));
        if (space > 0) {
          final rest = value.substring(space).trim();
          if (rest.startsWith('"') || rest.startsWith("'")) {
            value = value.substring(0, space).trim();
          }
        }
      }
      value = value.split('|').first.split('#').first.split('?').first.trim();
      if (value.isEmpty || _isExternal(value)) return;
      try {
        value = Uri.decodeFull(value);
      } catch (_) {}
      targets.add(value.replaceAll('\\', '/'));
    }

    for (final m in _embed.allMatches(body)) {
      add(m.group(1) ?? '');
    }
    for (final m in _wikilink.allMatches(body)) {
      add(m.group(1) ?? '');
    }
    for (final m in _mdLink.allMatches(body)) {
      add(m.group(1) ?? '');
    }
    return targets.toList(growable: false);
  }

  static String _resolveTarget(String noteRelativePath, String target) {
    var raw = target.trim();
    if (raw.startsWith('/')) {
      raw = raw.substring(1);
    }
    final noteDir = p.posix.dirname(noteRelativePath);
    final prefix = noteDir == '.' ? '' : '$noteDir/';
    final joined = p.posix.normalize('$prefix$raw');
    return joined;
  }

  static bool _referencesAsset(
    String noteRelativePath,
    String rawContent,
    String assetRelativePath,
  ) {
    final assetLower = assetRelativePath.toLowerCase();
    final assetBase = p.posix.basename(assetLower);
    for (final target in _referencedTargets(rawContent)) {
      final targetLower = target.toLowerCase();
      final resolved = _resolveTarget(noteRelativePath, target).toLowerCase();
      if (resolved == assetLower || targetLower == assetLower) return true;
      if (p.posix.basename(targetLower) == assetBase) return true;
    }
    return false;
  }

  /// Lists all vault files that are not referenced by any Markdown note.
  static List<String> findUnusedAttachments({
    required String vaultRoot,
    required List<NoteDocument> notes,
  }) {
    if (vaultRoot.trim().isEmpty) return const <String>[];
    final root = Directory(vaultRoot);
    if (!root.existsSync()) return const <String>[];
    final allFiles = <String>[];
    void walk(Directory dir, String relPrefix) {
      List<FileSystemEntity> entries;
      try {
        entries = dir.listSync(followLinks: false);
      } catch (_) {
        return;
      }
      for (final entity in entries) {
        final name = p.basename(entity.path);
        if (entity is Directory) {
          if (_ignoredDirs.contains(name) || name.startsWith('.')) continue;
          walk(entity, relPrefix.isEmpty ? name : '$relPrefix/$name');
        } else if (entity is File) {
          final ext = p.extension(name).toLowerCase();
          if (ext == '.md' ||
              ext == '.canvas' ||
              ext == '.base' ||
              ext == '.excalidraw') {
            continue;
          }
          if (name.startsWith('.')) continue;
          allFiles.add(relPrefix.isEmpty ? name : '$relPrefix/$name');
        }
      }
    }

    walk(root, '');
    final unused = <String>[];
    for (final asset in allFiles) {
      var referenced = false;
      for (final note in notes) {
        if (_referencesAsset(note.relativePath, note.rawContent, asset)) {
          referenced = true;
          break;
        }
      }
      if (!referenced) unused.add(asset);
    }
    unused.sort();
    return unused;
  }

  /// Returns attachments referenced by [note] that no other note references.
  static List<String> attachmentsOnlyUsedByNote({
    required NoteDocument note,
    required List<NoteDocument> notes,
  }) {
    if (note.absolutePath.isEmpty) return const <String>[];
    final root = File(note.absolutePath).parent;
    // Locate vault root by stripping the note's relative path segments.
    var vaultRoot = note.absolutePath;
    final relSegments = note.relativePath.split('/').length;
    for (var i = 0; i < relSegments; i++) {
      vaultRoot = p.dirname(vaultRoot);
    }
    if (!Directory(vaultRoot).existsSync() || !root.existsSync()) {
      return const <String>[];
    }
    final unused = <String>[];
    final allFiles = <String>[];
    void walk(Directory dir, String relPrefix) {
      List<FileSystemEntity> entries;
      try {
        entries = dir.listSync(followLinks: false);
      } catch (_) {
        return;
      }
      for (final entity in entries) {
        final name = p.basename(entity.path);
        if (entity is Directory) {
          if (_ignoredDirs.contains(name) || name.startsWith('.')) continue;
          walk(entity, relPrefix.isEmpty ? name : '$relPrefix/$name');
        } else if (entity is File) {
          if (name.toLowerCase().endsWith('.md') || name.startsWith('.')) {
            continue;
          }
          allFiles.add(relPrefix.isEmpty ? name : '$relPrefix/$name');
        }
      }
    }

    walk(Directory(vaultRoot), '');
    for (final asset in allFiles) {
      if (!_referencesAsset(note.relativePath, note.rawContent, asset))
        continue;
      var shared = false;
      for (final other in notes) {
        if (other.relativePath == note.relativePath) continue;
        if (_referencesAsset(other.relativePath, other.rawContent, asset)) {
          shared = true;
          break;
        }
      }
      if (!shared) unused.add(asset);
    }
    return unused..sort();
  }
}
