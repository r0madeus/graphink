import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/docx_converter.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/note_exporter.dart';
import 'package:locus/core/note_lock_service.dart';
import 'package:locus/core/notion_importer.dart';
import 'package:locus/core/vault_attachment_health.dart';
import 'package:locus/core/vault_replace.dart';
import 'package:locus/vault/models.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('Post-pull audit hardening regressions', () {
    test(
      'VaultAttachmentHealth preserves standalone .canvas, .base, and .excalidraw files',
      () {
        final dir = Directory.systemTemp.createTempSync('locus_attach_audit_');
        addTearDown(() => dir.deleteSync(recursive: true));

        File(p.join(dir.path, 'Note.md')).writeAsStringSync('# Note\n');
        File(p.join(dir.path, 'Board.canvas')).writeAsStringSync('{}');
        File(p.join(dir.path, 'Tasks.base')).writeAsStringSync('views: []\n');
        File(p.join(dir.path, 'Diagram.excalidraw')).writeAsStringSync('{}');
        File(p.join(dir.path, 'orphan.png')).writeAsBytesSync(<int>[1, 2, 3]);

        final unused = VaultAttachmentHealth.findUnusedAttachments(
          vaultRoot: dir.path,
          notes: <NoteDocument>[
            NoteDocument(
              id: 'note',
              title: 'Note',
              relativePath: 'Note.md',
              absolutePath: p.join(dir.path, 'Note.md'),
              rawContent: '# Note\n',
              body: '# Note\n',
              modifiedAt: DateTime.utc(2026, 12, 30),
            ),
          ],
        );

        expect(unused, equals(<String>['orphan.png']));
      },
    );

    test(
      'VaultReplaceService skips locked notes for both text replace and tag rename',
      () async {
        final locked = await NoteLockService.lock(
          '---\ntags:\n  - secret\n---\n# Secret\nsecret body #secret\n',
          'pass1234',
          iterations: 2000,
        );
        final lockedNote = NoteDocument(
          id: 'locked',
          title: 'Locked',
          relativePath: 'Locked.md',
          absolutePath: '/tmp/Locked.md',
          rawContent: locked,
          body: locked,
          modifiedAt: DateTime.utc(2026, 12, 30),
        );

        final textPreview = VaultReplaceService.previewText(
          notes: <NoteDocument>[lockedNote],
          query: 'locus_locked',
          replacement: 'corrupted',
        );
        expect(textPreview.totalMatches, 0);
        expect(textPreview.notes, isEmpty);

        final tagPreview = VaultReplaceService.previewTagRename(
          notes: <NoteDocument>[lockedNote],
          oldTag: 'secret',
          newTag: 'public',
        );
        expect(tagPreview.totalMatches, 0);
        expect(tagPreview.notes, isEmpty);
      },
    );

    test(
      'NoteExporter blocks paths outside vaultRoot and handles literal percent signs',
      () {
        final outer = Directory.systemTemp.createTempSync('locus_export_outer_');
        addTearDown(() => outer.deleteSync(recursive: true));
        final vault = Directory(p.join(outer.path, 'vault'))..createSync();
        final outsideSecret = File(p.join(outer.path, 'secret.png'))
          ..writeAsBytesSync(<int>[0x89, 0x50, 0x4E, 0x47]);
        File(p.join(vault.path, '100%_chart.png'))
          ..writeAsBytesSync(<int>[0x89, 0x50, 0x4E, 0x47]);

        final note = NoteDocument(
          id: 'n1',
          title: 'Export Safety',
          relativePath: 'n1.md',
          absolutePath: p.join(vault.path, 'n1.md'),
          rawContent:
              '![[${outsideSecret.path}]]\n![[../secret.png]]\n![[100%_chart.png]]\n',
          body:
              '![[${outsideSecret.path}]]\n![[../secret.png]]\n![[100%_chart.png]]\n',
          modifiedAt: DateTime.utc(2026, 12, 30),
        );

        final html = NoteExporter.buildStandaloneHtml(
          note,
          vaultRoot: vault.path,
        );
        // Only the in-vault 100%_chart.png should be embedded as data URI.
        expect(RegExp(r'data:image/png;base64,').allMatches(html).length, 1);
      },
    );

    test(
      'NoteLockService.unlock rejects out-of-range iterations and invalid nonce/salt',
      () async {
        final badIter = '''---
locus_locked: true
locus_lock_iterations: 999999999
locus_lock_salt: ${base64Encode(List<int>.filled(16, 1))}
locus_lock_nonce: ${base64Encode(List<int>.filled(12, 2))}
---
${base64Encode(List<int>.filled(32, 3))}
''';
        await expectLater(
          NoteLockService.unlock(badIter, 'pw'),
          throwsA(
            isA<NoteLockException>().having((e) => e.code, 'code', 'corrupt'),
          ),
        );

        final badNonce = '''---
locus_locked: true
locus_lock_iterations: 5000
locus_lock_salt: ${base64Encode(List<int>.filled(16, 1))}
locus_lock_nonce: ${base64Encode(List<int>.filled(4, 2))}
---
${base64Encode(List<int>.filled(32, 3))}
''';
        await expectLater(
          NoteLockService.unlock(badNonce, 'pw'),
          throwsA(
            isA<NoteLockException>().having((e) => e.code, 'code', 'corrupt'),
          ),
        );
      },
    );

    test(
      'NotionImporter strips UUIDs in Markdown links while preserving body MD5 hashes',
      () async {
        final dir = Directory.systemTemp.createTempSync('locus_notion_audit_');
        addTearDown(() => dir.deleteSync(recursive: true));

        const md5Hash = 'd41d8cd98f00b204e9800998ecf8427e';
        const noteMd =
            '# Page\n\nChecksum: `$md5Hash`\nSee [Other](Other%201234567890abcdef1234567890abcdef.md)\n';
        final archive = Archive()
          ..addFile(
            ArchiveFile(
              'Page 1234567890abcdef1234567890abcdef.md',
              utf8.encode(noteMd).length,
              utf8.encode(noteMd),
            ),
          );
        final zipPath = p.join(dir.path, 'notion.zip');
        File(zipPath).writeAsBytesSync(ZipEncoder().encode(archive));

        final result = await NotionImporter.importZip(
          zipPath: zipPath,
          parentDir: dir.path,
          folderName: 'Imported',
        );
        final imported = File(
          p.join(result.vaultPath, 'Page.md'),
        ).readAsStringSync();
        expect(imported, contains(md5Hash));
        expect(imported, contains('(Other.md)'));
      },
    );

    test('DocxConverter respects w:val="0" on bold and italic runs', () {
      const xml = '''<?xml version="1.0" encoding="UTF-8"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p>
      <w:r><w:rPr><w:b w:val="0"/></w:rPr><w:t>Plain</w:t></w:r>
      <w:r><w:rPr><w:b/></w:rPr><w:t>Bold</w:t></w:r>
    </w:p>
  </w:body>
</w:document>''';
      final archive = Archive()
        ..addFile(
          ArchiveFile(
            'word/document.xml',
            utf8.encode(xml).length,
            utf8.encode(xml),
          ),
        );
      final res = DocxConverter.convertBytes(ZipEncoder().encode(archive));
      expect(res.markdown, contains('Plain**Bold**'));
      expect(res.markdown, isNot(contains('**Plain**')));
    });
  });
}
