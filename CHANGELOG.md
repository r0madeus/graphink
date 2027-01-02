# Changelog

All notable changes to Locus are documented here. Versions follow
`vMAJOR.MINOR.PATCH` in `pubspec.yaml` / `Cargo.toml`, newest first.

## 0.21.0+31 — 3-Way Merge, Split View Live Sync, English Hunspell & Platform Hardening (2027-01-02)
- **3-way conflict resolution:** added pure-Rust Myers/diff3 line merging (`vault_merge_three_way`) and a calm `NoteConflictDialog` supporting auto-merge, conflict-marker editing, keep local, reload from disk, and inline hunk diff inspection, plus `NoteDrawer` lifecycle flush on app pause/detach.
- **Split View live preview & scroll sync:** non-focused split panes viewing the same note now update live as you type via selective `ValueListenable` slices and offer a one-tap linked scroll sync toggle, alongside an active-pane top focus bar.
- **English Hunspell spellcheck (`en_US`):** replaced the temporary FrequencyWords fallback with gzip-compressed `wooorm/dictionaries` `dictionary-en` v4.0.0 (`MIT AND BSD` / SCOWL), supporting English morphology, contractions, possessives, and academic/legal vocabulary while shrinking embedded dictionary assets by 86 KB.
- **Large-note editing & modularity:** notes at or above 25,000 characters open automatically in Source mode with lazy Live Preview sync and a one-tap opt-in banner; split all five large Dart shell/editor/settings/controller files into modular `part` files with selective controller listeners.
- **Capsule & Mobile/Desktop UI polish:** upgraded `CapsuleSurface` (44×44 touch Semantics, keyboard focus, smooth micro-motion, optional border) and `LocusSegmentedSwitch` touch height, added a one-tap mobile Read/Edit header toggle, 48px floating mobile pill with 44×44 targets, Android Predictive Back-safe drawer swipe margins, `MobileMarkdownGamepad` scroll fade & non-exiting keyboard dismiss, unified graph floating pills, and clickable `#tag` capsules.
- **Windows, Android & Supply Chain:** restored Windows x64 CI and releases (`setup.exe` + portable `.zip` + Win11 Snap Layouts + `locus://` protocol), enforced Android 16 KB ELF alignment with `locales_config`, `backup_rules`, `lintRelease` on JDK 21, and pinned Flutter 3.50.4 CI; added SLSA build provenance attestation, RUSTSEC security CI, Dependabot, `PRIVACY.md`, `docs/README.md`, `docs/RELEASING.md`, and automated release tooling (`bump_version.py`, `check_repo_hygiene.py`).

## 0.20.1+30 — Flatpak Offline Rust Toolchain Fix (2027-01-02)
- **Flatpak release build:** set `RUSTUP_TOOLCHAIN=1.100.1` in the Flatpak manifest so building `locus-mcp` inside the offline sandbox uses the preinstalled minimal toolchain instead of trying to download `rustfmt`/`clippy` declared in `rust-toolchain.toml`.

## 0.20.0+29 — Local MCP Bridge, Rust Core Expansion, Calendar & UI Fluidity (2027-01-02)
- **Local MCP bridge:** 27-tool local Model Context Protocol bridge (`locus-mcp` stdio shim + Rust MCP runtime) with read/propose/audit/undo workflows, desktop Settings controls, Windows named pipe/DPAPI support, and Flatpak app-runtime socket support (`flatpak run --command=locus-mcp`).
- **Rust core migration (phases 1–6):** moved note lock (`PBKDF2` + `AES-256-GCM`), local secret store, sidecar/insights and note statistics, incremental concept graph construction, DOCX/Notion/ZIP/gzip archive & export path safety, Hunspell-backed Turkish/English spellcheck (`ferrolex`), and RSS/ICS/Readability parsing into Rust, dropping `pointycastle`, `xml`, and runtime `archive` from Dart.
- **Unified calendar & ICS subscriptions:** month/week calendar views combining daily notes, dated tasks, and read-only external `.ics` subscriptions with XDG portal file picker fixes on Linux.
- **UI fluidity & semantic capsules:** cached complex Markdown editor blocks, lazy `ListView.builder` reading view sections, instant pane swaps without `AnimatedSwitcher` jank, and the `CapsuleSurface` primitive (`docs/CAPSULE.md`) rolled out across filter, mode, settings, graph, and RSS chips with golden coverage.
- **Packaging & security hardening:** gzip-compressed embedded spellcheck dictionaries and removed duplicate Flutter spellcheck assets (~8.7 MB smaller release artifacts), replaced `rustls-rustcrypto` alpha with `rustls` + `ring`, and added `CODE_OF_CONDUCT.md` and `ACCESSIBILITY.md`.

