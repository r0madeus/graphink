use anyhow::{bail, Context, Result};
use serde::Deserialize;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::io::{BufRead, BufReader, Write};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Condvar, Mutex, OnceLock};
use std::thread;
use std::time::{Duration, Instant};

use crate::mcp::endpoint;
use crate::mcp::model::*;
use crate::mcp::{store, tools, transport};
use crate::vault::fs_atomic::now_ms;

#[derive(Clone, Debug)]
pub struct PendingDecision {
    pub approved: bool,
    pub client_id: Option<String>,
    pub token: Option<String>,
    pub message: Option<String>,
}

#[derive(Clone, Debug)]
pub struct PendingConnection {
    pub id: String,
    pub client_name: String,
    pub created_at_ms: i64,
    pub decision: Option<PendingDecision>,
}

#[derive(Clone, Debug)]
pub struct UiAction {
    pub id: String,
    pub kind: String,
    pub args: Value,
    pub delivered: bool,
    pub done: bool,
    pub ok: bool,
    pub result: Option<Value>,
    pub error: Option<String>,
}

pub struct ServerHandle {
    pub stop: Arc<AtomicBool>,
    pub endpoint: PathBuf,
}

pub struct McpVaultState {
    pub vault_id: String,
    pub pending: Mutex<Vec<PendingConnection>>,
    pub pending_cv: Condvar,
    pub ui: Mutex<Vec<UiAction>>,
    pub ui_cv: Condvar,
    pub context: Mutex<ActiveContext>,
    pub server: Mutex<Option<ServerHandle>>,
}

static STATES: OnceLock<Mutex<HashMap<String, Arc<McpVaultState>>>> = OnceLock::new();

fn states() -> &'static Mutex<HashMap<String, Arc<McpVaultState>>> {
    STATES.get_or_init(|| Mutex::new(HashMap::new()))
}

pub fn state_for(vault_id: &str) -> Arc<McpVaultState> {
    let mut guard = states().lock().unwrap();
    guard
        .entry(vault_id.to_string())
        .or_insert_with(|| {
            Arc::new(McpVaultState {
                vault_id: vault_id.to_string(),
                pending: Mutex::new(Vec::new()),
                pending_cv: Condvar::new(),
                ui: Mutex::new(Vec::new()),
                ui_cv: Condvar::new(),
                context: Mutex::new(ActiveContext::default()),
                server: Mutex::new(None),
            })
        })
        .clone()
}

pub fn remove_state(vault_id: &str) {
    stop_server(vault_id);
}

pub fn is_running(state: &McpVaultState) -> bool {
    state
        .server
        .lock()
        .unwrap()
        .as_ref()
        .map(|handle| !handle.stop.load(Ordering::SeqCst))
        .unwrap_or(false)
}

pub fn endpoint_for(vault_id: &str) -> Result<PathBuf> {
    endpoint::endpoint_for_vault(vault_id)
}

pub fn set_enabled(vault_id: &str, enabled: bool) -> Result<()> {
    let mut config = store::load_config(vault_id)?;
    config.enabled = enabled;
    store::save_config(vault_id, &config)?;
    ensure_server(vault_id)
}

pub fn ensure_server(vault_id: &str) -> Result<()> {
    let config = store::load_config(vault_id)?;
    let state = state_for(vault_id);
    let running = is_running(&state);
    if config.enabled && !running {
        start_server(vault_id, &state)?;
    } else if !config.enabled && running {
        stop_server(vault_id);
    }
    Ok(())
}

pub fn stop_server(vault_id: &str) {
    let Some(state) = states().lock().unwrap().get(vault_id).cloned() else {
        return;
    };
    let handle = state.server.lock().unwrap().take();
    if let Some(handle) = handle {
        handle.stop.store(true, Ordering::SeqCst);
        #[cfg(unix)]
        let _ = std::fs::remove_file(&handle.endpoint);
    }
    state.pending_cv.notify_all();
    state.ui_cv.notify_all();
}

