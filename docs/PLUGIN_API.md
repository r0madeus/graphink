# Graphink Plugin API v1

Plugins live in `<vault>/.graphink/plugins/<id>/`:

```
graphink-plugin.json   manifest (id must equal folder name)
main.js                entry script (QuickJS sandbox)
data.json              plugin data (created by graphink.data.save)
```

## Manifest

```json
{
  "id": "word-count",
  "name": "Word Counter",
  "version": "1.0.0",
  "apiVersion": 1,
  "minGraphinkVersion": "0.4.0",
  "description": "Counts vault words",
  "author": "Graphink",
  "main": "main.js",
  "permissions": ["commands", "views", "vault.read"]
}
```

Supported permissions: `vault.read`, `vault.write`, `vault.create`, `vault.delete`,
`commands`, `views`, `settings`, `notifications`, `network`, `network:<host>`.
A plugin is never loaded until the user approves its permissions. Approval is stored
per vault in `.graphink/plugins/state.json`. If a plugin update requests new
permissions, loading is blocked until they are approved.

## Runtime & security

- Each plugin runs in its own QuickJS runtime on a dedicated worker thread.
- No `require`, `process`, `fs`, DOM or Node APIs exist; only the `graphink` object.
- Execution deadline: 3 seconds per load and per command/UI event (interrupt handler).
- Memory limit: 32 MB; stack limit: 512 KB. A failing or runaway plugin never crashes the app.
- All vault access goes through the Rust core (`ops`/`index`) with capability checks and
  the same path validation as the app (no `..`, no hidden paths, atomic writes).
- `graphink.http.fetch(url)` currently enforces the capability boundary and host allow-list
  but real HTTP transfer is not wired in the M4 host build.

## Global `graphink` API

```js
graphink.apiVersion                       // 1
graphink.commands.register(id, title, fn)
graphink.views.register(id, title, schema)
graphink.views.update(id, schema)
graphink.settings.register(schema)
graphink.onUiEvent((viewId, event) => {})
graphink.onUnload(() => {})
graphink.log(message)                     // shown in plugin manager logs
graphink.notify(message)                  // requires "notifications"
graphink.statusBar.set(text)              // status text shown for the plugin
graphink.data.load() / .save(object)      // plugin data.json
graphink.vault.list()                     // ["Note.md", ...]      (vault.read)
graphink.vault.read(path)                 // string                 (vault.read)
graphink.vault.write(path, content)       //                        (vault.write)
graphink.vault.create(path, content)      //                        (vault.create)
graphink.vault.trash(path)                //                        (vault.delete)
graphink.vault.search(query)              // {total, hits}          (vault.read)
graphink.vault.backlinks(path)            // [{sourcePath, ...}]    (vault.read)
```

Scripts are plain script files (not ES modules) evaluated once on load; register
commands/views/settings at top level.

## Declarative UI schema (v1)

Views are JSON trees rendered natively by the host (no arbitrary DOM):

- `column`, `row` with `children: [...]`
- `heading` (`text`), `text` (`text`), `code` (`text`), `list` (`items`)
- `table` (`columns: [...]`, `rows: [[...]]`)
- `button` (`id`, `text`) — emits `{"type":"click","id":...,"values":{...}}`
- `input` (`id`, `label`, `value`), `select` (`id`, `label`, `options`, `value`),
  `toggle` (`id`, `label`, `value`)

UI events are delivered to handlers registered with `graphink.onUiEvent`. Call
`graphink.views.update(id, schema)` to refresh the view; the host re-reads the schema
from the plugin state after the event.

## Install / manage (v1)

Copy a plugin folder into `<vault>/.graphink/plugins/<id>/`, open **Plugins** from the vault
menu or command palette, review its permissions and enable it. Disabling unloads the
worker; `onUnload` handlers run in LIFO order. Shared local registry/marketplace is out
of scope for v1.

## v1 limitations (not wired yet)

- `graphink.keybindings.register`, `graphink.protocol.register`,
  `graphink.markdown.registerPostProcessor` and `registerCodeBlockRenderer` are not
  exposed in M4 v1.
- `graphink.http.fetch` checks capabilities and host allow-lists but does not perform
  real HTTP requests in this build.
- Plugin installation is local-folder based (copy to `.graphink/plugins/<id>/`);
  zip/remote registry install, uninstall UI and plugin event streaming are later work.
- Audience: Graphink's own plugin API; Obsidian `.obsidian/plugins` JS/DOM plugins are
  intentionally not executed.

## Samples

See `examples/plugins/word-count`, `examples/plugins/table-view`,
`examples/plugins/greeting-settings`.
