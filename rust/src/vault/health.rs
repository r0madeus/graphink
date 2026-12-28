use std::collections::{HashMap, HashSet};
use std::fs;
use std::sync::OnceLock;

use anyhow::Result;
use regex::Regex;

use crate::api::vault_api::{FileKind, VaultHealthIssue, VaultHealthReport};
use crate::doc::parser;
use crate::vault::filters::IgnoreFilters;
use crate::vault::paths::{is_markdown_path, normalize_key};
use crate::vault::scan::scan_tree;
use crate::vault::store::{full_path, get_vault};

const MAX_ISSUES: usize = 1000;

fn re_embed() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"!\[\[([^\[\]\r\n]+)\]\]").unwrap())
}

fn re_md_image() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"!\[[^\]\r\n]*\]\(([^)\r\n]+)\)").unwrap())
}

fn mask_code(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len());
    let mut in_fence = false;
    for line in raw.lines() {
        let trimmed = line.trim_start();
        if trimmed.starts_with("```") || trimmed.starts_with("~~~") {
            in_fence = !in_fence;
            out.push('\n');
            continue;
        }
        if in_fence {
            out.push('\n');
            continue;
        }
        let mut in_inline = false;
        for ch in line.chars() {
            if ch == '`' {
                in_inline = !in_inline;
                out.push(' ');
            } else if in_inline {
                out.push(' ');
            } else {
                out.push(ch);
            }
        }
        out.push('\n');
    }
    out
}

fn resolve_relative(note_path: &str, href: &str) -> Option<String> {
    let mut href = href.trim().to_string();
    if href.starts_with('<') {
        if let Some(end) = href.find('>') {
            if end > 1 {
                href = href[1..end].trim().to_string();
            }
        }
    } else {
        // Strip optional markdown title: `image.png "title"`.
        if let Some(idx) = href.find(char::is_whitespace) {
            let rest = href[idx..].trim_start();
            if rest.starts_with('"') || rest.starts_with('\'') {
                href = href[..idx].trim().to_string();
            }
        }
    }
    if let Some((before, _)) = href.split_once('#') {
        href = before.trim().to_string();
    }
    if let Some((before, _)) = href.split_once('?') {
        href = before.trim().to_string();
    }
    let href = href.replace('\\', "/");
    let lower = href.to_ascii_lowercase();
    if href.is_empty()
        || lower.starts_with("http://")
        || lower.starts_with("https://")
        || lower.starts_with("data:")
        || lower.starts_with("mailto:")
    {
        return None;
    }
    let href = href.trim_start_matches('/');
    let note_dir = note_path.rsplit_once('/').map(|(dir, _)| dir).unwrap_or("");
    let mut stack: Vec<&str> = if note_dir.is_empty() {
        Vec::new()
    } else {
        note_dir.split('/').collect()
    };
    for segment in href.split('/') {
        match segment {
            "" | "." => {}
            ".." => {
                stack.pop()?;
            }
            other => stack.push(other),
        }
    }
    if stack.is_empty() {
        None
    } else {
        Some(stack.join("/"))
    }
}

fn file_key(path: &str) -> String {
    path.to_lowercase()
}

fn basename_key(path: &str) -> String {
    file_key(path.rsplit('/').next().unwrap_or(path))
}

