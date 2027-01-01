# Mermaid diagrams

Locus renders ` ```mermaid ` fenced blocks natively in Flutter — no WebView,
JavaScript runtime or network request is involved.

## Engine decision (M0 / M4)

The pure-Dart [`mermaid_flutter`](https://pub.dev/packages/mermaid_flutter)
0.8.0 + [`mermaid_core`](https://pub.dev/packages/mermaid_core) 0.8.0 packages
(MIT, verified publisher `roszkowski.dev`) are used for every diagram type.
`mermaid_core` is a Dart port of mermaid.js with native layout, a backend-neutral
render scene, an SVG writer and 28 diagram types; `mermaid_flutter` provides
`TextPainter` measurement, a `CustomPainter`, `MermaidDiagram`, PNG rendering
and an optional interactive `MermaidView`.

Evaluation notes:

| Candidate | License | Scope | Outcome |
| --- | --- | --- | --- |
| `mermaid_flutter` / `mermaid_core` 0.8.0 | MIT | Flowchart, sequence, state, class, ER, Gantt and 22 more types; ELK/Dagre layout; SVG + PNG export | **Selected** — single engine covers all stages and export formats. |
| `mermaid_flowchart` 0.1.1 | MIT | Flowcharts only (`flowchart`/`graph`, TD/TB/BT/LR/RL, subgraphs, styles) | Prototype used for M1; replaced in M4 because other diagram types and SVG/PNG export needed. |
| `flutter_mermaid` | MIT | Flowchart, sequence, pie, gantt, timeline, … | Broad list, but less mature layout/export surface. |
| Rust engines (`merman`, `mermaid_flutter_native`) | — | Broad | Higher binary/build cost; unnecessary. |

The M0/M4 sample set in `test/mermaid_diagram_test.dart` covers legislation
flowcharts, decision diamonds with labeled edges, subgraphs, `classDef` styling,
direction variants, plus sequence, state, class, ER and Gantt diagrams.

## Reading view (M1)

- ` ```mermaid ` blocks become `MermaidDiagramCard`
  (`lib/ui/mermaid_diagram.dart`).
- Pan/zoom via `InteractiveViewer`; zoom in/out, reset and fit-to-screen
  controls float over the diagram; first layout auto-fits the diagram.
- Fullscreen opens a dialog with the same controls.
- Show source toggles the fenced source with copy support.
- Empty/invalid diagrams show an error card with the original source and a copy
  action instead of crashing. Unsupported engine types get a dedicated hint.
- Colors follow the active Locus palette (Calm Paper light/dark or custom JSON
  themes) through `mermaidThemeForPalette` (`lib/core/mermaid_export.dart`).
- Built-in Mermaid handling takes precedence over plugin code-block hooks
  claiming the `mermaid` language, so a plugin cannot shadow the renderer.

## Live Preview and writing (M2)

- `livemd_flutter` now accepts `codeFencePreviewBuilder` +
  `codeFencePreviewLanguages`. When the caret is outside a fenced block of a
  listed language, the editor projects a widget preview instead of code
  source; moving the caret inside (or pressing **Edit source**) reveals the
  editable source projection, matching Obsidian's Live Preview behaviour.
- The preview state is recalculated locally from the live document controller,
  so edits update the diagram without saving the note first.
- `/mermaid` slash command (and the mobile insert sheet) inserts a ready
  flowchart template.
- Reading view is unchanged; source remains editable from Live Preview and
  Source mode.

## Export (M3)

- **HTML export:** Mermaid fences are replaced by inline `<svg>` figures
  styled for Calm Paper; invalid diagrams fall back to a code block.
- **PDF / print:** diagrams are rasterized to PNG (2× scale) and embedded as
  images; invalid diagrams fall back to a code block.
- **Diagram card menu:** Copy SVG (clipboard), Export SVG, Export PNG, and
  Export to Sketch. SVG/PNG exports use the standard save dialog (or the
  vault's `Exports/` folder fallback). Sketch export writes an editable
  `.excalidraw` file next to the note with rectangles and arrows derived from
  the rendered scene's node bounds and edges, then refreshes the vault.
- **Large diagrams:** rendering uses the engine's cached scene/layout and the
  card wraps the painter in `RepaintBoundary`; performance is covered by a
  30-node flowchart budget test.

## Supported diagram types (M4)

All 28 diagram types detected by `mermaid_core` are available, including
`flowchart`/`graph`, `sequenceDiagram`, `stateDiagram-v2`, `classDiagram`,
`erDiagram`, `gantt`, `pie`, `journey`, `timeline`, `mindmap`, `gitGraph`,
`quadrantChart`, `xychart-beta`, `requirementDiagram`, `sankey-beta`, etc.
Diagram source may set `theme`, `themeVariables`, `look: handDrawn` and
`layout` as in Mermaid 12; Locus provides the base theme and default layout.

## Tests

- `test/mermaid_diagram_test.dart` — M0/M4 sample set (11 diagram types),
  reading integration, Live Preview source/preview switching, `/mermaid`
  command, zoom/fullscreen, invalid syntax fallback, export menu (SVG/PNG/Sketch),
  HTML/PDF export embedding, plugin-hook precedence, light/dark palettes and
  large-diagram performance.
- `test/mermaid_golden_test.dart` — Calm Paper light/dark goldens in
  `test/goldens/mermaid_card_{light,dark}.png`.