fn start_server(vault_id: &str, state: &Arc<McpVaultState>) -> Result<()> {
    let endpoint_path = endpoint_for(vault_id)?;
    let listener = transport::Listener::bind(&endpoint_path)?;
    let stop = Arc::new(AtomicBool::new(false));
    let thread_vault_id = vault_id.to_string();
    let thread_state = state.clone();
    let thread_stop = stop.clone();
    thread::spawn(move || {
        while !thread_stop.load(Ordering::SeqCst) {
            match listener.accept(&thread_stop) {
                Ok(Some(conn)) => {
                    let vault_id = thread_vault_id.clone();
                    let state = thread_state.clone();
                    let stop = thread_stop.clone();
                    thread::spawn(move || {
                        let _ = handle_connection(conn, vault_id, state, stop);
                    });
                }
                Ok(None) => {
                    if thread_stop.load(Ordering::SeqCst) {
                        break;
                    }
                }
                Err(_) => thread::sleep(Duration::from_millis(100)),
            }
        }
        listener.cleanup();
    });
    *state.server.lock().unwrap() = Some(ServerHandle {
        stop,
        endpoint: endpoint_path,
    });
    Ok(())
}

#[derive(Deserialize)]
struct HelloMessage {
    #[serde(rename = "type", default)]
    kind: String,
    #[serde(default)]
    token: Option<String>,
    #[serde(default)]
    client_name: Option<String>,
}

fn write_line<W: Write>(writer: &mut W, value: &Value) -> std::io::Result<()> {
    let text = serde_json::to_string(value).unwrap_or_else(|_| "{}".to_string());
    writer.write_all(text.as_bytes())?;
    writer.write_all(b"\n")?;
    writer.flush()
}

