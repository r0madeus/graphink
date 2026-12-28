import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/pdf_annotation_store.dart';
import 'package:locus/core/vault_state_store.dart';
import 'package:path/path.dart' as p;

void main() {
  test('PdfHighlight parses, clamps and rejects invalid entries', () {
    final parsed = PdfHighlight.tryParse({
      'id': 'h1',
      'page': 3,
      'x': 0.8,
      'y': -0.2,
      'w': 0.5,
      'h': 0.4,
      'quote': 'madde 49',
      'note': 'önemli',
      'createdAtMs': 123,
    });
    expect(parsed, isNotNull);
    expect(parsed!.page, 3);
    expect(parsed.x, 0.8);
    expect(parsed.y, 0.0);
    expect(parsed.width, closeTo(0.2, 0.0001));
    expect(parsed.height, closeTo(0.2, 0.0001));
    expect(parsed.quote, 'madde 49');

    expect(PdfHighlight.tryParse({'id': 'h2', 'page': 0}), isNull);
    expect(
      PdfHighlight.tryParse({'id': 'h3', 'page': 1, 'x': 0.5, 'y': 0.5, 'w': 0}),
      isNull,
    );
    expect(PdfHighlight.tryParse('garbage'), isNull);

    final roundTripped = PdfHighlight.tryParse(parsed.toJson());
    expect(roundTripped?.id, parsed.id);
    expect(roundTripped?.x, parsed.x);
    expect(roundTripped?.note, parsed.note);
  });

  test('PdfAnnotationStore persists highlights per PDF in .locus', () async {
    final vault = await Directory.systemTemp.createTemp('locus_pdf_ann_');
    addTearDown(() async {
      if (await vault.exists()) await vault.delete(recursive: true);
    });
    const store = VaultStateStore();
    const annotations = PdfAnnotationStore();

    final highlights = <PdfHighlight>[
      const PdfHighlight(
        id: 'h1',
        page: 1,
        x: 0.1,
        y: 0.2,
        width: 0.3,
        height: 0.05,
        quote: 'alıntı',
        note: '',
        createdAtMs: 100,
      ),
      const PdfHighlight(
        id: 'h2',
        page: 4,
        x: 0.2,
        y: 0.3,
        width: 0.4,
        height: 0.08,
        quote: '',
        note: 'not',
        createdAtMs: 200,
      ),
    ];
    await annotations.saveHighlights(
      store,
      vault.path,
      'Hukuk/Kanun.pdf',
      highlights,
    );
    expect(
      File(p.join(vault.path, '.locus', 'pdf-annotations.json')).existsSync(),
      isTrue,
    );
    final loaded = await annotations.loadHighlights(
      store,
      vault.path,
      'Hukuk/Kanun.pdf',
    );
    expect(loaded.map((h) => h.id), ['h1', 'h2']);
    expect(loaded[1].note, 'not');
    expect(
      await annotations.loadHighlights(store, vault.path, 'Other.pdf'),
      isEmpty,
    );

    // Saving another PDF keeps the first one intact.
    await annotations.saveHighlights(
      store,
      vault.path,
      'Other.pdf',
      const <PdfHighlight>[
        PdfHighlight(
          id: 'o1',
          page: 2,
          x: 0,
          y: 0,
          width: 0.5,
          height: 0.1,
          createdAtMs: 300,
        ),
      ],
    );
    expect(
      (await annotations.loadHighlights(store, vault.path, 'Hukuk/Kanun.pdf'))
          .length,
      2,
    );
    // Clearing a PDF removes only its entry.
    await annotations.saveHighlights(
      store,
      vault.path,
      'Hukuk/Kanun.pdf',
      const <PdfHighlight>[],
    );
    expect(
      await annotations.loadHighlights(store, vault.path, 'Hukuk/Kanun.pdf'),
      isEmpty,
    );
    expect(
      (await annotations.loadHighlights(store, vault.path, 'Other.pdf')).length,
      1,
    );
  });
}