## 0.19.0+28 — Mermaid Diagrams, Modules & Mobile Obsidian UI (2027-01-01)
- **Mermaid diagrams:** first-class rendering for 28 diagram types via `mermaid_flutter`/`mermaid_core`, with reading view and Live Preview support, `/mermaid` command, mobile insert chip, Calm Paper theme, auto-fit, Copy SVG, SVG/PNG export, `.excalidraw` Sketch export, and HTML/PDF/print PNG export.
- **Modular settings and plugins:** module settings and command dialogs, contribution counts, filtered hotkeys, collapsible Community plugins tree, plugin-focused manager overlay, settings search across plugins and modules, safe mode, bundled plugin update checks, per-plugin details/data/logs/retry/uninstall actions, 44px touch targets and status badges.
- **New note workflows:** random note, incoming/outgoing Footnotes sidebar panel with line jump, split note at heading or cursor, `---` slideshow, unique timestamped notes with templates, graph ambient motion and inline backlinks preferences, and AES-256-GCM `LocalSecretStore` for plugin secrets.
- **Mobile Obsidian layout:** simplified top bar (drawer, overflow menu, right sidebar), single document title without duplication, hidden properties/tag strip on phones, floating tabs/search pill and accent new-note FAB, floating formatting bar, full-width drawer, and automatic reveal of the active note's folder.
- **Desktop and mobile fixes:** removed the duplicate vault switcher row in the left sidebar, separated graph stats pill and zoom controls on desktop/mobile/tablet, simplified the mobile tab count pill, serialized `.locus` sidecar writes to prevent out-of-order settings saves, and fixed editor title-key transitions between notes.
- **Project hygiene:** generated iOS scaffolding is removed from the working tree and ignored in `.gitignore`.

## 0.18.0+27 — Offline Dictionary & UI Polish (2027-01-01)
- **Offline English dictionary:** look up English words from a bundled dictionary pack without a network connection.
- **Obsidian-style UI actions:** selection context menu with Heading / Format / Insert submenus, compact vault switcher popup, note statistics dialog, tab quick actions, per-note icons and foldable single-accent callouts.
- **Mobile polish:** graph overview fit, cleaner note header, hanging-indent nested lists, reordered formatting toolbar, tab previews, full-width drawer, full-screen Settings, right-aligned switches, language chips and hidden inactive back/forward arrows.
- **Desktop chrome:** consistent window chrome and table/status bar refinements.
- **Stability and docs:** dense-folder cleanup and PDF render test stabilization; README rewritten with desktop/mobile screenshots and current feature overview.

## 0.17.1+25 — Linux VRAM Fix & Flatpak Release (2026-12-31)
- **Much lower Linux VRAM usage:** Linux defaults to Skia (`LOCUS_RENDERER=impeller` opts in), ambient graph sway is off by default, hidden tabs pause tickers and the tab-switch animation layer was removed; idle VRAM dropped from ~502–521 MB to ~133–160 MB on the test laptop.
- **Flatpak + AppImage releases:** Linux releases now ship both a Flatpak bundle and the portable AppImage; AppImage keeps signed in-app updates while Flatpak updates through a newer bundle (or Flathub once accepted).
- **Desktop identity:** updated `.desktop` identity and the new "locus." wordmark icon, including `X-AppImage-Version` metadata.

## 0.17.0+24 — Home Dashboard & Insights (2026-12-31)
- **Customizable Home dashboard:** responsive 1/2/3-column widget grid persisted in `.locus/home.json`; reorder, resize, configure, hide, remove and reset widgets from a categorized add-widget drawer.
- **Writing heatmap and insights:** 26-week writing heatmap with streaks and totals, plus a local `.locus/insights/<device>.jsonl` store that merges across devices without telemetry.
- **Eight Home widgets:** heatmap, compact calendar, recent notes/bookmarks, RSS highlights, quick capture, open tasks, vault pulse and concept spotlight; QuickJS plugins can contribute widgets via `locus.home.registerWidget`.

