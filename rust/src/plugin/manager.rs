use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::sync::atomic::Ordering;
use std::sync::{mpsc, Arc, Mutex, OnceLock};
use std::time::Duration;

use anyhow::{anyhow, bail, Context, Result};
use serde_json::{json, Value};

use crate::api::plugin_api::{PluginEvent, PluginInfo};
use crate::plugin::manifest::{load_manifest, PluginManifest};
use crate::plugin::worker::{spawn_worker, HostContext, PluginLiveState, WorkerHandle, WorkerMsg};
use crate::vault::fs_atomic::atomic_write;
use crate::vault::store::get_vault;

const STATE_FILE: &str = "state.json";

struct PluginEntry {
    manifest: PluginManifest,
    dir: PathBuf,
    enabled: bool,
    approved_permissions: Vec<String>,
    error: Mutex<Option<String>>,
    state: Arc<PluginLiveState>,
    worker: Option<WorkerHandle>,
}

struct VaultPlugins {
    vault_id: String,
    plugins_dir: PathBuf,
    state_path: PathBuf,
    plugins: Mutex<HashMap<String, PluginEntry>>,
    events: Arc<Mutex<Vec<PluginEvent>>>,
}

static MANAGERS: OnceLock<Mutex<HashMap<String, Arc<VaultPlugins>>>> = OnceLock::new();

fn managers() -> &'static Mutex<HashMap<String, Arc<VaultPlugins>>> {
    MANAGERS.get_or_init(|| Mutex::new(HashMap::new()))
}

impl VaultPlugins {
    fn read_state(&self) -> HashMap<String, (bool, Vec<String>)> {
        let Ok(raw) = std::fs::read_to_string(&self.state_path) else {
            return HashMap::new();
        };
        let Ok(Value::Object(map)) = serde_json::from_str::<Value>(&raw) else {
            return HashMap::new();
        };
        let mut out = HashMap::new();
        for (id, value) in map {
            let enabled = value
                .get("enabled")
                .and_then(|v| v.as_bool())
                .unwrap_or(false);
            let permissions = value
                .get("permissions")
                .and_then(|v| v.as_array())
                .map(|list| {
                    list.iter()
                        .filter_map(|item| item.as_str().map(|s| s.to_string()))
                        .collect::<Vec<_>>()
                })
                .unwrap_or_default();
            out.insert(id, (enabled, permissions));
        }
        out
    }

    fn discover(&self) -> Result<()> {
        let persisted = self.read_state();
        let mut next: HashMap<String, PluginEntry> = HashMap::new();
        let Ok(read_dir) = std::fs::read_dir(&self.plugins_dir) else {
            *self.plugins.lock().unwrap() = next;
            return Ok(());
        };
        for item in read_dir.flatten() {
            let Ok(file_type) = item.file_type() else {
                continue;
            };
            if !file_type.is_dir() {
                continue;
            }
            let dir = item.path();
            let manifest = match load_manifest(&dir) {
                Ok(manifest) => manifest,
                Err(_) => continue,
            };
            let (enabled, approved) = persisted
                .get(&manifest.id)
                .cloned()
                .unwrap_or((false, Vec::new()));
            next.insert(
                manifest.id.clone(),
                PluginEntry {
                    manifest,
                    dir,
                    enabled: false,
                    approved_permissions: approved,
                    error: Mutex::new(None),
                    state: Arc::new(PluginLiveState::default()),
                    worker: None,
                },
            );
            let _ = enabled; // loaded below through trust flow
        }
        *self.plugins.lock().unwrap() = next;
        Ok(())
    }

    fn unload_all_workers(&self) {
        let mut guard = self.plugins.lock().unwrap();
        for entry in guard.values_mut() {
            if let Some(worker) = entry.worker.take() {
                let (tx, rx) = mpsc::channel();
                let _ = worker.tx.send(WorkerMsg::Unload { respond: tx });
                let _ = rx.recv_timeout(Duration::from_secs(2));
            }
            entry.state.loaded.store(false, Ordering::SeqCst);
        }
    }

