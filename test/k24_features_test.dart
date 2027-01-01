import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/markdown_table_editor.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/note_composer.dart';
import 'package:locus/core/note_exporter.dart';
import 'package:locus/core/notion_importer.dart';
import 'package:locus/core/spellcheck_service.dart';
import 'package:locus/core/task_reminders.dart';
import 'package:locus/core/text_diff.dart';
import 'package:locus/core/vault_attachment_health.dart';
import 'package:locus/core/vault_replace.dart';
import 'package:locus/vault/models.dart';

NoteDocument _note({
  String id = 'b',
  String title = 'Borclar',
  String relativePath = 'Borclar.md',
  String absolutePath = '',
  required String raw,
}) {
  final body = raw.startsWith('---')
      ? raw.replaceFirst(RegExp(r'^---\n[\s\S]*?\n---\n?'), '')
      : raw;
  return NoteDocument(
    id: id,
    title: title,
    relativePath: relativePath,
    absolutePath: absolutePath,
    rawContent: raw,
    body: body,
    modifiedAt: DateTime(2026, 12, 30),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('MarkdownTableEditor', () {
    test('parses GFM table with alignments and serializes round-trip', () {
      const src = '''
# Baslik

| Kural | Sure | Not |
| :--- | :---: | ---: |
| TBK m. 49 | 10 yil | **onemli** |
| TBK m. 50 | 5 yil | |
''';
      final editor = MarkdownTableEditor.parseAt(src, src.indexOf('| Kural'));
      expect(editor, isNotNull);
      expect(editor!.columnCount, 3);
      expect(editor.rows.length, 2);
      expect(editor.alignments[0], MarkdownTableAlignment.left);
      expect(editor.alignments[1], MarkdownTableAlignment.center);
      expect(editor.alignments[2], MarkdownTableAlignment.right);
      expect(editor.serialize(), contains('| Kural | Sure | Not |'));
      expect(
        editor.serialize(),
        contains('| TBK m. 49 | 10 yil | **onemli** |'),
      );
    });

    test('converts TSV clipboard into a Markdown table', () {
      expect(MarkdownTableEditor.isTableLikeClipboard('a\tb\n1\t2'), isTrue);
      expect(MarkdownTableEditor.isTableLikeClipboard('tek satir'), isFalse);
      final md = MarkdownTableEditor.fromTsv('Ad\tPuan\nAli\t90\nVeli\t80');
      expect(md, contains('| Ad | Puan |'));
      expect(md, contains('| --- | --- |'));
      expect(md, contains('| Ali | 90 |'));
      expect(md, contains('| Veli | 80 |'));
    });

    test('Tab moves between cells and appends a row past the end', () {
      const src = '| A | B |\n| --- | --- |\n| 1 | 2 |\n';
      // Caret inside header cell A.
      final first = MarkdownTableEditor.navigateCell(src, 2);
      expect(first, isNotNull);
      expect(first!.text, src);
      expect(src.substring(first.start, first.end), 'B');
      // From header B -> first data cell.
      final second = MarkdownTableEditor.navigateCell(src, 7);
      expect(src.substring(second!.start, second.end), '1');
      // From last cell -> new empty row appended.
      final appended = MarkdownTableEditor.navigateCell(src, src.indexOf('2'));
      expect(appended, isNotNull);
      expect(appended!.text.trimRight().split('\n').length, 4);
      expect(appended.text, contains('|  |  |'));
      expect(appended.start, appended.end);
      // Shift+Tab goes backwards and returns null at the very first cell.
      final back = MarkdownTableEditor.navigateCell(src, 7, reverse: true);
      expect(src.substring(back!.start, back.end), 'A');
      expect(MarkdownTableEditor.navigateCell(src, 2, reverse: true), isNull);
      // Outside a table nothing is handled.
      expect(MarkdownTableEditor.navigateCell('plain text', 3), isNull);
    });

    test('mutates rows and columns and escapes pipes', () {
      final parsed = MarkdownTableEditor.parseAt(
        '| A | B |\n| --- | --- |\n| 1 | 2 |',
        0,
      )!;
      final withPipe = MarkdownTableEditor(
        header: parsed.header,
        rows: [
          ['a|b', '2'],
        ],
        alignments: parsed.alignments,
        startOffset: parsed.startOffset,
        endOffset: parsed.endOffset,
      );
      expect(withPipe.serialize(), contains(r'a\|b'));
      final addedRow = withPipe.insertRow(1);
      expect(addedRow.rows.length, 2);
      final addedCol = addedRow.insertColumn(2);
      expect(addedCol.columnCount, 3);
      expect(addedCol.serialize(), contains('|  |'));
      expect(
        addedCol.setAlignment(0, MarkdownTableAlignment.center).serialize(),
        contains(':---:'),
      );
      final removed = addedCol.deleteColumn(2).deleteRow(1);
      expect(removed.columnCount, 2);
      expect(removed.rows.length, 1);
    });
  });

  group('VaultReplaceService', () {
    final notes = [
      _note(
        raw: '---\ntags: [hukuk, borclar]\n---\n# Borclar\n\nBorclar hukuku ve borclar davasi. #borclar\n',
      ),
      _note(
        id: 'c',
        title: 'Anayasa',
        relativePath: 'Anayasa.md',
        raw: '# Anayasa\n\nTemel haklar. #anayasa\n',
      ),
    ];

    test('previews text replace with case/whole-word/regex controls', () {
      final preview = VaultReplaceService.previewText(
        notes: notes,
        query: 'borclar',
        replacement: 'alacaklar',
        caseSensitive: false,
        wholeWord: true,
      );
      expect(preview.totalMatches, 5);
      expect(preview.totalNotes, 1);
      expect(preview.notes.first.newContent, contains('alacaklar hukuku'));
      expect(preview.notes.first.changedLineNumbers, isNotEmpty);

      final regex = VaultReplaceService.previewText(
        notes: notes,
        query: r'Borclar (\w+)',
        replacement: r'X $1',
        regex: true,
      );
      expect(regex.notes.first.newContent, contains('X hukuku'));

      final invalid = VaultReplaceService.previewText(
        notes: notes,
        query: '(',
        replacement: 'x',
        regex: true,
      );
      expect(invalid.error, isNotNull);
      expect(invalid.totalMatches, 0);
    });

    test(
      'renames tags in frontmatter, body hashtags and only exact tokens',
      () {
        final preview = VaultReplaceService.previewTagRename(
          notes: notes,
          oldTag: 'borclar',
          newTag: 'alacaklar',
        );
        expect(preview.totalNotes, 1);
        final updated = preview.notes.first.newContent;
        expect(updated, contains('tags: [hukuk, alacaklar]'));
        expect(updated, contains('#alacaklar'));
        // Plain prose word is not rewritten as a tag.
        expect(updated, contains('Borclar hukuku ve borclar davasi'));
        // A tag with the old value as prefix must stay untouched.
        final prefixed = _note(raw: '# T\n\n#borclar-hukuku ve #borclar\n');
        final p2 = VaultReplaceService.previewTagRename(
          notes: [prefixed],
          oldTag: '#borclar',
          newTag: '#ticaret',
        );
        expect(p2.notes.first.newContent, contains('#borclar-hukuku'));
        expect(p2.notes.first.newContent, contains('#ticaret'));
      },
    );
  });

  group('text_diff', () {
    test(
      'marks inserted, deleted and unchanged lines and compacts context',
      () {
        final diff = diffTextLines('a\nb\nc\nd\ne', 'a\nb\nx\nd\ne');
        expect(diff.where((d) => d.type == DiffLineType.insert).length, 1);
        expect(diff.where((d) => d.type == DiffLineType.delete).length, 1);
        expect(diff.where((d) => d.type == DiffLineType.equal).length, 4);
        final compact = compactDiff(diff, context: 0);
        expect(compact.length, lessThan(diff.length));
      },
    );
  });

  group('VaultAttachmentHealth', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('locus_attach_');
    });
    tearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('finds unused attachments and attachments only used by one note', () {
      File('${dir.path}/a.png').writeAsBytesSync([1, 2, 3]);
      File('${dir.path}/b.png').writeAsBytesSync([1, 2, 3]);
      File('${dir.path}/c.png').writeAsBytesSync([1, 2, 3]);
      final noteA = _note(
        id: 'a',
        title: 'A',
        relativePath: 'A.md',
        absolutePath: '${dir.path}/A.md',
        raw: '# A\n\n![[a.png]]\n![[shared.png]]\n',
      );
      File('${dir.path}/shared.png').writeAsBytesSync([4, 5]);
      File('${dir.path}/A.md').writeAsStringSync(noteA.rawContent);
      final noteB = _note(
        id: 'b',
        title: 'B',
        relativePath: 'B.md',
        absolutePath: '${dir.path}/B.md',
        raw: '# B\n\n![[b.png]] ![[shared.png]]\n',
      );
      final unused = VaultAttachmentHealth.findUnusedAttachments(
        vaultRoot: dir.path,
        notes: [noteA, noteB],
      );
      expect(unused, contains('c.png'));
      expect(unused, isNot(contains('a.png')));
      expect(unused, isNot(contains('shared.png')));

      expect(
        VaultAttachmentHealth.attachmentsOnlyUsedByNote(
          note: noteA,
          notes: [noteA, noteB],
        ),
        ['a.png'],
      );
      expect(
        VaultAttachmentHealth.attachmentsOnlyUsedByNote(
          note: noteB,
          notes: [noteA, noteB],
        ),
        ['b.png'],
      );
    });
  });

  group('TaskReminderParser', () {
    test('parses due:: and emoji dates, ignores fences and non-tasks', () {
      final note = _note(
        raw: '''# Plan

- [ ] Odev teslim due:: 2026-12-31
- [x] Yapildi due:: 2026-12-30
- [ ] Sinav 📅 2027-01-05 14:30
- [ ] Tarihsiz gorev
```
- [ ] Kod ici due:: 2026-12-31
```
''',
      );
      final reminders = TaskReminderParser.parseAll([note]).toList();
      expect(reminders.length, 2);
      expect(reminders[0].text, 'Odev teslim');
      expect(reminders[0].dueAt, DateTime(2026, 12, 31, 9));
      expect(reminders[1].text, 'Sinav');
      expect(reminders[1].dueAt, DateTime(2027, 1, 5, 14, 30));

      final due = TaskReminderParser.dueNow(
        [note],
        now: DateTime(2026, 12, 31, 10),
        alreadyNotified: const <String>{},
      );
      expect(due.length, 1);
      expect(due.first.text, 'Odev teslim');
      final again = TaskReminderParser.dueNow(
        [note],
        now: DateTime(2026, 12, 31, 10),
        alreadyNotified: {due.first.id},
      );
      expect(again, isEmpty);
      final upcoming = TaskReminderParser.upcoming(
        [note],
        now: DateTime(2026, 12, 30),
        days: 10,
      );
      expect(upcoming.length, 2);
    });
  });

  group('NoteComposer', () {
    test('extracts selection into a note and replaces it with a wikilink', () {
      expect(
        NoteComposer.suggestTitle('\n## Kusurlu Fiil Sorumlulugu\nmetin'),
        'Kusurlu Fiil Sorumlulugu',
      );
      expect(NoteComposer.suggestTitle('   '), 'Yeni Not');
      expect(
        NoteComposer.extractedNoteBody('Kusur', '  metin  '),
        '# Kusur\n\nmetin\n',
      );
      const text = 'Once kusur sonra';
      final replaced = NoteComposer.replaceSelectionWithLink(
        text,
        5,
        10,
        'Kusur',
      );
      expect(replaced.text, 'Once [[Kusur]] sonra');
      expect(replaced.cursorOffset, 14);
      final merged = NoteComposer.mergeContent(
        '# Hedef\n\nmetin\n',
        'Kaynak',
        'kaynak govde',
      );
      expect(merged, contains('## Kaynak'));
      expect(merged, contains('---'));
      expect(merged, contains('kaynak govde'));
    });
  });

  group('NoteExporter', () {
    test(
      'builds standalone HTML with embedded image and no raw wikilink',
      () async {
        final dir = Directory.systemTemp.createTempSync('locus_export_');
        addTearDown(() => dir.deleteSync(recursive: true));
        File('${dir.path}/img.png').writeAsBytesSync([137, 80, 78, 71]);
        final note = _note(
          id: 'n',
          title: 'Deneme Notu',
          relativePath: 'Deneme Notu.md',
          absolutePath: '${dir.path}/Deneme Notu.md',
          raw: '''# Deneme Notu

Metin **kalin** ve [[Diger Not|takma ad]].

![[img.png]]

| A | B |
| --- | --- |
| 1 | 2 |
''',
        );
        final html = NoteExporter.buildStandaloneHtml(
          note,
          vaultRoot: dir.path,
        );
        expect(html, contains('<!DOCTYPE html>'));
        expect(html, contains('<strong>kalin</strong>'));
        expect(html, contains('data:image/png;base64,'));
        expect(html, contains('takma ad'));
        expect(html, contains('<table>'));
        expect(html, isNot(contains('[[Diger Not')));
        final out = '${dir.path}/out.html';
        await NoteExporter.writeHtml(
          note,
          vaultRoot: dir.path,
          destinationPath: out,
        );
        expect(File(out).readAsStringSync(), contains('Deneme Notu'));
      },
    );

    test('builds a non-empty PDF byte stream', () async {
      final dir = Directory.systemTemp.createTempSync('locus_pdf_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final note = _note(raw: '# PDF\n\nTürkçe karakter: ğüşıöç.\n\n- madde\n');
      final bytes = await NoteExporter.buildPdfBytes(note, vaultRoot: dir.path);
      expect(bytes.length, greaterThan(1000));
      expect(String.fromCharCodes(bytes.sublist(0, 4)), '%PDF');
    });
  });

  group('NotionImporter', () {
    test(
      'imports ZIP, strips UUIDs, rejects traversal and keeps allowed files',
      () async {
        final dir = Directory.systemTemp.createTempSync('locus_notion_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final zip = Archive();
        void add(String name, String content) {
          final bytes = utf8.encode(content);
          zip.addFile(ArchiveFile(name, bytes.length, bytes));
        }

        add(
          'Notlar/Osmanli Tarihi 0123456789abcdef0123456789abcdef.md',
          '[[Anayasa 0123456789abcdef0123456789abcdef]]',
        );
        add('Notlar/.DS_Store', 'x');
        add('../evil.md', '# evil');
        final zipFile = File('${dir.path}/export.zip');
        zipFile.writeAsBytesSync(ZipEncoder().encode(zip));

        final result = await NotionImporter.importZip(
          zipPath: zipFile.path,
          parentDir: dir.path,
          folderName: 'Notion Kasa',
        );
        final imported = Directory(result.vaultPath);
        final files = imported
            .listSync(recursive: true)
            .whereType<File>()
            .map((f) => f.path.substring(imported.path.length + 1))
            .toList();
        expect(result.noteCount, 1);
        expect(files.any((f) => f.endsWith('Osmanli Tarihi.md')), isTrue);
        expect(files.any((f) => f.endsWith('.DS_Store')), isFalse);
        expect(File('${dir.path}/evil.md').existsSync(), isFalse);
        final md = File('${imported.path}/Notlar/Osmanli Tarihi.md')
            .readAsStringSync();
        expect(md, contains('[[Anayasa]]'));
        expect(md, isNot(contains('0123456789abcdef')));
      },
    );
  });

  group('Spellcheck', () {
    test('flags Turkish and English typos but accepts common words', () async {
      final service = LocalSpellCheckService.instance;
      await service.ensureLoaded();
      expect(service.isKnownWord('hukuk'), isTrue);
      expect(service.isKnownWord('kitaplar'), isTrue);
      expect(service.isKnownWord('law'), isTrue);
      expect(service.isKnownWord('hukuukk'), isFalse);
      expect(service.suggestionsFor('hukuukk'), isNotEmpty);
      final issues = await service.checkText(
        '```\nzzzqqq\n```\n\nHukuk metni hukuukk ve law konusu.\n',
      );
      expect(issues.map((e) => e.word), contains('hukuukk'));
      expect(issues.map((e) => e.word), isNot(contains('zzzqqq')));
    });
  });
}
