use std::collections::{HashMap, HashSet};
use std::io::Read;
use std::sync::OnceLock;
use std::time::Duration;

use anyhow::{anyhow, Result};
use ferrolex::{import, SuggestOptions, Suggester, WordList};
use flate2::read::GzDecoder;
use regex::Regex;

use crate::api::spellcheck_api::SpellIssueData;
use crate::doc::parser::{split_frontmatter_body, utf16_offset};

const TR_AFF_GZ: &[u8] = include_bytes!("../../../assets/spellcheck/tr_TR/index.aff.gz");
const TR_DIC_GZ: &[u8] = include_bytes!("../../../assets/spellcheck/tr_TR/index.dic.gz");
const EN_FALLBACK_WORDS_GZ: &[u8] = include_bytes!("../../../assets/spellcheck/en_50k.txt.gz");
const DEFAULT_LANGS: [&str; 2] = ["tr_TR", "en_US"];

struct EngineState {
    tr: ferrolex::HunspellDictionary,
    en: WordList,
}

static ENGINE: OnceLock<Result<EngineState, String>> = OnceLock::new();

fn gunzip(bytes: &[u8], label: &str) -> Result<Vec<u8>, String> {
    let mut decoder = GzDecoder::new(bytes);
    let mut out = Vec::new();
    decoder
        .read_to_end(&mut out)
        .map_err(|err| format!("{label} decompress failed: {err}"))?;
    Ok(out)
}

fn initialize_engine() -> Result<&'static EngineState> {
    let result = ENGINE.get_or_init(|| {
        let tr_aff = gunzip(TR_AFF_GZ, "TR affix")?;
        let tr_dic = gunzip(TR_DIC_GZ, "TR dictionary")?;
        let tr =
            import(&tr_aff, &tr_dic).map_err(|err| format!("TR dictionary load failed: {err}"))?;
        let _ = tr.suggest_within("hukuk", Some(Duration::from_millis(1)));
        let en_bytes = gunzip(EN_FALLBACK_WORDS_GZ, "EN word list")?;
        let en_text = String::from_utf8(en_bytes)
            .map_err(|err| format!("EN word list UTF-8 decode failed: {err}"))?;
        let words: Vec<String> = en_text
            .lines()
            .filter_map(|line| {
                let token = line.split_whitespace().next()?.trim();
                if token.is_empty() {
                    None
                } else {
                    Some(normalize_word(token))
                }
            })
            .filter(|word| word.len() >= 2 && word.chars().all(|c| c.is_alphabetic()))
            .collect();
        let en = WordList::new(words).map_err(|err| format!("EN word list load failed: {err}"))?;
        Ok(EngineState { tr, en })
    });
    result.as_ref().map_err(|err| anyhow!(err.clone()))
}

pub fn initialize() -> Result<()> {
    initialize_engine().map(|_| ())
}

fn normalize_word(raw: &str) -> String {
    raw.trim()
        .replace('İ', "i")
        .replace('I', "ı")
        .to_lowercase()
}

fn has_turkish_chars(word: &str) -> bool {
    word.chars()
        .any(|c| matches!(c, 'ç' | 'ğ' | 'ı' | 'ö' | 'ş' | 'ü' | 'â' | 'î' | 'û'))
}

fn active_languages(languages: &[String]) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for lang in languages {
        let normalized = match lang.trim().to_lowercase().as_str() {
            "tr" | "tr_tr" | "turkish" => "tr_TR".to_string(),
            "en" | "en_us" | "en_gb" | "english" => "en_US".to_string(),
            other if !other.is_empty() => other.to_string(),
            _ => continue,
        };
        if !out.contains(&normalized) {
            out.push(normalized);
        }
    }
    if out.is_empty() {
        out = DEFAULT_LANGS.iter().map(|s| s.to_string()).collect();
    }
    out
}

fn personal_set(words: &[String]) -> HashSet<String> {
    words
        .iter()
        .map(|word| normalize_word(word))
        .filter(|word| !word.is_empty())
        .collect()
}

fn word_candidates(raw: &str) -> Vec<&str> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Vec::new();
    }
    let mut out = vec![trimmed];
    if let Some(index) = trimmed.find(['\'', '’']) {
        if index > 0 {
            out.push(&trimmed[..index]);
        }
    }
    out
}

fn is_known_with(
    word: &str,
    active: &[String],
    personal: &HashSet<String>,
    engine: &EngineState,
) -> bool {
    let trimmed = word.trim();
    if trimmed.is_empty() {
        return true;
    }
    if trimmed.chars().count() <= 1 {
        return true;
    }
    let normalized = normalize_word(trimmed);
    if personal.contains(&normalized) {
        return true;
    }
    let candidates = word_candidates(trimmed);
    for lang in active {
        if lang == "tr_TR" {
            if candidates
                .iter()
                .copied()
                .any(|candidate| engine.tr.contains(candidate))
            {
                return true;
            }
        } else if lang == "en_US" {
            for candidate in candidates.iter().copied() {
                let lower = normalize_word(candidate);
                if engine.en.contains(&lower) || engine.en.contains(candidate) {
                    return true;
                }
            }
        }
    }
    false
}