    fn start_worker(&self, entry: &mut PluginEntry) -> Result<()> {
        if let Some(worker) = entry.worker.take() {
            let (tx, rx) = mpsc::channel();
            let _ = worker.tx.send(WorkerMsg::Unload { respond: tx });
            let _ = rx.recv_timeout(Duration::from_secs(2));
        }
        let main_path = entry.dir.join(&entry.manifest.main);
        let source = std::fs::read_to_string(&main_path)
            .with_context(|| format!("Missing plugin entry file: {}", main_path.display()))?;
        let fresh_state = Arc::new(PluginLiveState::default());
        let host = Arc::new(HostContext {
            vault_id: self.vault_id.clone(),
            plugin_id: entry.manifest.id.clone(),
            plugin_dir: entry.dir.clone(),
            permissions: entry.approved_permissions.iter().cloned().collect(),
            state: fresh_state.clone(),
            events: self.events.clone(),
        });
        match spawn_worker(host, source, Duration::from_secs(3)) {
            Ok(handle) => {
                entry.state = fresh_state;
                entry.state.loaded.store(true, Ordering::SeqCst);
                entry.worker = Some(handle);
                *entry.error.lock().unwrap() = None;
                Ok(())
            }
            Err(err) => {
                entry.state = fresh_state;
                entry.state.loaded.store(false, Ordering::SeqCst);
                entry.worker = None;
                *entry.error.lock().unwrap() = Some(err.clone());
                Err(anyhow!(err))
            }
        }
    }

    fn load_enabled_trusted(&self) -> Result<()> {
        let persisted = self.read_state();
        let mut guard = self.plugins.lock().unwrap();
        let ids: Vec<String> = guard.keys().cloned().collect();
        for id in ids {
            let Some((enabled, approved)) = persisted.get(&id).cloned() else {
                continue;
            };
            if !enabled {
                continue;
            }
            let Some(entry) = guard.get_mut(&id) else {
                continue;
            };
            let requested: HashSet<&String> = entry.manifest.permissions.iter().collect();
            let approved_set: HashSet<&String> = approved.iter().collect();
            if !requested.is_subset(&approved_set) {
                *entry.error.lock().unwrap() =
                    Some("Plugin requests permissions that are not approved".to_string());
                continue;
            }
            entry.approved_permissions = approved;
            if let Err(err) = self.start_worker(entry) {
                *entry.error.lock().unwrap() = Some(err.to_string());
            }
        }
        Ok(())
    }

    fn info_for(&self, entry: &PluginEntry) -> PluginInfo {
        let commands = entry
            .state
            .commands
            .lock()
            .map(|guard| guard.clone())
            .unwrap_or_default();
        let views = entry
            .state
            .views
            .lock()
            .map(|guard| guard.clone())
            .unwrap_or_default();
        let logs = entry
            .state
            .logs
            .lock()
            .map(|guard| guard.clone())
            .unwrap_or_default();
        let settings_schema_json = entry
            .state
            .settings_schema_json
            .lock()
            .map(|guard| guard.clone())
            .unwrap_or_default();
        let status_text = entry
            .state
            .status_text
            .lock()
            .map(|guard| guard.clone())
            .unwrap_or_default();
        PluginInfo {
            id: entry.manifest.id.clone(),
            name: entry.manifest.name.clone(),
            version: entry.manifest.version.clone(),
            api_version: entry.manifest.api_version,
            description: entry.manifest.description.clone(),
            author: entry.manifest.author.clone(),
            permissions: entry.manifest.permissions.clone(),
            approved_permissions: entry.approved_permissions.clone(),
            enabled: entry.enabled,
            loaded: entry.state.loaded.load(Ordering::SeqCst),
            error: entry.error.lock().ok().and_then(|guard| guard.clone()),
            logs,
            commands,
            views,
            settings_schema_json,
            status_text,
        }
    }

