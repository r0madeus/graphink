import 'markdown_parser.dart';
import 'models.dart';

/// Built-in sample concept vault so Graphink opens with an immediately
/// explorable typed concept graph before the user selects a local folder.
abstract final class SampleVault {
  static VaultSnapshot build() {
    const parser = MarkdownNoteParser();
    final now = DateTime.utc(2026, 12, 6);

    final rawNotes = <String, String>{
      'Hierarchy of Norms.md': '''---
title: Hierarchy of Norms
aliases:
  - Kelsen Pyramid
tags:
  - constitutional
  - theory
relations:
  child:
    - "[[Constitution]]"
    - "[[Statute]]"
    - "[[Regulation]]"
  basis:
    - "[[Rule of Law]]"
---
# Hierarchy of Norms

Every lower norm derives its validity from a higher norm and cannot contradict it.

basis:: [[Rule of Law]]
contrast:: [[Arbitrary Power]]
''',
      'Constitution.md': '''---
title: Constitution
tags:
  - constitutional
relations:
  parent:
    - "[[Hierarchy of Norms]]"
  child:
    - "[[Fundamental Rights]]"
    - "[[Statute]]"
---
# Constitution

Supreme legal norm establishing state organs, competences, and protected individual rights.

exception:: [[State of Emergency]] — temporary suspension only; core rights remain intact
''',
      'Statute.md': '''---
title: Statute
tags:
  - constitutional
  - legislation
relations:
  parent:
    - "[[Constitution]]"
  child:
    - "[[Regulation]]"
---
# Statute

General, abstract, and permanent rule enacted by the legislature.

basis:: [[Constitution]]
exception:: [[Executive Decree]] — limited strictly to executive subject matter
''',
      'Regulation.md': '''---
title: Regulation
tags:
  - administrative
relations:
  parent:
    - "[[Statute]]"
---
# Regulation

Secondary administrative rule issued to implement primary legislation without exceeding statutory bounds.

basis:: [[Statute]]
''',
      'Fundamental Rights.md': '''---
title: Fundamental Rights
aliases:
  - Basic Liberties
tags:
  - constitutional
relations:
  parent:
    - "[[Constitution]]"
  basis:
    - "[[Rule of Law]]"
---
# Fundamental Rights

Protected spheres of individual autonomy. Restrictions require a valid [[Statute]] and must respect proportionality.

exception:: [[State of Emergency]] — strictly proportionate to the crisis
cause:: [[Proportionality]]
''',
      'State of Emergency.md': '''---
title: State of Emergency
aliases:
  - Emergency Regime
tags:
  - constitutional
relations:
  contrast:
    - "[[Fundamental Rights]]"
---
# State of Emergency

Exceptional constitutional regime allowing temporary suspension of certain rights during acute crises.

basis:: [[Constitution]]
contrast:: [[Proportionality]]
''',
      'Rule of Law.md': '''---
title: Rule of Law
tags:
  - theory
  - constitutional
relations:
  child:
    - "[[Proportionality]]"
    - "[[Judicial Review]]"
---
# Rule of Law

State authority is bound by predictable norms and subject to independent judicial accountability.

contrast:: [[Arbitrary Power]]
''',
      'Proportionality.md': '''---
title: Proportionality
tags:
  - constitutional
relations:
  parent:
    - "[[Rule of Law]]"
---
# Proportionality

Three-part test (suitability, necessity, strict proportionality) limiting interference with rights.

basis:: [[Fundamental Rights]]
''',
      'Judicial Review.md': '''---
title: Judicial Review
tags:
  - constitutional
  - administrative
relations:
  parent:
    - "[[Rule of Law]]"
---
# Judicial Review

Independent courts verify that legislative and executive acts comply with superior norms.

basis:: [[Hierarchy of Norms]]
cause:: [[Constitution]]
''',
      'Executive Decree.md': '''---
title: Executive Decree
tags:
  - constitutional
  - administrative
relations:
  basis:
    - "[[Constitution]]"
---
# Executive Decree

Executive norm-making instrument bounded by constitutional subject-matter limits.

contrast:: [[Statute]]
''',
      'Arbitrary Power.md': '''---
title: Arbitrary Power
tags:
  - theory
relations:
  contrast:
    - "[[Rule of Law]]"
---
# Arbitrary Power

Exercise of authority unconstrained by general norms or judicial accountability.
''',
    };

    final notes = rawNotes.entries
        .map(
          (entry) => parser.parse(
            rawContent: entry.value,
            relativePath: entry.key,
            absolutePath: '',
            modifiedAt: now,
          ),
        )
        .toList(growable: false);

    return VaultSnapshot(
      rootPath: '',
      name: 'Demo Vault · Constitutional Concepts',
      notes: notes,
      scannedAt: now,
      isSample: true,
    );
  }
}
