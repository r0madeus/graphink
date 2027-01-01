use anyhow::Result;

use crate::spellcheck;

#[derive(Clone, Debug)]
pub struct SpellIssueData {
    pub word: String,
    pub start: i64,
    pub end: i64,
    pub suggestions: Vec<String>,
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

/// Preloads the bundled Turkish Hunspell dictionary and English fallback word
/// list on the Rust worker pool so first spelling checks do not block the UI.
pub async fn spellcheck_load_default() -> Result<()> {
    blocking(spellcheck::initialize).await
}

#[flutter_rust_bridge::frb(sync)]
pub fn spellcheck_is_known_word(
    word: String,
    languages: Vec<String>,
    personal_words: Vec<String>,
) -> Result<bool> {
    spellcheck::is_known_word(&word, &languages, &personal_words)
}

#[flutter_rust_bridge::frb(sync)]
pub fn spellcheck_suggest(
    word: String,
    languages: Vec<String>,
    personal_words: Vec<String>,
    limit: i32,
) -> Result<Vec<String>> {
    spellcheck::suggest(&word, &languages, &personal_words, limit.max(0) as usize)
}

#[flutter_rust_bridge::frb(sync)]
pub fn spellcheck_check_text(
    text: String,
    languages: Vec<String>,
    personal_words: Vec<String>,
    markdown: bool,
    dedupe: bool,
) -> Result<Vec<SpellIssueData>> {
    spellcheck::check_text(&text, &languages, &personal_words, markdown, dedupe)
}