    fn infos(&self) -> Vec<PluginInfo> {
        let guard = self.plugins.lock().unwrap();
        let mut list: Vec<PluginInfo> = guard.values().map(|entry| self.info_for(entry)).collect();
        list.sort_by(|a, b| a.id.cmp(&b.id));
        list
    }
}

fn manager_for(vault_id: &str) -> Result<Arc<VaultPlugins>> {
    if let Some(existing) = managers().lock().unwrap().get(vault_id) {
        return Ok(existing.clone());
    }
    let vault = get_vault(vault_id)?;
    let plugins_dir = vault.root.join(".graphink").join("plugins");
    std::fs::create_dir_all(&plugins_dir)?;
    let manager = Arc::new(VaultPlugins {
        vault_id: vault_id.to_string(),
        state_path: plugins_dir.join(STATE_FILE),
        plugins_dir,
        plugins: Mutex::new(HashMap::new()),
        events: Arc::new(Mutex::new(Vec::new())),
    });
    manager.discover()?;
    managers()
        .lock()
        .unwrap()
        .insert(vault_id.to_string(), manager.clone());
    Ok(manager)
}

pub fn list_plugins(vault_id: &str) -> Result<Vec<PluginInfo>> {
    let manager = manager_for(vault_id)?;
    // First listing of a fresh manager should load enabled/trusted plugins.
    let needs_load = manager
        .plugins
        .lock()
        .unwrap()
        .values()
        .all(|entry| entry.worker.is_none());
    if needs_load {
        let _ = manager.load_enabled_trusted();
    }
    Ok(manager.infos())
}

pub fn reload_plugins(vault_id: &str) -> Result<Vec<PluginInfo>> {
    let manager = manager_for(vault_id)?;
    manager.unload_all_workers();
    manager.discover()?;
    let _ = manager.load_enabled_trusted();
    Ok(manager.infos())
}

pub fn set_plugin_enabled(
    vault_id: &str,
    plugin_id: &str,
    enabled: bool,
    permissions: Option<Vec<String>>,
) -> Result<PluginInfo> {
    let manager = manager_for(vault_id)?;
    let mut guard = manager.plugins.lock().unwrap();
    let Some(entry) = guard.get_mut(plugin_id) else {
        bail!("Plugin not found: {plugin_id}");
    };
    if enabled {
        let approved = match permissions {
            Some(list) => list,
            None => {
                if entry.approved_permissions.is_empty() {
                    bail!("Plugin permissions must be approved before enabling");
                }
                entry.approved_permissions.clone()
            }
        };
        let approved_set: HashSet<&String> = approved.iter().collect();
        let missing: Vec<String> = entry
            .manifest
            .permissions
            .iter()
            .filter(|p| !approved_set.contains(p))
            .cloned()
            .collect();
        if !missing.is_empty() {
            bail!(
                "Permissions not approved for {}: {}",
                plugin_id,
                missing.join(", ")
            );
        }
        entry.approved_permissions = approved;
        entry.enabled = true;
        let info_ready = manager.start_worker(entry).is_ok();
        let info = manager.info_for(entry);
        let entries_snapshot = {
            // Re-read enabled state for persistence.
            let mut map = HashMap::new();
            for (id, e) in guard.iter() {
                map.insert(id.clone(), (e.enabled, e.approved_permissions.clone()));
            }
            map
        };
        drop(guard);
        let mut state = serde_json::Map::new();
        for (id, (en, perms)) in entries_snapshot {
            state.insert(id, json!({"enabled": en, "permissions": perms}));
        }
        atomic_write(
            &manager.state_path,
            serde_json::to_string_pretty(&Value::Object(state))?.as_bytes(),
        )?;
        let _ = info_ready;
        Ok(info)
    } else {
        entry.enabled = false;
        if let Some(worker) = entry.worker.take() {
            let (tx, rx) = mpsc::channel();
            let _ = worker.tx.send(WorkerMsg::Unload { respond: tx });
            let _ = rx.recv_timeout(Duration::from_secs(2));
        }
        entry.state.loaded.store(false, Ordering::SeqCst);
        let info = manager.info_for(entry);
        let entries_snapshot: HashMap<String, (bool, Vec<String>)> = guard
            .iter()
            .map(|(id, e)| (id.clone(), (e.enabled, e.approved_permissions.clone())))
            .collect();
        drop(guard);
        let mut state = serde_json::Map::new();
        for (id, (en, perms)) in entries_snapshot {
            state.insert(id, json!({"enabled": en, "permissions": perms}));
        }
        atomic_write(
            &manager.state_path,
            serde_json::to_string_pretty(&Value::Object(state))?.as_bytes(),
        )?;
        Ok(info)
    }
}