## 0.16.1+23 — AppImage & Security Hardening (2026-12-30)
- **Linux AppImage with self-update:** Linux releases switched from `tar.gz` to a Minisign-verified AppImage with atomic in-place self-update via `$APPIMAGE`.
- **External video playback:** removed `media_kit` / `libmpv`; video cards open in the system player, dropping the Linux runtime dependency and shrinking the Android APK.
- **Security and data integrity:** fixed nine audit findings across attachment health, locked-note protection and vault replace, external file launch, export path containment, PBKDF2 lock envelope validation, Notion ZIP/UUID import safety, DOCX ZIP-bomb and bold parsing, and the version history dialog.
- **Release scope:** Windows CI/release jobs were removed for now so releases focus on Linux AppImage and Android APK.

## 0.16.0+22 — Core Gaps, Formats & Sketch (2026-12-30)
- **Daily-use gaps:** OS drag-and-drop import, interactive Markdown tables, vault-wide find/replace with diff preview, HTML/PDF export and print, local Turkish/English spellcheck, URL-over-selection links, Note Composer extract/merge, dated task reminders, attachment cleanup, snapshot diff viewer, onboarding with Notion ZIP import, PDF text selection and embedded video.
- **Formats and viewers:** editable `.txt`/`.log`, JSON/YAML/XML/HTML previews, SVG viewer, CSV tables with `.base` conversion, HEIC/HEIF fallback, read-only DOCX preview with Markdown import, and a generic card for unsupported files.
- **PDF, Sketch and vault features:** PDF highlights to Canvas cards with Tidy Up, smart folders, focus mode/typewriter scrolling/auto-pair, supertag YAML schemas, per-note PBKDF2 + AES-256-GCM password locks, and a pure-Flutter Sketch module using `.excalidraw` files with SVG export.
- **Editor, plugins and tests:** nested list guides and inline/display math in Live Preview, Flashcards SRS 1.1.0 (SM-2), 10k-note Linux benchmark harness, and fixes for table carets, regex replacement, Notion UUID filenames and atomic saves (245 Flutter tests, 45 Rust tests).

## 0.15.1+21 — Calm Paper Design System (2026-12-30)
- **Unified design system:** standardized desktop/mobile geometry (44/52px bars, 28px status bar, 46px ribbon, 52px modal header), concentric radii, a 4-tier icon scale and hairline dividers.
- **Shared UI kit:** introduced `LocusViewToolbar`, `LocusIconButton`, `LocusPillChip`, `LocusSegmentedSwitch`, `LocusBadge`, `LocusSectionLabel`, `LocusEmptyState` and an upgraded modal shell.
- **Visual cohesion pass:** removed boxy borders, hardcoded colors, raw text styles and fractional icon sizes across all shell, editor and studio surfaces; fixed dialog/blockquote border assertions and narrow sidebar tab fitting (206 Flutter tests, 45 Rust tests).

## 0.15.0+20 — Settings, Mobile & Studio Polish (2026-12-29)
- **Settings, vault and plugins:** two-column Settings with reactive core-plugin schemas, key-capture shortcut recorder, embedded Plugin Manager, two-column Vault Switcher with actionable Vault Health Center, localized relation queries and a cancellable Markdown update dialog.
- **Tablet and mobile ergonomics:** large tablets (`>= 960px`) use the multi-pane workspace while keeping 44px touch targets; swipe-to-close drawers, improved Markdown gamepad with undo/redo/long-press repeat and a pin-protected tab switcher.
- **Canvas, Bases and studio views:** lossless Obsidian JSON Canvas round-tripping, live-syncing Bases, labeled local graph with depth 1–2, quick-note capture, PDF zoom and side-by-side annotations, media playback offsets and RSS feed refresh/delete.