fn handle_connection(
    stream: transport::Conn,
    vault_id: String,
    state: Arc<McpVaultState>,
    stop: Arc<AtomicBool>,
) -> Result<()> {
    if !stream.peer_is_same_user() {
        return Ok(());
    }
    let mut writer = stream.try_clone_conn()?;
    let _ = stream.set_timeout(Some(Duration::from_secs(20)));
    let mut reader = BufReader::new(stream);

    let mut hello_line = String::new();
    let read = reader.read_line(&mut hello_line)?;
    if read == 0 {
        return Ok(());
    }
    let hello: HelloMessage = match serde_json::from_str::<HelloMessage>(hello_line.trim()) {
        Ok(hello) if hello.kind == "hello" => hello,
        _ => {
            let _ = write_line(
                &mut writer,
                &json!({"type":"error","code":"bad_request","message":"Expected hello message"}),
            );
            return Ok(());
        }
    };
    let client_name = hello
        .client_name
        .as_deref()
        .map(str::trim)
        .filter(|name| !name.is_empty())
        .unwrap_or("MCP client")
        .to_string();

    let mut welcome_extra_token: Option<String> = None;
    let mut client = if let Some(token) = hello
        .token
        .as_deref()
        .map(str::trim)
        .filter(|token| !token.is_empty())
    {
        match store::find_client_by_token(&vault_id, token)? {
            Some(client) => {
                store::mark_client_used(&vault_id, &client.id);
                client
            }
            None => {
                let _ = write_line(
                    &mut writer,
                    &json!({"type":"error","code":"invalid_token","message":"Unknown or revoked token"}),
                );
                return Ok(());
            }
        }
    } else {
        let pending_id = store::new_id("p");
        {
            let mut pending = state.pending.lock().unwrap();
            let active_count = pending
                .iter()
                .filter(|entry| entry.decision.is_none())
                .count();
            let duplicate_name = pending.iter().any(|entry| {
                entry.decision.is_none() && entry.client_name.eq_ignore_ascii_case(&client_name)
            });
            if active_count >= 5 || duplicate_name {
                drop(pending);
                let _ = write_line(
                    &mut writer,
                    &json!({
                        "type":"error",
                        "code":"approval_pending",
                        "message":"Another connection request from this client is already waiting for approval in Locus"
                    }),
                );
                return Ok(());
            }
            pending.push(PendingConnection {
                id: pending_id.clone(),
                client_name: client_name.clone(),
                created_at_ms: now_ms(),
                decision: None,
            });
            state.pending_cv.notify_all();
        }
        let decision = wait_pending_decision(&state, &stop, &pending_id, Duration::from_secs(300));
        {
            let mut pending = state.pending.lock().unwrap();
            pending.retain(|entry| entry.id != pending_id);
        }
        match decision {
            Some(decision) if decision.approved => {
                let Some(client_id) = decision.client_id.clone() else {
                    let _ = write_line(
                        &mut writer,
                        &json!({"type":"error","code":"rejected","message":"Connection was not approved"}),
                    );
                    return Ok(());
                };
                let config = store::load_config(&vault_id)?;
                let Some(client) = config
                    .clients
                    .into_iter()
                    .find(|c| c.id == client_id && !c.revoked)
                else {
                    let _ = write_line(
                        &mut writer,
                        &json!({"type":"error","code":"rejected","message":"Connection was not approved"}),
                    );
                    return Ok(());
                };
                welcome_extra_token = decision.token.clone();
                store::mark_client_used(&vault_id, &client.id);
                client
            }
            Some(decision) => {
                let message = decision
                    .message
                    .unwrap_or_else(|| "Connection rejected in Locus".to_string());
                let _ = write_line(
                    &mut writer,
                    &json!({"type":"error","code":"rejected","message": message}),
                );
                return Ok(());
            }
            None => {
                let _ = write_line(
                    &mut writer,
                    &json!({"type":"error","code":"approval_timeout","message":"Approval request timed out in Locus"}),
                );
                return Ok(());
            }
        }
    };

    let _ = reader.get_ref().set_timeout(None);
    let mut welcome = json!({
        "type":"welcome",
        "client_id": client.id,
        "client_name": client.name,
        "mode": client.mode.as_str(),
    });
    if let Some(token) = welcome_extra_token {
        welcome["token"] = Value::String(token);
    }
    write_line(&mut writer, &welcome)?;
    store::mark_client_used(&vault_id, &client.id);

    let client_id = client.id.clone();
    let mut legacy_version: Option<String> = None;
    let mut line = String::new();
    loop {
        line.clear();
        let read = match reader.read_line(&mut line) {
            Ok(read) => read,
            Err(_) => break,
        };
        if read == 0 {
            break;
        }
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        if stop.load(Ordering::SeqCst) {
            break;
        }
        client = match active_client(&state, &client_id) {
            Some(client) => client,
            None => {
                let _ = write_line(
                    &mut writer,
                    &json!({
                        "jsonrpc":"2.0",
                        "id":Value::Null,
                        "error":{"code":-32000,"message":"AI access was disabled or this client was revoked"}
                    }),
                );
                break;
            }
        };
        let request: Value = match serde_json::from_str(trimmed) {
            Ok(value) => value,
            Err(err) => {
                let _ = write_line(
                    &mut writer,
                    &json!({"jsonrpc":"2.0","id":Value::Null,"error":{"code":-32700,"message":format!("Parse error: {err}")}}),
                );
                continue;
            }
        };
        if let Some(response) = handle_rpc_message(&state, &client, &request, &mut legacy_version) {
            if write_line(&mut writer, &response).is_err() {
                break;
            }
        }
    }
    Ok(())
}

fn wait_pending_decision(
    state: &Arc<McpVaultState>,
    stop: &Arc<AtomicBool>,
    pending_id: &str,
    timeout: Duration,
) -> Option<PendingDecision> {
    let deadline = Instant::now() + timeout;
    let mut guard = state.pending.lock().unwrap();
    loop {
        if stop.load(Ordering::SeqCst) {
            return None;
        }
        let entry = guard.iter().find(|entry| entry.id == pending_id)?;
        if let Some(decision) = &entry.decision {
            return Some(decision.clone());
        }
        let remaining = deadline.saturating_duration_since(Instant::now());
        if remaining.is_zero() {
            return None;
        }
        guard = state.pending_cv.wait_timeout(guard, remaining).ok()?.0;
    }
}

pub fn active_client(state: &Arc<McpVaultState>, client_id: &str) -> Option<McpClient> {
    if !is_running(state) {
        return None;
    }
    let config = store::load_config(&state.vault_id).ok()?;
    if !config.enabled {
        return None;
    }
    config
        .clients
        .into_iter()
        .find(|client| client.id == client_id && !client.revoked)
}

