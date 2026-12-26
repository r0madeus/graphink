use std::collections::HashSet;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, Receiver, Sender};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use rquickjs::{Context, Ctx, Function, Runtime};
use serde_json::{json, Value};

use crate::api::plugin_api::{PluginCommandInfo, PluginEvent, PluginViewInfo};
use crate::index::search;
use crate::vault::{self, fs_atomic};

const MEMORY_LIMIT_BYTES: usize = 32 * 1024 * 1024;
const MAX_STACK_BYTES: usize = 512 * 1024;
const EXECUTION_TIMEOUT: Duration = Duration::from_secs(3);
const MAX_LOGS: usize = 100;
const MAX_STRING_ARG: usize = 2 * 1024 * 1024;

pub enum WorkerMsg {
    InvokeCommand {
        id: String,
        respond: Sender<Result<String, String>>,
    },
    UiEvent {
        view_id: String,
        event_json: String,
        respond: Sender<Result<(), String>>,
    },
    Unload {
        respond: Sender<()>,
    },
}

pub struct WorkerHandle {
    pub tx: Sender<WorkerMsg>,
}

#[derive(Default)]
pub struct PluginLiveState {
    pub commands: Mutex<Vec<PluginCommandInfo>>,
    pub views: Mutex<Vec<PluginViewInfo>>,
    pub settings_schema_json: Mutex<String>,
    pub logs: Mutex<Vec<String>>,
    pub loaded: AtomicBool,
    pub status_text: Mutex<String>,
}

pub struct HostContext {
    pub vault_id: String,
    pub plugin_id: String,
    pub plugin_dir: PathBuf,
    pub permissions: HashSet<String>,
    pub state: Arc<PluginLiveState>,
    pub events: Arc<Mutex<Vec<PluginEvent>>>,
}

impl HostContext {
    fn require(&self, permission: &str) -> std::result::Result<(), String> {
        if self.permissions.contains(permission) {
            Ok(())
        } else {
            Err(format!("Missing permission: {permission}"))
        }
    }

    fn log(&self, message: String) {
        if let Ok(mut logs) = self.state.logs.lock() {
            logs.push(message.chars().take(500).collect());
            if logs.len() > MAX_LOGS {
                let excess = logs.len() - MAX_LOGS;
                logs.drain(0..excess);
            }
        }
    }

    fn push_event(&self, event: PluginEvent) {
        if let Ok(mut events) = self.events.lock() {
            events.push(event.clone());
            if events.len() > 200 {
                let excess = events.len() - 200;
                events.drain(0..excess);
            }
        }
    }

    fn data_path(&self) -> PathBuf {
        self.plugin_dir.join("data.json")
    }
}

fn json_ok(value: Value) -> String {
    json!({"ok": true, "value": value}).to_string()
}

fn json_err(message: impl Into<String>) -> String {
    json!({"ok": false, "error": message.into()}).to_string()
}

fn sanitize_arg(value: &str) -> std::result::Result<(), String> {
    if value.len() > MAX_STRING_ARG {
        Err("Argument exceeds host size limit".to_string())
    } else {
        Ok(())
    }
}

fn host_register_command(host: &HostContext, id: &str, title: &str) -> String {
    if let Err(err) = host.require("commands") {
        return json_err(err);
    }
    if let Err(err) = sanitize_arg(id) {
        return json_err(err);
    }
    if id.is_empty()
        || id.len() > 64
        || !id
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-')
    {
        return json_err("Invalid command id");
    }
    let mut commands = match host.state.commands.lock() {
        Ok(guard) => guard,
        Err(_) => return json_err("Plugin state unavailable"),
    };
    if commands.iter().any(|c| c.id == id) {
        return json_err(format!("Command already registered: {id}"));
    }
    commands.push(PluginCommandInfo {
        plugin_id: host.plugin_id.clone(),
        id: id.to_string(),
        title: title.chars().take(120).collect(),
    });
    json_ok(Value::Null)
}

