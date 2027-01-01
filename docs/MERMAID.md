# Mermaid diagrams

Locus renders ` ```mermaid ` fenced blocks in reading mode as native Flutter
diagrams. No WebView, JavaScript runtime or network request is involved.

## Engine decision (M0)

The pure-Dart [`mermaid_flowchart`](https://pub.dev/packages/mermaid_flowchart)
package (0.1.1, MIT, verified publisher) was selected for the first wave:

| Candidate | License | Scope | Notes |
| --- | --- | --- | --- |
| `mermaid_flowchart` 0.1.1 | MIT | Flowchart (`flowchart`/`graph`, TD/TB/BT/LR/RL) | Subgraphs, every classic node shape, labeled edges, orthogonal routing, styles/classes, light/dark palettes, `errorBuilder`, CustomPainter; only dependency is Flutter. **Selected.** |
| `flutter_mermaid` | MIT | Flowchart, sequence, pie, gantt, timeline, … | Broader type list, but fewer flowchart layout details and no subgraph/style emphasis. Kept as an option for M4. |
| `mermaid_flutter` / `mermaid_core` | MIT | 28 diagram types | TextPainter + CustomPainter; larger surface than needed for M1. |
| `mermaid_flutter_native` / `merman` | Rust engine | Broad | Higher binary/build cost; unnecessary for the reading-view first wave. |

The M0 sample set lives in `test/mermaid_diagram_test.dart`: the legislation
flow (`flowchart LR`), decision diamonds with labeled edges, subgraphs,
`classDef` styling, and `graph`/`flowchart` direction variants.

## Reading mode (M1)

- ` ```mermaid ` blocks become `MermaidDiagramCard`
  (`lib/ui/mermaid_diagram.dart`).
- Pan/zoom via `InteractiveViewer`; zoom in/out, reset and fit-to-screen
  controls float over the diagram.
- Fullscreen opens a dialog with the same controls.
- Show source toggles the fenced source with copy support.
- Empty/invalid flows (including unbalanced brackets and unsupported diagram
  types such as `sequenceDiagram`) show an error card with the original source
  and a copy action instead of crashing.
- Colors follow the active Locus palette (Calm Paper light/dark), passed
  explicitly to `FlowchartPalette` so diagrams match the surrounding note.

## Later stages

- M2: Live Preview rendering and `/mermaid` insertion command.
- M3: HTML/PDF/print export and SVG/PNG copy.
- M4: additional Mermaid diagram types if needed (re-evaluate candidates).
