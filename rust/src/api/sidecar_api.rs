use anyhow::Result;

use crate::sidecar;

#[derive(Clone, Debug)]
pub struct InsightsMapEntry {
    pub key: String,
    pub value: i32,
}

#[derive(Clone, Debug)]
pub struct InsightsDayData {
    pub date_key: String,
    pub hourly: Vec<i32>,
    pub created: i32,
    pub edited: i32,
    pub opened: i32,
    pub words_added: i32,
    pub words_deleted: i32,
    pub links: i32,
    pub tasks_done: i32,
    pub focus_minutes: i32,
    pub relations: Vec<InsightsMapEntry>,
    pub modules: Vec<InsightsMapEntry>,
}

#[derive(Clone, Debug)]
pub struct InsightsLoadResult {
    pub own: Vec<InsightsDayData>,
    pub merged: Vec<InsightsDayData>,
}

/// Sidecar JSON files are small; sync FFI keeps UI state reads/writes immediate
/// and avoids async gaps in widget lifecycle code.
#[flutter_rust_bridge::frb(sync)]
pub fn sidecar_read(vault_root: String, file_name: String) -> Result<Option<String>> {
    sidecar::read(&vault_root, &file_name)
}

#[flutter_rust_bridge::frb(sync)]
pub fn sidecar_write(vault_root: String, file_name: String, content: String) -> Result<()> {
    sidecar::write(&vault_root, &file_name, &content)
}

#[flutter_rust_bridge::frb(sync)]
pub fn sidecar_migrate_legacy(vault_root: String) -> Result<bool> {
    sidecar::migrate_legacy_dir(&vault_root)
}

#[flutter_rust_bridge::frb(sync)]
pub fn insights_load(vault_root: String, device_id: String) -> Result<InsightsLoadResult> {
    sidecar::insights::load_insights(&vault_root, &device_id)
}

#[flutter_rust_bridge::frb(sync)]
pub fn insights_flush(
    vault_root: String,
    device_id: String,
    days: Vec<InsightsDayData>,
) -> Result<()> {
    sidecar::insights::flush_insights(&vault_root, &device_id, days)
}

#[flutter_rust_bridge::frb(sync)]
pub fn insights_delete_own(vault_root: String, device_id: String) -> Result<()> {
    sidecar::insights::delete_own_insights(&vault_root, &device_id)
}