fn host_register_view(host: &HostContext, id: &str, title: &str, schema_json: &str) -> String {
    if let Err(err) = host.require("views") {
        return json_err(err);
    }
    if let Err(err) = sanitize_arg(schema_json) {
        return json_err(err);
    }
    if id.is_empty() || id.len() > 64 {
        return json_err("Invalid view id");
    }
    let Ok(parsed) = serde_json::from_str::<Value>(schema_json) else {
        return json_err("View schema must be valid JSON");
    };
    if !parsed.is_object() {
        return json_err("View schema must be a JSON object");
    }
    let mut views = match host.state.views.lock() {
        Ok(guard) => guard,
        Err(_) => return json_err("Plugin state unavailable"),
    };
    if views.iter().any(|v| v.id == id) {
        return json_err(format!("View already registered: {id}"));
    }
    views.push(PluginViewInfo {
        plugin_id: host.plugin_id.clone(),
        id: id.to_string(),
        title: title.chars().take(120).collect(),
        schema_json: schema_json.to_string(),
    });
    json_ok(Value::Null)
}

fn host_update_view(host: &HostContext, id: &str, schema_json: &str) -> String {
    if let Err(err) = host.require("views") {
        return json_err(err);
    }
    if let Err(err) = sanitize_arg(schema_json) {
        return json_err(err);
    }
    let Ok(parsed) = serde_json::from_str::<Value>(schema_json) else {
        return json_err("View schema must be valid JSON");
    };
    if !parsed.is_object() {
        return json_err("View schema must be a JSON object");
    }
    let mut views = match host.state.views.lock() {
        Ok(guard) => guard,
        Err(_) => return json_err("Plugin state unavailable"),
    };
    if let Some(view) = views.iter_mut().find(|v| v.id == id) {
        view.schema_json = schema_json.to_string();
    } else {
        views.push(PluginViewInfo {
            plugin_id: host.plugin_id.clone(),
            id: id.to_string(),
            title: id.to_string(),
            schema_json: schema_json.to_string(),
        });
    }
    json_ok(Value::Null)
}

fn host_register_settings(host: &HostContext, schema_json: &str) -> String {
    if let Err(err) = host.require("settings") {
        return json_err(err);
    }
    if let Err(err) = sanitize_arg(schema_json) {
        return json_err(err);
    }
    let Ok(parsed) = serde_json::from_str::<Value>(schema_json) else {
        return json_err("Settings schema must be valid JSON");
    };
    if !parsed.is_object() {
        return json_err("Settings schema must be a JSON object");
    }
    if let Ok(mut slot) = host.state.settings_schema_json.lock() {
        *slot = schema_json.to_string();
    }
    json_ok(Value::Null)
}

fn host_log(host: &HostContext, message: &str) -> String {
    host.log(message.to_string());
    json_ok(Value::Null)
}

fn host_notify(host: &HostContext, message: &str) -> String {
    if let Err(err) = host.require("notifications") {
        return json_err(err);
    }
    host.push_event(PluginEvent {
        kind: "notification".to_string(),
        plugin_id: host.plugin_id.clone(),
        message: message.chars().take(500).collect(),
        payload_json: String::new(),
    });
    json_ok(Value::Null)
}

fn host_status_bar(host: &HostContext, text: &str) -> String {
    if let Ok(mut slot) = host.state.status_text.lock() {
        *slot = text.chars().take(200).collect();
    }
    json_ok(Value::Null)
}

fn host_data_load(host: &HostContext) -> String {
    let path = host.data_path();
    let raw = std::fs::read_to_string(&path).unwrap_or_else(|_| "null".to_string());
    json_ok(Value::String(raw))
}

fn host_data_save(host: &HostContext, raw: &str) -> String {
    if let Err(err) = sanitize_arg(raw) {
        return json_err(err);
    }
    if serde_json::from_str::<Value>(raw).is_err() {
        return json_err("Plugin data must be valid JSON");
    }
    match fs_atomic::atomic_write(&host.data_path(), raw.as_bytes()) {
        Ok(()) => json_ok(Value::Null),
        Err(err) => json_err(err.to_string()),
    }
}

