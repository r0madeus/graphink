import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/graph/graph_models.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/vault/markdown_parser.dart';
import 'package:graphink/vault/models.dart';
import 'package:graphink/vault/note_editor_ops.dart';
import 'package:graphink/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  const parser = MarkdownNoteParser();
  final now = DateTime.utc(2026, 12, 7);

  group('Obsidian Properties & Markdown links parsing', () {
    test('parses top-level Obsidian Properties with wikilinks and ignores plain metadata',
        () {
      const raw = '''---
title: Judicial Review
author: Hans Kelsen
status: draft
basis:
  - "[[Constitution]]"
  - "[[Rule of Law|Rule of Law]]"
exception: "[[Political Question]] — non-justiciable"
---
Body text.
''';

      final note = parser.parse(
        rawContent: raw,
        relativePath: 'Law/Judicial Review.md',
        absolutePath: '/vault/Law/Judicial Review.md',
        modifiedAt: now,
      );

      expect(
        note.relations,
        unorderedEquals(<RawRelation>[
          const RawRelation(
            target: 'Constitution',
            type: 'basis',
            origin: RelationOrigin.frontmatter,
          ),
          const RawRelation(
            target: 'Rule of Law',
            type: 'basis',
            alias: 'Rule of Law',
            origin: RelationOrigin.frontmatter,
          ),
          const RawRelation(
            target: 'Political Question',
            type: 'exception',
            note: 'non-justiciable',
            origin: RelationOrigin.frontmatter,
          ),
        ]),
      );
    });

    test('parses relative Markdown .md links while skipping external URLs and images',
        () {
      const raw = '''
See [Constitutional Law](./Constitution.md#Article-1) and
[Civil Code](../Private/Civil%20Code.md) and [Root Note](Root.md).
Ignore [External](https://example.com/doc.md), [Anchor](#top),
![Diagram](diagram.png), and [PDF](ruling.pdf).
''';

      final note = parser.parse(
        rawContent: raw,
        relativePath: 'Public/Review.md',
        absolutePath: '/vault/Public/Review.md',
        modifiedAt: now,
      );

      expect(
        note.relations,
        <RawRelation>[
          const RawRelation(
            target: 'Public/Constitution',
            alias: 'Constitutional Law',
            heading: 'Article-1',
            origin: RelationOrigin.wikilink,
          ),
          const RawRelation(
            target: 'Private/Civil Code',
            alias: 'Civil Code',
            origin: RelationOrigin.wikilink,
          ),
          const RawRelation(
            target: 'Root',
            alias: 'Root Note',
            origin: RelationOrigin.wikilink,
          ),
        ],
      );
    });
  });

  group('NoteEditorOps Obsidian-safe writes', () {
    test('formatTargetWikilink prefers file stem over YAML title', () {
      final doc = parser.parse(
        rawContent: '---\ntitle: Anayasa Hukuku\n---\n# Anayasa Hukuku\n',
        relativePath: 'Hukuk/anayasa-hukuku.md',
        absolutePath: '/vault/Hukuk/anayasa-hukuku.md',
        modifiedAt: now,
      );
      final node = GraphNode(
        id: doc.id,
        label: doc.title,
        isGhost: false,
        inDegree: 0,
        outDegree: 0,
        note: doc,
      );

      expect(
        NoteEditorOps.formatTargetWikilink(node),
        '[[anayasa-hukuku|Anayasa Hukuku]]',
      );
    });

    test('addTypedRelation writes plain relations to top-level YAML Properties',
        () {
      const initial = '# Statute\n\nSome prose.\n';
      final step1 = NoteEditorOps.addTypedRelation(
        rawContent: initial,
        relationType: 'basis',
        wikilink: '[[Constitution]]',
      );
      expect(step1, startsWith('---\nbasis:\n  - "[[Constitution]]"\n---\n'));
      expect(step1, endsWith('# Statute\n\nSome prose.\n'));

      // Appending a second link under the same key keeps a clean YAML list.
      final step2 = NoteEditorOps.addTypedRelation(
        rawContent: step1,
        relationType: 'basis',
        wikilink: '[[Rule of Law]]',
      );
      final parsed = parser.parse(
        rawContent: step2,
        relativePath: 'Statute.md',
        absolutePath: '/vault/Statute.md',
        modifiedAt: now,
      );
      expect(
        parsed.relations.map((r) => (r.type, r.target)).toList(),
        [('basis', 'Constitution'), ('basis', 'Rule of Law')],
      );
    });

    test('addTypedRelation writes qualified relations with condition to Dataview inline',
        () {
      const initial = '---\ntitle: Rule\n---\n# Rule\n';
      final updated = NoteEditorOps.addTypedRelation(
        rawContent: initial,
        relationType: 'exception',
        wikilink: '[[Emergency]]',
        note: 'during martial law',
      );
      expect(updated, contains('exception:: [[Emergency]] — during martial law'));
    });

    test('removeRelation never deletes unrelated prose bullets or other YAML keys',
        () {
      const raw = '''---
title: Statute
basis:
  - "[[Constitution]]"
  - "[[Rule of Law]]"
exception:
  - "[[Constitution]]"
---
# Statute

- Remember to read Constitution chapter 2.
- Another bullet about [[Rule of Law]].
''';

      final updated = NoteEditorOps.removeRelation(
        rawContent: raw,
        relationType: 'basis',
        targetNamesLower: {'constitution'},
      );

      // `basis -> Constitution` is gone, but `basis -> Rule of Law`,
      // `exception -> Constitution`, and the prose bullet remain intact.
      expect(updated, isNot(contains('basis:\n  - "[[Constitution]]"')));
      expect(updated, contains('  - "[[Rule of Law]]"'));
      expect(updated, contains('exception:\n  - "[[Constitution]]"'));
      expect(updated, contains('- Remember to read Constitution chapter 2.'));
      expect(updated, contains('- Another bullet about [[Rule of Law]].'));
    });
  });

  group('VaultScanner & WorkspaceController v0.2.0 features', () {
    test('respects .obsidian/app.json userIgnoreFilters and supports incremental updates',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('graphink_v020_');
      addTearDown(() => tempDir.delete(recursive: true));

      await Directory(p.join(tempDir.path, '.obsidian')).create();
      await File(p.join(tempDir.path, '.obsidian', 'app.json')).writeAsString(
        '{"userIgnoreFilters": ["Templates/", "receipts/"]}',
      );

      await Directory(p.join(tempDir.path, 'Templates')).create();
      await File(p.join(tempDir.path, 'Templates', 'Tpl.md'))
          .writeAsString('# Template\n');

      await Directory(p.join(tempDir.path, 'Hukuk')).create();
      final anayasaFile = File(p.join(tempDir.path, 'Hukuk', 'Anayasa.md'));
      await anayasaFile.writeAsString(
        '---\ntags:\n  - hukuk/anayasa\n---\n# Anayasa\n',
      );

      await Directory(p.join(tempDir.path, 'Arsiv')).create();
      await File(p.join(tempDir.path, 'Arsiv', 'Eski.md'))
          .writeAsString('# Eski\n');

      final prefsFile = File(p.join(tempDir.path, 'prefs.json'));
      final controller = WorkspaceController(
        preferences: VaultPreferences(fileOverride: prefsFile),
      );
      addTearDown(controller.dispose);

      await controller.openVaultDirectory(tempDir.path);

      // Templates/ was ignored via .obsidian/app.json.
      expect(controller.snapshot.notes.map((n) => n.title),
          unorderedEquals(['Anayasa', 'Eski']));

      // Recent vaults persisted.
      expect(controller.recentVaultPaths, contains(tempDir.path));

      // Hierarchical tag filter: `#hukuk` matches `#hukuk/anayasa`.
      expect(controller.graph.tags, containsAll(['hukuk', 'hukuk/anayasa']));
      controller.toggleTagFilter('hukuk');
      expect(controller.contextTaggedNodeIds, contains('hukuk/anayasa'));
      controller.clearTagFilter();

      // Folder exclusion hides `Arsiv` and persists to prefs.
      await controller.toggleExcludedFolder('Arsiv');
      expect(controller.graph.nodes.keys, contains('hukuk/anayasa'));
      expect(controller.graph.nodes.keys, isNot(contains('arsiv/eski')));
      final savedExcluded =
          await VaultPreferences(fileOverride: prefsFile).loadExcludedFolders(
        tempDir.path,
      );
      expect(savedExcluded, contains('Arsiv'));

      // Target folder note creation writes inside `Hukuk/`.
      await controller.createNote(title: 'Kanun', folder: 'Hukuk');
      final kanunFile = File(p.join(tempDir.path, 'Hukuk', 'Kanun.md'));
      expect(await kanunFile.exists(), isTrue);
      expect(controller.graph.nodes.keys, contains('hukuk/kanun'));

      // Incremental file edit picks up new relation without full reload.
      await kanunFile.writeAsString(
        '---\ntitle: Kanun\nbasis:\n  - "[[Anayasa]]"\n---\n# Kanun\n',
      );
      await controller.applyIncrementalFileChanges(<String>{kanunFile.path});
      expect(
        controller.graph.edges.any(
          (e) =>
              e.sourceId == 'hukuk/kanun' &&
              e.targetId == 'hukuk/anayasa' &&
              e.rawType == 'basis',
        ),
        isTrue,
      );
    });
  });
}
