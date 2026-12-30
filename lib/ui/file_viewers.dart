import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/csv_table.dart';
import '../core/docx_converter.dart';
import '../core/file_formats.dart';
import '../core/file_viewer_registry.dart';
import '../core/heic_converter.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'base_view.dart';
import 'canvas_board.dart';
import 'locus_ui.dart';
import 'sketch_view.dart';

/// Registers the K23 priority format viewers: plain/structured text, SVG, CSV
/// (with `.base` conversion), HEIC fallback and read-only DOCX preview.
void registerExtraFileViewers([FileViewerRegistry? registry]) {
  final target = registry ?? FileViewerRegistry.instance;
  target.register(
    FileViewerRegistration(
      id: 'builtin.plainText',
      label: 'Text Viewer',
      icon: LucideIcons.fileText,
      extensions: LocusFileFormats.plainText,
      builder: (context, controller, relativePath, fragment) =>
          PlainTextViewer(controller: controller, relativePath: relativePath),
    ),
  );
  target.register(
    FileViewerRegistration(
      id: 'builtin.svg',
      label: 'SVG Viewer',
      icon: LucideIcons.image,
      extensions: const <String>{'.svg'},
      builder: (context, controller, relativePath, fragment) =>
          SvgFileViewer(controller: controller, relativePath: relativePath),
      inlineBuilder: (context, controller, relativePath, absolutePath) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: AppTokens.space2),
          child: SvgPicture.file(
            File(absolutePath),
            fit: BoxFit.contain,
            placeholderBuilder: (_) => const SizedBox(height: 80),
          ),
        );
      },
    ),
  );
  target.register(
    FileViewerRegistration(
      id: 'builtin.csv',
      label: 'CSV Table',
      icon: LucideIcons.table2,
      extensions: const <String>{'.csv', '.tsv'},
      builder: (context, controller, relativePath, fragment) =>
          CsvFileViewer(controller: controller, relativePath: relativePath),
    ),
  );
  target.register(
    FileViewerRegistration(
      id: 'builtin.heic',
      label: 'HEIC Image',
      icon: LucideIcons.image,
      extensions: const <String>{'.heic', '.heif'},
      builder: (context, controller, relativePath, fragment) =>
          HeicFileViewer(controller: controller, relativePath: relativePath),
    ),
  );
  target.register(
    FileViewerRegistration(
      id: 'builtin.baseFile',
      label: 'Bases',
      icon: LucideIcons.database,
      extensions: const <String>{'.base'},
      builder: (context, controller, relativePath, fragment) =>
          BasesWorkspaceView(
            controller: controller,
            baseRelativePath: relativePath,
          ),
    ),
  );
  target.register(
    FileViewerRegistration(
      id: 'builtin.excalidraw',
      label: 'Sketch',
      icon: LucideIcons.pencilRuler,
      extensions: const <String>{'.excalidraw'},
      builder: (context, controller, relativePath, fragment) =>
          SketchView(controller: controller, relativePath: relativePath),
    ),
  );
  target.register(
    FileViewerRegistration(
      id: 'builtin.canvasFile',
      label: 'Canvas',
      icon: LucideIcons.layoutDashboard,
      extensions: const <String>{'.canvas'},
      builder: (context, controller, relativePath, fragment) => CanvasBoardView(
        controller: controller,
        canvasRelativePath: relativePath,
      ),
    ),
  );
  target.register(
    FileViewerRegistration(
      id: 'builtin.docx',
      label: 'DOCX Preview',
      icon: LucideIcons.fileType2,
      extensions: const <String>{'.docx'},
      builder: (context, controller, relativePath, fragment) =>
          DocxFileViewer(controller: controller, relativePath: relativePath),
    ),
  );
}

String resolveVaultFilePath(WorkspaceController controller, String path) {
  if (p.isAbsolute(path)) return path;
  final root = controller.snapshot.rootPath;
  if (root.trim().isEmpty) return path;
  return p.join(root, path);
}

Future<void> openPathWithSystem(String absolutePath) async {
  final resolved = p.absolute(absolutePath);
  final file = File(resolved);
  if (!file.existsSync()) return;
  try {
    if (Platform.isLinux) {
      await Process.start(
        'xdg-open',
        <String>[resolved],
        mode: ProcessStartMode.detached,
      );
    } else if (Platform.isWindows) {
      await Process.start(
        'explorer',
        <String>[resolved],
        mode: ProcessStartMode.detached,
      );
    } else if (Platform.isMacOS) {
      await Process.start(
        'open',
        <String>[resolved],
        mode: ProcessStartMode.detached,
      );
    }
  } catch (_) {}
}