fn host_vault_list(host: &HostContext) -> String {
    if let Err(err) = host.require("vault.read") {
        return json_err(err);
    }
    match vault::list_tree(&host.vault_id) {
        Ok(entries) => {
            let paths: Vec<Value> = entries
                .into_iter()
                .filter(|entry| entry.kind == crate::api::vault_api::FileKind::File)
                .map(|entry| Value::String(entry.path))
                .collect();
            json_ok(Value::Array(paths))
        }
        Err(err) => json_err(err.to_string()),
    }
}

fn host_vault_read(host: &HostContext, path: &str) -> String {
    if let Err(err) = host.require("vault.read") {
        return json_err(err);
    }
    let normalized = match crate::vault::paths::normalize_rel_path(path, false) {
        Ok(path) => path,
        Err(err) => return json_err(err.to_string()),
    };
    match vault::read_text(&host.vault_id, &normalized) {
        Ok(result) => json_ok(Value::String(result.content)),
        Err(err) => json_err(err.to_string()),
    }
}

fn host_vault_write(host: &HostContext, path: &str, content: &str) -> String {
    if let Err(err) = host.require("vault.write") {
        return json_err(err);
    }
    if let Err(err) = sanitize_arg(content) {
        return json_err(err);
    }
    match vault::write_note(&host.vault_id, path, content, None) {
        Ok(result) => json_ok(Value::String(format!("{:?}", result.status))),
        Err(err) => json_err(err.to_string()),
    }
}

fn host_vault_create(host: &HostContext, path: &str, content: &str) -> String {
    if let Err(err) = host.require("vault.create") {
        return json_err(err);
    }
    if let Err(err) = sanitize_arg(content) {
        return json_err(err);
    }
    match vault::create_note(&host.vault_id, path, content) {
        Ok(entry) => json_ok(Value::String(entry.path)),
        Err(err) => json_err(err.to_string()),
    }
}

fn host_vault_delete(host: &HostContext, path: &str) -> String {
    if let Err(err) = host.require("vault.delete") {
        return json_err(err);
    }
    match vault::move_to_trash(&host.vault_id, path) {
        Ok(result) => json_ok(Value::String(result.trash_path)),
        Err(err) => json_err(err.to_string()),
    }
}

fn host_vault_search(host: &HostContext, query: &str) -> String {
    if let Err(err) = host.require("vault.read") {
        return json_err(err);
    }
    match search::search_notes(&host.vault_id, query, 20, 0) {
        Ok(results) => {
            let hits: Vec<Value> = results
                .hits
                .into_iter()
                .map(|hit| {
                    json!({
                        "path": hit.path,
                        "title": hit.title,
                        "line": hit.line,
                        "lineText": hit.line_text,
                    })
                })
                .collect();
            json_ok(json!({"total": results.total, "hits": hits}))
        }
        Err(err) => json_err(err.to_string()),
    }
}

fn host_vault_backlinks(host: &HostContext, path: &str) -> String {
    if let Err(err) = host.require("vault.read") {
        return json_err(err);
    }
    match search::backlinks(&host.vault_id, path) {
        Ok(links) => {
            let out: Vec<Value> = links
                .into_iter()
                .map(|link| {
                    json!({
                        "sourcePath": link.source_path,
                        "sourceTitle": link.source_title,
                        "context": link.context,
                        "relationType": link.relation_type,
                    })
                })
                .collect();
            json_ok(Value::Array(out))
        }
        Err(err) => json_err(err.to_string()),
    }
}