pub fn is_known_word(word: &str, languages: &[String], personal_words: &[String]) -> Result<bool> {
    let engine = initialize_engine()?;
    let active = active_languages(languages);
    let personal = personal_set(personal_words);
    Ok(is_known_with(word, &active, &personal, engine))
}

pub fn suggest(
    word: &str,
    languages: &[String],
    personal_words: &[String],
    limit: usize,
) -> Result<Vec<String>> {
    let engine = initialize_engine()?;
    let active = active_languages(languages);
    let personal = personal_set(personal_words);
    let trimmed = word.trim();
    if trimmed.is_empty() || is_known_with(trimmed, &active, &personal, engine) {
        return Ok(Vec::new());
    }
    let limit = limit.max(1);
    let mut languages = active;
    if has_turkish_chars(trimmed) {
        languages.sort_by_key(|lang| if lang == "tr_TR" { 0 } else { 1 });
    }
    let mut out: Vec<String> = Vec::new();
    let options = SuggestOptions::default().with_max_results(limit * 2);
    for lang in &languages {
        let suggestions = if lang == "tr_TR" {
            let time_limit = if cfg!(debug_assertions) {
                None
            } else {
                Some(Duration::from_secs(1))
            };
            engine.tr.suggest_within(trimmed, time_limit).words
        } else if lang == "en_US" {
            Suggester::new(&engine.en, options)
                .suggest(normalize_word(trimmed).as_str())
                .words
        } else {
            Vec::new()
        };
        for suggestion in suggestions {
            if !suggestion.trim().is_empty() && !out.contains(&suggestion) {
                out.push(suggestion);
                if out.len() >= limit {
                    return Ok(out);
                }
            }
        }
    }
    Ok(out)
}

fn word_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r"[A-Za-zÇĞİÖŞÜçğıöşüÂâÎîÛû]+(?:'[A-Za-zÇĞİÖŞÜçğıöşü]+)?").unwrap()
    })
}

fn mask_patterns() -> &'static Vec<Regex> {
    static RES: OnceLock<Vec<Regex>> = OnceLock::new();
    RES.get_or_init(|| {
        [
            r"`[^`]*`",
            r"!?\[\[[^\]]*\]\]",
            r"!?\[[^\]]*\]\([^)]*\)",
            r"https?://\S+",
            r"<[^>]+>",
        ]
        .iter()
        .map(|pattern| Regex::new(pattern).unwrap())
        .collect()
    })
}

fn tag_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(?:^|[^\w])#[A-Za-z0-9_\u00C0-\u024F/-]+").unwrap())
}

fn masked_ranges(line: &str) -> Vec<(usize, usize)> {
    let mut ranges = Vec::new();
    for regex in mask_patterns() {
        for matched in regex.find_iter(line) {
            ranges.push((matched.start(), matched.end()));
        }
    }
    for matched in tag_regex().find_iter(line) {
        let text = matched.as_str();
        let start = if text.starts_with('#') {
            matched.start()
        } else {
            matched.start() + text.chars().next().map(|c| c.len_utf8()).unwrap_or(0)
        };
        ranges.push((start, matched.end()));
    }
    ranges
}

struct IssueBuilder<'a> {
    text: &'a str,
    active: Vec<String>,
    personal: HashSet<String>,
    engine: &'a EngineState,
    dedupe: bool,
    seen: HashSet<String>,
    suggestion_cache: HashMap<String, Vec<String>>,
    issues: Vec<SpellIssueData>,
}

impl<'a> IssueBuilder<'a> {
    fn suggestions_for(&mut self, raw_word: &str) -> Vec<String> {
        let key = normalize_word(raw_word);
        if let Some(cached) = self.suggestion_cache.get(&key) {
            return cached.clone();
        }
        let computed = suggest(
            raw_word,
            &self.active,
            &self.personal.iter().cloned().collect::<Vec<_>>(),
            5,
        )
        .unwrap_or_default();
        self.suggestion_cache.insert(key, computed.clone());
        computed
    }

    fn inspect_word(&mut self, raw_word: &str, start_byte: usize, end_byte: usize) {
        if raw_word.chars().count() <= 2 {
            return;
        }
        if raw_word.contains('\'') || raw_word.contains('’') {
            let base = raw_word.split(['\'', '’']).next().unwrap_or(raw_word);
            if is_known_with(base, &self.active, &self.personal, self.engine) {
                return;
            }
        }
        if is_known_with(raw_word, &self.active, &self.personal, self.engine) {
            return;
        }
        let key = normalize_word(raw_word);
        if self.dedupe && !self.seen.insert(key) {
            return;
        }
        let suggestions = self.suggestions_for(raw_word);
        self.issues.push(SpellIssueData {
            word: raw_word.to_string(),
            start: utf16_offset(self.text, start_byte),
            end: utf16_offset(self.text, end_byte),
            suggestions,
        });
    }
}

