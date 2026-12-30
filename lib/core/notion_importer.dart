import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

class NotionImportResult {
  const NotionImportResult({
    required this.vaultPath,
    required this.fileCount,
    required this.noteCount,
  });

  final String vaultPath;
  final int fileCount;
  final int noteCount;
}

/// Safe basic importer for Notion "Export → Markdown & CSV" ZIP archives.
///
/// Strips Notion's trailing 32-hex UUIDs from filenames and Markdown links,
/// keeps only note/data/image/PDF files and rejects traversal or oversized
/// archives. Extracted files form a new local vault folder.
class NotionImporter {
  NotionImporter._();

  static const int _maxEntries = 5000;
  static const int _maxTotalBytes = 300 * 1024 * 1024;
  static const int _maxZipBytes = 350 * 1024 * 1024;

  static final RegExp _uuidSuffix = RegExp(r'(?:[ -]|%20)?[0-9a-fA-F]{32}');
  static final RegExp _uuidName = RegExp(r'(?:[ -]|%20)[0-9a-fA-F]{32}$');
  static const Set<String> _allowedExtensions = <String>{
    '.md',
    '.csv',
    '.png',
    '.jpg',
    '.jpeg',
    '.gif',
    '.webp',
    '.svg',
    '.pdf',
  };

  static String _cleanName(String name) {
    var cleaned = name.trim();
    // Notion puts the 32-hex object id before the extension ("Page 32hex.md")
    // for files and at the end for folders ("Folder 32hex").
    final dot = cleaned.lastIndexOf('.');
    if (dot > 0) {
      final stem = cleaned.substring(0, dot).replaceAll(_uuidName, '').trim();
      final ext = cleaned.substring(dot);
      cleaned = '$stem$ext';
    }
    cleaned = cleaned.replaceAll(_uuidName, '').trim();
    cleaned = cleaned.replaceAll(RegExp(r'[\\:*?"<>|]'), '-');
    if (cleaned.isEmpty) cleaned = 'Untitled';
    return cleaned;
  }

  static String? _safeEntryPath(String rawName) {
    final normalized = rawName.replaceAll('\\', '/');
    if (normalized.startsWith('/')) return null;
    final parts = <String>[];
    for (final segment in normalized.split('/')) {
      if (segment.isEmpty || segment == '.') continue;
      if (segment == '..') return null;
      if (segment == '__MACOSX' || segment.startsWith('.')) continue;
      parts.add(_cleanName(segment));
    }
    if (parts.isEmpty) return null;
    return parts.join('/');
  }

  static final RegExp _mdLinkTarget = RegExp(r'(\[[^\]]*\]\()([^)\r\n]+)(\))');
  static final RegExp _wikilinkTarget = RegExp(r'(\[\[)([^\[\]\r\n]+)(\]\])');

  static String _cleanMarkdownLinks(String content) {
    // Only strip Notion's trailing 32-hex object IDs inside relative Markdown
    // link targets and wikilinks so MD5 hashes, hex literals, and code blocks
    // in the note body stay intact.
    var out = content.replaceAllMapped(_mdLinkTarget, (match) {
      final prefix = match.group(1) ?? '';
      final target = match.group(2) ?? '';
      final suffix = match.group(3) ?? '';
      final lower = target.trim().toLowerCase();
      if (lower.startsWith('http://') ||
          lower.startsWith('https://') ||
          lower.startsWith('mailto:')) {
        return match.group(0) ?? '';
      }
      final cleaned = target.replaceAll(_uuidSuffix, '');
      return '$prefix$cleaned$suffix';
    });
    out = out.replaceAllMapped(_wikilinkTarget, (match) {
      final prefix = match.group(1) ?? '';
      final inner = match.group(2) ?? '';
      final suffix = match.group(3) ?? '';
      final cleaned = inner.replaceAll(_uuidSuffix, '');
      return '$prefix$cleaned$suffix';
    });
    return out;
  }

  static Future<NotionImportResult> importZip({
    required String zipPath,
    required String parentDir,
    String? folderName,
  }) async {
    final file = File(zipPath);
    if (!file.existsSync()) {
      throw const FormatException('ZIP file not found');
    }
    final size = file.lengthSync();
    if (size <= 0 || size > _maxZipBytes) {
      throw const FormatException('ZIP file is empty or too large');
    }
    final bytes = await file.readAsBytes();
    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, verify: true);
    } catch (err) {
      throw FormatException('Invalid ZIP archive: $err');
    }
    if (archive.length > _maxEntries) {
      throw const FormatException('ZIP archive has too many entries');
    }

    final parent = Directory(parentDir);
    await parent.create(recursive: true);
    final baseName = folderName?.trim().isNotEmpty == true
        ? _cleanName(folderName!.trim())
        : _cleanName('Notion Import');
    var target = Directory(p.join(parent.path, baseName));
    var counter = 2;
    while (target.existsSync()) {
      target = Directory(p.join(parent.path, '$baseName $counter'));
      counter++;
    }
    await target.create(recursive: true);

    var totalBytes = 0;
    var fileCount = 0;
    var noteCount = 0;
    try {
      for (final entry in archive) {
        if (!entry.isFile || entry.isSymbolicLink) continue;
        final safe = _safeEntryPath(entry.name);
        if (safe == null) continue;
        final ext = p.extension(safe).toLowerCase();
        if (!_allowedExtensions.contains(ext)) continue;
        if (entry.size > _maxTotalBytes ||
            totalBytes + entry.size > _maxTotalBytes) {
          throw const FormatException('ZIP contents exceed size limit');
        }
        final data = entry.readBytes();
        if (data == null) continue;
        totalBytes += data.length;
        if (totalBytes > _maxTotalBytes) {
          throw const FormatException('ZIP contents exceed size limit');
        }
        final dest = File(p.joinAll(<String>[target.path, ...safe.split('/')]));
        await dest.parent.create(recursive: true);
        Uint8List output = data;
        if (ext == '.md' || ext == '.csv') {
          final text = utf8.decode(data, allowMalformed: true);
          output = Uint8List.fromList(
            utf8.encode(ext == '.md' ? _cleanMarkdownLinks(text) : text),
          );
          if (ext == '.md') noteCount++;
        }
        await dest.writeAsBytes(output, flush: true);
        fileCount++;
      }
    } catch (_) {
      try {
        await target.delete(recursive: true);
      } catch (_) {}
      rethrow;
    }
    if (fileCount == 0) {
      try {
        await target.delete(recursive: true);
      } catch (_) {}
      throw const FormatException(
        'No supported Markdown/CSV/image files found',
      );
    }
    return NotionImportResult(
      vaultPath: target.path,
      fileCount: fileCount,
      noteCount: noteCount,
    );
  }
}