fn host_http_fetch(host: &HostContext, url: &str) -> String {
    let has_network = host.permissions.contains("network")
        || host.permissions.iter().any(|p| p.starts_with("network:"));
    if !has_network {
        return json_err("Missing permission: network");
    }
    let host_part = url
        .split("://")
        .nth(1)
        .and_then(|rest| rest.split('/').next())
        .unwrap_or_default();
    if host_part.is_empty() {
        return json_err("Invalid URL");
    }
    let allowed = host.permissions.contains("network")
        || host.permissions.contains(&format!("network:{host_part}"))
        || host.permissions.contains("network:*");
    if !allowed {
        return json_err(format!("Network host is not allowed: {host_part}"));
    }
    // M4 v1 sandbox exposes the capability boundary; real HTTP fetching is
    // wired in a later milestone.
    json_err("http.fetch is not available in this host build")
}

fn js_string_literal(value: &str) -> String {
    serde_json::to_string(value).unwrap_or_else(|_| "\"\"".to_string())
}

const JS_WRAPPER: &str = r#"
(function () {
  const G = globalThis;
  const call = (name, ...args) => {
    if (typeof G[name] !== 'function') throw new Error('Host function missing: ' + name);
    const raw = G[name](...args);
    const res = JSON.parse(raw);
    if (!res.ok) throw new Error(res.error || 'host error');
    return res.value;
  };
  const commands = {};
  const views = {};
  const uiHandlers = [];
  const unloadHandlers = [];
  G.graphink = {
    apiVersion: 1,
    commands: {
      register(id, title, fn) {
        if (typeof fn !== 'function') throw new Error('Command callback must be a function');
        call('__host_registerCommand', String(id), String(title));
        commands[String(id)] = fn;
      },
    },
    views: {
      register(id, title, schema) {
        call('__host_registerView', String(id), String(title), JSON.stringify(schema || {}));
        views[String(id)] = schema || {};
      },
      update(id, schema) {
        call('__host_updateView', String(id), JSON.stringify(schema || {}));
        views[String(id)] = schema || {};
      },
    },
    settings: {
      register(schema) {
        call('__host_registerSettings', JSON.stringify(schema || {}));
      },
    },
    onUiEvent(handler) {
      if (typeof handler === 'function') uiHandlers.push(handler);
    },
    onUnload(handler) {
      if (typeof handler === 'function') unloadHandlers.push(handler);
    },
    log(message) { call('__host_log', String(message)); },
    notify(message) { call('__host_notify', String(message)); },
    statusBar: {
      set(text) { call('__host_status_bar', String(text)); },
    },
    data: {
      load() {
        const raw = call('__host_data_load');
        return raw === 'null' || raw === '' ? null : JSON.parse(raw);
      },
      save(obj) { call('__host_data_save', JSON.stringify(obj === undefined ? null : obj)); },
    },
    vault: {
      list() { return call('__host_vault_list'); },
      read(path) { return call('__host_vault_read', String(path)); },
      write(path, content) { return call('__host_vault_write', String(path), String(content)); },
      create(path, content) { return call('__host_vault_create', String(path), String(content)); },
      trash(path) { return call('__host_vault_delete', String(path)); },
      search(query) { return call('__host_vault_search', String(query)); },
      backlinks(path) { return call('__host_vault_backlinks', String(path)); },
    },
    http: {
      fetch(url) { return call('__host_http_fetch', String(url)); },
    },
  };
  G.__graphink_callCommand = function (id) {
    const fn = commands[String(id)];
    if (typeof fn !== 'function') throw new Error('Command not found: ' + id);
    const result = fn();
    return JSON.stringify({ ok: true, value: result === undefined ? null : result });
  };
  G.__graphink_uiEvent = function (viewId, eventJson) {
    const event = JSON.parse(eventJson);
    for (const handler of uiHandlers) {
      try {
        handler(String(viewId), event);
      } catch (err) {
        // One failing UI handler must not break other handlers.
      }
    }
    return JSON.stringify({ ok: true, value: null });
  };
  G.__graphink_unload = function () {
    while (unloadHandlers.length) {
      const handler = unloadHandlers.pop();
      try { handler(); } catch (err) {}
    }
    return JSON.stringify({ ok: true, value: null });
  };
  return 'ok';
})();
"#;

