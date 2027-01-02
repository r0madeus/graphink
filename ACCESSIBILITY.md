# Accessibility

**Last reviewed:** 2027-01-01

Locus is a local-first Markdown knowledge workspace for Linux desktop and
Android. This document records the accessibility work that is already in place,
the known limitations, and how to report a barrier. It is an honest status
report, not a claim of full conformance.

## Commitment

We treat accessibility barriers as bugs. Reports are welcome, and fixes are
made where the project can verify and test them. Locus has not yet been audited
against WCAG 2.1 or 2.2, so no conformance level is claimed.

## Supported environments

Official releases target Linux desktop (x86_64, Flatpak bundle and AppImage)
and Android (arm64), as listed on the
[GitHub Releases page](https://github.com/r0madeus/locus/releases). Windows is
present in the source tree but is not part of official releases right now.
The interface is available in English and Turkish.

## What is in place

- **Keyboard shortcuts on desktop:** quick switcher (`Ctrl/Cmd+O`), command
  palette (`Ctrl/Cmd+P`), graph search (`Ctrl/Cmd+K`), new note/tab
  (`Ctrl/Cmd+N` / `Ctrl/Cmd+T`), close tab (`Ctrl/Cmd+W`), next/previous tab
  (`Ctrl/Cmd+Tab` / `Ctrl/Cmd+Shift+Tab`), toggle editing (`Ctrl/Cmd+E`), graph
  view (`Ctrl/Cmd+G`), vault search (`Ctrl/Cmd+Shift+F`), toggle Files sidebar
  (`Ctrl/Cmd+Shift+E`), daily note (`Alt+D`), Settings
  (`Ctrl/Cmd+Alt+S`) and `Esc` to close overlays. All bindings can be changed
  in Settings → Hotkeys.
- **Keyboard navigation in core flows:** the quick switcher, command palette
  and search overlays support arrow keys and Enter; the file explorer supports
  arrow keys, Enter, `F2` and `Delete`; graph-only keys cover fit, recall
  mode, link mode, Network/Focus switch and relation query (`Alt+Q`).
- **Text scaling:** system text scaling is combined with the in-app font-size
  slider (85–135%), with the effective scale clamped to 200% so the UI stays
  usable while honoring accessibility settings.
- **Reduced motion:** a Reduce motion setting and the system animation-disable
  flag are wired through the workspace, and many transitions and sheets honor
  them.
- **Themes and contrast:** four built-in themes include light, dark and the
  high-contrast Neomodern Dark palette, and custom JSON themes are supported.
  Primary, secondary, accent and status colors meet AA contrast in the built-in
  themes.
- **Labels and touch targets:** custom icon buttons, tabs and player controls
  use Flutter semantics annotations and tooltips; touch layouts use a 44px
  minimum target.
- **Localization:** the interface is available in English and Turkish with
  localized Material widgets.

## Known limitations

- No formal WCAG 2.1/2.2 audit has been performed. Focus order, focus
  indicators and target sizes have not been checked screen by screen.
- **Screen readers:** support is partial. Orca, NVDA, Narrator and TalkBack
  have not been systematically tested. Custom-painted surfaces — the
  force-directed graph canvas, the local mini graph, Canvas/Sketch boards, PDF
  annotations and Mermaid diagrams — expose limited semantics; in particular
  individual graph nodes are not individually labelled for screen readers.
- **Graph and canvas navigation:** the main graph, Canvas and Sketch boards are
  primarily pointer/touch driven. Some keyboard commands exist, but full
  keyboard node-by-node navigation and drawing alternatives are not available.
- **Muted text contrast:** the muted text token (`inkMuted`) is below the AA
  4.5:1 threshold for normal text in the built-in themes (roughly 3.2–4.0:1,
  depending on theme and surface). Primary and secondary text, accents and
  status colors pass. Imported custom JSON themes are not validated for
  contrast.
- **Text scaling and display settings:** the effective scale is capped at 200%
  and layouts at large font sizes, display scaling and OS high-contrast themes
  have not been audited; some views may overflow or clip.
- **Reduced motion coverage:** not every animation and transition yet honors
  the setting.
- **Drag interactions:** tab/note drag-and-drop and calendar drag-to-reschedule
  do not have complete keyboard alternatives; alternatives have not been
  audited for every pointer gesture.
- **Non-text content:** Mermaid diagrams, Canvas/Sketch boards, PDF pages and
  images do not systematically provide text alternatives; Mermaid source is
  available through the source toggle.

## Audit progress (2027-01-02)
- Added explicit `Semantics(button: true, selected: ..., label: ...)` coverage
  to `LocusSegmentedSwitch` and `WorkspaceStatusBar` interactive metrics, plus
  44px touch targets on `CapsuleSurface` controls (`docs/CAPSULE.md`).
- Added `AppLifecycleState` autosave flush in `NoteDrawer` so unsaved edits are
  preserved when assistive or mobile OS workflows background the app.
- Remaining audit items: full keyboard focus-order traversal on complex overlays,
  raising `inkMuted` contrast to WCAG AA 4.5:1 across all built-in themes, and
  automated screen-reader testing on TalkBack/Orca/NVDA.

## Reporting an accessibility barrier

Open an issue on the [issue tracker](https://github.com/r0madeus/locus/issues)
with `[Accessibility]` in the title; there is an `accessibility` label for these
reports. Please include:

- Locus version (Settings → About) and platform (Linux distribution/session
  type, or Android version and device)
- The assistive technology or input method you use (screen reader, keyboard,
  zoom level, high-contrast theme)
- What you tried to do, what happened, and what you expected
- Whether it happens in a fresh sample vault or only in your own vault

If the report contains private information, contact the maintainer at
r0mad3us@gmail.com instead of opening a public issue. Security problems should
follow [SECURITY.md](SECURITY.md), not the public issue tracker.
