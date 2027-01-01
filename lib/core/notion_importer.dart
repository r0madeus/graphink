import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';

import 'bridge/generated/api/archive_api.dart' as archive_bridge;
import 'locus_core.dart';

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
/// Archive validation, path sanitization, UUID stripping and extraction run in
/// the Rust core; extracted files form a new local vault folder.
class NotionImporter {
  NotionImporter._();

  static Future<NotionImportResult> importZip({
    required String zipPath,
    required String parentDir,
    String? folderName,
  }) async {
    if (!LocusCore.isInitialized) {
      await LocusCore.ensureInitialized();
    }
    try {
      final result = await archive_bridge.notionImportZip(
        zipPath: zipPath,
        parentDir: parentDir,
        folderName: folderName,
      );
      return NotionImportResult(
        vaultPath: result.vaultPath,
        fileCount: result.fileCount,
        noteCount: result.noteCount,
      );
    } on AnyhowException catch (error) {
      throw FormatException(error.message);
    }
  }
}