fn js_error_text(ctx: &Ctx<'_>, err: rquickjs::Error) -> String {
    if err.is_exception() {
        let caught = ctx.catch();
        if let Some(exception) = caught.into_exception() {
            if let Some(message) = exception.message() {
                return message;
            }
        }
        return err.to_string();
    }
    err.to_string()
}

fn setup_host_functions<'js>(ctx: Ctx<'js>, host: Arc<HostContext>) -> rquickjs::Result<()> {
    let globals = ctx.globals();

    let h = host.clone();
    globals.set(
        "__host_registerCommand",
        Function::new(ctx.clone(), move |id: String, title: String| -> String {
            host_register_command(&h, &id, &title)
        })?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_registerView",
        Function::new(
            ctx.clone(),
            move |id: String, title: String, schema: String| -> String {
                host_register_view(&h, &id, &title, &schema)
            },
        )?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_updateView",
        Function::new(ctx.clone(), move |id: String, schema: String| -> String {
            host_update_view(&h, &id, &schema)
        })?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_registerSettings",
        Function::new(ctx.clone(), move |schema: String| -> String {
            host_register_settings(&h, &schema)
        })?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_log",
        Function::new(ctx.clone(), move |message: String| -> String {
            host_log(&h, &message)
        })?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_notify",
        Function::new(ctx.clone(), move |message: String| -> String {
            host_notify(&h, &message)
        })?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_status_bar",
        Function::new(ctx.clone(), move |text: String| -> String {
            host_status_bar(&h, &text)
        })?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_data_load",
        Function::new(ctx.clone(), move || -> String { host_data_load(&h) })?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_data_save",
        Function::new(ctx.clone(), move |raw: String| -> String {
            host_data_save(&h, &raw)
        })?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_vault_list",
        Function::new(ctx.clone(), move || -> String { host_vault_list(&h) })?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_vault_read",
        Function::new(ctx.clone(), move |path: String| -> String {
            host_vault_read(&h, &path)
        })?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_vault_write",
        Function::new(
            ctx.clone(),
            move |path: String, content: String| -> String {
                host_vault_write(&h, &path, &content)
            },
        )?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_vault_create",
        Function::new(
            ctx.clone(),
            move |path: String, content: String| -> String {
                host_vault_create(&h, &path, &content)
            },
        )?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_vault_delete",
        Function::new(ctx.clone(), move |path: String| -> String {
            host_vault_delete(&h, &path)
        })?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_vault_search",
        Function::new(ctx.clone(), move |query: String| -> String {
            host_vault_search(&h, &query)
        })?,
    )?;
    let h = host.clone();
    globals.set(
        "__host_vault_backlinks",
        Function::new(ctx.clone(), move |path: String| -> String {
            host_vault_backlinks(&h, &path)
        })?,
    )?;
    let h = host;
    globals.set(
        "__host_http_fetch",
        Function::new(ctx.clone(), move |url: String| -> String {
            host_http_fetch(&h, &url)
        })?,
    )?;
    Ok(())
}

/// Spawns the QuickJS worker thread for one plugin. Loads `main.js` with a 3s
/// deadline before returning; errors are reported through the returned handle
/// error string.
pub fn spawn_worker(
    host: Arc<HostContext>,
    main_source: String,
    load_timeout: Duration,
) -> std::result::Result<WorkerHandle, String> {
    let (tx, rx) = mpsc::channel::<WorkerMsg>();
    let (load_tx, load_rx) = mpsc::channel::<std::result::Result<(), String>>();
    std::thread::Builder::new()
        .name(format!("graphink-plugin-{}", host.plugin_id))
        .spawn(move || {
            if let Err(err) = run_worker(host, main_source, rx, load_tx) {
                // Load failure is sent by run_worker; if it failed even before
                // sending, there is nothing else to notify here.
                let _ = err;
            }
        })
        .map_err(|err| format!("Failed to spawn plugin thread: {err}"))?;
    match load_rx.recv_timeout(load_timeout) {
        Ok(Ok(())) => Ok(WorkerHandle { tx }),
        Ok(Err(err)) => Err(err),
        Err(_) => Err("Plugin load timed out".to_string()),
    }
}

