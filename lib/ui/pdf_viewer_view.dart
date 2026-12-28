import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../core/file_viewer_registry.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'media_player_view.dart';

/// Registers all built-in modular file viewers (PDF, audio, video) with
/// [FileViewerRegistry].
void registerBuiltInFileViewers([FileViewerRegistry? registry]) {
  final target = registry ?? FileViewerRegistry.instance;
  target.register(
    FileViewerRegistration(
      id: 'builtin.pdf',
      label: 'PDF Viewer',
      icon: LucideIcons.fileText,
      extensions: const <String>{'.pdf'},
      builder: (context, controller, relativePath, fragment) => PdfViewerView(
        controller: controller,
        relativePath: relativePath,
        initialPage: PdfViewerView.parsePageFragment(fragment),
      ),
    ),
  );
  registerMediaFileViewers(target);
}

/// In-vault modular PDF viewer supporting page rendering (Android native
/// `PdfRenderer`, Linux `pdftoppm`), selectable text extraction, `#page=N`
/// deep-linking, and 1-click page citation (`[[file.pdf#page=N]]`).
class PdfViewerView extends StatefulWidget {
  const PdfViewerView({
    required this.controller,
    required this.relativePath,
    this.initialPage = 1,
    super.key,
  });

  final WorkspaceController controller;
  final String relativePath;
  final int initialPage;

  /// Parses `page=14` or `14` from a wikilink fragment.
  static int parsePageFragment(String? fragment) {
    if (fragment == null || fragment.trim().isEmpty) return 1;
    final clean = fragment.trim();
    final m = RegExp(r'(?:page=)?(\d+)', caseSensitive: false).firstMatch(clean);
    if (m == null) return 1;
    return (int.tryParse(m.group(1) ?? '') ?? 1).clamp(1, 99999);
  }

  @override
  State<PdfViewerView> createState() => _PdfViewerViewState();
}

class _PdfViewerViewState extends State<PdfViewerView> {
  static const MethodChannel _androidPdfChannel = MethodChannel(
    'com.r0madeus.graphink/pdf_renderer',
  );

  int _pageCount = 1;
  int _currentPage = 1;
  double _zoom = 1.0;
  bool _loading = true;
  String? _error;
  Uint8List? _renderedPageBytes;
  String _extractedText = '';
  bool _showTextPanel = false;

