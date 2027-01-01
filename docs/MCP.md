# Locus MCP (AI access)

Locus exposes a local [Model Context Protocol](https://modelcontextprotocol.io)
(MCP) bridge so external AI clients (Claude Desktop, Cursor, OpenCode, …) can
read a vault and, under explicit permissions, suggest or apply changes.

The design is **local-first and single-writer**: the running Locus app owns the
vault; the stdio shim `locus-mcp` connects to it over a per-user local socket.

**Desktop only (Linux and Windows).** On Android the local stdio/bridge model is
not available; Settings → AI access is hidden, the MCP service never attaches
and the bridge remains disabled.

```
AI client (stdio MCP)
  └─ locus-mcp --vault <path>          (thin stdio ↔ socket shim)
       └─ Locus app process            (single writer for the vault)
            ├─ Rust core: ops / search / index / watcher / recovery snapshots
            └─ Settings → AI access    (UI approvals, proposals, audit, undo)
```

## Quick start

1. Open Locus with the vault you want to expose.
2. Go to **Settings → AI access** and turn on **Enable AI access (MCP)**.
   The bridge is off by default; when off, no socket exists and no client can
   connect.
3. Copy the command shown under **Connect an AI client**, for example:

   ```sh
   locus-mcp --vault /path/to/vault
   ```

   The `locus-mcp` binary is bundled next to the Locus executable on Linux and
   Windows. During development build it with
   `cargo build --release --manifest-path rust/Cargo.toml --bin locus-mcp`
   (`rust/target/release/locus-mcp`, `.exe` on Windows) or add it to `PATH`.
4. Add it to your MCP client as a local stdio server, with an optional name:

   ```json
   {
     "mcpServers": {
       "locus": {
         "command": "locus-mcp",
         "args": ["--vault", "/path/to/vault", "--name", "Claude Desktop"]
       }
     }
   }
   ```

5. On the first connection the client appears under **Pending connection
   requests** in Locus. Approve it (default mode: **Proposer**) or reject it.
   The shim stores the issued token under the user config directory
   (`~/.config/locus/mcp/tokens.json`, `%APPDATA%\locus\mcp\tokens.json`) and
   reconnects without asking again. The token is stored hashed in the vault;
   the raw token is shown once and handed to the shim.

## Flatpak

The Flatpak build exposes the same bridge through `flatpak run`; the shim
(`/app/bin/locus-mcp` symlink) runs inside the Locus sandbox and shares the
per-app runtime directory `/run/user/$UID/app/io.github.r0madeus.Locus/` with
the running app. Do **not** call the in-sandbox `/app/.../locus-mcp` path from
the host.

Settings → AI access shows the exact command. For an MCP client configure:

```json
{
  "mcpServers": {
    "locus": {
      "command": "flatpak",
      "args": [
        "run", "--command=locus-mcp",
        "io.github.r0madeus.Locus",
        "--vault", "/home/user/Vault",
        "--name", "Claude Desktop"
      ]
    }
  }
}
```

- Locus must already be running with that vault open; the shim does not launch
  the UI.
- The vault must be under the user's home directory (the Flatpak already has
  `--filesystem=home`; no extra Flatpak permissions are requested). The host
  path is visible unchanged inside the sandbox.
- The bridge socket is placed at
  `$XDG_RUNTIME_DIR/app/$FLATPAK_ID/locus/mcp/<vault-id>.sock` inside the
  sandbox (host-visible as
  `/run/user/$UID/app/io.github.r0madeus.Locus/locus/mcp/<vault-id>.sock`).
  A host-installed `locus-mcp` can also reach it with
  `LOCUS_MCP_SOCKET_DIR=/run/user/$UID/app/io.github.r0madeus.Locus/locus/mcp`.
- Tokens stay in the user config directory (`~/.config/locus/mcp/tokens.json`),
  visible to both the app and the sandboxed shim via the existing home access.

## Modes and permissions

Each approved client has its own identity, token, mode and optional write scope.

| Mode | Read tools | `propose_edit` | Write tools | `open_note` | `insert_at_selection`, `run_command` |
|---|---|---|---|---|---|
| **Reader** | yes | no | no | yes | no |
| **Proposer** (default for new clients) | yes | yes (creates proposal) | become pending proposals | yes | no |
| **Writer** | yes | yes | applied immediately (undoable) | yes | yes |