pub fn check_vault_health(vault_id: &str) -> Result<VaultHealthReport> {
    let vault = get_vault(vault_id)?;
    let filters = IgnoreFilters::load(&vault.root);
    let scan = scan_tree(&vault.root, &filters)?;

    let mut files: Vec<String> = Vec::new();
    let mut notes: Vec<(String, String)> = Vec::new();
    let mut file_count = 0i32;
    for entry in &scan.entries {
        if entry.kind != FileKind::File {
            continue;
        }
        file_count += 1;
        files.push(file_key(&entry.path));
        if is_markdown_path(&entry.path) {
            let full = full_path(&vault, &entry.path);
            let Ok(raw) = fs::read(&full) else {
                continue;
            };
            let stripped = crate::vault::fs_atomic::strip_bom(&raw);
            let Ok(content) = String::from_utf8(stripped.to_vec()) else {
                continue;
            };
            notes.push((entry.path.clone(), content));
        }
    }
    let file_set: HashSet<String> = files.iter().cloned().collect();
    let asset_set: HashSet<String> = files
        .iter()
        .filter(|path| !path.ends_with(".md"))
        .cloned()
        .collect();
    let asset_basenames: HashSet<String> = asset_set.iter().map(|p| basename_key(p)).collect();

    let mut parsed = Vec::with_capacity(notes.len());
    let mut by_path = HashMap::new();
    let mut by_stem = HashMap::new();
    let mut by_title = HashMap::new();
    let mut by_alias = HashMap::new();
    for (path, content) in &notes {
        let Ok(note) = parser::parse_content(path, content) else {
            continue;
        };
        by_path.insert(
            normalize_key(note.id.trim_end_matches(".md")),
            note.path.clone(),
        );
        let stem = note.path.rsplit('/').next().unwrap_or(&note.path);
        let stem = stem.strip_suffix(".md").unwrap_or(stem);
        by_stem
            .entry(normalize_key(stem))
            .or_insert_with(|| note.path.clone());
        by_title
            .entry(normalize_key(&note.title))
            .or_insert_with(|| note.path.clone());
        for alias in &note.aliases {
            let key = normalize_key(alias);
            if !key.is_empty() {
                by_alias.entry(key).or_insert_with(|| note.path.clone());
            }
        }
        parsed.push((path.clone(), content.clone(), note));
    }

    let resolve_note = |target: &str| -> Option<String> {
        let raw = target.trim();
        if raw.is_empty() {
            return None;
        }
        let without_md = raw.strip_suffix(".md").unwrap_or(raw);
        let key = normalize_key(without_md);
        by_path
            .get(&key)
            .or_else(|| by_stem.get(&key))
            .or_else(|| by_title.get(&key))
            .or_else(|| by_alias.get(&key))
            .cloned()
    };
    let resolve_asset = |note_path: &str, raw: &str| -> bool {
        if raw.trim().is_empty() {
            return false;
        }
        let cleaned = raw.trim().trim_start_matches('<').trim_end_matches('>');
        if let Some(resolved) = resolve_relative(note_path, cleaned) {
            let key = file_key(&resolved);
            if file_set.contains(&key) {
                return true;
            }
        }
        let base = basename_key(cleaned.split(['#', '?']).next().unwrap_or(cleaned));
        !base.is_empty() && (asset_basenames.contains(&base) || file_set.contains(&base))
    };

    let mut broken_link_count = 0i32;
    let mut missing_attachment_count = 0i32;
    let mut orphan_note_count = 0i32;
    let mut empty_note_count = 0i32;
    let mut issues: Vec<VaultHealthIssue> = Vec::new();
    let mut incoming: HashMap<String, usize> = HashMap::new();

    for (path, content, note) in &parsed {
        if note.body.trim().is_empty() {
            empty_note_count += 1;
            if issues.len() < MAX_ISSUES {
                issues.push(VaultHealthIssue {
                    kind: "empty_note".to_string(),
                    source_path: path.clone(),
                    target: String::new(),
                    detail: "Note body is empty".to_string(),
                });
            }
        }
        for relation in &note.relations {
            if let Some(target_path) = resolve_note(&relation.target) {
                if target_path != *path {
                    *incoming.entry(target_path).or_insert(0) += 1;
                }
            } else if resolve_asset(path, &relation.target) {
                // Wikilink to an attachment (PDF, image, etc.) resolves.
            } else {
                broken_link_count += 1;
                if issues.len() < MAX_ISSUES {
                    issues.push(VaultHealthIssue {
                        kind: "broken_link".to_string(),
                        source_path: path.clone(),
                        target: relation.target.clone(),
                        detail: "Linked note or file was not found".to_string(),
                    });
                }
            }
        }
        let masked = mask_code(content);
        for caps in re_embed().captures_iter(&masked) {
            let raw = caps.get(1).map(|m| m.as_str()).unwrap_or("");
            let target = raw
                .split('|')
                .next()
                .unwrap_or("")
                .split('#')
                .next()
                .unwrap_or("")
                .trim();
            if target.is_empty() {
                continue;
            }
            if let Some(note_path) = resolve_note(target) {
                if note_path != *path {
                    *incoming.entry(note_path).or_insert(0) += 1;
                }
            } else if !resolve_asset(path, target) {
                missing_attachment_count += 1;
                if issues.len() < MAX_ISSUES {
                    issues.push(VaultHealthIssue {
                        kind: "missing_attachment".to_string(),
                        source_path: path.clone(),
                        target: target.to_string(),
                        detail: "Embedded note or attachment was not found".to_string(),
                    });
                }
            }
        }
        for caps in re_md_image().captures_iter(&masked) {
            let raw = caps.get(1).map(|m| m.as_str()).unwrap_or("");
            if raw.trim().is_empty() {
                continue;
            }
            if !resolve_asset(path, raw) {
                missing_attachment_count += 1;
                if issues.len() < MAX_ISSUES {
                    issues.push(VaultHealthIssue {
                        kind: "missing_attachment".to_string(),
                        source_path: path.clone(),
                        target: raw.trim().to_string(),
                        detail: "Image or attachment was not found".to_string(),
                    });
                }
            }
        }
    }
    for (path, _, note) in &parsed {
        if incoming.get(path).copied().unwrap_or(0) == 0 {
            orphan_note_count += 1;
            if issues.len() < MAX_ISSUES {
                issues.push(VaultHealthIssue {
                    kind: "orphan_note".to_string(),
                    source_path: path.clone(),
                    target: String::new(),
                    detail: note.title.clone(),
                });
            }
        }
    }
    issues.sort_by(|a, b| {
        a.kind
            .cmp(&b.kind)
            .then_with(|| a.source_path.cmp(&b.source_path))
            .then_with(|| a.target.cmp(&b.target))
    });
    Ok(VaultHealthReport {
        note_count: parsed.len() as i32,
        file_count,
        broken_link_count,
        missing_attachment_count,
        orphan_note_count,
        empty_note_count,
        issues,
    })
}
