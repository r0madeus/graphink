use std::sync::OnceLock;

use regex::Regex;

use crate::doc::parser;

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct NoteTextStats {
    pub word_count: i32,
    pub wikilink_count: i32,
    pub completed_task_count: i32,
}

fn wikilink_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"\[\[[^\]]+\]\]").unwrap())
}

fn completed_task_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"^\s*[-*+]\s+\[[xX]\]\s+").unwrap())
}

/// Computes word, wikilink and completed-task counts for the note body
/// (frontmatter excluded), mirroring the previous Dart regex helpers.
pub fn note_stats(raw_content: &str) -> NoteTextStats {
    let (body, _) = parser::split_frontmatter_body(raw_content);
    let word_count = body.split_whitespace().count() as i32;
    let wikilink_count = wikilink_regex().find_iter(&body).count() as i32;
    let completed_task_count = body
        .lines()
        .filter(|line| completed_task_regex().is_match(line))
        .count() as i32;
    NoteTextStats {
        word_count,
        wikilink_count,
        completed_task_count,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn counts_body_words_links_and_completed_tasks() {
        let raw = "---\ntitle: Not\n---\n# Başlık\n\nBir iki üç [[Hedef|takma]] ve [[Başka]].\n- [x] bitti\n- [ ] açık\n* [X] tamam\n";
        let stats = note_stats(raw);
        assert_eq!(stats.word_count, 18);
        assert_eq!(stats.wikilink_count, 2);
        assert_eq!(stats.completed_task_count, 2);
    }
}