Future<void> copyToClipboardWithNotice(
  BuildContext context,
  String text, {
  String? notice,
}) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  final l10n = AppLocalizations.of(context)!;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      backgroundColor: AppTokens.overlay,
      content: Text(
        notice ?? l10n.copyPathDone,
        style: AppTheme.ui(size: AppTokens.textMeta),
      ),
    ),
  );
}

/// Shared header used by the lightweight file viewers.
class FileViewerHeader extends StatelessWidget {
  const FileViewerHeader({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.actions = const <Widget>[],
    super.key,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space4,
        vertical: AppTokens.space2,
      ),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(
          bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: AppTokens.iconSm, color: AppTokens.inkMuted),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    weight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.mono(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppTokens.space2),
          ...actions,
        ],
      ),
    );
  }
}

/// Editable `.txt`/log viewer and read-only `.json`/`.yaml`/`.xml`/`.html`
/// preview sharing one lightweight component.
class PlainTextViewer extends StatefulWidget {
  const PlainTextViewer({
    required this.controller,
    required this.relativePath,
    super.key,
  });

  final WorkspaceController controller;
  final String relativePath;

  @override
  State<PlainTextViewer> createState() => _PlainTextViewerState();
}

class _PlainTextViewerState extends State<PlainTextViewer> {
  final TextEditingController _text = TextEditingController();
  bool _loading = true;
  bool _editing = false;
  bool _htmlPreview = false;
  String? _error;
  String _loaded = '';

  String get _abs =>
      resolveVaultFilePath(widget.controller, widget.relativePath);
  String get _ext => LocusFileFormats.extensionOf(widget.relativePath);
  bool get _allowEdit => _ext == '.txt' || _ext == '.log';
  bool get _isHtml => _ext == '.html' || _ext == '.htm';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant PlainTextViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.relativePath != widget.relativePath) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final file = File(_abs);
      if (!file.existsSync()) {
        throw const FileSystemException('File not found');
      }
      final size = file.lengthSync();
      if (size > 4 * 1024 * 1024) {
        throw const FormatException('File is larger than 4 MB');
      }
      var content = utf8.decode(await file.readAsBytes(), allowMalformed: true);
      if (!_allowEdit && _ext == '.json') {
        try {
          content = const JsonEncoder.withIndent('  ')
              .convert(jsonDecode(content));
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _loaded = content;
        _text.text = content;
        _loading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final content = _text.text;
      final target = File(_abs);
      final temp = File(
        '$_abs.locus_tmp_${DateTime.now().microsecondsSinceEpoch}',
      );
      await temp.writeAsString(content, flush: true);
      if (Platform.isWindows) {
        // Windows rename cannot replace an existing destination: keep a
        // backup until the new file is in place, then delete it.
        final backup = File('$_abs.locus_bak');
        if (await backup.exists()) await backup.delete();
        if (await target.exists()) await target.rename(backup.path);
        try {
          await temp.rename(target.path);
        } catch (_) {
          if (await backup.exists()) await backup.rename(target.path);
          rethrow;
        }
        if (await backup.exists()) await backup.delete();
      } else {
        // POSIX rename atomically replaces the destination.
        await temp.rename(target.path);
      }
      if (!mounted) return;
      setState(() {
        _loaded = content;
        _editing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            l10n.savedLabel,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text('$err', style: AppTheme.ui(size: AppTokens.textMeta)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final file = File(_abs);
    final size = file.existsSync() ? file.lengthSync() : 0;
    final subtitle =
        '${LocusFileFormats.describeExtension(widget.relativePath)} · '
        '${LocusFileFormats.formatBytes(size)}';
    return Column(
      children: [
        FileViewerHeader(
          title: p.basename(widget.relativePath),
          subtitle: subtitle,
          icon: LucideIcons.fileText,
          actions: [
            if (_isHtml && !_editing)
              LocusIconButton(
                tooltip: _htmlPreview ? 'HTML' : l10n.filePreview,
                icon: _htmlPreview ? LucideIcons.code : LucideIcons.eye,
                compact: true,
                onPressed: () => setState(() => _htmlPreview = !_htmlPreview),
              ),
            if (_allowEdit && !_editing)
              LocusIconButton(
                tooltip: l10n.edit,
                icon: LucideIcons.pencil,
                compact: true,
                onPressed: () => setState(() {
                  _editing = true;
                  _text.text = _loaded;
                }),
              ),
            if (_allowEdit && _editing) ...[
              LocusIconButton(
                tooltip: l10n.cancel,
                icon: LucideIcons.x,
                compact: true,
                onPressed: () => setState(() {
                  _editing = false;
                  _text.text = _loaded;
                }),
              ),
              LocusIconButton(
                tooltip: l10n.save,
                icon: LucideIcons.check,
                compact: true,
                onPressed: () => unawaited(_save()),
              ),
            ],
            if (!_editing)
              LocusIconButton(
                tooltip: l10n.copyPathDone,
                icon: LucideIcons.copy,
                compact: true,
                onPressed: () =>
                    unawaited(copyToClipboardWithNotice(context, _loaded)),
              ),
            LocusIconButton(
              tooltip: l10n.fileOpenExternal,
              icon: LucideIcons.externalLink,
              compact: true,
              onPressed: () => unawaited(openPathWithSystem(_abs)),
            ),
          ],
        ),
        Expanded(
          child: _loading
              ? const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 1.5),
                  ),
                )
              : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppTokens.space4),
                    child: Text(
                      _error!,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.signalRec,
                      ),
                    ),
                  ),
                )
              : _editing
              ? Padding(
                  padding: const EdgeInsets.all(AppTokens.space4),
                  child: TextField(
                    controller: _text,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    style: AppTheme.mono(size: AppTokens.textMeta)
                        .copyWith(height: 1.5),
                    decoration: const InputDecoration(border: InputBorder.none),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(AppTokens.space4),
                  child: _isHtml && _htmlPreview
                      ? Container(
                          padding: const EdgeInsets.all(AppTokens.space4),
                          decoration: BoxDecoration(
                            color: AppTokens.surface,
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusMd,
                            ),
                            border: Border.all(color: AppTokens.borderSubtle),
                          ),
                          child: HtmlWidget(_loaded),
                        )
                      : SelectableText(
                          _loaded,
                          style: AppTheme.mono(size: AppTokens.textMeta)
                              .copyWith(height: 1.5),
                        ),
                ),
        ),
      ],
    );
  }
}

