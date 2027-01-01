import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';

import 'bridge/generated/api/archive_api.dart' as archive_bridge;

class DocxConversionResult {
  const DocxConversionResult({
    required this.markdown,
    required this.blockCount,
  });

  final String markdown;
  final int blockCount;
}

/// Converts a `.docx` document (OOXML `word/document.xml`) into readable
/// Markdown for preview and vault import. Archive safety, XML parsing and
/// Markdown generation run in the Rust core.
class DocxConverter {
  DocxConverter._();

  static const int _maxDocxBytes = 50 * 1024 * 1024;

  static DocxConversionResult convertBytes(List<int> bytes) {
    if (bytes.isEmpty) {
      throw const FormatException('Empty DOCX file');
    }
    if (bytes.length > _maxDocxBytes) {
      throw const FormatException('DOCX file exceeds 50 MB limit');
    }
    try {
      final result = archive_bridge.docxConvertBytes(bytes: bytes);
      return DocxConversionResult(
        markdown: result.markdown,
        blockCount: result.blockCount,
      );
    } on AnyhowException catch (error) {
      throw FormatException(error.message);
    }
  }

  /// Preferred async path for UI callers: parsing runs on the Rust worker
  /// pool so large DOCX files never block the Flutter isolate.
  static Future<DocxConversionResult> convertBytesAsync(List<int> bytes) async {
    if (bytes.isEmpty) {
      throw const FormatException('Empty DOCX file');
    }
    if (bytes.length > _maxDocxBytes) {
      throw const FormatException('DOCX file exceeds 50 MB limit');
    }
    try {
      final result = await archive_bridge.docxConvertBytesAsync(bytes: bytes);
      return DocxConversionResult(
        markdown: result.markdown,
        blockCount: result.blockCount,
      );
    } on AnyhowException catch (error) {
      throw FormatException(error.message);
    }
  }
}