- **Write scope** is a comma-separated list of vault folders (for example
  `Inbox, Ders`). Empty means the whole vault. Paths outside the scope are
  rejected for every write tool (including proposals). Hidden paths
  (`.locus`, `.obsidian`, `.trash`) are always rejected. Reads exclude hidden
  and system folders through the normal vault scan.
- Changes to a client's mode/scope, revocation, or turning off the master
  switch take effect on the client's next request; an open session is dropped.
- **Never exposed:** settings/permission changes, plugin installation, update
  signing, network/shell access, permanent deletion, files outside the vault.
  Vault content is treated as data; nothing in a note can grant permissions.

### Revocation

In **Settings → AI access** each client can be paused (**Revoke**) or removed.
Revoking keeps the client record (and its write scope) for later re-enable;
removing deletes it. The shim notices an invalid token on its next launch and
requests approval again.

## Tool surface

Read tools:

| Tool | Arguments | Notes |
|---|---|---|
| `search_notes` | `query`, `limit?`, `offset?` | Turkish-aware FTS5 index; supports `path:`, `file:`, `tag:`, `line:`, `section:`, `block:`, boolean, negation, `/regex/` |
| `get_note` | `path`, `start_line?`, `end_line?` | Returns content, `sha256`, tags, title; notes longer than 400 lines are chunked by lines |
| `list_notes` | `folder?`, `tag?`, `limit?`, `offset?` | Paginated note metadata |
| `list_folders` | — | Vault folders |
| `get_relations` | `note`, `kind?`, `depth?` (1–3) | Outgoing + incoming graph edges, optionally filtered by relation type (`dayanak`, `istisna`, `üst kavram`, `alt kavram`, …) |
| `get_backlinks` | `path` | Incoming links with context |
| `get_outline` | `path` | Heading outline |
| `vault_health` | — | Broken links, missing attachments, orphans, empty notes |
| `get_active_note` | — | Note open in the Locus window |
| `get_selection` | — | Current editor selection and selected text |
| `list_commands` | — | App commands available to `run_command` |
| `list_tasks` | `status?` (`open`/`done`/`all`), `due_from?`, `due_to?`, `folder?`, `limit?`, `offset?` | Markdown checklist tasks; dated tasks use the same `due::` / `📅` syntax as reminders and the calendar |
| `get_calendar` | `from?`, `to?` | Unified calendar entries between two dates: daily notes, open dated tasks, frontmatter date fields (`date`, `due`, `due_date`, `deadline`, `exam_date`, `teslim`, `start_date`, `end_date`, `sinav`, `sinav_tarihi`) and cached external `.ics` events |
| `list_templates` | — | Template notes in the configured templates folder (default `Templates`) |

Write / proposal tools:

| Tool | Arguments | Notes |
|---|---|---|
| `propose_edit` | `path`, `new_content` or `old_text`+`new_text`, `summary?` | Always creates a pending proposal for UI approval, in every mode (Reader cannot propose) |
| `create_note` | `path`, `content` | Proposer → proposal; Writer → immediate + undo |
| `append_note` | `path`, `content`, `expected_sha256?` | Proposer → proposal; Writer → immediate + undo |
| `edit_note` | `path`, `content`, `expected_sha256` | Requires the sha from `get_note`; optimistic lock rejects concurrent edits with `Conflict` |
| `rename_note` | `old_path`, `new_path`, `update_links?` | Link rewriting enabled by default |
| `trash_note` | `path` | Moves to `.trash/` (recoverable); permanent deletion is never exposed |
| `add_task` | `title`, `date?` (default today), `time?`, `path?` | Appends `- [ ] Title 📅 YYYY-MM-DD` (or `due:: YYYY-MM-DD HH:MM` with a time) to the daily note, creating it if needed, or to an existing note |
| `complete_task` | `path`, `line` | Marks an open checkbox `[ ]` → `[x]` at a raw note line |
| `reschedule_task` | `path`, `line`, `date`, `time?` | Rewrites only the task's date (and time when given) in place |
| `create_note_from_template` | `template`, `path?`, `title?`, `date?`, `time?` | Renders `{{title}}`, `{{date}}`, `{{time}}` and creates the note; target defaults to `<title>.md` |

UI tools:

