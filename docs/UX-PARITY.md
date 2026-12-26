# Graphink — Obsidian UX Parity Progress

Reference plan: [`docs/UX-PARITY-PLAN.md`](UX-PARITY-PLAN.md) (also stored in the vault as
`projects/baglamsal-graf/Graphink-Obsidian-UX-Parity-Plan.md`).

Decisions in force (K8, 2026-12-26):
- Experience parity with Obsidian is the target; visual skin stays Graphink/Neomodern
  (Monokrom + REC tokens).
- Obsidian `.obsidian/plugins` JS/DOM plugins and CSS snippets/themes are not executed;
  Graphink keeps its own QuickJS sandbox + plugin API.
- Canvas/Bases and Formatting Keyboard/Markdown Gamepad are later work (Formatting
  Keyboard v1 = U9).
- Editor engine decision (2026-12-26): **`livemd_flutter` 0.6.1 (MIT)** is the primary
  Live Preview engine (continuous Obsidian-style source projection, wikilinks, tables,
  callouts, tasks, media, IME/undo support); the existing source editor remains as the
  Source mode fallback.

## U1 — Workspace shell (complete for first release)
- `lib/core/workspace_v2.dart` + `lib/state/workspace_session.dart`: pane/tab tree
  (`WorkspacePaneLeafV2` / `WorkspacePaneSplitV2`), view kinds, stacked panes, sidebar/
  ribbon state, pinned sidebar note, JSON codec, corrupt-state fallback.
- Unified persistence in `.graphink/workspace.json` (version 2): legacy v1 pane trees are
  migrated into v2 note tabs on load; the legacy `WorkspaceLayout` model remains in memory
  for old APIs/tests only.
- Desktop shell: ribbon, collapsible/resizable left sidebar (Files / Search / Bookmarks),
  main pane tree with per-pane tab strips, resizable horizontal/vertical splits, right
  sidebar (Backlinks / Outgoing / Outline / Tags / Properties), status bar, persistent
  vault menu toolbar, stacked tabs mode (vertical page stack), tab context menu, pin,
  tab drag reorder and pane-to-pane move, note tab sync, read-only preview for unfocused
  note panes.
- First-run/default workspace: fresh disk vaults open the active note with the file
  sidebar; real first launch with no saved vault opens the Vault Manager. The sample vault
  keeps the graph as its welcome view.
- Drag/drop: note rows drag onto left sidebar (open in new tab), right sidebar (pin note),
  another folder (move), or the editor (insert `[[wikilink]]`); tabs drag between panes.
- Shortcuts: `Ctrl+T`, `Ctrl+W`, `Ctrl+Tab` / `Ctrl+Shift+Tab`, `Ctrl+E`, `Ctrl+P`,
  `Ctrl+O`, `Ctrl+Shift+F`, `Ctrl+F/H`, `F2`, `Ctrl+,`.
- Known platform limit: OS-level pop-out windows are not available in the current Flutter
  desktop plugin stack; split panes and stacked tabs cover the workflow. Windows URI
  scheme registration remains outside U1.

## U2 — Note view, Live Preview, reading and properties
- **Editor engine:** `livemd_flutter` Live Preview is the default edit surface with
  Obsidian-style inline formatting, caret-visible source, task checkboxes, callouts,
  tables, media, undo/redo and IME; a Live Preview / Source switch preserves the original
  source editor for raw Markdown editing.
- **Properties:** inline `NotePropertiesPanel` at the top of the note view with typed
  icons, edit dialog (text/list/number/bool), add/remove, backed by `NoteEditorOps`.
- **Editing assistance:** `[[` autocomplete for notes, aliases, headings (`[[Note#...`,
  `[[#...`) and block ids (`#^id`), `[[##` vault heading search, `/` slash commands
  (headings, lists, tasks, quote, callout, code, table, divider, link) with keyboard
  selection, find/replace, auto-save, conflict handling, version history, local mini graph.
- **Reading view:** custom block renderer with callout types/icons, clickable task
  checkboxes that update source, note embeds (`![[Note]]`), image embeds, fenced code
  blocks with language label + copy button, tables, lists, wikilinks/aliases, local images;
  existing Markdown renderer used for remaining blocks.
- Still later: foldable callouts, math/footnotes full rendering, inline backlinks at note
  bottom, mobile editor toolbar/Formatting Keyboard (U6/U9).

## U3 — Vault manager and file explorer (complete for first release)
- `VaultManagerOverlay` (`Manage vaults` from ribbon/vault menu): create vault, open folder
  as vault, recent vault list with active badge, open, rename, move, copy path, copy vault
  ID, remove from list; controller `createVault/renameVault/moveVault/removeRecentVault/
  duplicateNote`; recent paths persisted.
- First-run onboarding: owned app launch with no saved vault opens the Vault Manager;
  injected-controller test/automation keeps the sample vault.
- File explorer: sort menu (name A–Z/Z–A, modified new/old), expand/collapse all,
  auto-reveal active file, multi-select (Alt/Ctrl toggle, Shift range) with bulk bar
  (bookmark/move/trash), duplicate note, copy vault-relative path, copy `graphink://open`
  URL, open in new tab, open to the right, reveal in file system, open in default app,
  search in folder, drag note onto folder to move; configurable delete confirmation and
  trash behavior (vault `.trash` or permanent) in Settings → Files.
- Still later: duplicate folder, system trash integration, keyboard explorer navigation.

## Verification (2026-12-26)
- `flutter analyze --no-fatal-infos`: clean
- `dart run tool/check_l10n.dart`: EN/TR key parity (388 keys)
- `flutter test`: green suite (legacy + workspace v2 + UX completion tests)
- `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test`: green
- `flutter build linux --release`: verified
