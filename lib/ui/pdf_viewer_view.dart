import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../core/canvas_layout.dart';
import '../core/canvas_model.dart';
import '../core/file_viewer_registry.dart';
import '../core/pdf_annotation_store.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'locus_ui.dart';
import 'file_viewers.dart';
import 'media_player_view.dart';
import 'responsive_utils.dart';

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
  registerExtraFileViewers(target);
}

/// In-vault modular PDF viewer supporting page rendering (Android native
/// `PdfRenderer`, bundled PDFium via `pdfrx` on desktop; Poppler CLI fallback
/// on non-Flatpak Linux), selectable text extraction, `#page=N`
/// deep-linking, 1-click page citation, persistent highlights/annotations and
/// sending highlights to notes.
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
    final m = RegExp(
      r'(?:page=)?(\d+)',
      caseSensitive: false,
    ).firstMatch(clean);
    if (m == null) return 1;
    return (int.tryParse(m.group(1) ?? '') ?? 1).clamp(1, 99999);
  }

  @override
  State<PdfViewerView> createState() => _PdfViewerViewState();
}

class _PdfViewerViewState extends State<PdfViewerView> {
  static const MethodChannel _androidPdfChannel = MethodChannel(
    'com.r0madeus.locus/pdf_renderer',
  );
  static const PdfAnnotationStore _annotationStore = PdfAnnotationStore();

  int _pageCount = 1;
  int _currentPage = 1;
  double _zoom = 1.0;
  bool _loading = true;
  String? _error;
  Uint8List? _renderedPageBytes;
  String _extractedText = '';
  bool _showTextPanel = false;
  double _pageAspect = 1 / 1.414;
  List<PdfHighlight> _highlights = const <PdfHighlight>[];
  bool _highlightMode = false;
  bool _showAnnotationsPanel = false;
  Offset? _dragStart;
  Rect? _draftRect;
  int _renderRequestId = 0;
  PdfDocument? _pdfrxDoc;
  String? _pdfrxPath;

  File get _pdfFile {
    final root = widget.controller.snapshot.rootPath;
    if (p.isAbsolute(widget.relativePath)) {
      return File(widget.relativePath);
    }
    return File(p.join(root, widget.relativePath));
  }

