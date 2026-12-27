use anyhow::Result;

use crate::plugin::manager;

#[derive(Clone, Debug)]
pub struct PluginInfo {
    pub id: String,
    pub name: String,
    pub version: String,
    pub api_version: i32,
    pub description: String,
    pub author: String,
    pub permissions: Vec<String>,
    pub approved_permissions: Vec<String>,
    pub enabled: bool,
    pub loaded: bool,
    pub error: Option<String>,
    pub logs: Vec<String>,
    pub commands: Vec<PluginCommandInfo>,
    pub views: Vec<PluginViewInfo>,
    pub keybindings: Vec<PluginKeybindingInfo>,
    pub code_blocks: Vec<String>,
    pub settings_schema_json: String,
    pub status_text: String,
}

#[derive(Clone, Debug)]
pub struct PluginCommandInfo {
    pub plugin_id: String,
    pub id: String,
    pub title: String,
}

#[derive(Clone, Debug)]
pub struct PluginViewInfo {
    pub plugin_id: String,
    pub id: String,
    pub title: String,
    pub schema_json: String,
    pub location: String,
}

#[derive(Clone, Debug)]
pub struct PluginKeybindingInfo {
    pub plugin_id: String,
    pub command_id: String,
    pub shortcut: String,
}

#[derive(Clone, Debug)]
pub struct PluginCodeBlockResult {
    pub plugin_id: String,
    pub schema_json: String,
}

#[derive(Clone, Debug)]
pub struct PluginEvent {
    pub kind: String,
    pub plugin_id: String,
    pub message: String,
    pub payload_json: String,
}

async fn blocking<T, F>(f: F) -> Result<T>
where
    T: Send + 'static,
    F: FnOnce() -> Result<T> + Send + 'static,
{
    flutter_rust_bridge::spawn_blocking_with(f, || unreachable!())
        .await
        .map_err(|err| anyhow::anyhow!("Rust task failed: {err}"))?
}

pub async fn list_plugins(vault_id: String) -> Result<Vec<PluginInfo>> {
    blocking(move || manager::list_plugins(&vault_id)).await
}

pub async fn reload_plugins(vault_id: String) -> Result<Vec<PluginInfo>> {
    blocking(move || manager::reload_plugins(&vault_id)).await
}

pub async fn set_plugin_enabled(
    vault_id: String,
    plugin_id: String,
    enabled: bool,
    permissions: Option<Vec<String>>,
) -> Result<PluginInfo> {
    blocking(move || manager::set_plugin_enabled(&vault_id, &plugin_id, enabled, permissions)).await
}

pub async fn invoke_plugin_command(
    vault_id: String,
    plugin_id: String,
    command_id: String,
) -> Result<String> {
    blocking(move || manager::invoke_plugin_command(&vault_id, &plugin_id, &command_id)).await
}

pub async fn plugin_ui_event(
    vault_id: String,
    plugin_id: String,
    view_id: String,
    event_json: String,
) -> Result<()> {
    blocking(move || manager::plugin_ui_event(&vault_id, &plugin_id, &view_id, &event_json)).await
}

pub async fn plugin_drain_events(vault_id: String) -> Result<Vec<PluginEvent>> {
    blocking(move || manager::drain_events(&vault_id)).await
}

pub async fn plugin_get_data(vault_id: String, plugin_id: String) -> Result<String> {
    blocking(move || manager::plugin_get_data(&vault_id, &plugin_id)).await
}

pub async fn plugin_save_data(
    vault_id: String,
    plugin_id: String,
    data_json: String,
) -> Result<()> {
    blocking(move || manager::plugin_save_data(&vault_id, &plugin_id, &data_json)).await
}

pub async fn plugin_dispatch_event(
    vault_id: String,
    event_name: String,
    payload_json: String,
) -> Result<()> {
    blocking(move || manager::dispatch_event(&vault_id, &event_name, &payload_json)).await
}

pub async fn plugin_render_code_block(
    vault_id: String,
    language: String,
    source: String,
    context_json: String,
) -> Result<Option<PluginCodeBlockResult>> {
    blocking(move || manager::render_code_block(&vault_id, &language, &source, &context_json)).await
}

pub async fn plugin_set_editor_state(
    vault_id: String,
    path: String,
    content: String,
    selection_start: i32,
    selection_end: i32,
) -> Result<()> {
    blocking(move || {
        manager::set_editor_state(&vault_id, path, content, selection_start, selection_end)
    })
    .await
}

pub async fn plugin_install_from_dir(vault_id: String, source_dir: String) -> Result<PluginInfo> {
    blocking(move || manager::install_plugin_from_dir(&vault_id, &source_dir)).await
}

pub async fn plugin_uninstall(vault_id: String, plugin_id: String) -> Result<Vec<PluginInfo>> {
    blocking(move || manager::uninstall_plugin(&vault_id, &plugin_id)).await
}
