# Graphink — Obsidian UX Parity Progress

Reference plan: [`docs/UX-PARITY-PLAN.md`](UX-PARITY-PLAN.md) (also stored in the vault as
`projects/baglamsal-graf/Graphink-Obsidian-UX-Parity-Plan.md`).

Decisions in force (K8, 2026-12-26):
- Experience parity with Obsidian is the target; visual skin stays Graphink/Neomodern
  (Monokrom + REC tokens).
- Obsidian `.obsidian/plugins` JS/DOM plugins and CSS snippets/themes are not executed;
  Graphink keeps its own QuickJS sandbox + plugin API.
- Canvas/Bases and Formatting Keyboard/Markdown Gamepad are later work (Formatting
  Keyboard v1 = U9). Editor engine selection is pending the U0 spike and Melih's approval.
- First release path: U0 → U1 → U2 → U3 → U4 → U5 → U6 → U7 hardening.

## Current implementation status

### U1 — Workspace shell foundation (implemented, iterating)
- `lib/core/workspace_v2.dart` + `lib/state/workspace_session.dart`: pane/tab tree
  (`WorkspacePaneLeafV2` / `WorkspacePaneSplitV2`), view kinds, sidebar/ribbon state,
  JSON codec, corrupt-state fallback, persistence in `.graphink/workspace-v2.json`.
- Desktop shell: vertical ribbon, collapsible/resizable left sidebar (Files / Search /
  Bookmarks), main pane tree with per-pane tab strips, resizable horizontal/vertical
  splits, right sidebar (Backlinks / Outgoing / Outline / Tags / Properties), bottom
  status bar, persistent vault menu toolbar.
- Tabs: open/activate/close, context menu (new/close/split right/split down/pin), pin,
  drag reorder, drag tab to another pane, note tabs synced with note selection, avoid
  duplicate editor mutations by rendering non-focused note panes read-only.
- Shortcuts: `Ctrl+T`, `Ctrl+W`, `Ctrl+Tab` / `Ctrl+Shift+Tab`, `Ctrl+E` edit/read,
  `Ctrl+P`, `Ctrl+O`, `Ctrl+Shift+F`, `Ctrl+F/H`, `F2`, `Ctrl+,` (existing bindings
  preserved).
- Still open for U1: first-run default workspace choice, unified `workspace.json` v2
  migration/legacy sync, pop-out/stacked tabs, drag file to sidebar, full text drag-drop.

### U2 — Note view, editor, reading and properties (partial)
- Inline Obsidian-style `NotePropertiesPanel` at the top of the note view: typed icons,
  edit dialog (list/bool/number/text), remove property and add property backed by
  `WorkspaceController.setSelectedNoteProperty/removeSelectedNoteProperty`.
- `Ctrl+E` toggles reading/edit mode; existing source editor features remain (wikilink
  autocomplete, find/replace, version history, conflict handling, auto-save).
- Still open: background evaluation spike for `livemd_flutter` vs `live_markdown_editor`
  (Live Preview engine) and Melih's approval; advanced reading blocks (callouts, embeds,
  task toggle, code copy), heading/block link completion, slash commands, mobile editor
  toolbar/Formatting Keyboard/U9.

### U3 — Vault manager and file explorer (partial)
- `VaultManagerOverlay` (`Manage vaults` from ribbon/vault menu): create vault, open folder
  as vault, recent vault list with active badge, open, rename, move, copy path, copy vault
  ID, remove from list. Controller methods: `createVault`, `renameVault`, `moveVault`,
  `removeRecentVault`, `duplicateNote`; preferences `saveRecentVaultPaths`; async sidecar
  writes are allowed to settle before moving an active vault.
- File explorer: sort menu (name A–Z/Z–A, modified new/old), expand/collapse all,
  auto-reveal active file (expands ancestors), duplicate note, copy vault-relative path,
  copy `graphink://open?...` URL, drag note onto folder to move.
- Still open: true first-run onboarding (currently sample vault remains the fallback),
  multi-select (Alt/Shift), context-menu open in new tab/split, reveal in system file
  manager, open in default app, configurable trash behavior, folder search.

## Verification (2026-12-26)
- `flutter analyze --no-fatal-infos`: clean
- `dart run tool/check_l10n.dart`: EN/TR key parity
- `flutter test`: all tests green (workspace v2, vault manager, properties and legacy suite)
- `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test`: unchanged core green
- `flutter build linux --release`: verified
