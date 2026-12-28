import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../state/workspace_controller.dart';

/// Builder callback for rendering a non-Markdown vault file inside a workspace
/// tab (for example `.pdf`, `.mp3`, `.mp4`, or `.epub`).
typedef FileViewerBuilder = Widget Function(
  BuildContext context,
  WorkspaceController controller,
  String relativePath,
  String? fragment,
);

/// Optional builder callback for rendering an inline `![[file.ext]]` embed
/// directly inside a Markdown note's reading view.
typedef FileEmbedBuilder = Widget Function(
  BuildContext context,
  WorkspaceController controller,
  String relativePath,
  String absolutePath,
);

/// Describes a modular file viewer registered for one or more file extensions.
class FileViewerRegistration {
  const FileViewerRegistration({
    required this.id,
    required this.label,
    required this.icon,
    required this.extensions,
    required this.builder,
    this.inlineBuilder,
  });

  final String id;
  final String label;
  final IconData icon;

  /// Lowercase extensions with leading dot (e.g. `{'.pdf'}`).
  final Set<String> extensions;
  final FileViewerBuilder builder;

  /// Optional inline embed renderer for `![[file.ext]]` inside Markdown notes.
  final FileEmbedBuilder? inlineBuilder;
}

/// Extension-based modular registry that maps vault file extensions to their
/// workspace tab viewer widgets without hardcoding media formats into the core.
class FileViewerRegistry {
  FileViewerRegistry();

  static final FileViewerRegistry instance = FileViewerRegistry();

  final Map<String, FileViewerRegistration> _byId =
      <String, FileViewerRegistration>{};
  final Map<String, FileViewerRegistration> _byExtension =
      <String, FileViewerRegistration>{};

  void register(FileViewerRegistration registration) {
    _byId[registration.id] = registration;
    for (final raw in registration.extensions) {
      final ext = _normalizeExt(raw);
      if (ext.isNotEmpty) {
        _byExtension[ext] = registration;
      }
    }
  }

  void unregister(String id) {
    final removed = _byId.remove(id);
    if (removed == null) return;
    _byExtension.removeWhere((_, reg) => reg.id == id);
  }

  /// Strips an optional `#fragment` (e.g. `#page=14`) and looks up the viewer
  /// registered for the path's extension.
  FileViewerRegistration? viewerForPath(String relativePath) {
    final clean = stripFragment(relativePath);
    final ext = p.extension(clean).toLowerCase();
    if (ext.isEmpty) return null;
    return _byExtension[ext];
  }

  /// Looks up a registered viewer that also provides an [inlineBuilder] for
  /// `![[file.ext]]` embeds inside Markdown notes.
  FileViewerRegistration? inlineViewerForPath(String relativePath) {
    final reg = viewerForPath(relativePath);
    return reg?.inlineBuilder != null ? reg : null;
  }

  bool canOpen(String relativePath) => viewerForPath(relativePath) != null;

  Set<String> get registeredExtensions =>
      Set<String>.unmodifiable(_byExtension.keys);

  List<FileViewerRegistration> get registrations =>
      List<FileViewerRegistration>.unmodifiable(_byId.values);

  static String stripFragment(String path) {
    final idx = path.indexOf('#');
    return idx >= 0 ? path.substring(0, idx) : path;
  }

  static String? extractFragment(String path) {
    final idx = path.indexOf('#');
    if (idx < 0 || idx + 1 >= path.length) return null;
    return path.substring(idx + 1);
  }

  static String _normalizeExt(String ext) {
    final trimmed = ext.trim().toLowerCase();
    if (trimmed.isEmpty) return '';
    return trimmed.startsWith('.') ? trimmed : '.$trimmed';
  }
}
