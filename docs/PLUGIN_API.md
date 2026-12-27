# Graphink Plugin API v2

Plugins live in `<vault>/.graphink/plugins/<id>/`:

```
graphink-plugin.json   manifest (id must equal folder name)
main.js                entry script (QuickJS sandbox)
data.json              plugin data (created by graphink.data.save)
```

Official bundled plugins (`assets/plugins/<id>/`) can be installed into any open vault with one click from **Plugin Manager → Official Bundled Plugins (API v2)**:
- `law-linker` — Turkish legal citation & precedent detector + `Ctrl+Shift+L` wikilink helper
- `smart-cards` — ```` ```olay ````, ```` ```dava ````, and ```` ```ozet ```` declarative code-block cards
- `flashcards-srs` — inline `question:: answer` SM-2 spaced-repetition flashcards
- `calibre-bridge` — local Calibre Content Server (`http://127.0.0.1:8080`) search & citation inserter
- `vault-hygiene` — broken `[[wikilink]]` & orphan note auditor with live status bar summary
- `focus-meter` — active note word count, reading time & daily touched notes counter
- `quick-templates` — instant Markdown & case-card cursor templates with shortcuts

## Manifest

```json
{
  "id": "law-linker",
  "name": "Kanun & İçtihat Bağlayıcı",
  "version": "1.0.0",
  "apiVersion": 2,
  "minGraphinkVersion": "0.8.0",
  "description": "Detects statute and precedent citations.",
  "author": "Graphink",
  "main": "main.js",
  "permissions": ["commands", "views", "editor.read", "editor.write", "events", "keybindings", "vault.read", "notifications"]
}
```

Supported permissions:
- `vault.read`, `vault.write`, `vault.create`, `vault.delete`
- `editor.read`, `editor.write`
- `commands`, `keybindings`, `views`, `codeblocks`, `events`, `settings`, `notifications`
- `network`, `network:<host>` (supports both `http://` and pure-Rust TLS `https://` via `rustls` + `rustls-rustcrypto` + `webpki-roots`)

A plugin is never loaded until the user approves its permissions. Approval is stored per vault in `.graphink/plugins/state.json`. If a plugin update requests new permissions, loading is blocked until approved.

## Runtime & security

- Each plugin runs in its own QuickJS runtime on a dedicated worker thread.
- No `require`, `process`, `fs`, DOM or Node APIs exist; only the `graphink` object.
- Execution deadline: 3 seconds per load and per command/UI event (interrupt handler).
- Memory limit: 32 MB; stack limit: 512 KB. A failing or runaway plugin never crashes the app.
- All vault access goes through the Rust core with capability checks and path validation.
- `graphink.http.fetch(url, options)` enforces `network` / `network:<host>` permissions, 100ms–15s timeout, 2 MB response limit, chunked transfer decoding, and pure-Rust TLS for `https://`.

## Global `graphink` API (v1 + v2)

```js
graphink.apiVersion                                        // 1 or 2
graphink.commands.register(id, title, fn)
graphink.keybindings.register(commandId, shortcut)         // v2
graphink.views.register(id, title, schema, { location })   // location: 'tab' | 'left' | 'right' | 'panel'
graphink.views.update(id, schema)
graphink.registerCodeBlock(lang, (source) => schema)       // v2 (requires 'codeblocks')
graphink.events.onNoteOpen(fn)                             // v2 (requires 'events')
graphink.events.onNoteSave(fn)                             // v2 (requires 'events')
graphink.events.onVaultChange(fn)                          // v2 (requires 'events')
graphink.editor.getActiveNote()                            // v2 (requires 'editor.read')
graphink.editor.getSelection()                             // v2 (requires 'editor.read')
graphink.editor.replaceSelection(text)                     // v2 (requires 'editor.write')
graphink.editor.insertAtCursor(text)                       // v2 (requires 'editor.write')
graphink.settings.register(schema)
graphink.onUiEvent((viewId, event) => {})
graphink.onUnload(() => {})
graphink.log(message)
graphink.notify(message)                                   // requires 'notifications'
graphink.statusBar.set(text)
graphink.data.load() / .save(object)
graphink.vault.list() / .read(path) / .write(path, content)
graphink.vault.create(path, content) / .trash(path)
graphink.vault.search(query) / .backlinks(path)
graphink.http.fetch(url, { method, headers, body, timeoutMs, maxBytes })
```

## Declarative UI schema

Views and code blocks return JSON trees rendered natively by the host:

- `column`, `row` with `children: [...]`
- `heading` (`text`), `text` (`text`), `code` (`text`), `list` (`items`)
- `table` (`columns: [...]`, `rows: [[...]]`)
- `button` (`id`, `text`) — emits `{"type":"click","id":...,"values":{...}}`
- `input` (`id`, `label`, `value`), `select` (`id`, `label`, `options`, `value`), `toggle` (`id`, `label`, `value`)
