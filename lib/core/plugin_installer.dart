import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';

import 'bridge/generated/api/archive_api.dart' as archive_bridge;
import 'bridge/generated/api/plugin_api.dart' as plugin_bridge;
import 'locus_core.dart';
import '../state/workspace_controller.dart';

/// ZIP installer for local Locus plugins. Archive validation (zip-slip, size
/// limits, symlink/encryption guards) and extraction run in the Rust core.
class PluginInstaller {
  static const int _maxArchiveBytes = 32 * 1024 * 1024;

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

  /// Extracts [bytes] of a ZIP archive into [targetDir] with shared Rust
  /// zip-slip/size/symlink safeguards.
  static Future<void> extractZipBytes(
    Uint8List bytes,
    Directory targetDir,
  ) async {
    if (!LocusCore.isInitialized) {
      await LocusCore.ensureInitialized();
    }
    try {
      await archive_bridge.pluginExtractZipBytes(
        bytes: bytes,
        targetDir: targetDir.path,
      );
    } on AnyhowException catch (error) {
      throw FormatException(error.message);
    }
  }
}
