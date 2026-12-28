import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'bridge/generated/api/plugin_api.dart' as plugin_bridge;
import '../state/workspace_controller.dart';

/// Safe pure-Dart ZIP extractor and installer for local Locus plugins.
///
/// Supports STORED (method 0) and DEFLATE (method 8) ZIP entries using
/// `dart:io`'s `ZLibDecoder(raw: true)`, rejecting path traversal (zip-slip)
/// and excessive uncompressed output sizes.
class PluginInstaller {
  static const int _maxEntries = 512;
  static const int _maxArchiveBytes = 32 * 1024 * 1024;
  static const int _maxTotalBytes = 16 * 1024 * 1024;
  static const int _localFileHeaderSig = 0x04034b50;
  static const int _centralDirHeaderSig = 0x02014b50;
  static const int _endOfCentralDirSig = 0x06054b50;

  /// Extracts a `.zip` plugin archive into a temporary directory, delegates
  /// manifest validation and installation to the Rust plugin manager, and
  /// cleans up the temporary directory.
  static Future<plugin_bridge.PluginInfo?> installFromZip(
    WorkspaceController controller,
    String zipPath,
  ) async {
    final file = File(zipPath);
    if (!await file.exists()) {
      throw FileSystemException('Plugin archive not found', zipPath);
    }
    if (await file.length() > _maxArchiveBytes) {
      throw const FormatException('ZIP archive exceeds maximum archive size');
    }
    final bytes = await file.readAsBytes();
    final tempDir = await Directory.systemTemp.createTemp('locus-plugin-');
    try {
      await extractZipBytes(bytes, tempDir);
      return await controller.pluginInstallFromDir(tempDir.path);
    } finally {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  }

  /// Extracts [bytes] of a ZIP archive into [targetDir] with zip-slip checks.
  static Future<void> extractZipBytes(
    Uint8List bytes,
    Directory targetDir,
  ) async {
    final data = ByteData.sublistView(bytes);
    final eocdOffset = _findEndOfCentralDirectory(bytes, data);
    if (eocdOffset < 0) {
      throw const FormatException('Invalid ZIP archive: missing EOCD');
    }
    final entryCount = data.getUint16(eocdOffset + 10, Endian.little);
    final centralDirSize = data.getUint32(eocdOffset + 12, Endian.little);
    final centralDirOffset = data.getUint32(eocdOffset + 16, Endian.little);
    if (entryCount > _maxEntries) {
      throw const FormatException('ZIP archive contains too many entries');
    }
    if (centralDirOffset + centralDirSize > bytes.length) {
      throw const FormatException('ZIP archive central directory is truncated');
    }

    final rootPath = p.canonicalize(targetDir.path);
    var offset = centralDirOffset;
    var totalWritten = 0;

    for (var i = 0; i < entryCount; i++) {
      if (offset + 46 > bytes.length ||
          data.getUint32(offset, Endian.little) != _centralDirHeaderSig) {
        throw const FormatException('Corrupt ZIP central directory entry');
      }
      final compression = data.getUint16(offset + 10, Endian.little);
      final compressedSize = data.getUint32(offset + 20, Endian.little);
      final uncompressedSize = data.getUint32(offset + 24, Endian.little);
      final nameLen = data.getUint16(offset + 28, Endian.little);
      final extraLen = data.getUint16(offset + 30, Endian.little);
      final commentLen = data.getUint16(offset + 32, Endian.little);
      final localHeaderOffset = data.getUint32(offset + 42, Endian.little);

      final nameBytes = bytes.sublist(offset + 46, offset + 46 + nameLen);
      final entryName = String.fromCharCodes(nameBytes).replaceAll('\\', '/');
      offset += 46 + nameLen + extraLen + commentLen;

      if (entryName.isEmpty ||
          entryName.startsWith('/') ||
          entryName.startsWith('__MACOSX/')) {
        continue;
      }
      final segments = entryName
          .split('/')
          .where((segment) => segment.isNotEmpty)
          .toList(growable: false);
      if (segments.any((s) => s == '..' || s == '.')) {
        throw FormatException('Unsafe path in ZIP archive: $entryName');
      }
      if (segments.isEmpty) continue;

      final outPath = p.canonicalize(p.joinAll(<String>[rootPath, ...segments]));
      if (outPath != rootPath && !p.isWithin(rootPath, outPath)) {
        throw FormatException('ZIP entry escapes target directory: $entryName');
      }

      if (entryName.endsWith('/')) {
        await Directory(outPath).create(recursive: true);
        continue;
      }

      if (localHeaderOffset + 30 > bytes.length ||
          data.getUint32(localHeaderOffset, Endian.little) !=
              _localFileHeaderSig) {
        throw const FormatException('Corrupt ZIP local file header');
      }
      final localNameLen = data.getUint16(
        localHeaderOffset + 26,
        Endian.little,
      );
      final localExtraLen = data.getUint16(
        localHeaderOffset + 28,
        Endian.little,
      );
      final dataStart = localHeaderOffset + 30 + localNameLen + localExtraLen;
      final dataEnd = dataStart + compressedSize;
      if (dataEnd > bytes.length) {
        throw const FormatException('Truncated ZIP entry payload');
      }
      final remaining = _maxTotalBytes - totalWritten;
      if (uncompressedSize < 0 ||
          uncompressedSize > remaining ||
          compressedSize > _maxArchiveBytes) {
        throw const FormatException('ZIP archive exceeds maximum size limit');
      }

      final compressedSlice = bytes.sublist(dataStart, dataEnd);
      final List<int> content;
      if (compression == 0) {
        if (compressedSlice.length > remaining) {
          throw const FormatException('ZIP archive exceeds maximum size limit');
        }
        content = compressedSlice;
      } else if (compression == 8) {
        content = _inflateLimited(compressedSlice, remaining);
      } else {
        throw FormatException(
          'Unsupported ZIP compression method ($compression) for $entryName',
        );
      }

      totalWritten += content.length;
      if (totalWritten > _maxTotalBytes) {
        throw const FormatException('ZIP archive exceeds maximum size limit');
      }

      final outFile = File(outPath);
      await outFile.parent.create(recursive: true);
      await outFile.writeAsBytes(content, flush: true);
    }
  }

  static Uint8List _inflateLimited(List<int> compressed, int maxBytes) {
    final sink = _LimitedBytesSink(maxBytes);
    try {
      final input = ZLibDecoder(raw: true).startChunkedConversion(sink);
      input.add(compressed);
      input.close();
    } catch (_) {
      throw const FormatException('ZIP archive exceeds maximum size limit');
    }
    return sink.takeBytes();
  }

  static int _findEndOfCentralDirectory(Uint8List bytes, ByteData data) {
    if (bytes.length < 22) return -1;
    final minOffset = (bytes.length - 65557).clamp(0, bytes.length - 22);
    for (var i = bytes.length - 22; i >= minOffset; i--) {
      if (data.getUint32(i, Endian.little) == _endOfCentralDirSig) {
        return i;
      }
    }
    return -1;
  }
}

class _LimitedBytesSink implements Sink<List<int>> {
  _LimitedBytesSink(this.limit);

  final int limit;
  final BytesBuilder _builder = BytesBuilder(copy: false);
  int _length = 0;

  @override
  void add(List<int> chunk) {
    _length += chunk.length;
    if (_length > limit) {
      throw const FormatException('ZIP archive exceeds maximum size limit');
    }
    _builder.add(chunk);
  }

  @override
  void close() {}

  Uint8List takeBytes() => _builder.takeBytes();
}
