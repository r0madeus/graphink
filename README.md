<p align="center">
  <img src="assets/icon/graphink_logo.svg" alt="Graphink logo" width="96" height="96" />
</p>

# Graphink

A cross-platform, local-first concept graph lens for Markdown vaults built with pure **Flutter + Dart**.

## Core Principles

- **Obsidian-compatible Markdown source of truth:** Open any local folder of `.md` notes with zero lock-in. Plain `[[Note]]`, `[[Note|Alias]]`, and `[[Note#Heading]]` wikilinks work out of the box, `.obsidian/` is skipped, and `aliases` resolve automatically.
- **Typed, directed relations:** Express semantic relationships without breaking Obsidian links using YAML frontmatter (`relations:` / `iliskiler:`) or Dataview-compatible inline fields (`exception:: [[Concept]]`, `basis:: [[Concept]]`).
- **Two focused views:**
  - **Network:** Force-directed overview with relation-type filters and zero idle CPU once settled.
  - **Context Lens:** Deterministic layered focus mode placing upper concepts above, sub-concepts below, basis/cause on the left, and exceptions/contrasts on the right.
- **Active Recall (Occlusion):** Hide concept labels, relation labels, or both with one click and reveal on inspection.
- **Sharp-Contrast Instrument UI (Monochrome + REC):** `#09090B` graphite canvas, `#FAFAFA` primary ink, `#E5484D` REC signal for focus/exceptions/contrasts, `1px` borders, `2–4px` radii, embedded `Plus Jakarta Sans` + `JetBrains Mono` fonts, zero decorative shadows.
- **Scales cleanly:** Barnes-Hut quadtree force layout ($O(N \log N)$ above 64 nodes) with viewport culling and automatic last-vault restore.

## Keyboard Shortcuts

- `Ctrl/Cmd+K` — Focus concept search
- `Ctrl/Cmd+N` — Create new concept note
- `Ctrl/Cmd+S` — Save note while editing
- `F` — Fit graph to viewport
- `R` — Cycle Recall (Occlusion) mode
- `Space` — Toggle Network / Context Lens
- `Esc` — Exit edit mode, clear search, or deselect

## Development

```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run -d linux
```
