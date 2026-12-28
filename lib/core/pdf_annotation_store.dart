import 'vault_state_store.dart';

/// A persisted highlight/annotation rectangle on a PDF page.
///
/// Coordinates are normalized to the rendered page (0..1), so they stay valid
/// across zoom levels, screen sizes and platforms.
class PdfHighlight {
  const PdfHighlight({
    required this.id,
    required this.page,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.createdAtMs,
    this.quote = '',
    this.note = '',
  });

  final String id;
  final int page;
  final double x;
  final double y;
  final double width;
  final double height;
  final String quote;
  final String note;
  final int createdAtMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'page': page,
    'x': x,
    'y': y,
    'w': width,
    'h': height,
    'quote': quote,
    'note': note,
    'createdAtMs': createdAtMs,
  };

  static PdfHighlight? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final page = raw['page'];
    final x = raw['x'];
    final y = raw['y'];
    final w = raw['w'];
    final h = raw['h'];
    final createdAtMs = raw['createdAtMs'];
    if (id is! String || id.trim().isEmpty) return null;
    if (page is! num || page < 1) return null;
    if (x is! num || y is! num || w is! num || h is! num) return null;
    final dx = x.toDouble();
    final dy = y.toDouble();
    final dw = w.toDouble();
    final dh = h.toDouble();
    if (!dx.isFinite || !dy.isFinite || !dw.isFinite || !dh.isFinite) {
      return null;
    }
    if (dw <= 0 || dh <= 0) return null;
    final left = dx.clamp(0.0, 1.0);
    final top = dy.clamp(0.0, 1.0);
    final right = (dx + dw).clamp(0.0, 1.0);
    final bottom = (dy + dh).clamp(0.0, 1.0);
    if (right <= left || bottom <= top) return null;
    return PdfHighlight(
      id: id,
      page: page.round(),
      x: left,
      y: top,
      width: right - left,
      height: bottom - top,
      quote: raw['quote'] is String ? raw['quote'] as String : '',
      note: raw['note'] is String ? raw['note'] as String : '',
      createdAtMs: createdAtMs is num
          ? createdAtMs.round()
          : DateTime.now().millisecondsSinceEpoch,
    );
  }

  PdfHighlight copyWith({String? quote, String? note}) => PdfHighlight(
    id: id,
    page: page,
    x: x,
    y: y,
    width: width,
    height: height,
    quote: quote ?? this.quote,
    note: note ?? this.note,
    createdAtMs: createdAtMs,
  );
}

/// Persists PDF highlights in `<vault>/.locus/pdf-annotations.json`, keyed by
/// the PDF's vault-relative path.
class PdfAnnotationStore {
  const PdfAnnotationStore();

  static const String fileName = 'pdf-annotations.json';

  Future<List<PdfHighlight>> loadHighlights(
    VaultStateStore store,
    String vaultRoot,
    String pdfRelativePath,
  ) async {
    if (vaultRoot.trim().isEmpty || pdfRelativePath.trim().isEmpty) {
      return const <PdfHighlight>[];
    }
    final data = await store.loadMap(vaultRoot, fileName);
    final raw = data[pdfRelativePath];
    if (raw is! List) return const <PdfHighlight>[];
    final out = <PdfHighlight>[];
    for (final item in raw) {
      final parsed = PdfHighlight.tryParse(item);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }

  Future<void> saveHighlights(
    VaultStateStore store,
    String vaultRoot,
    String pdfRelativePath,
    List<PdfHighlight> highlights,
  ) async {
    if (vaultRoot.trim().isEmpty || pdfRelativePath.trim().isEmpty) return;
    final data = await store.loadMap(vaultRoot, fileName);
    data.remove(pdfRelativePath);
    if (highlights.isNotEmpty) {
      data[pdfRelativePath] = highlights
          .map((h) => h.toJson())
          .toList(growable: false);
    }
    await store.saveMap(vaultRoot, fileName, data);
  }
}