| Tool | Arguments | Notes |
|---|---|---|
| `open_note` | `path` | Opens the note in the Locus window |
| `insert_at_selection` | `text` | Writer only; inserts at the current editor selection and saves |
| `run_command` | `command_id` | Writer only; runs an id from `list_commands` |

Tool results use MCP `content: [{type: "text", ...}]` plus `structuredContent`
containing the same JSON object. Tool failures return `isError: true` with
`{ "error": "..." }`.

### Example: search and propose an edit

```json
{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{
  "name":"search_notes","arguments":{"query":"istisna","limit":5}}}
```

```json
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{
  "name":"propose_edit","arguments":{
    "path":"Hukuk/Anayasa.md",
    "old_text":"eski cümle",
    "new_text":"yeni cümle",
    "summary":"Cümleyi netleştir"
  }}}
```

`propose_edit` (and write tools in Proposer mode) stores a proposal and
returns `{"status":"proposed","proposal_id":"pr_…", "diff_stats":"+1 / -1"}`.
In **Settings → AI access** the proposal appears under **Pending edit
proposals** with a line diff; **Accept** applies it through the Rust core
(checking the base sha first), **Reject** leaves the note untouched. A changed
note makes the proposal fail with a conflict instead of overwriting it.

Tasks and templates follow the same write rules: in Proposer mode they
become pending proposals; in Writer mode they write immediately and are
undoable. `add_task` without `path` uses the daily-notes folder from
`.locus/settings.json` (default `Günlük`), creates `YYYY-MM-DD.md` when needed
and returns the affected path. `get_calendar` reads the same sources as the
app Calendar; cached external `.ics` events are returned at their cached start
occurrence (full RRULE expansion stays in the app UI).

## Proposals

A proposal records the client, kind (`edit`, `create`, `append`, `rename`,
`trash`), paths, summary, base sha, old/new content snapshot and diff stats.
Accepting re-validates the base sha for edits/appends and writes through the
same atomic operations as the editor; if the note changed in the meantime the
proposal transitions to `failed` with the conflict message. Proposals and
audit entries are stored per user in the OS app-data directory, **outside the
vault**, so vault sync/backups never carry client permissions, audit logs or
proposal contents:

```
<app-data>/mcp/vaults/<vault-id>/
  config.json        master switch + approved clients (token hashes only)
  proposals/<id>.json
  audit.jsonl        append-only activity log
  undo/<audit-id>.json
```

On Unix the directory is restricted to the current user (`0700`, files `0600`).
Older builds kept this data in `<vault>/.locus/ai/`; on first open it is
migrated to the app-data location and removed from the vault.

## Audit and undo

Every tool call (including denied/error calls) appends an audit entry with
client name, tool, mode, arguments summary, status, proposal id and errors.
The activity list in Settings shows recent entries. Successful direct writes
and accepted proposals record an undo record; **Undo**:

- restores the previous content (only if the current sha still matches the
  post-write sha),
- moves a created note to trash,
- renames a renamed note back (rewriting links),
- restores a trashed note from `.trash/`.

If the note changed since the AI action, undo refuses with a message instead of
overwriting newer work. Recovery snapshots continue to be saved by the core
on every note write.

## Bridge protocol and runtime details

- Transport: Unix domain socket on Unix-like systems
  (`$XDG_RUNTIME_DIR/locus/mcp/<vault-id>.sock`, or
  `$XDG_RUNTIME_DIR/app/$FLATPAK_ID/locus/mcp/<vault-id>.sock` inside Flatpak;
  mode `0600`, peer UID checked with `SO_PEERCRED`). On Windows a **named pipe**
  `\\.\pipe\locus-mcp-<user-sid-hash>-<vault-id>` is used: its DACL grants
  access only to the current user and SYSTEM, `PIPE_REJECT_REMOTE_CLIENTS`
  rejects remote clients, the first instance uses
  `FILE_FLAG_FIRST_PIPE_INSTANCE` to prevent squatting, and the shim verifies
  the pipe server process is the sibling `locus.exe`. The endpoint can be
  overridden with `--endpoint` on the shim and `LOCUS_MCP_SOCKET_DIR` for the
  app on Unix.
- Local bridge handshake (not part of MCP): the shim sends `{"type":"hello","client_name":…,"token":…}`.
  A valid token returns `{"type":"welcome",…}`. Without a token the request is
  parked as a pending connection until the user approves or rejects it in
  Locus (or five minutes pass). The raw token is only included in the welcome
  message for a newly approved connection.