const MODERN_VERSIONS: [&str; 1] = ["2026-07-28"];
const LEGACY_VERSIONS: [&str; 4] = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"];
const SERVER_INSTRUCTIONS: &str = "Locus note vault MCP server. Start with search_notes or get_note. Writes follow the client permission mode (reader, proposer, writer).";

fn server_info_json() -> Value {
    json!({"name": "locus-mcp", "version": env!("CARGO_PKG_VERSION")})
}

fn modern_result(mut result: Value) -> Value {
    if let Some(object) = result.as_object_mut() {
        object.insert("resultType".to_string(), json!("complete"));
        let meta = object
            .entry("_meta".to_string())
            .or_insert_with(|| json!({}));
        if let Some(meta_object) = meta.as_object_mut() {
            meta_object.insert(
                "io.modelcontextprotocol/serverInfo".to_string(),
                server_info_json(),
            );
        }
    }
    result
}

fn error_response(id: &Value, code: i64, message: &str, data: Option<Value>) -> Value {
    let mut error = json!({"code": code, "message": message});
    if let Some(data) = data {
        error["data"] = data;
    }
    json!({"jsonrpc": "2.0", "id": id, "error": error})
}

fn legacy_supports_structured(legacy_version: &Option<String>) -> bool {
    legacy_version
        .as_deref()
        .map(|version| version >= "2025-06-18")
        .unwrap_or(true)
}

