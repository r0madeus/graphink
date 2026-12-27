use std::io::{Read, Write};
use std::net::TcpListener;
use std::thread;

use rust_lib_graphink::plugin::manager;
use rust_lib_graphink::vault::open_vault;
use tempfile::tempdir;

#[test]
fn plugin_api_v2_views_events_codeblocks_editor_keybindings_and_install() {
    let vault_dir = tempdir().unwrap();
    std::fs::write(vault_dir.path().join("Deck.md"), "# Deck\nHello world\n").unwrap();
    let opened = open_vault(&vault_dir.path().to_string_lossy()).unwrap();

    // Prepare a standalone source plugin directory outside the vault to test install_plugin_from_dir.
    let src_dir = tempdir().unwrap();
    let plugin_src = src_dir.path().join("srs-helper-pkg");
    std::fs::create_dir_all(&plugin_src).unwrap();
    std::fs::write(
        plugin_src.join("graphink-plugin.json"),
        r#"{
            "id": "srs-helper",
            "name": "SRS Helper",
            "version": "2.0.0",
            "apiVersion": 2,
            "description": "Spaced repetition helper",
            "main": "main.js",
            "permissions": [
                "commands",
                "keybindings",
                "views",
                "codeblocks",
                "events",
                "editor.read",
                "editor.write",
                "notifications"
            ]
        }"#,
    )
    .unwrap();
    std::fs::write(
        plugin_src.join("main.js"),
        r#"
        graphink.log("api=" + graphink.apiVersion);
        graphink.statusBar.set("SRS: 3 due");
        graphink.views.register("srs-deck", "SRS Deck", {
            type: "column",
            children: [{ type: "heading", text: "Review Queue" }]
        }, { location: "tab" });
        graphink.views.register("srs-side", "SRS Queue", {
            type: "text",
            text: "Due today: 3"
        }, { location: "right" });

        graphink.commands.register("insert-card", "Insert SRS Card", () => {
            const active = graphink.editor.getActiveNote();
            const sel = graphink.editor.getSelection();
            graphink.editor.replaceSelection("[" + sel.text.toUpperCase() + "]");
            graphink.editor.insertAtCursor("!");
            return active ? active.path : "none";
        });
        graphink.keybindings.register("insert-card", "Ctrl+Shift+R");

        graphink.registerCodeBlock("srs", (source, ctx) => ({
            type: "column",
            children: [
                { type: "heading", text: "SRS Card (" + (ctx.notePath || "") + ")" },
                { type: "text", text: source.trim() }
            ]
        }));

        graphink.events.onNoteOpen((payload) => {
            graphink.statusBar.set("SRS: opened " + payload.path);
        });
        graphink.events.onNoteSave((payload) => {
            graphink.notify("Saved " + payload.path);
        });
        "#,
    )
    .unwrap();

    // Install from external folder.
    let installed =
        manager::install_plugin_from_dir(&opened.vault_id, &plugin_src.to_string_lossy()).unwrap();
    assert_eq!(installed.id, "srs-helper");
    assert_eq!(installed.api_version, 2);
    assert!(!installed.enabled);

    // Enable with all requested permissions.
    let enabled = manager::set_plugin_enabled(
        &opened.vault_id,
        "srs-helper",
        true,
        Some(installed.permissions.clone()),
    )
    .unwrap();
    assert!(enabled.loaded);
    assert!(enabled.logs.iter().any(|l| l.contains("api=2")));
    assert_eq!(enabled.status_text, "SRS: 3 due");
    assert_eq!(enabled.keybindings.len(), 1);
    assert_eq!(enabled.keybindings[0].shortcut, "Ctrl+Shift+R");
    assert_eq!(enabled.code_blocks, vec!["srs".to_string()]);
    assert_eq!(enabled.views.len(), 2);
    assert_eq!(enabled.views[0].location, "tab");
    assert_eq!(enabled.views[1].location, "right");

    // Declarative code block rendering.
    let rendered = manager::render_code_block(
        &opened.vault_id,
        "srs",
        "Q: Capital of France?\nA: Paris",
        r#"{"notePath":"Deck.md"}"#,
    )
    .unwrap()
    .expect("srs renderer should return schema");
    assert_eq!(rendered.plugin_id, "srs-helper");
    assert!(rendered.schema_json.contains("SRS Card (Deck.md)"));
    assert!(rendered.schema_json.contains("Capital of France"));

    // Unclaimed language returns None.
    assert!(
        manager::render_code_block(&opened.vault_id, "rust", "fn main() {}", "{}")
            .unwrap()
            .is_none()
    );

    // Editor read/write hooks.
    let _ = manager::drain_events(&opened.vault_id).unwrap();
    manager::set_editor_state(
        &opened.vault_id,
        "Deck.md".to_string(),
        "Hello world".to_string(),
        6,
        11,
    )
    .unwrap();
    let cmd_out =
        manager::invoke_plugin_command(&opened.vault_id, "srs-helper", "insert-card").unwrap();
    assert!(cmd_out.contains("Deck.md"));
    let editor_events = manager::drain_events(&opened.vault_id).unwrap();
    assert!(editor_events
        .iter()
        .any(|e| e.kind == "editor_replace" && e.payload_json.contains("[WORLD]")));
    assert!(editor_events
        .iter()
        .any(|e| e.kind == "editor_insert" && e.payload_json.contains('!')));

    // Reactive events.
    manager::dispatch_event(&opened.vault_id, "noteOpen", r#"{"path":"Deck.md"}"#).unwrap();
    manager::dispatch_event(&opened.vault_id, "noteSave", r#"{"path":"Deck.md"}"#).unwrap();
    let reactive_events = manager::drain_events(&opened.vault_id).unwrap();
    assert!(reactive_events
        .iter()
        .any(|e| e.kind == "status_bar" && e.message == "SRS: opened Deck.md"));
    assert!(reactive_events
        .iter()
        .any(|e| e.kind == "notification" && e.message == "Saved Deck.md"));

    // Uninstall removes plugin cleanly.
    let remaining = manager::uninstall_plugin(&opened.vault_id, "srs-helper").unwrap();
    assert!(remaining.is_empty());
    assert!(!vault_dir
        .path()
        .join(".graphink/plugins/srs-helper")
        .exists());
}

#[test]
fn plugin_http_fetch_enforces_allow_list_and_fetches_local_http() {
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    let addr = listener.local_addr().unwrap();
    let server = thread::spawn(move || {
        if let Ok((mut stream, _)) = listener.accept() {
            let mut req_buf = [0u8; 1024];
            let _ = stream.read(&mut req_buf);
            let body = r#"{"books":42}"#;
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            let _ = stream.write_all(resp.as_bytes());
        }
    });

    let vault_dir = tempdir().unwrap();
    let plugin_dir = vault_dir
        .path()
        .join(".graphink")
        .join("plugins")
        .join("calibre-sync");
    std::fs::create_dir_all(&plugin_dir).unwrap();
    std::fs::write(
        plugin_dir.join("graphink-plugin.json"),
        format!(
            r#"{{
                "id": "calibre-sync",
                "name": "Calibre Sync",
                "version": "1.0.0",
                "apiVersion": 2,
                "main": "main.js",
                "permissions": ["commands", "network:127.0.0.1:{}"]
            }}"#,
            addr.port()
        ),
    )
    .unwrap();
    std::fs::write(
        plugin_dir.join("main.js"),
        format!(
            r#"
            graphink.commands.register("fetch-ok", "Fetch Allowed", () => {{
                const res = graphink.http.fetch("http://127.0.0.1:{}/books", {{ timeoutMs: 2000 }});
                return res.status + ":" + res.body;
            }});
            graphink.commands.register("fetch-denied", "Fetch Denied", () => {{
                return graphink.http.fetch("http://example.com/secret");
            }});
            "#,
            addr.port()
        ),
    )
    .unwrap();

    let opened = open_vault(&vault_dir.path().to_string_lossy()).unwrap();
    let plugins = manager::list_plugins(&opened.vault_id).unwrap();
    manager::set_plugin_enabled(
        &opened.vault_id,
        "calibre-sync",
        true,
        Some(plugins[0].permissions.clone()),
    )
    .unwrap();

    let ok_res =
        manager::invoke_plugin_command(&opened.vault_id, "calibre-sync", "fetch-ok").unwrap();
    assert!(ok_res.contains("200"));
    assert!(ok_res.contains("42"));

    let denied = manager::invoke_plugin_command(&opened.vault_id, "calibre-sync", "fetch-denied");
    assert!(denied.is_err());
    assert!(denied.unwrap_err().to_string().contains("not allowed"));

    let _ = server.join();
}
