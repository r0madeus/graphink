import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/vault/markdown_parser.dart';
import 'package:graphink/vault/models.dart';

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  const parser = MarkdownNoteParser();
  final modifiedAt = DateTime.utc(2026, 12, 6);

  NoteDocument parseNote(
    String rawContent, {
    String relativePath = 'notes/Sample Note.md',
  }) {
    return parser.parse(
      rawContent: rawContent,
      relativePath: relativePath,
      absolutePath: '/vault/$relativePath',
      modifiedAt: modifiedAt,
    );
  }

  group('MarkdownNoteParser', () {
    test('parses YAML frontmatter title, aliases, tags, relations, and iliskiler',
        () {
      const content = '''---
title: Constitutional Supremacy
aliases:
  - Supremacy Clause
  - Higher Law
tags:
  - "#constitutional"
  - theory
relations:
  parent:
    - "[[Hierarchy of Norms]]"
  exception: "[[State of Emergency]]"
iliskiler:
  dayanak:
    - "[[Rule of Law]]"
  karsit:
    - "[[Arbitrary Power]]"
---
# Constitutional Supremacy

Inline body tag #public-law.
''';

      final note = parseNote(content, relativePath: 'law/Supremacy.md');

      expect(note.id, 'law/supremacy');
      expect(note.title, 'Constitutional Supremacy');
      expect(note.aliases, ['Supremacy Clause', 'Higher Law']);
      expect(note.tags, ['constitutional', 'public-law', 'theory']);
      expect(note.body.trimLeft(), startsWith('# Constitutional Supremacy'));

      expect(
        note.relations,
        containsAll(<RawRelation>[
          const RawRelation(
            target: 'Hierarchy of Norms',
            type: 'parent',
            origin: RelationOrigin.frontmatter,
          ),
          const RawRelation(
            target: 'State of Emergency',
            type: 'exception',
            origin: RelationOrigin.frontmatter,
          ),
          const RawRelation(
            target: 'Rule of Law',
            type: 'dayanak',
            origin: RelationOrigin.frontmatter,
          ),
          const RawRelation(
            target: 'Arbitrary Power',
            type: 'karsit',
            origin: RelationOrigin.frontmatter,
          ),
        ]),
      );
      expect(note.relations, hasLength(4));
    });

    test('parses inline Dataview typed links without duplicating as plain wikilinks',
        () {
      const content = '''
# Norms

exception:: [[State of Emergency]]
- child:: [[Constitution]], [[Statute|Primary Law]], [[Regulation#Scope]]

Grounded in [basis:: [[Rule of Law]]] and (dayanak:: [[Anayasa]]).
''';

      final note = parseNote(content);

      expect(
        note.relations,
        unorderedEquals(<RawRelation>[
          const RawRelation(
            target: 'State of Emergency',
            type: 'exception',
            origin: RelationOrigin.inlineTyped,
          ),
          const RawRelation(
            target: 'Constitution',
            type: 'child',
            origin: RelationOrigin.inlineTyped,
          ),
          const RawRelation(
            target: 'Statute',
            type: 'child',
            alias: 'Primary Law',
            origin: RelationOrigin.inlineTyped,
          ),
          const RawRelation(
            target: 'Regulation',
            type: 'child',
            heading: 'Scope',
            origin: RelationOrigin.inlineTyped,
          ),
          const RawRelation(
            target: 'Rule of Law',
            type: 'basis',
            origin: RelationOrigin.inlineTyped,
          ),
          const RawRelation(
            target: 'Anayasa',
            type: 'dayanak',
            origin: RelationOrigin.inlineTyped,
          ),
        ]),
      );
    });

    test('parses standard Obsidian wikilinks with aliases, headings, and .md suffix',
        () {
      const content = '''
See [[Target]], [[Target|Custom Alias]], [[Target#Overview]],
[[folder/Nested Note.md#Details|Nested]], and [[#Local Section]].
''';

      final note = parseNote(content);

      expect(
        note.relations,
        <RawRelation>[
          const RawRelation(
            target: 'Target',
            origin: RelationOrigin.wikilink,
          ),
          const RawRelation(
            target: 'Target',
            alias: 'Custom Alias',
            origin: RelationOrigin.wikilink,
          ),
          const RawRelation(
            target: 'Target',
            heading: 'Overview',
            origin: RelationOrigin.wikilink,
          ),
          const RawRelation(
            target: 'folder/Nested Note',
            heading: 'Details',
            alias: 'Nested',
            origin: RelationOrigin.wikilink,
          ),
        ],
      );
    });

    test('skips media embeds and intra-note heading links', () {
      const content = '''
Diagram: ![[diagram.png]]
PDF embed: ![[court-ruling.pdf|Page 1]]
Internal jump: [[#Section Two]]
Actual link: [[Judicial Review]]
''';

      final note = parseNote(content);

      expect(note.relations, <RawRelation>[
        const RawRelation(
          target: 'Judicial Review',
          origin: RelationOrigin.wikilink,
        ),
      ]);
    });

    test('ignores links and tags inside fenced and inline code blocks', () {
      const content = '''
Real link: [[Rule of Law]] and #real-tag.

Inline code: `exception:: [[Ignored Inline]] [[Also Ignored]] #inline-tag`

```markdown
basis:: [[Ignored Fenced Backtick]]
[[Another Fenced Link]] #fenced-tag
```

~~~text
contrast:: [[Ignored Tilde Fence]]
~~~

Trailing link: [[Constitution]]
''';

      final note = parseNote(content);

      expect(note.relations, <RawRelation>[
        const RawRelation(
          target: 'Rule of Law',
          origin: RelationOrigin.wikilink,
        ),
        const RawRelation(
          target: 'Constitution',
          origin: RelationOrigin.wikilink,
        ),
      ]);
      expect(note.tags, ['real-tag']);
    });

    test('falls back gracefully on malformed YAML frontmatter', () {
      const content = '''---
title: [unclosed bracket
relations:
  - : invalid: yaml: :::
---
Body still parses [[Statute]].
exception:: [[Executive Decree]]
''';

      final note = parseNote(content, relativePath: 'Fallback Title.md');

      expect(note.title, 'Fallback Title');
      expect(note.frontmatter, isEmpty);
      expect(note.aliases, isEmpty);
      expect(note.tags, isEmpty);
      expect(
        note.relations,
        unorderedEquals(<RawRelation>[
          const RawRelation(
            target: 'Statute',
            origin: RelationOrigin.wikilink,
          ),
          const RawRelation(
            target: 'Executive Decree',
            type: 'exception',
            origin: RelationOrigin.inlineTyped,
          ),
        ]),
      );
    });
  });
}
