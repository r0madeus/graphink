use std::path::Path;

use anyhow::Result;

use crate::archive;

#[derive(Clone, Debug)]
pub struct DocxConversionResult {
    pub markdown: String,
    pub block_count: i32,
}

#[derive(Clone, Debug)]
pub struct NotionImportResult {
    pub vault_path: String,
    pub file_count: i32,
    pub note_count: i32,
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

/// Extracts a DOCX archive and converts `word/document.xml` to Markdown.
/// Sync FFI because the Dart export/preview API is synchronous.
#[flutter_rust_bridge::frb(sync)]
pub fn docx_convert_bytes(bytes: Vec<u8>) -> Result<DocxConversionResult> {
    archive::docx::convert_docx_bytes(&bytes)
}

pub async fn notion_import_zip(
    zip_path: String,
    parent_dir: String,
    folder_name: Option<String>,
) -> Result<NotionImportResult> {
    blocking(move || {
        archive::notion::import_notion_zip(&zip_path, &parent_dir, folder_name.as_deref())
    })
    .await
}

pub async fn plugin_extract_zip_bytes(bytes: Vec<u8>, target_dir: String) -> Result<()> {
    blocking(move || {
        archive::zip_safe::extract_zip_bytes(
            &bytes,
            Path::new(&target_dir),
            archive::zip_safe::PLUGIN_ZIP_LIMITS,
        )
    })
    .await
}

/// Resolves embed/image targets for HTML/PDF export inside the vault.
#[flutter_rust_bridge::frb(sync)]
pub fn resolve_vault_export_file(vault_root: String, raw_target: String) -> Option<String> {
    archive::export_path::resolve_vault_export_file(&vault_root, &raw_target)
}
