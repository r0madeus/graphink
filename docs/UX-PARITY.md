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

## U4 — Discovery and navigation (implemented)
- **Rust search operators:** full-text query extensions for `content:`, `match-case:`,
  `ignore-case:`, `task:`, `task-todo:`, `task-done:`, property queries `[key]`,
  `[key:value]`, `[key:null]`, `OR` alternatives, numeric/comparison operators
  (`>`, `>=`, `<`, `<=`), plus existing boolean/phrase/regex/scope/tag/path/file filters.
  Covered by `rust/tests/search_core.rs` (`search_supports_obsidian_operator_extensions`).
- **Search sidebar:** match-case/regex toggles, sort menu (relevance/file/modified),
  collapse results, explain search terms panel, copy results, bookmark/save searches,
  saved searches + history views, result counts/timing, note hover previews.
- **Embedded query blocks:** ```query fenced blocks render live search result lists in
  reading view.
- **Command palette:** pinned commands, recent commands (persisted in `commands.json`),
  pin/unpin toggle in palette, Shift+Enter pins, hotkey display, full command search.
- **Quick switcher:** recent notes when empty, fuzzy results, creates exact note entry,
  Shift+Enter creates exact note even with matches, Ctrl+Enter opens in new tab,
  Right arrow opens a file actions submenu (open in new tab/right, rename, delete,
  bookmark, copy path).
- **Sidebar panels:** backlinks with linked/unlinked mentions and filter; outgoing links;
  outline; tag counts; file properties backed by the inline properties editor; note
  bookmarks include saved searches.
- **Page preview:** hover cards on explorer rows and search results.
- **Named workspaces:** save/load/delete layouts in `.graphink/workspaces.json`.
- Existing Daily notes, Templates, File recovery/version history, Word count, Slash
  commands and Graph/Lens/Relation views are exposed through the new shell and palette.

## U5 — Settings, appearance, hotkeys and core plugin center (implemented)
- Category rail with settings search: General, Editor, Files & links, Appearance,
  Hotkeys, Core plugins, Plugins, About.
- Editor default mode (Live Preview / Source) persisted per vault; Files deletion
  confirmation and trash behavior; Daily/Templates folders; vault open/reload.
- Appearance: Neomodern (Monokrom + REC) theme identity, font scale, reduced motion.
- Hotkeys: searchable command list, edit multi-chord binding, reset all defaults.
- Core plugins: module toggles with dependency protection, module settings forms.
- Plugins: plugin manager entry point; About shows version `0.5.0+7`.

## U6 — Mobile core (implemented)
- Phone shell: top header (left sidebar, vault title, more-options menu, right sidebar),
  bottom navigation bar (tabs, back/forward history, quick switcher, search, new note),
  phone tab switcher sheet (pin/close/new tab/switch tab), sidebars as slide-over
  drawers with edge-swipe gestures, and editor toolbar (link, task, callout, bold,
  commands, Live/Source toggle, find, undo/redo) shown while editing.
- Existing compact graph canvas and note drawer remain for tablet/phone content.
- Deferred to U9 per plan: Formatting Keyboard, Markdown Gamepad, pull-down quick action,
  Quick Capture/share sheet, Android widgets/Quick Settings tiles, native interface.

## U7 — Hardening, performance, accessibility and first-release gate
- Tests: legacy suite + workspace v2 + UX completion + U4/U5/U6 tests; Rust search
  operator tests; 105 Flutter tests, 30 Rust tests.
- Accessibility: semantic labels on workspace tabs and ribbon buttons, tooltips on icon
  actions, keyboard focus color token, reduced motion, TR/EN l10n parity (450 keys).
- Performance: Live Preview engine integration, debounce/sidecar persistence queue,
  existing 5 MB/2000-line and benchmark gates; CI runs analyze/l10n/Rust/Flutter tests
  and Linux/Windows/Android release builds on main push.
- Known deliberate limits: OS pop-out windows; CSS snippet/Obsidian binary plugin
  compatibility; system trash integration (vault `.trash` or permanent provided);
  Canvas/Bases, Formatting Keyboard/Markdown Gamepad and mobile extras are post-v1
  (U9/U10). 1.0 tag remains Melih's explicit approval.