## 0.14.0+19 — Editing & Workspace Polish (2026-12-29)
- **Theme, motion and performance:** unified semantic palette tokens, compact Obsidian controls, isolated `ThemeData` rebuilds, proper exit animations and debounced workspace persistence.
- **Desktop shell, tabs and splits:** unified 40px top bars, top-rounded tabs with wheel scroll, middle-click close, pinned-tab protection, cross-pane drag-and-drop, hairline split dividers and horizontal stacked tabs.
- **Editor, reader and properties:** per-note isolated undo history, IME composing fix, formatting shortcuts, non-jumping `[[` and `/` popovers, unified Live Preview/Reading typography, copyable code blocks, semantic callouts, compact Properties panel and Markdown pop-out windows.
- **Palettes, search, explorer and sidebars:** route-guarded command palette, keyboard-navigable global search and file explorer, scrollable hover previews, state-preserving sidebar `IndexedStack` and clickable Outline (194 Flutter tests, 45 Rust tests).

## 0.13.0+18 — PDF Highlights & Turkish/Fuzzy Search (2026-12-28)
- **PDF highlights & annotations:** draw highlight rectangles on PDF pages on Linux, Windows and Android; add optional quote/note, persist them in `<vault>/.locus/pdf-annotations.json`, edit/delete them, jump to their page, and send highlights to the active note (or a new Inbox note) with a `[[file.pdf#page=N]]` link. The PDF toolbar is now horizontally scrollable with 44px touch targets and localized labels.
- **Turkish & fuzzy search:** lexical search now tolerates Turkish suffixes (`istisna` ↔ `istisnanın`), final-consonant softening (`ağaç` ↔ `ağacı`, `kitap` ↔ `kitabı`, `renk` ↔ `rengi`), and single/double-edit typos while FTS still provides ranking candidates and span highlighting. Search input remains folded for Turkish dotted/dotless I and diacritics.
- **Tests:** added PDF annotation model/store tests and Turkish suffix/consonant/typo search tests.

## 0.12.0+17 — Locus Rebrand (Graphink → Locus) (2026-12-28)
- **Renamed to Locus:** application name, UI/l10n strings (EN/TR), Dart package (`locus`) and imports, public classes/files (`LocusCore`, `LocusPalette`, `LocusModule`, …), Rust crate (`rust_lib_locus`), icon asset, installers (`locus.iss`), release assets (`Locus-*`), updater repository (`r0madeus/locus`), CI workflows and documentation.
- **New native identities:** Android namespace/applicationId, Linux/Windows application ID and native MethodChannels are now `com.r0madeus.locus`; URL scheme is `locus://`.
- **Backward-compatible migration:** vault sidecar state moves automatically from `.graphink/` to `.locus/`; legacy `graphink://` links, `graphink-plugin.json` plugin manifests, `graphink.*` QuickJS plugin API alias and `minGraphinkVersion` are still accepted; desktop app data/cache/preferences migrate from legacy `graphink` directories on first launch.
- **Signed in-app updates (all platforms):** release workflow now signs `SHA256SUMS.txt` with Minisign 2.0.1 (`SHA256SUMS.txt.minisig`, fail-closed `MINISIGN_SECRET_KEY`, see `docs/UPDATE-SIGNING.md`); the app verifies the signature against the compiled-in public key before downloading from official Locus release URLs and checks SHA-256 against the signed list. Windows launches the setup and exits; Linux performs an atomic tar.gz bundle swap + relaunch with manual fallback for read-only/dev installs; Android hands the APK to the system installer. Added localized update messages and tests.
- **UI/UX mobile & desktop polish:** enforced 44px touch targets across mobile chrome, file explorer, sidebar, editor gamepad, tab switcher, settings and dialogs (desktop stays dense); combined OS text scaling with the in-app font scale; unified reduced-motion with the OS setting; landscape phones stay in full-screen phone layout; overflow-safe explorer toolbar and responsive dialogs; localized mobile gamepad tooltips.
- **Backup, restore & vault health:** Manage Vaults now includes one-click ZIP backup (notes, attachments, `.locus`/`.obsidian` sidecars; skips `.trash`, `.git`, `node_modules`, symlinks; atomic write), safe restore into a brand-new vault folder (zip-slip/symlink/encrypted/oversize entry rejection; never overwrites existing vaults) and a health check (broken links, missing attachments, orphan and empty notes).
- **Security hardening:** vault paths and symlinks escaping the vault are rejected for reads/writes/plugins; plugin HTTP rejects control characters/header injection; plugin ZIP extraction enforces archive/entry limits with bounded streaming decompression; official Android releases fail closed if the signing keystore secret is missing.
- **Tests:** added compatibility tests for sidecar directory migration, desktop preferences/data migration, legacy manifest/API alias and legacy deep links, responsive/text-scaling tests, backup/restore/health and symlink/security hardening tests.

