use anyhow::Result;

use crate::doc::parser;
use crate::index::search as search_impl;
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

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct NoteStats {
    pub word_count: i32,
    pub wikilink_count: i32,
    pub completed_task_count: i32,
}

/// Counts body words, wikilinks and completed tasks in Rust so saves do not
/// run Dart regex scans.
#[flutter_rust_bridge::frb(sync)]
pub fn note_stats(raw_content: String) -> Result<NoteStats> {
    let stats = crate::doc::stats::note_stats(&raw_content);
    Ok(NoteStats {
        word_count: stats.word_count,
        wikilink_count: stats.wikilink_count,
        completed_task_count: stats.completed_task_count,
    })
}

#[derive(Clone, Debug)]
pub struct SearchSpan {
    pub start_u16: i64,
    pub end_u16: i64,
}

#[derive(Clone, Debug)]
pub struct SearchHit {
    pub path: String,
    pub title: String,
    pub line: i32,
    pub line_text: String,
    pub spans: Vec<SearchSpan>,
    pub score: f64,
}

#[derive(Clone, Debug)]
pub struct SearchResults {
    pub total: i32,
    pub hits: Vec<SearchHit>,
    pub took_ms: f64,
}

#[derive(Clone, Debug)]
pub struct QuickSwitchEntry {
    pub path: String,
    pub title: String,
    pub score: f64,
}

#[derive(Clone, Debug)]
pub struct BacklinkEntry {
    pub source_path: String,
    pub source_title: String,
    pub relation_type: Option<String>,
    pub alias: Option<String>,
    pub heading: Option<String>,
    pub note: Option<String>,
    pub origin: RelationOrigin,
    pub line: i32,
    pub context: String,
}

#[derive(Clone, Debug)]
pub struct OutgoingLinkEntry {
    pub target: String,
    pub resolved_path: Option<String>,
    pub relation_type: Option<String>,
    pub alias: Option<String>,
    pub heading: Option<String>,
    pub note: Option<String>,
    pub origin: RelationOrigin,
    pub line: i32,
    pub context: String,
}

#[derive(Clone, Debug)]
pub struct UnlinkedMentionEntry {
    pub path: String,
    pub title: String,
    pub line: i32,
    pub line_text: String,
}

#[derive(Clone, Debug)]
pub struct TagCount {
    pub tag: String,
    pub count: i32,
}

#[derive(Clone, Debug)]
pub struct OutlineEntry {
    pub level: i32,
    pub text: String,
    pub start_u16: i64,
}

#[derive(Clone, Debug)]
pub struct PropertySummary {
    pub key: String,
    pub count: i32,
    pub types: Vec<String>,
}

pub async fn search_notes(
    vault_id: String,
    query: String,
    limit: i32,
    offset: i32,
) -> Result<SearchResults> {
    blocking(move || search_impl::search_notes(&vault_id, &query, limit, offset)).await
}

pub async fn quick_switch(
    vault_id: String,
    query: String,
    recent_paths: Vec<String>,
    limit: i32,
) -> Result<Vec<QuickSwitchEntry>> {
    blocking(move || search_impl::quick_switch(&vault_id, &query, recent_paths, limit)).await
}

pub async fn backlinks(vault_id: String, path: String) -> Result<Vec<BacklinkEntry>> {
    blocking(move || search_impl::backlinks(&vault_id, &path)).await
}

pub async fn outgoing_links(vault_id: String, path: String) -> Result<Vec<OutgoingLinkEntry>> {
    blocking(move || search_impl::outgoing_links(&vault_id, &path)).await
}

pub async fn unlinked_mentions(
    vault_id: String,
    path: String,
) -> Result<Vec<UnlinkedMentionEntry>> {
    blocking(move || search_impl::unlinked_mentions(&vault_id, &path)).await
}

pub async fn tags_with_counts(vault_id: String) -> Result<Vec<TagCount>> {
    blocking(move || search_impl::tags_with_counts(&vault_id)).await
}

pub async fn note_outline(vault_id: String, path: String) -> Result<Vec<OutlineEntry>> {
    blocking(move || search_impl::note_outline(&vault_id, &path)).await
}

pub async fn all_properties(vault_id: String) -> Result<Vec<PropertySummary>> {
    blocking(move || search_impl::all_properties(&vault_id)).await
}