fn run_worker(
    host: Arc<HostContext>,
    main_source: String,
    rx: Receiver<WorkerMsg>,
    load_tx: Sender<std::result::Result<(), String>>,
) -> std::result::Result<(), String> {
    let runtime = Runtime::new().map_err(|err| format!("QuickJS runtime error: {err}"))?;
    runtime.set_memory_limit(MEMORY_LIMIT_BYTES);
    runtime.set_max_stack_size(MAX_STACK_BYTES);
    let deadline = Arc::new(Mutex::new(Instant::now() + EXECUTION_TIMEOUT));
    let deadline_for_interrupt = deadline.clone();
    runtime.set_interrupt_handler(Some(Box::new(move || {
        deadline_for_interrupt
            .lock()
            .map(|d| Instant::now() > *d)
            .unwrap_or(true)
    })));
    let context = Context::full(&runtime).map_err(|err| format!("QuickJS context error: {err}"))?;

    let load_result: std::result::Result<(), String> = context.with(|ctx| {
        setup_host_functions(ctx.clone(), host.clone())
            .map_err(|err| format!("Host setup failed: {err}"))?;
        let _: String = ctx
            .eval(JS_WRAPPER)
            .map_err(|err| format!("JS wrapper failed: {}", js_error_text(&ctx, err)))?;
        if let Ok(mut guard) = deadline.lock() {
            *guard = Instant::now() + EXECUTION_TIMEOUT;
        }
        let _: rquickjs::Value = ctx
            .eval(main_source)
            .map_err(|err| format!("Plugin script error: {}", js_error_text(&ctx, err)))?;
        Ok(())
    });
    let _ = load_tx.send(load_result.clone());
    if load_result.is_err() {
        return Ok(());
    }
    host.state.loaded.store(true, Ordering::SeqCst);

    while let Ok(message) = rx.recv() {
        match message {
            WorkerMsg::InvokeCommand { id, respond } => {
                if let Ok(mut guard) = deadline.lock() {
                    *guard = Instant::now() + EXECUTION_TIMEOUT;
                }
                let script = format!("__graphink_callCommand({})", js_string_literal(&id));
                let result = context.with(|ctx| match ctx.eval::<String, _>(script) {
                    Ok(value) => Ok(value),
                    Err(err) => Err(format!(
                        "Plugin command error: {}",
                        js_error_text(&ctx, err)
                    )),
                });
                let _ = respond.send(result);
            }
            WorkerMsg::UiEvent {
                view_id,
                event_json,
                respond,
            } => {
                if let Ok(mut guard) = deadline.lock() {
                    *guard = Instant::now() + EXECUTION_TIMEOUT;
                }
                let script = format!(
                    "__graphink_uiEvent({}, {})",
                    js_string_literal(&view_id),
                    js_string_literal(&event_json)
                );
                let result = context.with(|ctx| match ctx.eval::<String, _>(script) {
                    Ok(_) => Ok(()),
                    Err(err) => Err(format!(
                        "Plugin UI event error: {}",
                        js_error_text(&ctx, err)
                    )),
                });
                let _ = respond.send(result);
            }
            WorkerMsg::Unload { respond } => {
                if let Ok(mut guard) = deadline.lock() {
                    *guard = Instant::now() + EXECUTION_TIMEOUT;
                }
                let _: rquickjs::Result<String> =
                    context.with(|ctx| ctx.eval("__graphink_unload()"));
                let _ = respond.send(());
                break;
            }
        }
    }
    host.state.loaded.store(false, Ordering::SeqCst);
    Ok(())
}