pub fn invoke_plugin_command(vault_id: &str, plugin_id: &str, command_id: &str) -> Result<String> {
    let manager = manager_for(vault_id)?;
    let sender = {
        let guard = manager.plugins.lock().unwrap();
        let Some(entry) = guard.get(plugin_id) else {
            bail!("Plugin not found: {plugin_id}");
        };
        let Some(worker) = entry.worker.as_ref() else {
            bail!("Plugin is not loaded: {plugin_id}");
        };
        worker.tx.clone()
    };
    let (tx, rx) = mpsc::channel();
    sender
        .send(WorkerMsg::InvokeCommand {
            id: command_id.to_string(),
            respond: tx,
        })
        .map_err(|_| anyhow!("Plugin worker stopped"))?;
    match rx.recv_timeout(Duration::from_secs(4)) {
        Ok(Ok(value)) => Ok(value),
        Ok(Err(err)) => bail!(err),
        Err(_) => bail!("Plugin command timed out"),
    }
}

pub fn plugin_ui_event(
    vault_id: &str,
    plugin_id: &str,
    view_id: &str,
    event_json: &str,
) -> Result<()> {
    let manager = manager_for(vault_id)?;
    let sender = {
        let guard = manager.plugins.lock().unwrap();
        let Some(entry) = guard.get(plugin_id) else {
            bail!("Plugin not found: {plugin_id}");
        };
        let Some(worker) = entry.worker.as_ref() else {
            bail!("Plugin is not loaded: {plugin_id}");
        };
        worker.tx.clone()
    };
    let (tx, rx) = mpsc::channel();
    sender
        .send(WorkerMsg::UiEvent {
            view_id: view_id.to_string(),
            event_json: event_json.to_string(),
            respond: tx,
        })
        .map_err(|_| anyhow!("Plugin worker stopped"))?;
    match rx.recv_timeout(Duration::from_secs(4)) {
        Ok(Ok(())) => Ok(()),
        Ok(Err(err)) => bail!(err),
        Err(_) => bail!("Plugin UI event timed out"),
    }
}

pub fn drain_events(vault_id: &str) -> Result<Vec<PluginEvent>> {
    let manager = manager_for(vault_id)?;
    let mut events = manager.events.lock().unwrap();
    Ok(events.drain(..).collect())
}

pub fn plugin_get_data(vault_id: &str, plugin_id: &str) -> Result<String> {
    let manager = manager_for(vault_id)?;
    if !manager.plugins.lock().unwrap().contains_key(plugin_id) {
        bail!("Plugin not found: {plugin_id}");
    }
    let path = manager.plugins_dir.join(plugin_id).join("data.json");
    match std::fs::read_to_string(&path) {
        Ok(raw) => Ok(raw),
        Err(_) => Ok("{}".to_string()),
    }
}

pub fn plugin_save_data(vault_id: &str, plugin_id: &str, data_json: &str) -> Result<()> {
    let manager = manager_for(vault_id)?;
    let _value: Value = serde_json::from_str(data_json)
        .map_err(|err| anyhow!("Plugin data must be valid JSON: {err}"))?;
    let Some(entry) = manager
        .plugins
        .lock()
        .unwrap()
        .get(plugin_id)
        .map(|e| e.dir.clone())
    else {
        bail!("Plugin not found: {plugin_id}");
    };
    let _ = entry;
    let path = manager.plugins_dir.join(plugin_id).join("data.json");
    atomic_write(&path, data_json.as_bytes())
}
