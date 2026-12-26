use anyhow::Result;

use crate::doc::parser;
use crate::index::sync;

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum RelationOrigin {
    Frontmatter,
    InlineTyped,
    Wikilink,
}

#[derive(Clone, Debug)]
pub struct ParsedRelation {
    pub target: String,
    pub relation_type: Option<String>,
    pub alias: Option<String>,
    pub heading: Option<String>,
    pub note: Option<String>,
    pub origin: RelationOrigin,
    pub start_u16: i64,
    pub end_u16: i64,
}

#[derive(Clone, Debug)]
pub struct HeadingInfo {
    pub level: i32,
    pub text: String,
    pub start_u16: i64,
}

#[derive(Clone, Debug)]
pub struct ParsedNote {
    pub id: String,
    pub path: String,
    pub title: String,
    pub body: String,
    pub raw_content: String,
    pub modified_at_ms: i64,
    pub aliases: Vec<String>,
    pub tags: Vec<String>,
    pub relations: Vec<ParsedRelation>,
    pub frontmatter_json: String,
    pub summary: String,
    pub headings: Vec<HeadingInfo>,
    pub word_count: i32,
    pub char_count: i32,
}

/// Parses a Markdown note synchronously without touching a vault.
/// Used by Dart's thin `MarkdownNoteParser` facade and tests.
#[flutter_rust_bridge::frb(sync)]
pub fn parse_note_text(path: String, content: String, modified_at_ms: i64) -> Result<ParsedNote> {
    let mut note = parser::parse_content(&path, &content)?;
    note.modified_at_ms = modified_at_ms;
    Ok(note)
}

#[derive(Clone, Debug)]
pub struct IndexSyncSummary {
    pub indexed: i32,
    pub removed: i32,
    pub total: i32,
    pub took_ms: f64,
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

pub async fn sync_index(vault_id: String) -> Result<IndexSyncSummary> {
    blocking(move || sync::sync_vault(&vault_id)).await
}

pub async fn sync_vault_notes(vault_id: String) -> Result<Vec<ParsedNote>> {
    blocking(move || sync::sync_vault_notes(&vault_id)).await
}

pub async fn list_notes(vault_id: String) -> Result<Vec<ParsedNote>> {
    blocking(move || sync::list_notes(&vault_id)).await
}

pub async fn refresh_note(vault_id: String, path: String) -> Result<Option<ParsedNote>> {
    blocking(move || sync::refresh_note(&vault_id, &path)).await
}
