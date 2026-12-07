/// Origin of a parsed relation in a Markdown note.
enum RelationOrigin {
  frontmatter,
  inlineTyped,
  wikilink,
}

/// A raw directed link extracted from a Markdown note before target resolution.
class RawRelation {
  const RawRelation({
    required this.target,
    required this.origin,
    this.type,
    this.alias,
    this.heading,
    this.note,
  });

  /// Target note name or relative path without brackets (e.g. `Normlar Hiyerarşisi`).
  final String target;

  /// Optional semantic relation type (e.g. `exception`, `istisna`, `basis`, `parent`).
  /// Null represents an untyped Obsidian wikilink.
  final String? type;

  /// Optional display alias from `[[Target|Alias]]`.
  final String? alias;

  /// Optional heading fragment from `[[Target#Heading]]`.
  final String? heading;

  /// Optional short qualification/condition explaining why the relation holds
  /// (parsed from trailing `— note`, `-- note`, or `; note`).
  final String? note;

  /// Where in the note this relation was declared.
  final RelationOrigin origin;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is RawRelation &&
            target == other.target &&
            type == other.type &&
            alias == other.alias &&
            heading == other.heading &&
            note == other.note &&
            origin == other.origin;
  }

  @override
  int get hashCode => Object.hash(target, type, alias, heading, note, origin);
}

/// A parsed local Markdown note from a vault.
class NoteDocument {
  const NoteDocument({
    required this.id,
    required this.title,
    required this.relativePath,
    required this.absolutePath,
    required this.rawContent,
    required this.body,
    required this.modifiedAt,
    this.aliases = const <String>[],
    this.tags = const <String>[],
    this.relations = const <RawRelation>[],
    this.frontmatter = const <String, Object?>{},
    this.summary = '',
  });

  /// Canonical lowercase key derived from the note stem or relative path.
  final String id;

  /// Display title (filename without `.md` extension or frontmatter title).
  final String title;

  /// POSIX-style path relative to the vault root.
  final String relativePath;

  /// Absolute filesystem path (empty for in-memory sample vaults).
  final String absolutePath;

  /// Original Markdown source including YAML frontmatter.
  final String rawContent;

  /// Markdown body with YAML frontmatter stripped.
  final String body;

  /// Last file modification timestamp.
  final DateTime modifiedAt;

  /// Alternative names declared via YAML `aliases` / `alias`.
  final List<String> aliases;

  /// Normalized tags without leading `#`.
  final List<String> tags;

  /// All outgoing relations extracted from frontmatter and body.
  final List<RawRelation> relations;

  /// Raw frontmatter map for inspection or preservation.
  final Map<String, Object?> frontmatter;

  /// Short 1-2 line core summary (YAML `summary`/`ozet` or first prose
  /// paragraph) displayed on Semantic Zoom concept cards.
  final String summary;

  bool get isInMemory => absolutePath.isEmpty;

  /// POSIX-style parent folder relative to the vault root, or empty string for
  /// notes at the vault root.
  String get folder {
    final normalized = relativePath.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    if (slash <= 0) return '';
    return normalized.substring(0, slash);
  }
}

/// Complete snapshot of a scanned vault folder.
class VaultSnapshot {
  const VaultSnapshot({
    required this.rootPath,
    required this.name,
    required this.notes,
    required this.scannedAt,
    this.isSample = false,
  });

  final String rootPath;
  final String name;
  final List<NoteDocument> notes;
  final DateTime scannedAt;
  final bool isSample;

  /// Sorted unique folder prefixes present in this vault (including parent
  /// directories for nested paths).
  List<String> get folders {
    final set = <String>{};
    for (final note in notes) {
      final f = note.folder;
      if (f.isEmpty) continue;
      final parts = f.split('/');
      var acc = '';
      for (final part in parts) {
        acc = acc.isEmpty ? part : '$acc/$part';
        set.add(acc);
      }
    }
    return set.toList(growable: false)..sort();
  }
}