class SvgFileViewer extends StatelessWidget {
  const SvgFileViewer({
    required this.controller,
    required this.relativePath,
    super.key,
  });

  final WorkspaceController controller;
  final String relativePath;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final abs = resolveVaultFilePath(controller, relativePath);
    final file = File(abs);
    final size = file.existsSync() ? file.lengthSync() : 0;
    return Column(
      children: [
        FileViewerHeader(
          title: p.basename(relativePath),
          subtitle: 'SVG · ${LocusFileFormats.formatBytes(size)}',
          icon: LucideIcons.image,
          actions: [
            LocusIconButton(
              tooltip: l10n.copyPathDone,
              icon: LucideIcons.copy,
              compact: true,
              onPressed: () =>
                  unawaited(copyToClipboardWithNotice(context, relativePath)),
            ),
            LocusIconButton(
              tooltip: l10n.fileOpenExternal,
              icon: LucideIcons.externalLink,
              compact: true,
              onPressed: () => unawaited(openPathWithSystem(abs)),
            ),
          ],
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.all(AppTokens.space4),
            padding: const EdgeInsets.all(AppTokens.space4),
            decoration: BoxDecoration(
              color: AppTokens.surface,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              border: Border.all(color: AppTokens.borderSubtle),
            ),
            child: file.existsSync()
                ? InteractiveViewer(
                    child: Center(
                      child: SvgPicture.file(file, fit: BoxFit.contain),
                    ),
                  )
                : Center(
                    child: Text(
                      l10n.svgLoadFailed,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class CsvFileViewer extends StatefulWidget {
  const CsvFileViewer({
    required this.controller,
    required this.relativePath,
    super.key,
  });

  final WorkspaceController controller;
  final String relativePath;

  @override
  State<CsvFileViewer> createState() => _CsvFileViewerState();
}

class _CsvFileViewerState extends State<CsvFileViewer> {
  CsvTable? _table;
  String? _error;
  bool _loading = true;
  bool _converting = false;

  String get _abs =>
      resolveVaultFilePath(widget.controller, widget.relativePath);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final file = File(_abs);
      if (!file.existsSync()) {
        throw const FileSystemException('File not found');
      }
      final raw = utf8.decode(await file.readAsBytes(), allowMalformed: true);
      if (!mounted) return;
      setState(() {
        _table = CsvTable.parse(raw);
        _loading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loading = false;
      });
    }
  }

  Future<void> _convertToBase() async {
    final l10n = AppLocalizations.of(context)!;
    if (_converting) return;
    setState(() => _converting = true);
    try {
      final csvFile = File(_abs);
      final table = _table ?? CsvTable.parse(await csvFile.readAsString());
      final folder = p.dirname(widget.relativePath);
      final cleanFolder = folder == '.' ? '' : folder;
      final baseFile = table.writeSiblingBase(
        csvFile,
        folderFilter: cleanFolder,
      );
      if (!mounted) return;
      setState(() => _converting = false);
      final dir = p.posix.dirname(widget.relativePath);
      final relBase = dir == '.' || dir.isEmpty
          ? p.basename(baseFile.path)
          : '$dir/${p.basename(baseFile.path)}';
      if (!widget.controller.snapshot.isSample &&
          widget.controller.snapshot.rootPath.isNotEmpty) {
        widget.controller.requestOpenFile(relBase);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            l10n.csvConvertedBase(p.basename(baseFile.path)),
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
      );
    } catch (err) {
      if (!mounted) return;
      setState(() => _converting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text('$err', style: AppTheme.ui(size: AppTokens.textMeta)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final file = File(_abs);
    final size = file.existsSync() ? file.lengthSync() : 0;
    final table = _table;
    return Column(
      children: [
        FileViewerHeader(
          title: p.basename(widget.relativePath),
          subtitle:
              '${table == null ? 'CSV' : l10n.csvSummary(table.rows.length, table.headers.length)} · '
              '${LocusFileFormats.formatBytes(size)}',
          icon: LucideIcons.table2,
          actions: [
            TextButton.icon(
              onPressed: table == null || _converting
                  ? null
                  : () => unawaited(_convertToBase()),
              icon: const Icon(LucideIcons.database, size: AppTokens.iconXs),
              label: Text(l10n.csvConvertBase),
            ),
            LocusIconButton(
              tooltip: l10n.fileOpenExternal,
              icon: LucideIcons.externalLink,
              compact: true,
              onPressed: () => unawaited(openPathWithSystem(_abs)),
            ),
          ],
        ),
        Expanded(
          child: _loading
              ? const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 1.5),
                  ),
                )
              : _error != null
              ? Center(
                  child: Text(
                    _error!,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.signalRec,
                    ),
                  ),
                )
              : table == null || table.isEmpty
              ? Center(
                  child: Text(
                    l10n.csvEmpty,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                )
              : _buildTable(context, l10n, table),
        ),
      ],
    );
  }

  Widget _buildTable(
    BuildContext context,
    AppLocalizations l10n,
    CsvTable table,
  ) {
    final columns = table.headers.length;
    final shownRows = table.dataRows.take(500).toList(growable: false);
    const cellWidth = 170.0;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (var c = 0; c < columns; c++)
                      Container(
                        width: cellWidth,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space3,
                          vertical: AppTokens.space2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTokens.codeBg,
                          border: Border.all(
                            color: AppTokens.borderSubtle,
                            width: 0.75,
                          ),
                        ),
                        child: Text(
                          table.headers[c],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                for (final row in shownRows)
                  Row(
                    children: [
                      for (var c = 0; c < columns; c++)
                        Container(
                          width: cellWidth,
                          constraints: const BoxConstraints(minHeight: 34),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppTokens.space3,
                            vertical: AppTokens.space2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTokens.surface,
                            border: Border.all(
                              color: AppTokens.borderSubtle,
                              width: 0.75,
                            ),
                          ),
                          child: SelectableText(
                            c < row.length ? row[c] : '',
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              color: AppTokens.inkPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          if (table.dataRows.length > shownRows.length) ...[
            const SizedBox(height: AppTokens.space3),
            Text(
              l10n.csvTruncated(shownRows.length, table.dataRows.length),
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Inline HEIC image that automatically converts to JPEG on decode failure.
class HeicImage extends StatefulWidget {
  const HeicImage({required this.absolutePath, this.height = 200, super.key});

  final String absolutePath;
  final double height;

  @override
  State<HeicImage> createState() => _HeicImageState();
}

class _HeicImageState extends State<HeicImage> {
  String? _convertedPath;
  bool _converting = false;
  bool _failed = false;

  Future<void> _convert() async {
    if (_converting) return;
    setState(() {
      _converting = true;
      _failed = false;
    });
    final converted = await HeicConverter.convertToJpeg(widget.absolutePath);
    if (!mounted) return;
    setState(() {
      _converting = false;
      _convertedPath = converted;
      _failed = converted == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final path = _convertedPath ?? widget.absolutePath;
    return SizedBox(
      height: widget.height,
      child: Center(
        child: _failed
            ? TextButton.icon(
                onPressed: () => unawaited(_convert()),
                icon: const Icon(LucideIcons.image, size: AppTokens.iconXs),
                label: Text(AppLocalizations.of(context)!.heicConvert),
              )
            : Image.file(
                File(path),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) {
                  if (!_converting && _convertedPath == null) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) unawaited(_convert());
                    });
                  }
                  return const SizedBox.shrink();
                },
              ),
      ),
    );
  }
}

/// HEIC viewer with automatic JPEG fallback conversion.
class HeicFileViewer extends StatefulWidget {
  const HeicFileViewer({
    required this.controller,
    required this.relativePath,
    super.key,
  });

  final WorkspaceController controller;
  final String relativePath;

  @override
  State<HeicFileViewer> createState() => _HeicFileViewerState();
}

class _HeicFileViewerState extends State<HeicFileViewer> {
  String? _convertedPath;
  bool _converting = false;
  bool _directFailed = false;
  String? _error;

  String get _abs =>
      resolveVaultFilePath(widget.controller, widget.relativePath);

  Future<void> _convert() async {
    if (_converting) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _converting = true;
      _error = null;
    });
    final converted = await HeicConverter.convertToJpeg(_abs);
    if (!mounted) return;
    setState(() {
      _converting = false;
      _convertedPath = converted;
      _error = converted == null ? l10n.heicConvertFailed : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final file = File(_abs);
    final size = file.existsSync() ? file.lengthSync() : 0;
    final displayPath = _convertedPath ?? _abs;
    return Column(
      children: [
        FileViewerHeader(
          title: p.basename(widget.relativePath),
          subtitle: 'HEIC · ${LocusFileFormats.formatBytes(size)}',
          icon: LucideIcons.image,
          actions: [
            TextButton.icon(
              onPressed: _converting || _convertedPath != null
                  ? null
                  : () => unawaited(_convert()),
              icon: const Icon(LucideIcons.refreshCw, size: AppTokens.iconXs),
              label: Text(_converting ? l10n.heicConverting : l10n.heicConvert),
            ),
            LocusIconButton(
              tooltip: l10n.fileOpenExternal,
              icon: LucideIcons.externalLink,
              compact: true,
              onPressed: () => unawaited(openPathWithSystem(_abs)),
            ),
          ],
        ),
        Expanded(
          child: Center(
            child: _error != null && _convertedPath == null
                ? Padding(
                    padding: const EdgeInsets.all(AppTokens.space4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _error!,
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            color: AppTokens.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: AppTokens.space3),
                        FilledButton(
                          onPressed: () => unawaited(_convert()),
                          child: Text(l10n.heicConvert),
                        ),
                      ],
                    ),
                  )
                : InteractiveViewer(
                    child: _directFailed
                        ? Image.file(
                            File(displayPath),
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => Padding(
                              padding: const EdgeInsets.all(AppTokens.space4),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    l10n.heicConvertFailed,
                                    style: AppTheme.ui(
                                      size: AppTokens.textMeta,
                                      color: AppTokens.inkSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: AppTokens.space3),
                                  FilledButton(
                                    onPressed: () => unawaited(_convert()),
                                    child: Text(l10n.heicConvert),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : Image.file(
                            File(displayPath),
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) {
                              if (!_directFailed) {
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (mounted) {
                                    setState(() => _directFailed = true);
                                  }
                                });
                              }
                              return const SizedBox.shrink();
                            },
                          ),
                  ),
          ),
        ),
      ],
    );
  }
}

class DocxFileViewer extends StatefulWidget {
  const DocxFileViewer({
    required this.controller,
    required this.relativePath,
    super.key,
  });

  final WorkspaceController controller;
  final String relativePath;

  @override
  State<DocxFileViewer> createState() => _DocxFileViewerState();
}

class _DocxFileViewerState extends State<DocxFileViewer> {
  String? _markdown;
  String? _error;
  bool _loading = true;
  bool _importing = false;

  String get _abs =>
      resolveVaultFilePath(widget.controller, widget.relativePath);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final file = File(_abs);
      if (!file.existsSync()) {
        throw const FileSystemException('File not found');
      }
      final result = DocxConverter.convertBytes(await file.readAsBytes());
      if (!mounted) return;
      setState(() {
        _markdown = result.markdown;
        _loading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loading = false;
      });
    }
  }

  Future<void> _importMarkdown() async {
    final l10n = AppLocalizations.of(context)!;
    final markdown = _markdown;
    if (markdown == null || _importing) return;
    setState(() => _importing = true);
    try {
      final dir = p.posix.dirname(widget.relativePath);
      final folder = dir == '.' ? '' : dir;
      final title = p.basenameWithoutExtension(widget.relativePath);
      final id = await widget.controller.createNote(
        title: title,
        folder: folder,
        initialBody: markdown,
        openDrawer: true,
      );
      if (!mounted) return;
      setState(() => _importing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            id == null ? l10n.docxImportFailed : l10n.docxImported,
            style: AppTheme.ui(size: AppTokens.textMeta),
          ),
        ),
      );
    } catch (err) {
      if (!mounted) return;
      setState(() => _importing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text('$err', style: AppTheme.ui(size: AppTokens.textMeta)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final file = File(_abs);
    final size = file.existsSync() ? file.lengthSync() : 0;
    return Column(
      children: [
        FileViewerHeader(
          title: p.basename(widget.relativePath),
          subtitle: 'DOCX · ${LocusFileFormats.formatBytes(size)}',
          icon: LucideIcons.fileType2,
          actions: [
            if (_markdown != null)
              TextButton.icon(
                onPressed: _importing
                    ? null
                    : () => unawaited(_importMarkdown()),
                icon: const Icon(LucideIcons.fileInput, size: AppTokens.iconXs),
                label: Text(l10n.docxImportMarkdown),
              ),
            LocusIconButton(
              tooltip: l10n.fileOpenExternal,
              icon: LucideIcons.externalLink,
              compact: true,
              onPressed: () => unawaited(openPathWithSystem(_abs)),
            ),
          ],
        ),
        Expanded(
          child: _loading
              ? const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 1.5),
                  ),
                )
              : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppTokens.space4),
                    child: Text(
                      _error!,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.signalRec,
                      ),
                    ),
                  ),
                )
              : _markdown == null || _markdown!.trim().isEmpty
              ? Center(
                  child: Text(
                    l10n.docxEmpty,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(AppTokens.space4),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppTokens.space5),
                    decoration: BoxDecoration(
                      color: AppTokens.surface,
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      border: Border.all(color: AppTokens.borderSubtle),
                    ),
                    child: MarkdownBody(
                      data: _markdown!,
                      styleSheet: MarkdownStyleSheet(
                        p: AppTheme.ui(size: AppTokens.textBody, height: 1.6),
                        h1: AppTheme.heading(size: 24),
                        h2: AppTheme.heading(size: 20),
                        h3: AppTheme.heading(size: 17),
                        blockquote: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

/// Generic card shown when no viewer is registered for a file extension.
class UnknownFileCard extends StatelessWidget {
  const UnknownFileCard({
    required this.controller,
    required this.relativePath,
    super.key,
  });

  final WorkspaceController controller;
  final String relativePath;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final abs = resolveVaultFilePath(controller, relativePath);
    final file = File(abs);
    final size = file.existsSync() ? file.lengthSync() : 0;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          margin: const EdgeInsets.all(AppTokens.space4),
          padding: const EdgeInsets.all(AppTokens.space5),
          decoration: BoxDecoration(
            color: AppTokens.surface,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: AppTokens.borderSubtle),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.fileQuestion,
                size: AppTokens.iconLg,
                color: AppTokens.inkMuted,
              ),
              const SizedBox(height: AppTokens.space3),
              Text(
                p.basename(relativePath),
                textAlign: TextAlign.center,
                style: AppTheme.ui(
                  size: AppTokens.textSection,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppTokens.space1),
              Text(
                l10n.unknownFileSubtitle(
                  LocusFileFormats.describeExtension(relativePath),
                  LocusFileFormats.formatBytes(size),
                ),
                textAlign: TextAlign.center,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space4),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: () => unawaited(openPathWithSystem(abs)),
                    icon: const Icon(
                      LucideIcons.externalLink,
                      size: AppTokens.iconSm,
                    ),
                    label: Text(l10n.fileOpenExternal),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => unawaited(
                      copyToClipboardWithNotice(context, relativePath),
                    ),
                    icon: const Icon(LucideIcons.copy, size: AppTokens.iconSm),
                    label: Text(l10n.fileCopyPath),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
