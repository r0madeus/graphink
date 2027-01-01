import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/auto_pair.dart';
import 'package:locus/core/canvas_layout.dart';
import 'package:locus/core/canvas_model.dart';
import 'package:locus/core/csv_table.dart';
import 'package:locus/core/docx_converter.dart';
import 'package:locus/core/file_formats.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/note_lock_service.dart';
import 'package:locus/core/sketch_model.dart';
import 'package:locus/core/supertags.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/vault/models.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

NoteDocument _note({
  String id = 'kitap',
  String title = 'Kitap',
  String relativePath = 'Kitap.md',
  String absolutePath = '',
  required String raw,
  List<String> tags = const <String>[],
  Map<String, Object?> frontmatter = const <String, Object?>{},
}) {
  final match = RegExp(r'^---\r?\n[\s\S]*?\r?\n---\r?\n?').firstMatch(raw);
  return NoteDocument(
    id: id,
    title: title,
    relativePath: relativePath,
    absolutePath: absolutePath,
    rawContent: raw,
    body: match == null ? raw : raw.substring(match.end),
    modifiedAt: DateTime(2026, 12, 30),
    tags: tags,
    frontmatter: frontmatter,
  );
}

List<int> _docxBytes() {
  final xml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Ders Notu</w:t></w:r></w:p>
    <w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Kalın</w:t></w:r><w:r><w:t> paragraf</w:t></w:r></w:p>
    <w:p><w:pPr><w:numPr><w:ilvl w:val="0"/></w:numPr></w:pPr><w:r><w:t>Madde bir</w:t></w:r></w:p>
    <w:tbl>
      <w:tr><w:tc><w:p><w:r><w:t>Ad</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Puan</w:t></w:r></w:p></w:tc></w:tr>
      <w:tr><w:tc><w:p><w:r><w:t>Ali</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>90</w:t></w:r></w:p></w:tc></w:tr>
    </w:tbl>
  </w:body>
</w:document>''';
  final archive = Archive();
  final bytes = utf8.encode(xml);
  archive.addFile(ArchiveFile('word/document.xml', bytes.length, bytes));
  return ZipEncoder().encode(archive);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('CSV table', () {
    test('parses quotes, embedded newlines and delimiter detection', () {
      final table = CsvTable.parse(
        '"Ad";"Not"\r\n"Ali";"Satır 1\nSatır ""2"""\r\n"Veli";""\r\n',
      );
      expect(table.headers, ['Ad', 'Not']);
      expect(table.dataRows.length, 2);
      expect(table.dataRows[0][1], 'Satır 1\nSatır "2"');
      expect(table.dataRows[1][1], '');
      expect(table.baseColumns, ['ad', 'not']);
      expect(CsvTable.parse('a\tb\n1\t2').headers, ['a', 'b']);
    });

    test('writes a sibling .base file with derived columns', () {
      final dir = Directory.systemTemp.createTempSync('locus_csv_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final csv = File(p.join(dir.path, 'Notlar.csv'))
        ..writeAsStringSync('Ad, Puan, Ad\nAli,90,x\n');
      final table = CsvTable.parse(csv.readAsStringSync());
      final baseFile = table.writeSiblingBase(csv);
      expect(baseFile.path, endsWith('Notlar.base'));
      expect(baseFile.existsSync(), isTrue);
      final raw = baseFile.readAsStringSync();
      expect(raw, contains('ad'));
      expect(raw, contains('puan'));
      expect(raw, contains('ad_2'));
    });
  });

  group('DOCX converter', () {
    test('extracts headings, bold runs, lists and tables as Markdown', () {
      final res = DocxConverter.convertBytes(_docxBytes());
      expect(res.blockCount, 4);
      expect(res.markdown, contains('# Ders Notu'));
      expect(res.markdown, contains('**Kalın** paragraf'));
      expect(res.markdown, contains('- Madde bir'));
      expect(res.markdown, contains('| Ad | Puan |'));
      expect(res.markdown, contains('| Ali | 90 |'));
    });

    test('rejects non-DOCX bytes clearly', () {
      expect(
        () => DocxConverter.convertBytes(utf8.encode('not a zip')),
        throwsFormatException,
      );
    });
  });

  group('File format helpers', () {
    test('formats sizes and extension descriptions', () {
      expect(LocusFileFormats.formatBytes(512), '512 B');
      expect(LocusFileFormats.formatBytes(2048), '2 KB');
      expect(LocusFileFormats.formatBytes(1536), '1.5 KB');
      expect(LocusFileFormats.describeExtension('a/b/c.SVG'), 'SVG file');
      expect(LocusFileFormats.plainText.contains('.json'), isTrue);
    });
  });

  group('AutoPairFormatter', () {
    TextEditingValue apply(
      AutoPairFormatter formatter,
      String oldText,
      int cursor,
      String inserted,
    ) {
      final oldValue = TextEditingValue(
        text: oldText,
        selection: TextSelection.collapsed(offset: cursor),
      );
      final newText =
          oldText.substring(0, cursor) + inserted + oldText.substring(cursor);
      final newValue = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: cursor + inserted.length),
      );
      return formatter.formatEditUpdate(oldValue, newValue);
    }

    test('wraps openings, skips closers and deletes empty pairs', () {
      final f = AutoPairFormatter();
      final open = apply(f, '', 0, '(');
      expect(open.text, '()');
      expect(open.selection.baseOffset, 1);
      final bracket = apply(f, 'a ', 2, '[');
      expect(bracket.text, 'a []');
      final quote = apply(f, '', 0, '"');
      expect(quote.text, '""');
      expect(quote.selection.baseOffset, 1);
      // Skip over an existing closer.
      final skip = apply(f, '()', 1, ')');
      expect(skip.text, '()');
      expect(skip.selection.baseOffset, 2);
      // Backspace on empty pair deletes both characters.
      final backspaceOld = const TextEditingValue(
        text: '()',
        selection: TextSelection.collapsed(offset: 1),
      );
      // Simulate deleting the opening bracket (old '()' -> ')', selection 0).
      final deleted = f.formatEditUpdate(
        backspaceOld,
        const TextEditingValue(
          text: ')',
          selection: TextSelection.collapsed(offset: 0),
        ),
      );
      expect(deleted.text, '');
      expect(deleted.selection.baseOffset, 0);
      // Emphasis marker inside a word is not auto-paired.
      final word = apply(f, 'abc', 3, '*');
      expect(word.text, 'abc*');
      // Disabled formatter passes through.
      final off = apply(AutoPairFormatter(enabled: false), '', 0, '(');
      expect(off.text, '(');
    });
  });

  group('Supertags', () {
    test(
      'loads defaults, merges vault overrides and computes missing fields',
      () async {
        final dir = Directory.systemTemp.createTempSync('locus_supertags_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final defaults = SupertagService.load(dir.path);
        expect(defaults['kitap'], contains('yazar'));
        expect(defaults['dava'], contains('esas_no'));

        final saved = <String, List<String>>{
          'kitap': ['yazar', 'puan', 'ozel'],
        };
        await SupertagService.save(dir.path, saved);
        final loaded = SupertagService.load(dir.path);
        expect(loaded['kitap'], ['yazar', 'puan', 'ozel']);
        expect(loaded['ders'], isNotEmpty);

        final note = _note(
          raw: '---\nyazar: Orhan Pamuk\n---\n# Kitap\n',
          tags: const ['kitap'],
          frontmatter: const {'yazar': 'Orhan Pamuk'},
        );
        expect(SupertagService.missingFieldsForNote(note, loaded), [
          'puan',
          'ozel',
        ]);
        final updated = SupertagService.applyMissingFields(
          note.rawContent,
          const ['puan'],
        );
        expect(updated, contains('puan:'));
        expect(updated, contains('yazar: Orhan Pamuk'));
      },
    );
  });

  group('NoteLockService', () {
    test('round-trips Markdown and rejects wrong passwords', () async {
      const original =
          '---\ntitle: Özel Günlük\n---\n# Gizli\n\nTürkçe içerik: ğüşıöç.\n';
      final locked = await NoteLockService.lock(original, 'çok-gizli');
      expect(NoteLockService.isLocked(locked), isTrue);
      expect(locked, contains('locus_locked: true'));
      expect(locked, isNot(contains('Gizli')));
      expect(await NoteLockService.unlock(locked, 'çok-gizli'), original);
      await expectLater(
        NoteLockService.unlock(locked, 'yanlis'),
        throwsA(
          isA<NoteLockException>().having(
            (e) => e.wrongPassword,
            'wrongPassword',
            isTrue,
          ),
        ),
      );
      await expectLater(
        NoteLockService.lock(original, ''),
        throwsA(isA<NoteLockException>()),
      );
      // Locking an already locked envelope is a no-op.
      expect(await NoteLockService.lock(locked, 'x'), locked);
    });
  });

  group('Canvas layout', () {
    test('tidies nodes into a non-overlapping grid and grows groups', () {
      final doc = CanvasDocument(
        nodes: [
          CanvasNode(
            id: 'g',
            type: 'group',
            x: 0,
            y: 0,
            width: 300,
            height: 200,
          ),
          CanvasNode(
            id: 'a',
            type: 'text',
            x: 20,
            y: 20,
            width: 100,
            height: 60,
          ),
          CanvasNode(
            id: 'b',
            type: 'text',
            x: 900,
            y: 800,
            width: 120,
            height: 80,
          ),
          CanvasNode(
            id: 'c',
            type: 'text',
            x: 50,
            y: 500,
            width: 140,
            height: 70,
          ),
        ],
      );
      CanvasLayout.tidy(doc, gap: 40, columns: 2);
      final cards = doc.nodes.where((n) => n.type != 'group').toList();
      for (var i = 0; i < cards.length; i++) {
        for (var j = i + 1; j < cards.length; j++) {
          final a = cards[i];
          final b = cards[j];
          final overlapX = a.x < b.x + b.width && b.x < a.x + a.width;
          final overlapY = a.y < b.y + b.height && b.y < a.y + a.height;
          expect(overlapX && overlapY, isFalse);
        }
      }
      final group = doc.nodes.first;
      expect(
        group.x,
        lessThanOrEqualTo(
          cards.map((c) => c.x).reduce((a, b) => a < b ? a : b) - 24,
        ),
      );
      expect(group.width, greaterThan(300));

      final added = CanvasLayout.addTextCard(
        doc,
        id: 'pdf_1',
        text: '> alıntı',
      );
      expect(doc.nodes.contains(added), isTrue);
      expect(
        added.x,
        greaterThan(
          cards.map((c) => c.x + c.width).reduce((a, b) => a > b ? a : b),
        ),
      );
    });
  });

  group('Sketch scene (.excalidraw)', () {
    test('round-trips elements, bound labels, arrows and SVG export', () {
      final scene = SketchScene();
      final a = scene.addNode('rectangle', x: 40, y: 60)..text = 'Dava';
      final b = scene.addNode('ellipse', x: 300, y: 60)..text = 'İtiraz';
      final arrow = scene.connect(a, b);
      expect(arrow, isNotNull);
      expect(scene.elements.where((e) => e.type == 'arrow').length, 1);

      final json = scene.toJsonString();
      final decoded = jsonDecode(json) as Map<String, dynamic>;
      expect(decoded['type'], 'excalidraw');
      expect((decoded['elements'] as List).length, greaterThanOrEqualTo(4));
      final restored = SketchScene.fromJsonString(json);
      expect(restored.elements.where((e) => e.isNode).length, 2);
      expect(
        restored.elements.where((e) => e.isNode).map((e) => e.text),
        containsAll(<String>['Dava', 'İtiraz']),
      );
      expect(restored.elements.where((e) => e.type == 'arrow').length, 1);
      final svg = scene.toSvg();
      expect(svg, startsWith('<svg'));
      expect(svg, contains('Dava'));
      expect(svg, contains('<line'));
      expect(svg, contains('<ellipse'));
    });
  });

  group('Vault note lock integration', () {
    test(
      'locks in place, keeps disk encrypted on save and unlocks in session',
      () async {
        final dir = await Directory.systemTemp.createTemp('locus_lock_');
        addTearDown(() => dir.delete(recursive: true));
        final noteFile = File(p.join(dir.path, 'Gizli.md'));
        const original = '# Gizli\n\nKimse görmesin.\n';
        await noteFile.writeAsString(original);
        final prefs = VaultPreferences(
          fileOverride: File(p.join(dir.path, 'prefs.json')),
        );
        final controller = WorkspaceController(preferences: prefs);
        addTearDown(controller.dispose);
        await controller.openVaultDirectory(dir.path);
        await controller.openNoteByPath('Gizli.md', openDrawer: true);
        final noteId = controller.selectedNode!.note!.id;

        expect(await controller.lockNote(noteId, 'parola-123'), isTrue);
        final diskLocked = await noteFile.readAsString();
        expect(NoteLockService.isLocked(diskLocked), isTrue);
        expect(diskLocked, isNot(contains('Kimse görmesin')));
        expect(
          NoteLockService.isLocked(controller.selectedNode!.note!.rawContent),
          isTrue,
        );

        expect(await controller.unlockNote(noteId, 'parola-123'), isTrue);
        expect(controller.selectedNode!.note!.rawContent, original);
        expect(controller.isNoteUnlocked(noteId), isTrue);

        const edited = '# Gizli\n\nGüncellendi.\n';
        await controller.saveNoteById(noteId, edited);
        final diskAfterEdit = await noteFile.readAsString();
        expect(NoteLockService.isLocked(diskAfterEdit), isTrue);
        expect(diskAfterEdit, isNot(contains('Güncellendi')));
        expect(controller.selectedNode!.note!.rawContent, edited);

        final reloaded = WorkspaceController(preferences: prefs);
        addTearDown(reloaded.dispose);
        await reloaded.openVaultDirectory(dir.path);
        expect(
          NoteLockService.isLocked(reloaded.snapshot.notes.first.rawContent),
          isTrue,
        );
        final reopenedId = reloaded.snapshot.notes.first.id;
        await reloaded.openNoteByPath('Gizli.md', openDrawer: true);
        expect(await reloaded.unlockNote(reopenedId, 'parola-123'), isTrue);
        expect(reloaded.selectedNode!.note!.rawContent, edited);
      },
    );
  });
}
