use serde_json::{json, Value};
use std::fs;
use std::path::Path;
use tempfile::tempdir;

use rust_lib_locus::mcp::model::{McpClient, McpMode};
use rust_lib_locus::mcp::transport::Conn;
use rust_lib_locus::mcp::{runtime, store, tools};
use rust_lib_locus::vault::{open_vault, read_text};

fn write_file(root: &Path, rel: &str, content: &str) {
    let path = root.join(rel);
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).unwrap();
    }
    fs::write(path, content).unwrap();
}

fn call(
    state: &std::sync::Arc<runtime::McpVaultState>,
    client: &McpClient,
    name: &str,
    args: Value,
) -> tools::ToolOutcome {
    tools::call_tool(state, client, name, &args)
}

#[test]
fn mode_permissions_scope_proposals_and_audit() {
    let vault_dir = tempdir().unwrap();
    let root = vault_dir.path();
    write_file(root, "Inbox/A.md", "# A\n\nMerhaba dünya\n");
    write_file(root, "Diger.md", "# Diğer\n");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id.clone();
    runtime::set_enabled(&vault_id, true).unwrap();
    let state = runtime::state_for(&vault_id);

    let (proposer, _) = store::add_client(
        &vault_id,
        "Claude",
        McpMode::Proposer,
        &["Inbox".to_string()],
    )
    .unwrap();
    let (reader, _) = store::add_client(&vault_id, "Reader", McpMode::Reader, &[]).unwrap();
    let (writer, _) =
        store::add_client(&vault_id, "Writer", McpMode::Writer, &["Inbox".to_string()]).unwrap();

    // Reader can read, cannot write or propose.
    let search = call(&state, &reader, "search_notes", json!({"query": "Merhaba"}));
    assert!(!search.is_error);
    assert!(search.value["total"].as_i64().unwrap() >= 1);
    let denied = call(
        &state,
        &reader,
        "create_note",
        json!({"path": "Inbox/X.md", "content": "x"}),
    );
    assert!(denied.is_error);
    let denied = call(
        &state,
        &reader,
        "propose_edit",
        json!({"path": "Inbox/A.md", "old_text": "Merhaba", "new_text": "Selam"}),
    );
    assert!(denied.is_error);

    // Proposer write becomes a pending proposal, not a write.
    let created = call(
        &state,
        &proposer,
        "create_note",
        json!({"path": "Inbox/B.md", "content": "# B\n"}),
    );
    assert!(!created.is_error, "{}", created.value);
    assert_eq!(created.value["status"], "proposed");
    let proposal_id = created.value["proposal_id"].as_str().unwrap().to_string();
    assert!(!root.join("Inbox/B.md").exists());
    let pending = store::list_proposals(&vault_id, Some("pending")).unwrap();
    assert_eq!(pending.len(), 1);

    // Accepting applies the write and records an undoable audit entry.
    let accepted = tools::accept_proposal(&vault_id, &proposal_id).unwrap();
    assert_eq!(accepted.status.as_str(), "accepted");
    assert!(root.join("Inbox/B.md").exists());
    let audit = store::list_audit(&vault_id, 50).unwrap();
    let accept_entry = audit
        .iter()
        .find(|entry| entry.tool == "proposal.accept")
        .unwrap();
    assert!(accept_entry.undoable);
    tools::undo_audit(&vault_id, &accept_entry.id).unwrap();
    assert!(!root.join("Inbox/B.md").exists());

    // Scope enforcement: proposer cannot touch notes outside Inbox/.
    let outside = call(
        &state,
        &proposer,
        "edit_note",
        json!({
            "path": "Diger.md",
            "content": "hack",
            "expected_sha256": read_text(&vault_id, "Diger.md").unwrap().sha256
        }),
    );
    assert!(outside.is_error);
    assert!(outside.value["error"]
        .as_str()
        .unwrap()
        .contains("write scope"));

    // Writer direct edit requires matching sha and is undoable.
    let before = read_text(&vault_id, "Inbox/A.md").unwrap();
    let conflict = call(
        &state,
        &writer,
        "edit_note",
        json!({"path": "Inbox/A.md", "content": "nope", "expected_sha256": "deadbeef"}),
    );
    assert!(conflict.is_error);
    let edited = call(
        &state,
        &writer,
        "edit_note",
        json!({
            "path": "Inbox/A.md",
            "content": "# A\n\nGüncel içerik\n",
            "expected_sha256": before.sha256
        }),
    );
    assert!(!edited.is_error, "{}", edited.value);
    assert_eq!(
        read_text(&vault_id, "Inbox/A.md").unwrap().content,
        "# A\n\nGüncel içerik\n"
    );
    let audit = store::list_audit(&vault_id, 5).unwrap();
    let edit_entry = audit
        .iter()
        .find(|entry| entry.tool == "edit_note" && entry.undoable)
        .unwrap();
    tools::undo_audit(&vault_id, &edit_entry.id).unwrap();
    assert_eq!(
        read_text(&vault_id, "Inbox/A.md").unwrap().content,
        before.content
    );

    // Append, rename, trash and their undos.
    let appended = call(
        &state,
        &writer,
        "append_note",
        json!({"path": "Inbox/A.md", "content": "ek satır\n"}),
    );
    assert!(!appended.is_error, "{}", appended.value);
    assert!(read_text(&vault_id, "Inbox/A.md")
        .unwrap()
        .content
        .ends_with("ek satır\n"));

    let renamed = call(
        &state,
        &writer,
        "rename_note",
        json!({"old_path": "Inbox/A.md", "new_path": "Inbox/AA.md"}),
    );
    assert!(!renamed.is_error, "{}", renamed.value);
    assert!(root.join("Inbox/AA.md").exists());
    let renamed_audit = store::list_audit(&vault_id, 10).unwrap();
    let rename_entry = renamed_audit
        .iter()
        .find(|entry| entry.tool == "rename_note" && entry.undoable)
        .unwrap();
    tools::undo_audit(&vault_id, &rename_entry.id).unwrap();
    assert!(root.join("Inbox/A.md").exists());

    let trashed = call(&state, &writer, "trash_note", json!({"path": "Inbox/A.md"}));
    assert!(!trashed.is_error, "{}", trashed.value);
    assert!(!root.join("Inbox/A.md").exists());
    let trash_audit = store::list_audit(&vault_id, 10).unwrap();
    let trash_entry = trash_audit
        .iter()
        .find(|entry| entry.tool == "trash_note" && entry.undoable)
        .unwrap();
    tools::undo_audit(&vault_id, &trash_entry.id).unwrap();
    assert!(root.join("Inbox/A.md").exists());

    // Path sandbox: hidden and traversal paths rejected.
    let hidden = call(
        &state,
        &reader,
        "get_note",
        json!({"path": ".locus/ai/config.json"}),
    );
    assert!(hidden.is_error);
    let traversal = call(&state, &reader, "get_note", json!({"path": "../disari.md"}));
    assert!(traversal.is_error);

    runtime::set_enabled(&vault_id, false).unwrap();
}

