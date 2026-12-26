import 'dart:convert';

import '../core/bridge/generated/api/note_api.dart' as rust;
import 'models.dart';

/// Converts a Rust-parsed note DTO into the Dart [NoteDocument] model.
NoteDocument noteFromParsed(
  rust.ParsedNote parsed, {
  required String absolutePath,
}) {
  final decoded = jsonDecode(parsed.frontmatterJson);
  final frontmatter = decoded is Map<String, dynamic>
      ? Map<String, Object?>.from(decoded)
      : const <String, Object?>{};
  return NoteDocument(
    id: parsed.id,
    title: parsed.title,
    relativePath: parsed.path,
    absolutePath: absolutePath,
    rawContent: parsed.rawContent,
    body: parsed.body,
    modifiedAt: DateTime.fromMillisecondsSinceEpoch(
      parsed.modifiedAtMs.toInt(),
    ),
    aliases: List<String>.unmodifiable(parsed.aliases),
    tags: List<String>.unmodifiable(parsed.tags),
    relations: parsed.relations
        .map(
          (relation) => RawRelation(
            target: relation.target,
            type: relation.relationType,
            alias: relation.alias,
            heading: relation.heading,
            note: relation.note,
            origin: switch (relation.origin) {
              rust.RelationOrigin.frontmatter => RelationOrigin.frontmatter,
              rust.RelationOrigin.inlineTyped => RelationOrigin.inlineTyped,
              rust.RelationOrigin.wikilink => RelationOrigin.wikilink,
            },
          ),
        )
        .toList(growable: false),
    frontmatter: frontmatter,
    summary: parsed.summary,
  );
}