pub fn handle_rpc_message(
    state: &Arc<McpVaultState>,
    client: &McpClient,
    message: &Value,
    legacy_version: &mut Option<String>,
) -> Option<Value> {
    let method = message.get("method").and_then(Value::as_str).unwrap_or("");
    let Some(id) = message.get("id").cloned() else {
        // JSON-RPC notifications never receive a response.
        return None;
    };
    if id.is_null() {
        return Some(error_response(
            &Value::Null,
            -32600,
            "Invalid Request: id must not be null",
            None,
        ));
    }
    let params = message.get("params").cloned().unwrap_or(Value::Null);
    let meta = params.get("_meta");
    let protocol_version = meta
        .and_then(|value| value.get("io.modelcontextprotocol/protocolVersion"))
        .and_then(Value::as_str)
        .map(str::to_string);
    let has_modern_meta = protocol_version.is_some()
        || meta
            .and_then(|value| value.get("io.modelcontextprotocol/clientCapabilities"))
            .is_some();

    if has_modern_meta {
        // Modern (2026-07-28+) stateless request: version and capabilities are
        // carried on every request, never inferred from the connection.
        let Some(version) = protocol_version else {
            return Some(error_response(
                &id,
                -32602,
                "Invalid params: missing _meta.io.modelcontextprotocol/protocolVersion",
                None,
            ));
        };
        if !MODERN_VERSIONS.contains(&version.as_str()) {
            return Some(error_response(
                &id,
                -32022,
                "Unsupported protocol version",
                Some(json!({"supported": MODERN_VERSIONS, "requested": version})),
            ));
        }
        let capabilities =
            meta.and_then(|value| value.get("io.modelcontextprotocol/clientCapabilities"));
        if !capabilities.map(Value::is_object).unwrap_or(false) {
            return Some(error_response(
                &id,
                -32602,
                "Invalid params: missing _meta.io.modelcontextprotocol/clientCapabilities",
                None,
            ));
        }
        return match method {
            "server/discover" => Some(json!({
                "jsonrpc": "2.0",
                "id": id,
                "result": modern_result(json!({
                    "supportedVersions": MODERN_VERSIONS,
                    "capabilities": {"tools": {"listChanged": false}},
                    "instructions": SERVER_INSTRUCTIONS,
                    "ttlMs": 3600000,
                    "cacheScope": "private"
                }))
            })),
            "tools/list" => Some(json!({
                "jsonrpc": "2.0",
                "id": id,
                "result": modern_result(json!({
                    "tools": tools::list_tools(client.mode),
                    "ttlMs": 60000,
                    "cacheScope": "private"
                }))
            })),
            "tools/call" => {
                let Some(name) = params.get("name").and_then(Value::as_str) else {
                    return Some(error_response(&id, -32602, "Missing tool name", None));
                };
                let args = params
                    .get("arguments")
                    .cloned()
                    .unwrap_or_else(|| json!({}));
                let outcome = tools::call_tool(state, client, name, &args);
                let text = serde_json::to_string_pretty(&outcome.value)
                    .unwrap_or_else(|_| outcome.value.to_string());
                Some(json!({
                    "jsonrpc": "2.0",
                    "id": id,
                    "result": modern_result(json!({
                        "content": [{"type":"text","text": text}],
                        "structuredContent": outcome.value,
                        "isError": outcome.is_error
                    }))
                }))
            }
            _ => Some(error_response(
                &id,
                -32601,
                &format!("Method not found: {method}"),
                None,
            )),
        };
    }

    // Legacy (initialize handshake, 2025-11-25 and earlier) dual-era path.
    match method {
        "server/discover" => Some(error_response(
            &id,
            -32602,
            "Invalid params: server/discover requires _meta.io.modelcontextprotocol/protocolVersion",
            None,
        )),
        "initialize" => {
            let requested = params
                .get("protocolVersion")
                .and_then(Value::as_str)
                .unwrap_or("2024-11-05");
            let version = if LEGACY_VERSIONS.contains(&requested) {
                requested
            } else {
                "2025-11-25"
            };
            *legacy_version = Some(version.to_string());
            Some(json!({
                "jsonrpc": "2.0",
                "id": id,
                "result": {
                    "protocolVersion": version,
                    "capabilities": {"tools": {"listChanged": false}},
                    "serverInfo": server_info_json(),
                    "instructions": SERVER_INSTRUCTIONS
                }
            }))
        }
        "ping" => Some(json!({"jsonrpc": "2.0", "id": id, "result": {}})),
        "tools/list" => Some(json!({
            "jsonrpc": "2.0",
            "id": id,
            "result": {"tools": tools::list_tools(client.mode)}
        })),
        "tools/call" => {
            let Some(name) = params.get("name").and_then(Value::as_str) else {
                return Some(error_response(&id, -32602, "Missing tool name", None));
            };
            let args = params
                .get("arguments")
                .cloned()
                .unwrap_or_else(|| json!({}));
            let outcome = tools::call_tool(state, client, name, &args);
            let text = serde_json::to_string_pretty(&outcome.value)
                .unwrap_or_else(|_| outcome.value.to_string());
            let mut result = json!({
                "content": [{"type":"text","text": text}],
                "isError": outcome.is_error
            });
            if legacy_supports_structured(legacy_version) {
                result["structuredContent"] = outcome.value;
            }
            Some(json!({"jsonrpc": "2.0", "id": id, "result": result}))
        }
        _ => Some(error_response(
            &id,
            -32601,
            &format!("Method not found: {method}"),
            None,
        )),
    }
}

// ---------------------------------------------------------------------------
// Pending connection approval
// ---------------------------------------------------------------------------

pub fn list_pending(state: &McpVaultState) -> Vec<PendingConnection> {
    state
        .pending
        .lock()
        .unwrap()
        .iter()
        .filter(|entry| entry.decision.is_none())
        .cloned()
        .collect()
}

pub fn approve_connection(
    vault_id: &str,
    pending_id: &str,
    mode: McpMode,
    write_scope: &[String],
) -> Result<McpClient> {
    let state = state_for(vault_id);
    let client_name = {
        let pending = state.pending.lock().unwrap();
        pending
            .iter()
            .find(|entry| entry.id == pending_id && entry.decision.is_none())
            .map(|entry| entry.client_name.clone())
            .with_context(|| format!("Pending connection not found: {pending_id}"))?
    };
    let (client, token) = store::add_client(vault_id, &client_name, mode, write_scope)?;
    let mut pending = state.pending.lock().unwrap();
    if let Some(entry) = pending
        .iter_mut()
        .find(|entry| entry.id == pending_id && entry.decision.is_none())
    {
        entry.decision = Some(PendingDecision {
            approved: true,
            client_id: Some(client.id.clone()),
            token: Some(token),
            message: None,
        });
        state.pending_cv.notify_all();
        Ok(client)
    } else {
        drop(pending);
        let _ = store::remove_client(vault_id, &client.id);
        bail!("Connection request is no longer pending: {pending_id}")
    }
}