  File get _pdfFile {
    final root = widget.controller.snapshot.rootPath;
    if (p.isAbsolute(widget.relativePath)) {
      return File(widget.relativePath);
    }
    return File(p.join(root, widget.relativePath));
  }

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(1, 99999);
    unawaited(_loadDocument());
  }

  @override
  void didUpdateWidget(covariant PdfViewerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.relativePath != widget.relativePath) {
      _currentPage = widget.initialPage.clamp(1, 99999);
      unawaited(_loadDocument());
    } else if (oldWidget.initialPage != widget.initialPage) {
      unawaited(_goToPage(widget.initialPage));
    }
  }

  Future<void> _loadDocument() async {
    setState(() {
      _loading = true;
      _error = null;
      _renderedPageBytes = null;
      _extractedText = '';
    });
    final file = _pdfFile;
    if (!file.existsSync()) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'PDF file not found: ${widget.relativePath}';
        });
      }
      return;
    }

    final count = await _detectPageCount(file);
    if (!mounted) return;
    _pageCount = count.clamp(1, 99999);
    _currentPage = _currentPage.clamp(1, _pageCount);
    await _renderCurrentPage(file);
  }

  Future<int> _detectPageCount(File file) async {
    if (Platform.isAndroid) {
      try {
        final count = await _androidPdfChannel.invokeMethod<int>(
          'getPageCount',
          <String, dynamic>{'path': file.path},
        );
        if (count != null && count > 0) return count;
      } catch (_) {}
    } else if (Platform.isLinux) {
      try {
        final res = await Process.run('pdfinfo', <String>[file.path]);
        if (res.exitCode == 0) {
          final m = RegExp(r'Pages:\s+(\d+)').firstMatch('${res.stdout}');
          if (m != null) {
            final parsed = int.tryParse(m.group(1) ?? '');
            if (parsed != null && parsed > 0) return parsed;
          }
        }
      } catch (_) {}
    }
    // Pure-Dart fallback: count `/Type /Page` markers (excluding `/Pages`).
    try {
      final bytes = await file.readAsBytes();
      final raw = latin1.decode(bytes, allowInvalid: true);
      final matches = RegExp(r'/Type\s*/Page(?![a-zA-Z])').allMatches(raw);
      if (matches.isNotEmpty) return matches.length;
    } catch (_) {}
    return 1;
  }

  Future<void> _renderCurrentPage(File file) async {
    setState(() => _loading = true);
    Uint8List? pngBytes;
    String text = '';

    if (Platform.isAndroid) {
      try {
        pngBytes = await _androidPdfChannel.invokeMethod<Uint8List>(
          'renderPage',
          <String, dynamic>{
            'path': file.path,
            'pageIndex': _currentPage - 1,
            'widthPx': (1080 * _zoom).round().clamp(600, 2400),
          },
        );
      } catch (_) {}
    } else if (Platform.isLinux) {
      try {
        final tmpPrefix = p.join(
          Directory.systemTemp.path,
          'graphink_pdf_${DateTime.now().microsecondsSinceEpoch}',
        );
        final dpi = (140 * _zoom).round().clamp(96, 280);
        final res = await Process.run('pdftoppm', <String>[
          '-png',
          '-r',
          '$dpi',
          '-f',
          '$_currentPage',
          '-l',
          '$_currentPage',
          '-singlefile',
          file.path,
          tmpPrefix,
        ]);
        final outFile = File('$tmpPrefix.png');
        if (res.exitCode == 0 && outFile.existsSync()) {
          pngBytes = await outFile.readAsBytes();
          try {
            await outFile.delete();
          } catch (_) {}
        }
      } catch (_) {}

      try {
        final txtRes = await Process.run('pdftotext', <String>[
          '-f',
          '$_currentPage',
          '-l',
          '$_currentPage',
          file.path,
          '-',
        ]);
        if (txtRes.exitCode == 0) {
          text = '${txtRes.stdout}'.trim();
        }
      } catch (_) {}
    }

    if (text.isEmpty) {
      text = await _extractBasicPdfText(file);
    }

    if (!mounted) return;
    setState(() {
      _renderedPageBytes = pngBytes;
      _extractedText = text;
      _loading = false;
    });
  }

  Future<String> _extractBasicPdfText(File file) async {
    try {
      final bytes = await file.readAsBytes();
      final raw = latin1.decode(bytes, allowInvalid: true);
      final buf = StringBuffer();
      for (final m in RegExp(r'\(([^()\\]{2,120})\)\s*Tj').allMatches(raw)) {
        buf.writeln(m.group(1));
        if (buf.length > 4000) break;
      }
      return buf.toString().trim();
    } catch (_) {
      return '';
    }
  }

  Future<void> _goToPage(int page) async {
    final target = page.clamp(1, _pageCount);
    if (target == _currentPage && _renderedPageBytes != null) return;
    _currentPage = target;
    await _renderCurrentPage(_pdfFile);
  }

  Future<void> _citeCurrentPage() async {
    final l10n = AppLocalizations.of(context)!;
    final quoteController = TextEditingController();
    final quote = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          '${l10n.pdfCitePage} ($_currentPage)',
          style: AppTheme.heading(size: AppTokens.textSection),
        ),
        content: TextField(
          controller: quoteController,
          autofocus: true,
          maxLines: 4,
          style: AppTheme.ui(size: AppTokens.textMeta),
          decoration: InputDecoration(
            hintText: '[[${widget.relativePath}#page=$_currentPage]]',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(quoteController.text),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    quoteController.dispose();
    if (quote == null || !mounted) return;

    final link = '[[${widget.relativePath}#page=$_currentPage]]';
    final snippet = quote.trim().isEmpty
        ? '\n- $link\n'
        : '\n> ${quote.trim()}\n> — $link\n';

    await Clipboard.setData(ClipboardData(text: snippet.trim()));
    final activeNode = widget.controller.selectedNode;
    if (activeNode != null &&
        activeNode.note != null &&
        !widget.controller.snapshot.isSample) {
      await widget.controller.saveNoteById(
        activeNode.id,
        '${activeNode.note!.rawContent}$snippet',
        exitEditMode: false,
      );
    } else if (!widget.controller.snapshot.isSample) {
      final baseName = p.basenameWithoutExtension(widget.relativePath);
      await widget.controller.createNote(
        title: '$baseName p.$_currentPage',
        folder: 'Inbox',
        initialBody: '# $baseName (p.$_currentPage)\n$snippet',
      );
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.overlay,
          content: Text(
            link,
            style: AppTheme.mono(size: AppTokens.textMeta),
          ),
        ),
      );
    }
  }

  Future<void> _openExternally() async {
    final file = _pdfFile;
    if (!file.existsSync()) return;
    try {
      if (Platform.isLinux) {
        await Process.start('xdg-open', <String>[file.path]);
      } else if (Platform.isWindows) {
        await Process.start('cmd', <String>['/c', 'start', '', file.path]);
      } else if (Platform.isMacOS) {
        await Process.start('open', <String>[file.path]);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fileName = p.basename(widget.relativePath);

    return Container(
      color: AppTokens.canvas,
      child: Column(
        children: [
          // Top PDF toolbar
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
            decoration: BoxDecoration(
              color: AppTokens.surface,
              border: Border(
                bottom: BorderSide(color: AppTokens.border, width: 1),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  LucideIcons.fileText,
                  size: 15,
                  color: AppTokens.accentPrimary,
                ),
                const SizedBox(width: AppTokens.space2),
                Expanded(
                  child: Text(
                    fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.mobileBack,
                  iconSize: 16,
                  onPressed: _currentPage > 1
                      ? () => unawaited(_goToPage(_currentPage - 1))
                      : null,
                  icon: const Icon(LucideIcons.chevronLeft),
                ),
                Text(
                  '$_currentPage / $_pageCount',
                  style: AppTheme.mono(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkSecondary,
                  ),
                ),
                IconButton(
                  tooltip: l10n.mobileForward,
                  iconSize: 16,
                  onPressed: _currentPage < _pageCount
                      ? () => unawaited(_goToPage(_currentPage + 1))
                      : null,
                  icon: const Icon(LucideIcons.chevronRight),
                ),
                IconButton(
                  tooltip: 'Zoom out',
                  iconSize: 15,
                  onPressed: _zoom > 0.75
                      ? () {
                          _zoom = (_zoom - 0.25).clamp(0.75, 2.0);
                          unawaited(_renderCurrentPage(_pdfFile));
                        }
                      : null,
                  icon: const Icon(LucideIcons.zoomOut),
                ),
                IconButton(
                  tooltip: 'Zoom in',
                  iconSize: 15,
                  onPressed: _zoom < 2.0
                      ? () {
                          _zoom = (_zoom + 0.25).clamp(0.75, 2.0);
                          unawaited(_renderCurrentPage(_pdfFile));
                        }
                      : null,
                  icon: const Icon(LucideIcons.zoomIn),
                ),
                IconButton(
                  tooltip: l10n.pdfCitePage,
                  iconSize: 15,
                  onPressed: () => unawaited(_citeCurrentPage()),
                  icon: const Icon(LucideIcons.quote),
                ),
                if (_extractedText.isNotEmpty)
                  IconButton(
                    tooltip: 'Text view',
                    iconSize: 15,
                    onPressed: () =>
                        setState(() => _showTextPanel = !_showTextPanel),
                    icon: Icon(
                      LucideIcons.alignLeft,
                      color: _showTextPanel
                          ? AppTokens.accentPrimary
                          : AppTokens.inkSecondary,
                    ),
                  ),
                if (Platform.isLinux || Platform.isWindows || Platform.isMacOS)
                  IconButton(
                    tooltip: l10n.pdfOpenExternal,
                    iconSize: 15,
                    onPressed: () => unawaited(_openExternally()),
                    icon: const Icon(LucideIcons.externalLink),
                  ),
              ],
            ),
          ),

          // Main page viewport
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppTokens.space6),
                      child: Text(
                        _error!,
                        style: AppTheme.ui(
                          size: AppTokens.textBody,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  )
                : _showTextPanel || _renderedPageBytes == null
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(AppTokens.space4),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 740),
                        child: Container(
                          padding: const EdgeInsets.all(AppTokens.space4),
                          decoration: BoxDecoration(
                            color: AppTokens.surface,
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusMd,
                            ),
                            border: Border.all(color: AppTokens.border),
                          ),
                          child: SelectableText(
                            _extractedText.isNotEmpty
                                ? _extractedText
                                : '$fileName — Page $_currentPage / $_pageCount',
                            style: AppTheme.ui(
                              size: AppTokens.textBody,
                              height: 1.6,
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                : InteractiveViewer(
                    minScale: 0.75,
                    maxScale: 3.5,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppTokens.space4),
                      child: Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusSm,
                          ),
                          child: Image.memory(
                            _renderedPageBytes!,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
