import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Best-effort HEIC/HEIF to JPEG conversion used as a viewing and import
/// fallback on platforms whose image decoder cannot show HEIC directly.
class HeicConverter {
  HeicConverter._();

  static const MethodChannel _androidChannel = MethodChannel(
    'com.r0madeus.locus/image_tools',
  );

  static bool isHeicPath(String path) {
    final ext = p.extension(path).toLowerCase();
    return ext == '.heic' || ext == '.heif';
  }

  static String _outputPathFor(String sourcePath) {
    final dir = p.dirname(sourcePath);
    final stem = p.basenameWithoutExtension(sourcePath);
    var candidate = p.join(dir, '$stem.jpg');
    if (!File(candidate).existsSync()) return candidate;
    var counter = 2;
    while (counter < 1000) {
      candidate = p.join(dir, '$stem-$counter.jpg');
      if (!File(candidate).existsSync()) return candidate;
      counter++;
    }
    return p.join(dir, '$stem-converted.jpg');
  }

  /// Converts [sourcePath] to a JPEG sibling and returns its path, or `null`
  /// when no available converter succeeds.
  static Future<String?> convertToJpeg(String sourcePath) async {
    final source = File(sourcePath);
    if (!source.existsSync() || source.lengthSync() == 0) return null;
    final outPath = _outputPathFor(sourcePath);

    if (Platform.isAndroid) {
      try {
        final result = await _androidChannel.invokeMethod<String>(
          'convertHeicToJpeg',
          <String, dynamic>{'path': sourcePath, 'outputPath': outPath},
        );
        if (result != null && result.isNotEmpty && File(result).existsSync()) {
          return result;
        }
      } catch (_) {
        // Fall through to external tool attempts.
      }
    }

    final attempts = <List<String>>[
      if (Platform.isLinux || Platform.isMacOS)
        <String>['magick', sourcePath, '-quality', '90', outPath],
      if (Platform.isLinux || Platform.isMacOS)
        <String>['convert', sourcePath, '-quality', '90', outPath],
      if (Platform.isLinux || Platform.isMacOS)
        <String>['heif-convert', sourcePath, outPath],
      if (Platform.isMacOS)
        <String>['sips', '-s', 'format', 'jpeg', sourcePath, '--out', outPath],
      if (Platform.isLinux || Platform.isMacOS || Platform.isWindows)
        <String>['ffmpeg', '-y', '-i', sourcePath, '-frames:v', '1', outPath],
    ];
    for (final command in attempts) {
      try {
        final result = await Process.run(command.first, command.sublist(1));
        if (result.exitCode == 0 &&
            File(outPath).existsSync() &&
            File(outPath).lengthSync() > 0) {
          return outPath;
        }
      } catch (_) {
        // Try the next tool.
      }
    }
    return null;
  }
}