#[test]
fn propose_edit_old_text_and_reject() {
    let vault_dir = tempdir().unwrap();
    let root = vault_dir.path();
    write_file(root, "Not.md", "satır bir\nsatır iki\n");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id.clone();
    let state = runtime::state_for(&vault_id);
    let (proposer, _) = store::add_client(&vault_id, "Claude", McpMode::Proposer, &[]).unwrap();

    let proposed = call(
        &state,
        &proposer,
        "propose_edit",
        json!({
            "path": "Not.md",
            "old_text": "satır iki",
            "new_text": "satır 2",
            "summary": "Numarayı düzelt"
        }),
    );
    assert!(!proposed.is_error, "{}", proposed.value);
    let proposal_id = proposed.value["proposal_id"].as_str().unwrap().to_string();
    let proposal = store::load_proposal(&vault_id, &proposal_id).unwrap();
    assert_eq!(
        proposal.old_content.as_deref(),
        Some("satır bir\nsatır iki\n")
    );
    assert_eq!(
        proposal.new_content.as_deref(),
        Some("satır bir\nsatır 2\n")
    );

    tools::accept_proposal(&vault_id, &proposal_id).unwrap();
    assert_eq!(
        read_text(&vault_id, "Not.md").unwrap().content,
        "satır bir\nsatır 2\n"
    );

    let second = call(
        &state,
        &proposer,
        "propose_edit",
        json!({"path": "Not.md", "new_content": "tamamen değişti\n"}),
    );
    let second_id = second.value["proposal_id"].as_str().unwrap().to_string();
    tools::reject_proposal(&vault_id, &second_id).unwrap();
    assert_eq!(
        read_text(&vault_id, "Not.md").unwrap().content,
        "satır bir\nsatır 2\n"
    );
    let stored = store::load_proposal(&vault_id, &second_id).unwrap();
    assert_eq!(stored.status.as_str(), "rejected");
}