## 0.11.1+16 — Calm Paper / Obsidian Minimal UI/UX Overhaul & Chrome Mobile Tab Grid (2026-12-28)
- **Calm Paper Design Language:** Introduced low-strain **Calm Paper Dark** (`#1B1B1D` / `#141416`, soft off-white text, quiet borders) as the default dark theme, refined **Paper Light**, and preserved **Neomodern Dark** as a selectable theme under Settings → Appearance.
- **Pure Paper Editor (Mobile & Desktop):** Removed the stacked 30px status/icon bar and 36px formatting chip strip from the writing surface so notes show only a borderless `28px` inline H1 title and generous typography (`16px` mobile / `15.5px` desktop, `1.65` line height); Find & Replace (`Ctrl+F`) and `[[` / `/` suggestions appear strictly on-demand.
- **Unboxed Mobile Keyboard Bar & Insert Sheet:** Redesigned `MobileMarkdownGamepad` into a borderless 44px Obsidian Mobile-style bar with `+` Insert bottom sheet (preserving modular Voice Record & Camera contributions, Attach Image, Wikilinks, Relations, Table, Math, Callout), Undo/Redo, Cursor/Indent toggle, and Dismiss Keyboard.
- **Clean Mobile & Desktop Navigation:** Folders in File Explorer now start **collapsed by default**; replaced the mobile tab switcher with a **Chrome Mobile-style full-screen 2-column grid** (`MobileTabSwitcherScreen`); added a module switcher (`Quick notes`, `RSS Reader`, `Graph`, `Canvas`, `Bases`) and Vault/Plugins/Settings footer to the mobile Left Drawer; made the mobile top header borderless (`48px`) and scoped its `⋮` menu strictly to active-note actions; aligned desktop `NoteDrawer` headers to `24px` paper margins.

## 0.11.0+15 — Modular Local-First RSS Reader, Rich HTML Mode & Automation Engine (2026-12-28)
- **Local-First, Syncthing/Git-Friendly RSS Engine (`lib/core/rss/`):** Two-layer separation keeps triage data in `.locus/rss/` (`feeds.json`, `rules.json`, per-feed `items/<id>.json`, and conflict-free append-only `state/<device>.jsonl` with LWW merge) so raw feeds never pollute the Markdown vault. Supports RSS 2.0, RSS 1.0 (RDF), Atom 1.0 (GitHub/YouTube), JSON Feed 1.1, HTML/YouTube feed discovery, OPML 2.0 import/export, `ETag`/`If-Modified-Since` (`304`) conditional parallel refresh, Readability full-text extraction + HTML-to-Markdown conversion, and optional offline image archiving (`attachments/rss/`).
- **4-Mode Vault Archiving & Rule Engine:** Manual read-only, Star-to-Vault, Regex/Keyword rule-based auto-save (custom target folder & tags), and idempotent Daily Digest (`YYYY-MM-DD-RSS.md`).
- **Responsive RSS Reader (`RssReaderView`) with 3 Reading Modes:** 3-column desktop / 2-column tablet / 2-level mobile UI with **Rich HTML** (default, pure-Flutter theme-aware & script-safe `flutter_widget_from_html_core`), **Markdown** vault preview, and **Open in browser**, plus 1-click *Fetch full text*, *Save to vault* / *Open note*, *Quote to note*, Podcast `<enclosure>` playback, and feed/rules/OPML dialogs.
- **Full Modularity (`rss-reader`, `quick-notes`, `pdf-viewer`, `media`, `camera`):** Added toggleable `RssReaderModule` (`LocusModule`) with Ribbon action, Command Palette commands, live Status Bar unread counter, Settings schema, desktop periodic timer / mobile foreground stale-check, and LIFO cleanup; also completed modularity cleanup (`FileViewerRegistry.inlineBuilder`, `EditorToolbarContribution`).

