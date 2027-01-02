# Privacy Policy

Locus is a local-first, offline-capable Markdown workspace. **Locus does not collect telemetry, analytics, crash reports, usage metrics, or account data.**

## Where your data lives
- **Notes & media:** plain Markdown files and attachments inside the local folder (vault) you choose.
- **Workspace state:** stored locally under `<vault>/.locus/` (settings, layout, bookmarks, insights, plugin state, encrypted secrets).
- **MCP bridge state (desktop):** stored outside the vault in your OS application-data directory (`$XDG_DATA_HOME/locus/mcp` on Linux, `%LOCALAPPDATA%\locus\mcp` on Windows). Never uploaded.

## Outbound network connections
Locus makes network requests **only** for explicit features:

| Feature | Destination | Default | How to disable |
| --- | --- | --- | --- |
| Update check | GitHub Releases API (`api.github.com`) | On for AppImage/desktop builds | Ignore or build with `autoCheckUpdates: false` |
| RSS / Atom / ICS feeds | Only the feed/calendar URLs you add | Off until you subscribe | Remove feeds or disable the RSS/Calendar module |
| Local QuickJS plugins | Only domains explicitly approved in the plugin's `network:<host>` permission | Denied by default | Deny `network` permission or disable the plugin |
| External links | Opened in your system browser when clicked | User-triggered | — |

No third-party trackers, ad SDKs, or cloud sync servers are bundled.

## Deletion & backups
Deleting your vault folder and OS app-data directory removes all Locus data permanently. See [`docs/DATA-SAFETY.md`](docs/DATA-SAFETY.md) for backup, trash, and recovery behavior.
