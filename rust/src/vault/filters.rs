use regex::RegexBuilder;
use std::fs;
use std::path::Path;

/// Obsidian-compatible `userIgnoreFilters` from `.obsidian/app.json`.
///
/// Entries wrapped in slashes (`/regex/`) are case-insensitive regular
/// expressions; all other entries are case-insensitive prefix matches from
/// the vault root (the same semantics as Obsidian's metadata cache).
#[derive(Clone, Debug, Default)]
pub struct IgnoreFilters {
    regexes: Vec<regex::Regex>,
    prefixes: Vec<String>,
}

impl IgnoreFilters {
    pub fn load(root: &Path) -> Self {
        let app_json = root.join(".obsidian").join("app.json");
        let Ok(raw) = fs::read_to_string(app_json) else {
            return Self::default();
        };
        let Ok(decoded) = serde_json::from_str::<serde_json::Value>(&raw) else {
            return Self::default();
        };
        let Some(items) = decoded.get("userIgnoreFilters").and_then(|v| v.as_array()) else {
            return Self::default();
        };
        let mut filters = Self::default();
        for item in items {
            let Some(text) = item.as_str() else { continue };
            let trimmed = text.trim();
            if trimmed.is_empty() {
                continue;
            }
            if trimmed.len() >= 2 && trimmed.starts_with('/') && trimmed.ends_with('/') {
                let pattern = &trimmed[1..trimmed.len() - 1];
                if let Ok(regex) = RegexBuilder::new(pattern).case_insensitive(true).build() {
                    filters.regexes.push(regex);
                } else {
                    filters.prefixes.push(trimmed.to_lowercase());
                }
            } else {
                filters.prefixes.push(trimmed.to_lowercase());
            }
        }
        filters
    }

    pub fn is_empty(&self) -> bool {
        self.regexes.is_empty() && self.prefixes.is_empty()
    }

    fn matches(&self, value: &str) -> bool {
        if self.is_empty() {
            return false;
        }
        let lower = value.to_lowercase();
        if self.prefixes.iter().any(|prefix| lower.starts_with(prefix)) {
            return true;
        }
        self.regexes.iter().any(|regex| regex.is_match(value))
    }

    pub fn matches_file(&self, rel: &str) -> bool {
        self.matches(rel)
    }

    pub fn matches_dir(&self, rel: &str) -> bool {
        self.matches(rel) || self.matches(&format!("{rel}/"))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn prefix_and_regex_filters_match_obsidian_semantics() {
        let filters = IgnoreFilters {
            regexes: vec![RegexBuilder::new(r"^Archive/.*2025")
                .case_insensitive(true)
                .build()
                .unwrap()],
            prefixes: vec!["templates/".to_string()],
        };
        assert!(filters.matches_file("Templates/Tpl.md"));
        assert!(!filters.matches_file("notes/Templates/Tpl.md"));
        assert!(filters.matches_file("archive/log 2025.md"));
        assert!(!filters.matches_file("archive/log 2024.md"));
        assert!(filters.matches_dir("Templates"));
    }
}