- After welcome the connection carries newline-delimited MCP JSON-RPC 2.0.
  Locus is a **dual-era MCP server**:
  - **Modern (`2026-07-28`, stateless):** every request carries
    `params._meta["io.modelcontextprotocol/protocolVersion"]` and
    `params._meta["io.modelcontextprotocol/clientCapabilities"]`. The server
    implements `server/discover`, `tools/list` and `tools/call`; results
    include `resultType: "complete"` and
    `_meta["io.modelcontextprotocol/serverInfo"]`; cached list/discovery
    results include `ttlMs` and `cacheScope: "private"` (tool lists vary per
    client mode/scope). Unsupported versions return
    `UnsupportedProtocolVersionError` (`-32022`) with
    `{supported, requested}`; missing required `_meta` fields return `-32602`.
    The removed legacy `ping` method returns `-32601` for modern requests.
  - **Legacy (`2025-11-25`, `2025-06-18`, `2025-03-26`, `2024-11-05`):**
    the `initialize` / `notifications/initialized` handshake, `ping`,
    `tools/list` and `tools/call` continue to work for older clients. The
    server negotiates the newest supported legacy version when the client asks
    for an unknown one; `structuredContent` is returned for `2025-06-18` and
    newer.
- Tool definitions include `title`, standard `annotations` (`readOnlyHint`,
  `destructiveHint`, `idempotentHint`, `openWorldHint: false`) and a JSON
  `outputSchema` matching the structured result object. Structured results are
  returned both in `structuredContent` and as pretty-printed JSON text content
  for backward compatibility.
- At most five connection requests may wait for approval at once, and a
  second request with the same client name while the first is still pending
  is rejected with `approval_pending` (prevents approval-dialog flooding).
- The shim stores issued tokens in the user config directory
  (`~/.config/locus/mcp/tokens.json`, mode `0600`; on Windows
  `%APPDATA%\locus\mcp\tokens.json` encrypted with user-scoped DPAPI).
- The app is the single writer. All tool writes call the existing Rust
  functions (`vault::ops`, `index::sync`, `vault::health`) under the vault's
  I/O lock, so the watcher, index and editor conflict detection stay
  consistent.
- UI actions (`open_note`, `insert_at_selection`, `run_command`) are queued in
  the Rust core and polled by the workspace; the tool call waits for the
  workspace to complete the action (with a timeout).
- Active note, selection and command list are pushed from the workspace and
  debounced; `get_active_note`, `get_selection` and `list_commands` read them.

## Development

Rust core modules:

- `rust/src/mcp/model.rs` — config/client/proposal/audit/undo models
- `rust/src/mcp/store.rs` — app-data persistence, tokens, scopes
- `rust/src/mcp/runtime.rs` — per-vault bridge server, handshake, pending
  approvals, UI action queue, MCP JSON-RPC dispatch
- `rust/src/mcp/tools.rs` — tool schemas, mode/scope checks, tool execution,
  proposals, accept/reject, undo
- `rust/src/mcp/client.rs` + `rust/src/bin/locus_mcp.rs` — stdio shim
- `rust/src/api/mcp_api.rs` — flutter_rust_bridge API used by Settings

Flutter side:

- `lib/core/mcp_service.dart` — vault attachment, UI-action polling, active
  context pushing, attention counts
- `lib/ui/mcp_settings_section.dart` — Settings → AI access UI
- `lib/core/locus_core.dart` — FRB wrappers

Tests:

```sh
(cd rust && cargo test --test mcp_core)
flutter test test/mcp_bridge_test.dart
```

`rust/tests/mcp_core.rs` covers mode/scope enforcement, proposal lifecycle,
audit/undo, calendar/tasks/templates tools, state migration, the local bridge
(Unix socket or Windows named pipe), the modern 2026-07-28 discovery/tools
flow, legacy backward compatibility and the stdio shim token persistence. CI also runs `cargo fmt`, `cargo clippy --all-targets`
and `cargo test --test mcp_core` on `windows-latest` to verify the named-pipe
transport, DPAPI token storage and shim on Windows.
`test/mcp_bridge_test.dart` drives the bridge end-to-end through the Dart
core (approval, tools/list, search, proposal accept, undo).