pub fn check_text(
    text: &str,
    languages: &[String],
    personal_words: &[String],
    markdown: bool,
    dedupe: bool,
) -> Result<Vec<SpellIssueData>> {
    let engine = initialize_engine()?;
    let active = active_languages(languages);
    let personal = personal_set(personal_words);
    let mut builder = IssueBuilder {
        text,
        active,
        personal,
        engine,
        dedupe,
        seen: HashSet::new(),
        suggestion_cache: HashMap::new(),
        issues: Vec::new(),
    };
    if !markdown {
        for matched in word_regex().find_iter(text) {
            builder.inspect_word(matched.as_str(), matched.start(), matched.end());
        }
        return Ok(builder.issues);
    }
    let cleaned = text.strip_prefix('\u{FEFF}').unwrap_or(text);
    let bom_bytes = text.len() - cleaned.len();
    let (body, body_start) = split_frontmatter_body(cleaned);
    let body_abs_start = bom_bytes + body_start;
    let body_bytes = body.as_bytes();
    let mut line_start = 0usize;
    let mut in_fence = false;
    for line in body.split_inclusive('\n') {
        let line_without_newline = line.trim_end_matches('\n').trim_end_matches('\r');
        let trimmed = line_without_newline.trim_start();
        if trimmed.starts_with("```") || trimmed.starts_with("~~~") {
            in_fence = !in_fence;
            line_start += line.len();
            continue;
        }
        if in_fence {
            line_start += line.len();
            continue;
        }
        let masked = masked_ranges(line_without_newline);
        let slice = &body_bytes[line_start..line_start + line_without_newline.len()];
        let line_str = std::str::from_utf8(slice).unwrap_or("");
        for matched in word_regex().find_iter(line_str) {
            let start = matched.start();
            let end = matched.end();
            if masked
                .iter()
                .any(|(mask_start, mask_end)| start < *mask_end && end > *mask_start)
            {
                continue;
            }
            builder.inspect_word(
                matched.as_str(),
                body_abs_start + line_start + start,
                body_abs_start + line_start + end,
            );
        }
        line_start += line.len();
    }
    Ok(builder.issues)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn personal() -> Vec<String> {
        vec!["Locus".to_string(), "ferrolex".to_string()]
    }

    fn langs() -> Vec<String> {
        vec!["tr_TR".to_string(), "en_US".to_string()]
    }

    #[test]
    fn loads_turkish_hunspell_and_english_fallback() {
        initialize().unwrap();
        assert!(is_known_word("hukuk", &langs(), &[]).unwrap());
        assert!(is_known_word("kitaplar", &langs(), &[]).unwrap());
        assert!(is_known_word("law", &langs(), &[]).unwrap());
        assert!(!is_known_word("hukuukk", &langs(), &[]).unwrap());
        assert!(is_known_word("Locus", &langs(), &personal()).unwrap());
    }

    #[test]
    fn handles_turkish_morphology_apostrophes_and_suggestions() {
        let langs = langs();
        for word in [
            "kitaplarımızdan",
            "yapabileceklerimizden",
            "ağacı",
            "Türkiye'nin",
            "İstanbul'a",
        ] {
            assert!(
                is_known_word(word, &langs, &[]).unwrap(),
                "expected known: {word}"
            );
        }
        assert!(!is_known_word("hukuukk", &langs, &[]).unwrap());
        let suggestions = suggest("hukuukk", &langs, &[], 5).unwrap();
        assert!(!suggestions.is_empty());
        assert!(suggestions
            .iter()
            .any(|s| s.to_lowercase().contains("hukuk")));
    }

    #[test]
    fn respects_active_languages() {
        assert!(!is_known_word("law", &["tr_TR".to_string()], &[]).unwrap());
        assert!(is_known_word("law", &["en_US".to_string()], &[]).unwrap());
    }

    #[test]
    fn checks_markdown_skipping_code_links_tags_and_frontmatter() {
        let raw = "---\ntitle: Hukuukk\n---\n```\nzzzqqq\n```\nHukuk metni hukuukk ve [[Yanlışş]] `koddd` https://x.test/bozukkk #etikettt.\n";
        let issues = check_text(raw, &langs(), &[], true, true).unwrap();
        let words: Vec<&str> = issues.iter().map(|i| i.word.as_str()).collect();
        assert_eq!(words, vec!["hukuukk"]);
        let issue = &issues[0];
        let start = crate::doc::parser::utf16_to_byte(raw, issue.start);
        let end = crate::doc::parser::utf16_to_byte(raw, issue.end);
        assert_eq!(&raw[start..end], "hukuukk");
    }

    #[test]
    fn plain_check_does_not_dedupe_and_returns_utf16_offsets() {
        let raw = "Hukuukk ve hukuukk 🚀 hukuukk";
        let issues = check_text(raw, &langs(), &[], false, false).unwrap();
        assert_eq!(issues.len(), 3);
        let expected = ["Hukuukk", "hukuukk", "hukuukk"];
        for (issue, word) in issues.iter().zip(expected) {
            let start = crate::doc::parser::utf16_to_byte(raw, issue.start);
            let end = crate::doc::parser::utf16_to_byte(raw, issue.end);
            assert_eq!(&raw[start..end], word);
        }
    }
}