## 0.10.0+14 — Modular FileViewerRegistry, Quick Notes (Keep Mode), PDF Viewer & Media/Camera Suite (2026-12-28)
- **Settings & Android Signing (Faz 0):** Added *Default view for notes* (`Editing (Live Preview)` / `Reading view`) toggle in Settings → Editor, wired optional `ANDROID_KEYSTORE_BASE64` permanent signing in Release CI, and added `docs/ANDROID_SIGNING.md`.
- **Modular `FileViewerRegistry` & Google Keep Mode (Faz 1):** Added extension-based tab viewer registry (`FileViewerRegistry`) and `QuickNotesBoardView` (1–4 column Masonry card grid over plain `.md` files with colors, pinning, inline checklist toggling, and bottom quick capture bar).
- **In-Vault PDF Viewer & Citations (Faz 1):** Added `PdfViewerView` with native Android `PdfRenderer`, Linux `pdftoppm`/`pdftotext`, pure-Dart fallback, `[[file.pdf#page=N]]` wikilink jumping, and 1-click page citations.
- **Voice Recording, Media Player, Camera & QuickJS API v2.1 (Faz 2):** Added `MediaService` (native Android `MediaRecorder`/`MediaPlayer`/`ACTION_IMAGE_CAPTURE` + Linux subprocess support), `MediaPlayerView`, inline `![[audio/video]]` player cards in notes, clickable `[mm:ss]` timestamp seek links, and QuickJS `locus.media` & `locus.capture` plugin APIs (`media`, `capture` permissions).

## 0.9.1+13 — Mobile Obsidian UX, dense-folder virtualization & click-to-write flow (2026-12-27)
- **Dense-folder performance:** Replaced eager `ListView` and `O(F²)` scans in `FileExplorerSidebar` with `O(F)` indexing + lazy `ListView.builder` (`itemExtent` virtualization), skipping desktop hover/drag overhead on touch devices.
- **True Obsidian Mobile UX:** Full-screen note view (no hidden `GraphCanvas` mounted behind notes), seamless edge-to-edge `SafeArea` top/bottom chrome, single 50px header (eliminated duplicate note header), 5-icon bottom nav bar with live `[N]` tab count badge, single 44px `MobileMarkdownGamepad` above keyboard, and Android Back button navigating note history first.
- **Click-to-write & clean paper surface:** Real vaults now open notes directly in Live Preview editing mode (auto-saving), with Obsidian-style borderless inline editable H1 document titles, collapsible Connections/Local Graph footer, tap-tail-to-edit in Reading view, and clipboard/file image attach (`Ctrl/Cmd+Shift+V` + attach button).

## 0.9.0+12 — Obsidian parity, 7 API v2 plugins, Canvas, Bases & Mobile Gamepad (2026-12-27)

- **Obsidian-parity File Explorer & Workspace:** fixed duplicate nested folder rendering, added 1px vertical tree indent guides, compact 28px rows, right-click + hover context menus, centered icon toolbar, bottom vault switcher, full keyboard navigation (Arrows/Enter/F2/Delete), drag-to-edge split panes, Back/Forward tab history arrows, Obsidian empty tab screen, and editor-first startup on fresh real vaults.
- **Reader & Markdown Upgrades:** collapsible headings (`#`–`######`), LaTeX display math blocks (`$$...$$`), Markdown footnotes (`[^id]` / `[^id]: ...`), and OS System Trash (Freedesktop Trash on Linux).
- **7 Official Bundled QuickJS API v2 Plugins + Pure-Rust HTTPS/TLS:** added `rustls` + `rustls-rustcrypto` + `webpki-roots` for `https://` plugin fetch, 1-click bundled plugin catalog in Plugin Manager, and 7 ready-to-install plugins (`law-linker`, `smart-cards`, `flashcards-srs`, `calibre-bridge`, `vault-hygiene`, `focus-meter`, `quick-templates`).
- **Canvas, Bases, Pop-Out & Mobile:** Obsidian JSON Canvas 1.0 infinite whiteboard (`.canvas`), Bases Table & Kanban board (`.base`), draggable/resizable in-app floating pop-out note window, Mobile Formatting Keyboard & Markdown Gamepad, Android Share Sheet Quick Capture (`locus://capture`, `locus://daily`), Android home-screen widget, and `key.properties`/env-var Android release signing support.
- **Architecture & Cleanup:** added `LocusThemeExtension` (`ThemeExtension` + `lerp`), split `workspace_shell.dart`, `note_drawer.dart`, `workspace_controller.dart`, and `graph_canvas.dart` into modular `part` files, and removed unused `cupertino_icons`, `material_ui`, `ios/`, and duplicated docs.