  String get _vaultRoot => widget.controller.snapshot.rootPath;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(1, 99999);
    unawaited(_loadAnnotations());
    unawaited(_loadDocument());
  }

  @override
  void dispose() {
    final doc = _pdfrxDoc;
    _pdfrxDoc = null;
    if (doc != null) {
      unawaited(doc.dispose());
    }
    super.dispose();
  }

  Future<PdfDocument?> _ensurePdfrxDocument(File file) async {
    try {
      if (_pdfrxDoc != null && _pdfrxPath == file.path) return _pdfrxDoc;
      await _pdfrxDoc?.dispose();
      _pdfrxDoc = await PdfDocument.openFile(file.path);
      _pdfrxPath = file.path;
      return _pdfrxDoc;
    } catch (_) {
      return null;
    }
  }

  Future<({Uint8List? png, String text})> _loadWithPdfrx(
    File file,
    int pageNumber,
  ) async {
    try {
      final doc = await _ensurePdfrxDocument(file);
      if (doc == null || pageNumber < 1 || pageNumber > doc.pages.length) {
        return (png: null, text: '');
      }
      final page = doc.pages[pageNumber - 1];
      var text = '';
      try {
        text = (await page.loadStructuredText()).fullText.trim();
      } catch (_) {}
      Uint8List? png;
      try {
        final targetWidth = (1080 * _zoom).round().clamp(600, 2400);
        final aspect = page.width > 0 && page.height > 0
            ? page.height / page.width
            : 1.414;
        final targetHeight = (targetWidth * aspect).round().clamp(1, 5000);
        final image = await page.render(
          x: 0,
          y: 0,
          width: targetWidth,
          height: targetHeight,
          fullWidth: targetWidth.toDouble(),
          fullHeight: targetHeight.toDouble(),
        );
        if (image != null) {
          try {
            final pixels = image.pixels;
            final rgba = Uint8List(pixels.length);
            for (var i = 0; i + 3 < pixels.length; i += 4) {
              rgba[i] = pixels[i + 2];
              rgba[i + 1] = pixels[i + 1];
              rgba[i + 2] = pixels[i];
              rgba[i + 3] = pixels[i + 3];
            }
            final completer = Completer<ui.Image>();
            ui.decodeImageFromPixels(
              rgba,
              image.width,
              image.height,
              ui.PixelFormat.rgba8888,
              completer.complete,
            );
            final uiImage = await completer.future;
            final data = await uiImage.toByteData(
              format: ui.ImageByteFormat.png,
            );
            uiImage.dispose();
            if (data != null) {
              png = data.buffer.asUint8List();
            }
          } finally {
            image.dispose();
          }
        }
      } catch (_) {}
      return (png: png, text: text);
    } catch (_) {
      return (png: null, text: '');
    }
  }

  @override
  void didUpdateWidget(covariant PdfViewerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.relativePath != widget.relativePath) {
      _currentPage = widget.initialPage.clamp(1, 99999);
      _highlights = const <PdfHighlight>[];
      _showAnnotationsPanel = false;
      _highlightMode = false;
      _draftRect = null;
      _dragStart = null;
      unawaited(_loadAnnotations());
      unawaited(_loadDocument());
    } else if (oldWidget.initialPage != widget.initialPage) {
      unawaited(_goToPage(widget.initialPage));
    }
  }

  Future<void> _loadAnnotations() async {
    final root = _vaultRoot;
    if (root.trim().isEmpty) {
      if (mounted) setState(() => _highlights = const <PdfHighlight>[]);
      return;
    }
    try {
      final loaded = await _annotationStore.loadHighlights(
        widget.controller.stateStore,
        root,
        widget.relativePath,
      );
      if (!mounted) return;
      setState(() => _highlights = loaded);
    } catch (_) {
      if (mounted) setState(() => _highlights = const <PdfHighlight>[]);
    }
  }

  Future<void> _persistAnnotations() async {
    if (widget.controller.snapshot.isSample) return;
    final root = _vaultRoot;
    if (root.trim().isEmpty) return;
    await _annotationStore.saveHighlights(
      widget.controller.stateStore,
      root,
      widget.relativePath,
      _highlights,
    );
  }

  Future<void> _loadDocument() async {
    setState(() {
      _loading = true;
      _error = null;
      _renderedPageBytes = null;
      _extractedText = '';
      _highlightMode = false;
      _showAnnotationsPanel = false;
      _draftRect = null;
      _dragStart = null;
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
    }
    // PDFium via pdfrx is bundled in every desktop build and works inside
    // Flatpak without external poppler tools.
    try {
      final doc = await _ensurePdfrxDocument(file);
      if (doc != null && doc.pages.isNotEmpty) return doc.pages.length;
    } catch (_) {}
    if (Platform.isLinux) {
      // Poppler CLI fallback for non-Flatpak Linux builds where it is available.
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

  Future<double?> _aspectForBytes(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final width = frame.image.width;
      final height = frame.image.height;
      frame.image.dispose();
      codec.dispose();
      if (width > 0 && height > 0) return width / height;
    } catch (_) {}
    return null;
  }

  Future<void> _renderCurrentPage(File file) async {
    final requestId = ++_renderRequestId;
    final pageToRender = _currentPage;
    setState(() => _loading = true);
    Uint8List? pngBytes;
    String text = '';

    if (Platform.isAndroid) {
      try {
        pngBytes = await _androidPdfChannel.invokeMethod<Uint8List>(
          'renderPage',
          <String, dynamic>{
            'path': file.path,
            'pageIndex': pageToRender - 1,
            'widthPx': (1080 * _zoom).round().clamp(600, 2400),
          },
        );
      } catch (_) {}
    }

    if (!Platform.isAndroid) {
      // Android uses the native bitmap renderer; desktop platforms use the
      // bundled cross-platform PDFium engine (pdfrx). Flathub builds ship
      // PDFium and cannot rely on host poppler tools.
      final result = await _loadWithPdfrx(file, pageToRender);
      pngBytes ??= result.png;
      text = result.text;

      if (Platform.isLinux) {
        if (pngBytes == null) {
          // Poppler CLI fallback for non-Flatpak Linux builds where present.
          try {
            final tmpPrefix = p.join(
              Directory.systemTemp.path,
              'locus_pdf_${DateTime.now().microsecondsSinceEpoch}',
            );
            final dpi = (140 * _zoom).round().clamp(96, 280);
            final res = await Process.run('pdftoppm', <String>[
              '-png',
              '-r',
              '$dpi',
              '-f',
              '$pageToRender',
              '-l',
              '$pageToRender',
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
        }

        if (text.isEmpty) {
          try {
            final txtRes = await Process.run('pdftotext', <String>[
              '-f',
              '$pageToRender',
              '-l',
              '$pageToRender',
              file.path,
              '-',
            ]);
            if (txtRes.exitCode == 0) {
              text = '${txtRes.stdout}'.trim();
            }
          } catch (_) {}
        }
      }
    }

    if (text.isEmpty && Platform.isAndroid) {
      final result = await _loadWithPdfrx(file, pageToRender);
      text = result.text;
    }
    if (text.isEmpty) {
      text = await _extractBasicPdfText(file);
    }

    if (!mounted || requestId != _renderRequestId) return;
    setState(() {
      _renderedPageBytes = pngBytes;
      _extractedText = text;
      _loading = false;
    });
    if (pngBytes != null) {
      final bytesForAspect = pngBytes;
      unawaited(
        _aspectForBytes(bytesForAspect).then((aspect) {
          if (!mounted ||
              requestId != _renderRequestId ||
              aspect == null ||
              !aspect.isFinite ||
              aspect <= 0 ||
              !identical(_renderedPageBytes, bytesForAspect)) {
            return;
          }
          setState(() => _pageAspect = aspect);
        }),
      );
    }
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

  Future<void> _sendSnippetToNote(String snippet, String message) async {
    await Clipboard.setData(ClipboardData(text: snippet.trim()));
    final controller = widget.controller;
    final activeNode = controller.selectedNode;
    if (activeNode != null &&
        activeNode.note != null &&
        !controller.snapshot.isSample) {
      await controller.saveNoteById(
        activeNode.id,
        '${activeNode.note!.rawContent}$snippet',
        exitEditMode: false,
      );
    } else if (!controller.snapshot.isSample) {
      final baseName = p.basenameWithoutExtension(widget.relativePath);
      await controller.createNote(
        title: '$baseName p.$_currentPage',
        folder: 'Inbox',
        initialBody: '# $baseName (p.$_currentPage)\n$snippet',
      );
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(message, style: AppTheme.ui(size: AppTokens.textMeta)),
      ),
    );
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
    await _sendSnippetToNote(snippet, link);
  }

  Future<void> _sendHighlightToNote(PdfHighlight highlight) async {
    final l10n = AppLocalizations.of(context)!;
    final link = '[[${widget.relativePath}#page=${highlight.page}]]';
    final lines = <String>[];
    final quote = highlight.quote.trim();
    final note = highlight.note.trim();
    if (quote.isNotEmpty) lines.add('> $quote');
    if (note.isNotEmpty) lines.add('> $note');
    lines.add('> — $link');
    final snippet = '\n${lines.join('\n')}\n';
    await _sendSnippetToNote(snippet, '${l10n.pdfHighlightAdded} · $link');
  }

  Future<void> _sendHighlightToCanvas(PdfHighlight highlight) async {
    final l10n = AppLocalizations.of(context)!;
    final root = widget.controller.snapshot.rootPath;
    if (root.trim().isEmpty || widget.controller.snapshot.isSample) return;
    final file = CanvasLayout.boardFile(root);
    final doc = file.existsSync()
        ? CanvasDocument.loadFromFile(file)
        : CanvasDocument();
    final link = '[[${widget.relativePath}#page=${highlight.page}]]';
    final lines = <String>['> ${highlight.quote.trim()}'];
    if (highlight.note.trim().isNotEmpty) {
      lines.add('> ${highlight.note.trim()}');
    }
    lines.add('— $link');
    CanvasLayout.addTextCard(
      doc,
      id: 'pdf_${DateTime.now().microsecondsSinceEpoch}',
      text: lines.join('\n'),
    );
    await doc.saveToFileAsync(file);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(
          l10n.pdfHighlightAddedToCanvas(p.basename(file.path)),
          style: AppTheme.ui(size: AppTokens.textMeta),
        ),
        action: SnackBarAction(
          label: l10n.canvasOpenBoard,
          onPressed: () =>
              widget.controller.requestOpenFile(p.basename(file.path)),
        ),
      ),
    );
  }

  Future<void> _deleteHighlight(PdfHighlight highlight) async {
    setState(() {
      _highlights = _highlights
          .where((h) => h.id != highlight.id)
          .toList(growable: false);
    });
    await _persistAnnotations();
  }

  Future<void> _showHighlightEditor({
    PdfHighlight? existing,
    Rect? rect,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final quoteController = TextEditingController(text: existing?.quote ?? '');
    final noteController = TextEditingController(text: existing?.note ?? '');
    final result = await showDialog<Object?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          existing == null ? l10n.pdfHighlightMode : l10n.pdfHighlights,
          style: AppTheme.heading(size: AppTokens.textSection),
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: quoteController,
                maxLines: 3,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(labelText: l10n.pdfHighlightQuote),
              ),
              const SizedBox(height: AppTokens.space2),
              TextField(
                controller: noteController,
                maxLines: 3,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(labelText: l10n.pdfHighlightNote),
              ),
            ],
          ),
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('delete'),
              child: Text(l10n.pdfHighlightDelete),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext)
                    .pop((quoteController.text, noteController.text)),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      quoteController.dispose();
      noteController.dispose();
    });
    if (!mounted) return;
    if (result == 'delete' && existing != null) {
      await _deleteHighlight(existing);
      return;
    }
    if (result is (String, String)) {
      final quote = result.$1.trim();
      final note = result.$2.trim();
      if (existing != null) {
        setState(() {
          _highlights = _highlights
              .map(
                (h) => h.id == existing.id
                    ? h.copyWith(quote: quote, note: note)
                    : h,
              )
              .toList(growable: false);
        });
      } else if (rect != null) {
        final now = DateTime.now();
        final highlight = PdfHighlight(
          id: 'h${now.microsecondsSinceEpoch}',
          page: _currentPage,
          x: rect.left,
          y: rect.top,
          width: rect.width,
          height: rect.height,
          quote: quote,
          note: note,
          createdAtMs: now.millisecondsSinceEpoch,
        );
        setState(() {
          _highlights = <PdfHighlight>[..._highlights, highlight];
          _highlightMode = false;
          _draftRect = null;
          _dragStart = null;
        });
      }
      await _persistAnnotations();
      return;
    }
    if (rect != null) {
      setState(() => _draftRect = null);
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

  Future<void> _showGoToPageDialog(AppLocalizations l10n) async {
    final ctrl = TextEditingController(text: '$_currentPage');
    final target = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.pdfGoToPageTitle),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(hintText: '1 - $_pageCount'),
          onSubmitted: (v) =>
              Navigator.of(dialogContext).pop(int.tryParse(v.trim())),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(int.tryParse(ctrl.text.trim())),
            child: Text(l10n.confirmLabel),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), ctrl.dispose);
    if (target != null && mounted) {
      unawaited(_goToPage(target));
    }
  }

  BoxDecoration _highlightDecoration({required bool draft}) => BoxDecoration(
    color: AppTokens.accentPrimary.withValues(alpha: draft ? 0.16 : 0.24),
    border: Border.all(
      color: AppTokens.accentPrimary.withValues(alpha: draft ? 0.7 : 0.9),
      width: 1.2,
    ),
    borderRadius: BorderRadius.circular(AppTokens.radiusXs - 2),
  );

  Widget _buildPageCanvas(
    AppLocalizations l10n,
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final available = constraints.maxWidth - AppTokens.space8;
    final width = math.min(math.max(available, 120.0), 900.0) * _zoom;
    final height = width / _pageAspect;
    final pageHighlights = _highlights
        .where((h) => h.page == _currentPage)
        .toList(growable: false);

    Widget pageStack = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle),
        boxShadow: AppTheme.floatingShadow(),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Image.memory(
                _renderedPageBytes!,
                fit: BoxFit.fill,
                gaplessPlayback: true,
              ),
            ),
            for (final highlight in pageHighlights)
              Positioned(
                left: highlight.x * width,
                top: highlight.y * height,
                width: math.max(4, highlight.width * width),
                height: math.max(4, highlight.height * height),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _highlightMode
                      ? null
                      : () => unawaited(
                          _showHighlightEditor(existing: highlight),
                        ),
                  child: DecoratedBox(
                    decoration: _highlightDecoration(draft: false),
                  ),
                ),
              ),
            if (_draftRect != null)
              Positioned(
                left: _draftRect!.left * width,
                top: _draftRect!.top * height,
                width: math.max(2, _draftRect!.width * width),
                height: math.max(2, _draftRect!.height * height),
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: _highlightDecoration(draft: true),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (!_highlightMode) return Center(child: pageStack);

    Offset normalize(Offset local) => Offset(
      (local.dx / width).clamp(0.0, 1.0),
      (local.dy / height).clamp(0.0, 1.0),
    );

    return Center(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (details) {
          final start = normalize(details.localPosition);
          setState(() {
            _dragStart = start;
            _draftRect = null;
          });
        },
        onPanUpdate: (details) {
          final start = _dragStart;
          if (start == null) return;
          final current = normalize(details.localPosition);
          setState(() {
            _draftRect = Rect.fromPoints(start, current);
          });
        },
        onPanEnd: (_) {
          final rect = _draftRect;
          _dragStart = null;
          if (rect != null && rect.width > 0.01 && rect.height > 0.01) {
            unawaited(_showHighlightEditor(rect: rect));
          } else {
            setState(() => _draftRect = null);
          }
        },
        onPanCancel: () {
          setState(() {
            _dragStart = null;
            _draftRect = null;
          });
        },
        child: pageStack,
      ),
    );
  }

  Widget _buildAnnotationsPanel(AppLocalizations l10n, bool touch) {
    final highlights = <PdfHighlight>[..._highlights]
      ..sort((a, b) {
        final byPage = a.page.compareTo(b.page);
        if (byPage != 0) return byPage;
        return a.y.compareTo(b.y);
      });
    if (highlights.isEmpty) {
      return LocusEmptyState(
        icon: LucideIcons.highlighter,
        title: l10n.pdfNoHighlights,
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(AppTokens.space4),
      itemCount: highlights.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppTokens.space3),
      itemBuilder: (context, index) {
        final highlight = highlights[index];
        final quote = highlight.quote.trim();
        final note = highlight.note.trim();
        return Container(
          padding: const EdgeInsets.all(AppTokens.space3),
          decoration: BoxDecoration(
            color: AppTokens.surface,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(color: AppTokens.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Material(
                    color: AppTokens.signalRec.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: () {
                        setState(() => _showAnnotationsPanel = false);
                        unawaited(_goToPage(highlight.page));
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space2,
                          vertical: AppTokens.space1,
                        ),
                        child: Text(
                          l10n.pdfHighlightGoToPage(highlight.page),
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            weight: FontWeight.w600,
                            color: AppTokens.signalRec,
                            tabular: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  LocusIconButton(
                    tooltip: l10n.pdfHighlightDelete,
                    icon: LucideIcons.trash2,
                    compact: true,
                    onPressed: () => unawaited(_deleteHighlight(highlight)),
                  ),
                ],
              ),
              if (quote.isNotEmpty) ...[
                const SizedBox(height: AppTokens.space2),
                Text(
                  quote,
                  style: AppTheme.ui(size: AppTokens.textBody, height: 1.45),
                ),
              ],
              if (note.isNotEmpty) ...[
                const SizedBox(height: AppTokens.space1),
                Text(
                  note,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkSecondary,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: AppTokens.space2),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () => unawaited(_sendHighlightToNote(highlight)),
                    icon: const Icon(
                      LucideIcons.upload,
                      size: AppTokens.iconXs,
                    ),
                    label: Text(l10n.pdfHighlightSendToNote),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        unawaited(_sendHighlightToCanvas(highlight)),
                    icon: const Icon(
                      LucideIcons.layoutDashboard,
                      size: AppTokens.iconXs,
                    ),
                    label: Text(l10n.pdfHighlightSendToCanvas),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        unawaited(_showHighlightEditor(existing: highlight)),
                    icon: const Icon(
                      LucideIcons.pencil,
                      size: AppTokens.iconXs,
                    ),
                    label: Text(l10n.edit),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fileName = p.basename(widget.relativePath);
    final touch = isTouchLayout(context);

    Widget toolbarAction({
      required IconData icon,
      required String tooltip,
      VoidCallback? onPressed,
      bool active = false,
    }) {
      return LocusIconButton(
        icon: icon,
        tooltip: tooltip,
        onPressed: onPressed,
        active: active,
      );
    }

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          if (_currentPage > 1) unawaited(_goToPage(_currentPage - 1));
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          if (_currentPage < _pageCount) unawaited(_goToPage(_currentPage + 1));
        },
      },
      child: Focus(
        child: Container(
          color: AppTokens.canvas,
          child: Column(
            children: [
              // Top PDF toolbar (horizontally scrollable on narrow screens).
              Container(
                height: touch
                    ? AppTokens.mobileTopBarHeight
                    : AppTokens.topBarHeight,
                decoration: BoxDecoration(
                  color: AppTokens.surface,
                  border: Border(
                    bottom: BorderSide(
                      color: AppTokens.borderSubtle,
                      width: 0.75,
                    ),
                  ),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(
                    horizontal: touch ? AppTokens.space3 : AppTokens.space4,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.fileText,
                        size: AppTokens.iconSm,
                        color: AppTokens.accentPrimary,
                      ),
                      const SizedBox(width: AppTokens.space2),
                      SizedBox(
                        width: touch ? 110 : 220,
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
                      toolbarAction(
                        icon: LucideIcons.chevronLeft,
                        tooltip: l10n.mobileBack,
                        onPressed: _currentPage > 1
                            ? () => unawaited(_goToPage(_currentPage - 1))
                            : null,
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                        hoverColor: AppTokens.hoverBg,
                        onTap: () => unawaited(_showGoToPageDialog(l10n)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppTokens.space2,
                            vertical: AppTokens.space1,
                          ),
                          child: Text(
                            '$_currentPage / $_pageCount',
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              weight: FontWeight.w600,
                              color: AppTokens.inkSecondary,
                              tabular: true,
                            ),
                          ),
                        ),
                      ),
                      toolbarAction(
                        icon: LucideIcons.chevronRight,
                        tooltip: l10n.mobileForward,
                        onPressed: _currentPage < _pageCount
                            ? () => unawaited(_goToPage(_currentPage + 1))
                            : null,
                      ),
                      toolbarAction(
                        icon: LucideIcons.zoomOut,
                        tooltip: l10n.pdfZoomOut,
                        onPressed: _zoom > 0.75
                            ? () {
                                setState(() {
                                  _zoom = (_zoom - 0.25).clamp(0.75, 2.0);
                                });
                                unawaited(_renderCurrentPage(_pdfFile));
                              }
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space1,
                        ),
                        child: Text(
                          '${(_zoom * 100).round()}%',
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            weight: FontWeight.w600,
                            color: AppTokens.inkSecondary,
                            tabular: true,
                          ),
                        ),
                      ),
                      toolbarAction(
                        icon: LucideIcons.zoomIn,
                        tooltip: l10n.pdfZoomIn,
                        onPressed: _zoom < 2.0
                            ? () {
                                setState(() {
                                  _zoom = (_zoom + 0.25).clamp(0.75, 2.0);
                                });
                                unawaited(_renderCurrentPage(_pdfFile));
                              }
                            : null,
                      ),
                      toolbarAction(
                        icon: LucideIcons.highlighter,
                        tooltip: l10n.pdfHighlightMode,
                        active: _highlightMode,
                        onPressed: () {
                          setState(() {
                            _highlightMode = !_highlightMode;
                            _draftRect = null;
                            _dragStart = null;
                          });
                        },
                      ),
                      toolbarAction(
                        icon: LucideIcons.list,
                        tooltip: l10n.pdfHighlights,
                        active: _showAnnotationsPanel,
                        onPressed: () {
                          setState(() {
                            _showAnnotationsPanel = !_showAnnotationsPanel;
                            _draftRect = null;
                            _dragStart = null;
                          });
                        },
                      ),
                      if (_highlights.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(
                            right: AppTokens.space1,
                          ),
                          child: LocusBadge(
                            label: '${_highlights.length}',
                            accent: true,
                          ),
                        ),
                      toolbarAction(
                        icon: LucideIcons.quote,
                        tooltip: l10n.pdfCitePage,
                        onPressed: () => unawaited(_citeCurrentPage()),
                      ),
                      if (_extractedText.isNotEmpty)
                        toolbarAction(
                          icon: LucideIcons.alignLeft,
                          tooltip: l10n.pdfTextView,
                          active: _showTextPanel,
                          onPressed: () =>
                              setState(() => _showTextPanel = !_showTextPanel),
                        ),
                      if (Platform.isLinux ||
                          Platform.isWindows ||
                          Platform.isMacOS)
                        toolbarAction(
                          icon: LucideIcons.externalLink,
                          tooltip: l10n.pdfOpenExternal,
                          onPressed: () => unawaited(_openExternally()),
                        ),
                    ],
                  ),
                ),
              ),
              if (_loading && _renderedPageBytes != null)
                LinearProgressIndicator(
                  minHeight: 2,
                  color: AppTokens.accentPrimary,
                  backgroundColor: AppTokens.surface,
                ),
              if (_highlightMode)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space4,
                    vertical: AppTokens.space1 + 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTokens.activeBg,
                    border: Border(
                      bottom: BorderSide(
                        color: AppTokens.accentPrimary.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                  child: Text(
                    l10n.pdfHighlightModeHint,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w500,
                      color: AppTokens.accentPrimary,
                    ),
                  ),
                ),
              // Main page viewport + optional side-by-side annotations panel.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, viewportConstraints) {
                    final sideBySide =
                        _showAnnotationsPanel &&
                        viewportConstraints.maxWidth >= 720;

                    Widget mainViewport;
                    if (_loading && _renderedPageBytes == null) {
                      mainViewport = const Center(
                        child: CircularProgressIndicator(),
                      );
                    } else if (_error != null) {
                      mainViewport = LocusEmptyState(
                        icon: LucideIcons.fileWarning,
                        title: _error!,
                        isError: true,
                      );
                    } else if (_showAnnotationsPanel && !sideBySide) {
                      mainViewport = _buildAnnotationsPanel(l10n, touch);
                    } else if (_showTextPanel || _renderedPageBytes == null) {
                      mainViewport = SingleChildScrollView(
                        padding: const EdgeInsets.all(AppTokens.space5),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 740),
                            child: Container(
                              padding: const EdgeInsets.all(AppTokens.space5),
                              decoration: BoxDecoration(
                                color: AppTokens.surface,
                                borderRadius: BorderRadius.circular(
                                  AppTokens.radiusMd,
                                ),
                                border: Border.all(
                                  color: AppTokens.borderSubtle,
                                ),
                                boxShadow: AppTheme.floatingShadow(),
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
                      );
                    } else {
                      mainViewport = InteractiveViewer(
                        minScale: 0.75,
                        maxScale: 3.5,
                        panEnabled: !_highlightMode,
                        scaleEnabled: !_highlightMode,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(AppTokens.space4),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minWidth:
                                    viewportConstraints.maxWidth -
                                    (sideBySide ? 300 : 0) -
                                    AppTokens.space8,
                              ),
                              child: _buildPageCanvas(
                                l10n,
                                context,
                                viewportConstraints,
                              ),
                            ),
                          ),
                        ),
                      );
                    }

                    if (!sideBySide) return mainViewport;
                    return Row(
                      children: [
                        Expanded(child: mainViewport),
                        Container(
                          width: 300,
                          decoration: BoxDecoration(
                            color: AppTokens.surface,
                            border: Border(
                              left: BorderSide(
                                color: AppTokens.borderSubtle,
                                width: 0.75,
                              ),
                            ),
                          ),
                          child: _buildAnnotationsPanel(l10n, touch),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
