import 'package:path/path.dart' as p;

/// Shared file-format metadata and helpers for the modular viewers.
class LocusFileFormats {
  LocusFileFormats._();

  static const Set<String> plainText = <String>{
    '.txt',
    '.log',
    '.json',
    '.yaml',
    '.yml',
    '.xml',
    '.html',
    '.htm',
    '.css',
    '.js',
    '.ts',
    '.ini',
    '.conf',
  };

  static const Set<String> structuredPreview = <String>{
    '.json',
    '.yaml',
    '.yml',
    '.xml',
    '.html',
    '.htm',
  };

  static const Set<String> markdownLike = <String>{
    '.txt',
    '.md',
    '.markdown',
    '.json',
    '.yaml',
    '.yml',
    '.xml',
  };

  static const Set<String> rasterImage = <String>{
    '.png',
    '.jpg',
    '.jpeg',
    '.webp',
    '.gif',
    '.bmp',
    '.heic',
    '.heif',
  };

  static String extensionOf(String path) => p.extension(path).toLowerCase();

  static String describeExtension(String path) {
    final ext = extensionOf(path);
    if (ext.isEmpty) return 'File';
    return '${ext.substring(1).toUpperCase()} file';
  }

  static String formatBytes(int bytes) {
    if (bytes < 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    const units = <String>['KB', 'MB', 'GB', 'TB'];
    var value = bytes / 1024;
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    final fixed = value >= 10 || value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1);
    return '$fixed ${units[unit]}';
  }

  static String languageLabel(String path) {
    final ext = extensionOf(path);
    return switch (ext) {
      '.json' => 'json',
      '.yaml' || '.yml' => 'yaml',
      '.xml' => 'xml',
      '.html' || '.htm' => 'html',
      '.txt' || '.log' => 'text',
      _ => ext.replaceFirst('.', ''),
    };
  }
}