## 0.8.1+11 — Native window chrome & OS standards (2026-12-27)

- Linux (GNOME/GTK): client-side `GtkHeaderBar`, dark-theme preference and live header/background colors following the active Locus theme (no more white title bar).
- Windows 10/11: DWM dark mode, caption, text and border colors now follow the active theme (light themes no longer get a dark title bar).
- Android 14/15+: transparent edge-to-edge system bars with icon contrast driven by the in-app theme.
- New `PlatformWindowChrome` bridge (`com.r0madeus.locus/window_chrome`) with tests.

## 0.8.0+10 — Dynamic Theme System & Obsidian-Parity UI/UX Motion Polish (2026-12-27)

- **Dynamic Theme System:** Runtime `LocusPalette` + dynamic `AppTokens` +
  `AppTheme.fromPalette` supporting both dark and light modes across widgets and
  `GraphCanvas`; 3 built-in presets (`Neomodern Dark`, `Paper Light`,
  `Midnight Ink`) + `System (auto)` platform brightness tracking; custom `.json`
  themes stored in `<vault>/.locus/themes/*.json` via `ThemeStore` with
  import/delete UI and swatch previews in Settings → Appearance (EN/TR 462/462).
- **Obsidian-Parity Desktop & Mobile Layout:** Removed redundant 46px global
  desktop top bar in favor of a single unified 38px tab strip; centered desktop
  `NoteDrawer` to 780px readable line width; cleaned phone/tablet chrome into a
  single 48px top header + 50px bottom navigation bar with full-height note
  sheets and zero overlapping floating pills.
- **Motion & Micro-Interaction System:** Added reduced-motion-aware
  `AnimatedOverlayTransition` (backdrop fade + scale for all modals),
  `AnimatedSidebarHost` (smooth desktop sidebar collapse/expand),
  `AnimatedEdgeDrawer` (sliding mobile/tablet drawers and sheets),
  `AnimatedPopoverCard`, `AnimatedSwitcher` (tab kind, reading↔editing, and
  mobile nav↔editor toolbar transitions), and rounded `AnimatedContainer`
  controls with softer geometry (`radiusSm: 6`, `radiusMd: 10`, `radiusLg: 14`).
- **Verification:** 135 Flutter tests (`theme_system_test.dart` &
  `ui_motion_polish_test.dart` included), 34 Rust tests, EN/TR l10n 462/462,
  `flutter analyze --no-fatal-infos` clean.

## 0.7.0+9 — Stabilization, UI Modularity & Plugin API v2 (2026-12-27)

- **P0 Stabilization:** Live Preview ↔ Source controller sync, autosave flush on
  note switch/dispose (`saveNoteById`), unlinked mentions alias fix + Rust index API,
  Quick Switcher `Create` ordering, stacked tabs `PageController` lifecycle,
  narrow-screen `NoteHoverPreview` clamp, and Rust `ops::delete_permanently` with
  recovery snapshot and path containment.
- **P1 UX, Search, Rust & Mobile Polish:** Full Settings search + responsive narrow
  layout + dynamic `package_info_plus` version; Search `Aa` case-sensitivity, per-file
  collapse, $O(M \log M)$ date sort, `task:` explain; Rust `eval_task` line spans,
  single-char task markers, and FTS5 narrowing for `Exact`/`Task`; Source Undo/Redo,
  live `defaultLivePreview`, `[[#`/`[[##` completion, reading task toggle & external
  URL launch, cached `_ReadingQueryEmbed`; Palette `X`/`ArrowRight`/`confirmDelete`,
  Outline code-fence filtering, Bookmarks saved searches; Mobile/Tablet drawer clamp,
  edge-swipe sync, back-button handling and icons.
