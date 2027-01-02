use crate::frb_generated::StreamSink;
use anyhow::Result;

use crate::vault::{self, watch::watch_vault as watch_vault_impl};

#[derive(Clone, Debug)]
pub struct CoreConfig {
    pub app_data_dir: String,
    pub cache_dir: String,
}

#[derive(Clone, Debug)]
pub struct CoreInfo {
    pub app_data_dir: String,
    pub cache_dir: String,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum FileKind {
    File,
    Folder,
}

#[derive(Clone, Debug)]
pub struct FileEntry {
    pub path: String,
    pub kind: FileKind,
    pub size: i64,
    pub mtime_ms: i64,
}

#[derive(Clone, Debug)]
pub struct VaultInfo {
    pub vault_id: String,
    pub root: String,
    pub tree: Vec<FileEntry>,
}

#[derive(Clone, Debug)]
pub struct MarkdownFileData {
    pub path: String,
    pub content: String,
    pub sha256: String,
    pub size: i64,
    pub mtime_ms: i64,
}

#[derive(Clone, Debug)]
pub struct ReadTextResult {
    pub content: String,
    pub sha256: String,
    pub size: i64,
    pub mtime_ms: i64,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum MergeHunkKind {
    Equal,
    LocalOnly,
    ExternalOnly,
    Conflict,
}

#[derive(Clone, Debug)]
pub struct MergeHunk {
    pub kind: MergeHunkKind,
    pub base_text: String,
    pub local_text: String,
    pub external_text: String,
}

#[derive(Clone, Debug)]
pub struct ThreeWayMergeResult {
    pub merged: String,
    pub has_conflicts: bool,
    pub conflict_count: u32,
    pub hunks: Vec<MergeHunk>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum WriteStatus {
    Written,
    Unchanged,
    Conflict,
}

#[derive(Clone, Debug)]
pub struct WriteResult {
    pub status: WriteStatus,
    pub entry: FileEntry,
    pub sha256: Option<String>,
}

#[derive(Clone, Debug)]
pub struct RenameResult {
    pub entry: FileEntry,
    pub updated_links: i32,
}

#[derive(Clone, Debug)]
pub struct TrashResult {
    pub trash_path: String,
}

#[derive(Clone, Debug)]
pub struct RecoveryEntry {
    pub id: String,
    pub path: String,
    pub created_at_ms: i64,
    pub size: i64,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum VaultEventKind {
    FileCreated,
    FileModified,
    FileDeleted,
    FolderCreated,
    FolderDeleted,
    FileRenamed,
    Error,
}

#[derive(Clone, Debug)]
pub struct BackupInfo {
    pub path: String,
    pub file_count: i32,
    pub total_bytes: i64,
    pub skipped_symlinks: i32,
}

#[derive(Clone, Debug)]
pub struct RestoreInfo {
    pub path: String,
    pub file_count: i32,
    pub total_bytes: i64,
}

#[derive(Clone, Debug)]
pub struct VaultHealthIssue {
    pub kind: String,
    pub source_path: String,
    pub target: String,
    pub detail: String,
}

#[derive(Clone, Debug)]
pub struct VaultHealthReport {
    pub note_count: i32,
    pub file_count: i32,
    pub broken_link_count: i32,
    pub missing_attachment_count: i32,
    pub orphan_note_count: i32,
    pub empty_note_count: i32,
    pub issues: Vec<VaultHealthIssue>,
}

#[derive(Clone, Debug)]
pub struct VaultEvent {
    pub kind: VaultEventKind,
    pub path: String,
    pub old_path: Option<String>,
    pub message: Option<String>,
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

pub async fn open_vault(root: String) -> Result<VaultInfo> {
    blocking(move || vault::open_vault(&root)).await
}

pub async fn close_vault(vault_id: String) -> Result<()> {
    blocking(move || vault::store::close_vault(&vault_id)).await
}

pub async fn list_tree(vault_id: String) -> Result<Vec<FileEntry>> {
    blocking(move || vault::list_tree(&vault_id)).await
}

pub async fn read_text(vault_id: String, path: String) -> Result<ReadTextResult> {
    blocking(move || vault::read_text(&vault_id, &path)).await
}

pub async fn read_markdown_files(vault_id: String) -> Result<Vec<MarkdownFileData>> {
    blocking(move || vault::read_markdown_files(&vault_id)).await
}

pub async fn write_note(
    vault_id: String,
    path: String,
    content: String,
    expected_sha256: Option<String>,
) -> Result<WriteResult> {
    blocking(move || vault::write_note(&vault_id, &path, &content, expected_sha256)).await
}

pub async fn create_note(vault_id: String, path: String, content: String) -> Result<FileEntry> {
    blocking(move || vault::create_note(&vault_id, &path, &content)).await
}

pub async fn create_folder(vault_id: String, path: String) -> Result<FileEntry> {
    blocking(move || vault::create_folder(&vault_id, &path)).await
}

pub async fn rename_entry(
    vault_id: String,
    old_path: String,
    new_path: String,
    update_links: bool,
) -> Result<RenameResult> {
    blocking(move || vault::rename_entry(&vault_id, &old_path, &new_path, update_links)).await
}

pub async fn move_to_trash(vault_id: String, path: String) -> Result<TrashResult> {
    blocking(move || vault::move_to_trash(&vault_id, &path)).await
}

pub async fn delete_permanently(vault_id: String, path: String) -> Result<()> {
    blocking(move || vault::delete_permanently(&vault_id, &path)).await
}

pub async fn restore_from_trash(
    vault_id: String,
    trash_path: String,
    target_path: Option<String>,
) -> Result<FileEntry> {
    blocking(move || vault::restore_from_trash(&vault_id, &trash_path, target_path)).await
}

pub async fn list_recovery(vault_id: String, path: String) -> Result<Vec<RecoveryEntry>> {
    blocking(move || vault::list_recovery(&vault_id, &path)).await
}

pub async fn restore_recovery(
    vault_id: String,
    path: String,
    snapshot_id: String,
) -> Result<WriteResult> {
    blocking(move || vault::restore_recovery(&vault_id, &path, &snapshot_id)).await
}

pub async fn read_recovery(vault_id: String, path: String, snapshot_id: String) -> Result<String> {
    blocking(move || vault::read_recovery(&vault_id, &path, &snapshot_id)).await
}

pub async fn list_trash(vault_id: String) -> Result<Vec<String>> {
    blocking(move || vault::list_trash(&vault_id)).await
}

pub async fn backup_vault(vault_id: String, dest_zip: String) -> Result<BackupInfo> {
    blocking(move || vault::backup::backup_vault(&vault_id, &dest_zip)).await
}

pub async fn restore_backup_zip(zip_path: String, target_dir: String) -> Result<RestoreInfo> {
    blocking(move || vault::backup::restore_backup_zip(&zip_path, &target_dir)).await
}

pub async fn check_vault_health(vault_id: String) -> Result<VaultHealthReport> {
    blocking(move || vault::health::check_vault_health(&vault_id)).await
}

pub fn watch_vault(vault_id: String, sink: StreamSink<VaultEvent>) -> Result<()> {
    watch_vault_impl(&vault_id, sink)
}

#[flutter_rust_bridge::frb(sync)]
pub fn vault_merge_three_way(base: String, local: String, external: String) -> ThreeWayMergeResult {
    vault::merge::merge_three_way(&base, &local, &external)
}