#[test]
fn bridge_socket_rpc_and_revocation() {
    use std::io::{BufRead, BufReader, Write};
    use std::time::Duration;

    std::env::set_var("LOCUS_MCP_ALLOW_ANY_SERVER", "1");

    let vault_dir = tempdir().unwrap();
    let root = vault_dir.path();
    write_file(root, "Not.md", "# Not\n\nMCP köprüsü testi\n");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id.clone();
    runtime::set_enabled(&vault_id, true).unwrap();
    let endpoint = runtime::endpoint_for(&vault_id).unwrap();

    let stream = Conn::connect(&endpoint).unwrap();
    let mut writer = stream.try_clone_conn().unwrap();
    let mut reader = BufReader::new(stream);
    let hello = json!({"type":"hello","client_name":"Test Client"});
    writeln!(writer, "{}", serde_json::to_string(&hello).unwrap()).unwrap();
    writer.flush().unwrap();

    // Wait until the pending connection appears, then approve it as proposer.
    let state = runtime::state_for(&vault_id);
    let mut pending_id = None;
    for _ in 0..100 {
        if let Some(pending) = runtime::list_pending(&state).into_iter().next() {
            pending_id = Some(pending.id);
            break;
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    let pending_id = pending_id.expect("pending connection was not created");
    let client =
        runtime::approve_connection(&vault_id, &pending_id, McpMode::Proposer, &[]).unwrap();

    let mut line = String::new();
    reader.read_line(&mut line).unwrap();
    let welcome: Value = serde_json::from_str(line.trim()).unwrap();
    assert_eq!(welcome["type"], "welcome");
    assert!(welcome["token"].as_str().unwrap().starts_with("locus_"));
    assert_eq!(welcome["mode"], "proposer");

    let init = json!({"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"test","version":"1"}}});
    writeln!(writer, "{}", serde_json::to_string(&init).unwrap()).unwrap();
    writer.flush().unwrap();
    line.clear();
    reader.read_line(&mut line).unwrap();
    let response: Value = serde_json::from_str(line.trim()).unwrap();
    assert_eq!(response["result"]["protocolVersion"], "2025-06-18");
    assert_eq!(response["result"]["serverInfo"]["name"], "locus-mcp");

    let list = json!({"jsonrpc":"2.0","id":2,"method":"tools/list"});
    writeln!(writer, "{}", serde_json::to_string(&list).unwrap()).unwrap();
    writer.flush().unwrap();
    line.clear();
    reader.read_line(&mut line).unwrap();
    let response: Value = serde_json::from_str(line.trim()).unwrap();
    let names: Vec<String> = response["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .map(|tool| tool["name"].as_str().unwrap().to_string())
        .collect();
    assert!(names.contains(&"search_notes".to_string()));
    assert!(names.contains(&"edit_note".to_string())); // proposer sees write tools as proposals
    assert!(names.contains(&"propose_edit".to_string()));

    let call = json!({"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"search_notes","arguments":{"query":"köprü"}}});
    writeln!(writer, "{}", serde_json::to_string(&call).unwrap()).unwrap();
    writer.flush().unwrap();
    line.clear();
    reader.read_line(&mut line).unwrap();
    let response: Value = serde_json::from_str(line.trim()).unwrap();
    assert_eq!(response["result"]["isError"], false);
    assert!(
        response["result"]["structuredContent"]["total"]
            .as_i64()
            .unwrap()
            >= 1
    );

    // Revoking the client drops the open session on the next call.
    store::set_client_revoked(&vault_id, &client.id, true).unwrap();
    let second = json!({"jsonrpc":"2.0","id":4,"method":"ping"});
    writeln!(writer, "{}", serde_json::to_string(&second).unwrap()).unwrap();
    writer.flush().unwrap();
    line.clear();
    let _ = reader.read_line(&mut line);
    let response: Value = serde_json::from_str(line.trim()).unwrap();
    assert!(response.get("error").is_some());

    runtime::set_enabled(&vault_id, false).unwrap();
    // Windows named pipes disappear asynchronously when the listener thread
    // exits; wait briefly for the endpoint to be torn down.
    for _ in 0..100 {
        if !endpoint.exists() {
            break;
        }
        std::thread::sleep(std::time::Duration::from_millis(20));
    }
    assert!(!endpoint.exists());
}

#[test]
fn stdio_shim_roundtrip_and_token_persistence() {
    use std::io::{BufRead, BufReader, Write};
    use std::process::{Command, Stdio};
    use std::time::Duration;

    let vault_dir = tempdir().unwrap();
    let root = vault_dir.path();
    write_file(root, "Shim.md", "# Shim\n\nMerhaba köprü\n");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id.clone();
    runtime::set_enabled(&vault_id, true).unwrap();
    let endpoint = runtime::endpoint_for(&vault_id).unwrap();
    let config_dir = tempdir().unwrap();
    let bin = env!("CARGO_BIN_EXE_locus-mcp");

    let spawn = || {
        Command::new(bin)
            .args([
                "--vault",
                root.to_str().unwrap(),
                "--name",
                "ShimTest",
                "--endpoint",
                endpoint.to_str().unwrap(),
            ])
            .env("LOCUS_MCP_CONFIG_DIR", config_dir.path())
            .env("LOCUS_MCP_ALLOW_ANY_SERVER", "1")
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .unwrap()
    };

    let mut child = spawn();
    let state = runtime::state_for(&vault_id);
    let mut pending_id = None;
    for _ in 0..200 {
        if let Some(pending) = runtime::list_pending(&state).into_iter().next() {
            pending_id = Some(pending.id);
            break;
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    let pending_id = pending_id.expect("shim did not request approval");
    runtime::approve_connection(&vault_id, &pending_id, McpMode::Proposer, &[]).unwrap();

    let mut stdin = child.stdin.take().unwrap();
    let stdout = child.stdout.take().unwrap();
    let mut stdout_reader = BufReader::new(stdout);
    let init = json!({"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"shim-test","version":"1"}}});
    writeln!(stdin, "{}", serde_json::to_string(&init).unwrap()).unwrap();
    stdin.flush().unwrap();
    let mut line = String::new();
    stdout_reader.read_line(&mut line).unwrap();
    let response: Value = serde_json::from_str(line.trim()).unwrap();
    assert_eq!(response["result"]["serverInfo"]["name"], "locus-mcp");

    let call = json!({"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"get_note","arguments":{"path":"Shim.md"}}});
    writeln!(stdin, "{}", serde_json::to_string(&call).unwrap()).unwrap();
    stdin.flush().unwrap();
    line.clear();
    stdout_reader.read_line(&mut line).unwrap();
    let response: Value = serde_json::from_str(line.trim()).unwrap();
    assert_eq!(response["result"]["isError"], false);
    assert!(response["result"]["structuredContent"]["content"]
        .as_str()
        .unwrap()
        .contains("Merhaba köprü"));

    // The shim stores the issued token; a second launch reconnects without
    // creating another pending approval.
    let tokens_path = config_dir.path().join("mcp").join("tokens.json");
    assert!(tokens_path.is_file(), "token file was not saved");
    let stored_raw = std::fs::read(&tokens_path).unwrap();
    let stored_bytes = rust_lib_locus::mcp::transport::unprotect_secret(&stored_raw).unwrap();
    let stored = String::from_utf8(stored_bytes).unwrap();
    assert!(stored.contains(&vault_id));
    let _ = child.kill();
    let _ = child.wait();

    let mut second = spawn();
    std::thread::sleep(Duration::from_millis(150));
    assert!(
        runtime::list_pending(&state).is_empty(),
        "saved token should authenticate without pending approval"
    );
    let mut stdin2 = second.stdin.take().unwrap();
    let mut stdout2 = BufReader::new(second.stdout.take().unwrap());
    let list = json!({"jsonrpc":"2.0","id":3,"method":"tools/list"});
    writeln!(stdin2, "{}", serde_json::to_string(&list).unwrap()).unwrap();
    stdin2.flush().unwrap();
    let mut line2 = String::new();
    stdout2.read_line(&mut line2).unwrap();
    let response: Value = serde_json::from_str(line2.trim()).unwrap();
    assert!(response["result"]["tools"].as_array().unwrap().len() >= 5);
    let _ = second.kill();
    let _ = second.wait();
    runtime::set_enabled(&vault_id, false).unwrap();
}

#[test]
fn planning_tools_tasks_calendar_and_templates() {
    let vault_dir = tempdir().unwrap();
    let root = vault_dir.path();
    write_file(
        root,
        ".locus/settings.json",
        r#"{"dailyFolder":"Günlük","templatesFolder":"Templates"}"#,
    );
    write_file(
        root,
        "Templates/Ders.md",
        "---\ntype: ders\n---\n# {{title}}\n\nTarih: {{date}} {{time}}\n",
    );
    write_file(
        root,
        "Günlük/2027-01-15.md",
        "# 2027-01-15\n\n- [ ] Ödev due:: 2027-01-20 14:30\n- [x] Bitmiş 📅 2027-01-10\n",
    );
    write_file(
        root,
        "Hukuk/Anayasa.md",
        "---\ntitle: Anayasa\ndate: 2027-01-18\n---\n# Anayasa\n\n- [ ] Okuma 📅 2027-01-22\n",
    );
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id.clone();
    let state = runtime::state_for(&vault_id);
    let (writer, _) = store::add_client(&vault_id, "Writer", McpMode::Writer, &[]).unwrap();
    let (proposer, _) = store::add_client(&vault_id, "Proposer", McpMode::Proposer, &[]).unwrap();

    // list_tasks: open tasks only by default, with due filters.
    let open = call(&state, &writer, "list_tasks", json!({}));
    assert!(!open.is_error, "{}", open.value);
    assert_eq!(open.value["total"], 2);
    let titles: Vec<&str> = open.value["tasks"]
        .as_array()
        .unwrap()
        .iter()
        .map(|task| task["text"].as_str().unwrap())
        .collect();
    assert!(titles.contains(&"Ödev"));
    assert!(titles.contains(&"Okuma"));
    assert!(!titles.contains(&"Bitmiş"));
    let all = call(&state, &writer, "list_tasks", json!({"status": "all"}));
    assert_eq!(all.value["total"], 3);
    let filtered = call(
        &state,
        &writer,
        "list_tasks",
        json!({"due_from": "2027-01-21", "due_to": "2027-01-25"}),
    );
    assert_eq!(filtered.value["total"], 1);
    assert_eq!(filtered.value["tasks"][0]["text"], "Okuma");

    // get_calendar aggregates daily notes, tasks and frontmatter dates.
    let calendar = call(
        &state,
        &writer,
        "get_calendar",
        json!({"from": "2027-01-15", "to": "2027-01-25"}),
    );
    assert!(!calendar.is_error, "{}", calendar.value);
    let events = calendar.value["events"].as_array().unwrap();
    assert!(events
        .iter()
        .any(|e| e["kind"] == "daily_note" && e["path"] == "Günlük/2027-01-15.md"));
    assert!(events.iter().any(|e| {
        e["kind"] == "task"
            && e["title"] == "Ödev"
            && e["start"] == "2027-01-20 14:30"
            && e["all_day"] == false
    }));
    assert!(events.iter().any(|e| {
        e["kind"] == "frontmatter"
            && e["path"] == "Hukuk/Anayasa.md"
            && e["property"] == "date"
            && e["start"] == "2027-01-18"
    }));

    // list_templates + create_note_from_template.
    let templates = call(&state, &writer, "list_templates", json!({}));
    assert_eq!(templates.value["folder"], "Templates");
    assert_eq!(templates.value["templates"][0]["path"], "Templates/Ders.md");
    let created = call(
        &state,
        &writer,
        "create_note_from_template",
        json!({
            "template": "Ders",
            "title": "Hukuk Notu",
            "date": "2027-01-19",
            "time": "12:30"
        }),
    );
    assert!(!created.is_error, "{}", created.value);
    assert_eq!(created.value["path"], "Hukuk Notu.md");
    let rendered = fs::read_to_string(root.join("Hukuk Notu.md")).unwrap();
    assert!(rendered.contains("# Hukuk Notu"));
    assert!(rendered.contains("Tarih: 2027-01-19 12:30"));

    // add_task creates the daily note; undo removes it.
    let added = call(
        &state,
        &writer,
        "add_task",
        json!({"title": "Yeni görev", "date": "2027-01-25", "time": "09:15"}),
    );
    assert!(!added.is_error, "{}", added.value);
    assert_eq!(added.value["path"], "Günlük/2027-01-25.md");
    let daily = fs::read_to_string(root.join("Günlük/2027-01-25.md")).unwrap();
    assert!(daily.contains("- [ ] Yeni görev due:: 2027-01-25 09:15"));
    let audit = store::list_audit(&vault_id, 5).unwrap();
    let add_entry = audit.iter().find(|e| e.tool == "add_task").unwrap();
    assert!(add_entry.undoable);
    tools::undo_audit(&vault_id, &add_entry.id).unwrap();
    assert!(!root.join("Günlük/2027-01-25.md").exists());

    // Proposer add_task becomes a proposal instead of writing.
    let proposed = call(
        &state,
        &proposer,
        "add_task",
        json!({"title": "Öneri görevi", "date": "2027-01-26"}),
    );
    assert!(!proposed.is_error, "{}", proposed.value);
    assert_eq!(proposed.value["status"], "proposed");
    assert!(!root.join("Günlük/2027-01-26.md").exists());

    // reschedule_task and complete_task edit the line in place.
    let rescheduled = call(
        &state,
        &writer,
        "reschedule_task",
        json!({
            "path": "Günlük/2027-01-15.md",
            "line": 3,
            "date": "2027-01-21",
            "time": "10:00"
        }),
    );
    assert!(!rescheduled.is_error, "{}", rescheduled.value);
    let updated = read_text(&vault_id, "Günlük/2027-01-15.md").unwrap();
    assert!(updated
        .content
        .contains("- [ ] Ödev due:: 2027-01-21 10:00"));
    let completed = call(
        &state,
        &writer,
        "complete_task",
        json!({"path": "Günlük/2027-01-15.md", "line": 3}),
    );
    assert!(!completed.is_error, "{}", completed.value);
    let updated = read_text(&vault_id, "Günlük/2027-01-15.md").unwrap();
    assert!(updated
        .content
        .contains("- [x] Ödev due:: 2027-01-21 10:00"));
}

#[test]
fn pending_connection_cap_and_duplicate_names() {
    use std::io::{BufRead, BufReader, Write};
    use std::time::Duration;

    let vault_dir = tempdir().unwrap();
    let root = vault_dir.path();
    write_file(root, "Not.md", "# Not\n");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id.clone();
    runtime::set_enabled(&vault_id, true).unwrap();
    let endpoint = runtime::endpoint_for(&vault_id).unwrap();

    let first = Conn::connect(&endpoint).unwrap();
    let mut first_writer = first.try_clone_conn().unwrap();
    let _first_reader = BufReader::new(first);
    let hello = json!({"type":"hello","client_name":"Same Client"});
    writeln!(first_writer, "{}", serde_json::to_string(&hello).unwrap()).unwrap();
    first_writer.flush().unwrap();

    let state = runtime::state_for(&vault_id);
    for _ in 0..100 {
        if !runtime::list_pending(&state).is_empty() {
            break;
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    assert_eq!(runtime::list_pending(&state).len(), 1);

    // A second request with the same client name is rejected while the first
    // is still pending.
    let second = Conn::connect(&endpoint).unwrap();
    let mut second_writer = second.try_clone_conn().unwrap();
    let mut second_reader = BufReader::new(second);
    writeln!(second_writer, "{}", serde_json::to_string(&hello).unwrap()).unwrap();
    second_writer.flush().unwrap();
    let mut line = String::new();
    second_reader.read_line(&mut line).unwrap();
    let response: Value = serde_json::from_str(line.trim()).unwrap();
    assert_eq!(response["type"], "error");
    assert_eq!(response["code"], "approval_pending");
    assert_eq!(runtime::list_pending(&state).len(), 1);

    let pending_id = runtime::list_pending(&state)[0].id.clone();
    runtime::reject_connection(&vault_id, &pending_id).unwrap();
    runtime::set_enabled(&vault_id, false).unwrap();
}

fn open_approved_client(
    vault_id: &str,
    name: &str,
    mode: McpMode,
) -> (Conn, std::io::BufReader<Conn>) {
    use std::io::{BufRead, BufReader, Write};
    use std::time::Duration;

    let endpoint = runtime::endpoint_for(vault_id).unwrap();
    let conn = Conn::connect(&endpoint).unwrap();
    let mut writer = conn.try_clone_conn().unwrap();
    let hello = json!({"type":"hello","client_name": name});
    writeln!(writer, "{}", serde_json::to_string(&hello).unwrap()).unwrap();
    writer.flush().unwrap();
    let state = runtime::state_for(vault_id);
    let mut pending_id = None;
    for _ in 0..100 {
        if let Some(pending) = runtime::list_pending(&state).into_iter().next() {
            pending_id = Some(pending.id);
            break;
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    let pending_id = pending_id.expect("pending connection did not appear");
    runtime::approve_connection(vault_id, &pending_id, mode, &[]).unwrap();
    let mut reader = BufReader::new(conn);
    let mut line = String::new();
    reader.read_line(&mut line).unwrap();
    let welcome: Value = serde_json::from_str(line.trim()).unwrap();
    assert_eq!(welcome["type"], "welcome");
    (writer, reader)
}

#[test]
fn modern_2026_protocol_discover_and_tools() {
    use std::io::{BufRead, BufReader, Write};

    let vault_dir = tempdir().unwrap();
    let root = vault_dir.path();
    write_file(root, "Not.md", "# Not\n\nModern protokol testi\n");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id.clone();
    runtime::set_enabled(&vault_id, true).unwrap();
    let (mut writer, mut reader) =
        open_approved_client(&vault_id, "Modern Client", McpMode::Reader);

    let rpc = |writer: &mut Conn, reader: &mut BufReader<Conn>, request: Value| -> Value {
        writeln!(writer, "{}", serde_json::to_string(&request).unwrap()).unwrap();
        writer.flush().unwrap();
        let mut line = String::new();
        reader.read_line(&mut line).unwrap();
        serde_json::from_str(line.trim()).unwrap()
    };
    let meta = json!({
        "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        "io.modelcontextprotocol/clientInfo": {"name":"modern-test","version":"1"},
        "io.modelcontextprotocol/clientCapabilities": {}
    });

    let discover = rpc(
        &mut writer,
        &mut reader,
        json!({"jsonrpc":"2.0","id":1,"method":"server/discover","params":{"_meta": meta}}),
    );
    let result = &discover["result"];
    assert_eq!(result["resultType"], "complete");
    assert_eq!(result["supportedVersions"], json!(["2026-07-28"]));
    assert_eq!(result["capabilities"]["tools"]["listChanged"], false);
    assert_eq!(result["cacheScope"], "private");
    assert!(result["ttlMs"].is_i64());
    assert_eq!(
        result["_meta"]["io.modelcontextprotocol/serverInfo"]["name"],
        "locus-mcp"
    );

    let listed = rpc(
        &mut writer,
        &mut reader,
        json!({"jsonrpc":"2.0","id":2,"method":"tools/list","params":{"_meta": meta}}),
    );
    let tools = listed["result"]["tools"].as_array().unwrap();
    assert_eq!(listed["result"]["resultType"], "complete");
    assert!(listed["result"]["ttlMs"].is_i64());
    assert_eq!(listed["result"]["cacheScope"], "private");
    let search_tool = tools
        .iter()
        .find(|tool| tool["name"] == "search_notes")
        .unwrap();
    assert_eq!(search_tool["title"], "Search notes");
    assert_eq!(search_tool["annotations"]["readOnlyHint"], true);
    assert_eq!(search_tool["annotations"]["destructiveHint"], false);
    assert_eq!(search_tool["annotations"]["idempotentHint"], true);
    assert_eq!(search_tool["annotations"]["openWorldHint"], false);
    assert_eq!(search_tool["outputSchema"]["type"], "object");
    let trash_tool = tools.iter().find(|tool| tool["name"] == "trash_note");
    assert!(trash_tool.is_none(), "reader should not see write tools");

    let called = rpc(
        &mut writer,
        &mut reader,
        json!({"jsonrpc":"2.0","id":3,"method":"tools/call","params":{
            "name":"search_notes",
            "arguments":{"query":"Modern"},
            "_meta": meta
        }}),
    );
    assert_eq!(called["result"]["resultType"], "complete");
    assert_eq!(called["result"]["isError"], false);
    assert_eq!(
        called["result"]["_meta"]["io.modelcontextprotocol/serverInfo"]["name"],
        "locus-mcp"
    );
    assert!(
        called["result"]["structuredContent"]["total"]
            .as_i64()
            .unwrap()
            >= 1
    );
    assert!(called["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("Modern"));

    // Legacy ping is removed in the modern protocol.
    let ping = rpc(
        &mut writer,
        &mut reader,
        json!({"jsonrpc":"2.0","id":4,"method":"ping","params":{"_meta": meta}}),
    );
    assert_eq!(ping["error"]["code"], -32601);

    // Unknown modern protocol version gets UnsupportedProtocolVersionError.
    let unsupported = rpc(
        &mut writer,
        &mut reader,
        json!({"jsonrpc":"2.0","id":5,"method":"tools/list","params":{"_meta":{
            "io.modelcontextprotocol/protocolVersion":"1900-01-01",
            "io.modelcontextprotocol/clientCapabilities":{}
        }}}),
    );
    assert_eq!(unsupported["error"]["code"], -32022);
    assert_eq!(unsupported["error"]["data"]["requested"], "1900-01-01");
    assert!(unsupported["error"]["data"]["supported"]
        .as_array()
        .unwrap()
        .contains(&json!("2026-07-28")));

    // Missing required clientCapabilities is Invalid params on modern requests.
    let missing_caps = rpc(
        &mut writer,
        &mut reader,
        json!({"jsonrpc":"2.0","id":6,"method":"tools/list","params":{"_meta":{
            "io.modelcontextprotocol/protocolVersion":"2026-07-28"
        }}}),
    );
    assert_eq!(missing_caps["error"]["code"], -32602);

    runtime::set_enabled(&vault_id, false).unwrap();
}

#[test]
fn mcp_state_is_outside_vault_and_migrates_legacy_sidecar() {
    let vault_dir = tempdir().unwrap();
    let root = vault_dir.path();
    write_file(root, "Not.md", "# Not\n");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id.clone();
    let dir = store::ai_dir(&vault_id).unwrap();
    assert!(
        !dir.starts_with(root),
        "MCP state must live outside the vault: {}",
        dir.display()
    );
    let _ = store::add_client(&vault_id, "Outside", McpMode::Reader, &[]).unwrap();
    assert!(!root.join(".locus").join("ai").exists());

    // Simulate an old vault that still has `.locus/ai/audit.jsonl`.
    let old_vault_dir = tempdir().unwrap();
    let old_root = old_vault_dir.path();
    write_file(old_root, "Not.md", "# Not\n");
    let legacy = old_root.join(".locus").join("ai");
    fs::create_dir_all(&legacy).unwrap();
    let entry = json!({
        "id": "a_legacy",
        "timestamp_ms": 1,
        "client_id": "c_1",
        "client_name": "Old",
        "tool": "search_notes",
        "mode": "reader",
        "summary": "legacy",
        "status": "ok",
        "undoable": false
    });
    fs::write(
        legacy.join("audit.jsonl"),
        format!("{}\n", serde_json::to_string(&entry).unwrap()),
    )
    .unwrap();
    let old_info = open_vault(old_root.to_str().unwrap()).unwrap();
    let migrated = store::list_audit(&old_info.vault_id, 10).unwrap();
    assert_eq!(migrated.len(), 1);
    assert_eq!(migrated[0].id, "a_legacy");
    assert!(
        !legacy.exists(),
        "legacy .locus/ai should be removed from the vault"
    );
    let new_dir = store::ai_dir(&old_info.vault_id).unwrap();
    assert!(!new_dir.starts_with(old_root));
    assert!(new_dir.join("audit.jsonl").is_file());
}