- **UI Modularity & Daily Editor Polish:** 4 `ModuleContext` UI contribution points
  (`registerRibbonAction`, `registerSidebarPanel`, `registerViewType`,
  `registerStatusBarItem`) with `CleanupStack` teardown; Rust-backed right sidebar
  panels; per-tab note state (`NoteTabStateStore`); foldable callouts (`+`/`-`),
  syntax-highlighted code blocks, inline backlinks footer, heading/line jump from
  Outline/Search/`[[Note#Heading]]`, and vault `attachments/` image insertion.
- **QuickJS Plugin API v2:** `apiVersion: 1 | 2` with `editor.read`/`editor.write`/
  `events`/`keybindings`/`codeblocks` permissions; plugin tab/sidebar views & main
  status bar integration; debounced `onNoteOpen`/`onNoteSave`/`onVaultChange` events;
  declarative `registerCodeBlock(lang, fn)` rendering; editor hooks + pure-Rust
  allow-listed `http.fetch` + `keybindings.register`; local folder & safe `.zip`
  install/uninstall in Plugin Manager.
- **Verification:** 34 Rust tests (`--release`), 124 Flutter tests, EN/TR l10n
  455/455, `cargo fmt`/`clippy`/`flutter analyze` clean.

## 0.6.0+8 — UI/UX parity release (2026-12-27)

- Obsidian-level workspace: ribbon, tabbed split panes, left/right sidebars, stacked tabs,
  pinned notes, named workspace layouts, unified `workspace.json` v2 with v1 migration.
- Live Preview editor (`livemd_flutter`), Source/Reading modes, inline Properties, slash
  commands, `[[note#heading]]`/`[[#^block]]` completion, callouts/tasks/embeds/code copy.
- Vault manager + onboarding, full file explorer (multi-select, bulk actions, sort,
  actions, drag-drop, configurable deletion), rich search operator engine and sidebar,
  pinned/recent command palette, quick-switcher file menu, hover previews.
- Catalogue Settings (General/Editor/Files/Appearance/Hotkeys/Core plugins/Plugins/About),
  Neomodern theme, phone/tablet mobile shell with tab switcher, side drawers and editor
  toolbar.
- Hardening: 105 Flutter tests, 30 Rust tests, EN/TR l10n CI check, Linux/Windows/Android
  release builds verified on main push.

## 0.5.0+7 — M3–M6 (hardening, not a 1.0 release)

- Modular Flutter workspace: module registry, command palette, quick switcher,
  global search, file explorer with trash/restore, note panels (backlinks,
  outgoing, unlinked mentions, outline, properties, tags, local mini graph),
  settings, daily notes, templates, bookmarks, workspace tabs.
- Editor stage 1: source highlighting, find/replace, version history restore,
  save-conflict detection, word count.
- Sandboxed QuickJS plugin host v1: manifest/trust, capability permissions,
  execution/memory limits, declarative views, plugin manager, local samples.
- `locus://` deep links with Linux single-instance forwarding and Android
  intent filter; mobile back handling, edge-to-edge, reduced motion.
- Hardening: corrupt index/sidecar recovery, 5 MB note pipeline, permission
  errors, atomic sidecar writes, EN/TR l10n key CI check, benchmarks.
- U1–U6 UX parity: unified workspace v2 + legacy migration, ribbon/tabs/splits/sidebars,
  Live Preview editor (`livemd_flutter`), callouts/tasks/embeds/code copy, search
  operators + rich search sidebar, pinned commands, quick-switcher file menu, page
  previews, named workspace layouts, settings categories, phone shell with tab switcher,
  side drawers and editor toolbar.
- Android release builds compile rquickjs bindings with bindgen against the NDK
  sysroot (desktop keeps bundled bindings).

## 0.4.0+6 — M0–M2 (Rust core)

- `flutter_rust_bridge` 2.13 integration and native Rust vault core: atomic
  writes, reconcile watcher, trash/restore, recovery snapshots, link rewriting.
- Markdown/Obsidian parser moved to Rust; Dart parser removed.
- Persistent SQLite FTS5 metadata index with incremental sync, full-text search
  operators, quick switch, backlinks, outgoing/unlinked links, tags/outline.