pub fn reject_connection(vault_id: &str, pending_id: &str) -> Result<()> {
    let state = state_for(vault_id);
    let mut pending = state.pending.lock().unwrap();
    if let Some(entry) = pending
        .iter_mut()
        .find(|entry| entry.id == pending_id && entry.decision.is_none())
    {
        entry.decision = Some(PendingDecision {
            approved: false,
            client_id: None,
            token: None,
            message: Some("Connection rejected in Locus".to_string()),
        });
        state.pending_cv.notify_all();
        Ok(())
    } else {
        bail!("Pending connection not found: {pending_id}")
    }
}

// ---------------------------------------------------------------------------
// UI actions and active context
// ---------------------------------------------------------------------------

pub fn set_active_context(vault_id: &str, context: ActiveContext) {
    let state = state_for(vault_id);
    *state.context.lock().unwrap() = context;
}

pub fn active_context(state: &McpVaultState) -> ActiveContext {
    state.context.lock().unwrap().clone()
}

pub fn submit_ui_action(
    state: &Arc<McpVaultState>,
    kind: &str,
    args: Value,
    timeout: Duration,
) -> Result<Value> {
    let id = store::new_id("u");
    {
        let mut queue = state.ui.lock().unwrap();
        queue.push(UiAction {
            id: id.clone(),
            kind: kind.to_string(),
            args,
            delivered: false,
            done: false,
            ok: false,
            result: None,
            error: None,
        });
        state.ui_cv.notify_all();
    }
    let deadline = Instant::now() + timeout;
    let mut queue = state.ui.lock().unwrap();
    loop {
        if let Some(index) = queue
            .iter()
            .position(|action| action.id == id && action.done)
        {
            let action = queue.remove(index);
            if action.ok {
                return Ok(action.result.unwrap_or(Value::Null));
            }
            bail!(
                "{}",
                action
                    .error
                    .unwrap_or_else(|| "UI action failed".to_string())
            );
        }
        let remaining = deadline.saturating_duration_since(Instant::now());
        if remaining.is_zero() {
            queue.retain(|action| action.id != id);
            bail!("UI action timed out (is the Locus window open?)");
        }
        let (next, _) = state.ui_cv.wait_timeout(queue, remaining).unwrap();
        queue = next;
    }
}

pub fn take_ui_actions(state: &Arc<McpVaultState>) -> Vec<UiAction> {
    let mut queue = state.ui.lock().unwrap();
    let mut out = Vec::new();
    for action in queue.iter_mut() {
        if !action.done && !action.delivered {
            action.delivered = true;
            out.push(action.clone());
        }
    }
    out
}

pub fn complete_ui_action(
    state: &Arc<McpVaultState>,
    action_id: &str,
    ok: bool,
    result_json: &str,
    error: Option<String>,
) -> Result<()> {
    let result = if result_json.trim().is_empty() {
        Value::Null
    } else {
        serde_json::from_str(result_json).unwrap_or_else(|_| Value::String(result_json.to_string()))
    };
    let mut queue = state.ui.lock().unwrap();
    let Some(action) = queue.iter_mut().find(|action| action.id == action_id) else {
        bail!("UI action not found: {action_id}");
    };
    action.done = true;
    action.ok = ok;
    action.result = Some(result);
    action.error = error;
    state.ui_cv.notify_all();
    Ok(())
}

pub fn pending_status(state: &McpVaultState) -> (i32, Option<String>, bool) {
    let handle = state.server.lock().unwrap();
    match handle.as_ref() {
        Some(handle) if !handle.stop.load(Ordering::SeqCst) => (
            state.pending.lock().unwrap().len() as i32,
            Some(endpoint::endpoint_display(&handle.endpoint)),
            true,
        ),
        _ => (state.pending.lock().unwrap().len() as i32, None, false),
    }
}
