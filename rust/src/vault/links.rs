use anyhow::Result;
use regex::Regex;
use std::collections::{HashMap, HashSet};
use std::fs;
use std::sync::Arc;
use unicode_normalization::UnicodeNormalization;

use crate::api::vault_api::{FileEntry, FileKind};
use crate::vault::filters::IgnoreFilters;
use crate::vault::fs_atomic::{atomic_write, strip_bom, system_time_to_ms};
use crate::vault::paths::{is_markdown_path, normalize_key};
use crate::vault::recovery;
use crate::vault::scan::scan_tree;
use crate::vault::store::{full_path, set_realpath, Vault};

fn basename_without_ext(rel: &str) -> String {
    let name = rel.rsplit('/').next().unwrap_or(rel);
    if name.to_ascii_lowercase().ends_with(".md") {
        name[..name.len() - 3].to_string()
    } else {
        name.to_string()
    }
}

fn strip_md_suffix(target: &str) -> (String, bool) {
    if target.to_ascii_lowercase().ends_with(".md") {
        (target[..target.len() - 3].to_string(), true)
    } else {
        (target.to_string(), false)
    }
}

fn percent_decode(input: &str) -> String {
    let bytes = input.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            if let Ok(hex) = std::str::from_utf8(&bytes[i + 1..i + 3]) {
                if let Ok(value) = u8::from_str_radix(hex, 16) {
                    out.push(value);
                    i += 3;
                    continue;
                }
            }
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

fn encode_href(input: &str) -> String {
    input.replace(' ', "%20")
}

/// Resolves a relative markdown href (without fragment) against the source
/// note's folder, returning a normalized vault-relative path (keeping `.md`).
fn resolve_relative_href(source_rel: &str, href: &str) -> Option<String> {
    let source_dir: Vec<&str> = source_rel.split('/').collect();
    let mut stack: Vec<String> = source_dir[..source_dir.len().saturating_sub(1)]
        .iter()
        .map(|s| s.to_string())
        .collect();
    let cleaned = href.replace('\\', "/");
    let cleaned = cleaned.strip_prefix("./").unwrap_or(&cleaned);
    for segment in cleaned.split('/') {
        if segment.is_empty() || segment == "." {
            continue;
        }
        if segment == ".." {
            stack.pop()?;
        } else {
            let nfc: String = segment.nfc().collect();
            stack.push(nfc);
        }
    }
    if stack.is_empty() {
        None
    } else {
        Some(stack.join("/"))
    }
}

fn relative_href_between(source_rel: &str, target_rel: &str) -> String {
    let source_dir: Vec<&str> = source_rel.split('/').collect();
    let from = &source_dir[..source_dir.len().saturating_sub(1)];
    let to: Vec<&str> = target_rel.split('/').collect();
    let mut common = 0;
    while common < from.len() && common < to.len() && from[common] == to[common] {
        common += 1;
    }
    let mut parts: Vec<String> = Vec::new();
    for _ in common..from.len() {
        parts.push("..".to_string());
    }
    for segment in &to[common..] {
        parts.push(segment.to_string());
    }
    if parts.len() == 1 && !parts[0].starts_with("..") {
        format!("./{}", parts[0])
    } else {
        parts.join("/")
    }
}

struct RenameContext {
    old_rel: String,
    new_rel: String,
    old_stem: String,
    new_stem: String,
    old_is_file: bool,
    stem_counts: HashMap<String, usize>,
}

impl RenameContext {
    /// Returns the replacement wikilink target (without heading/alias) or None.
    fn rewrite_wikilink_target(&self, raw_target: &str) -> Option<String> {
        let target = raw_target.trim();
        if target.is_empty() {
            return None;
        }
        let (without_ext, had_md) = strip_md_suffix(target);
        let normalized = normalize_key(&without_ext.replace('\\', "/"));
        if self.old_is_file {
            let old_rel_norm = normalize_key(&self.old_rel[..self.old_rel.len() - 3]);
            let old_stem_norm = normalize_key(&self.old_stem);
            let is_path_form = without_ext.contains('/');
            let matched_path = normalized == old_rel_norm;
            let matched_stem = !is_path_form && normalized == old_stem_norm;
            if !matched_path && !matched_stem {
                return None;
            }
            if matched_stem {
                // Ambiguous basenames: avoid rewriting links that may target a twin note.
                if self.stem_counts.get(&old_stem_norm).copied().unwrap_or(0) > 1
                    && self
                        .stem_counts
                        .get(&normalize_key(&self.new_stem))
                        .copied()
                        .unwrap_or(0)
                        == 0
                {
                    return None;
                }
            }
            let new_target = if is_path_form || self.old_stem != self.new_stem {
                if is_path_form {
                    self.new_rel[..self.new_rel.len() - 3].to_string()
                } else {
                    self.new_stem.clone()
                }
            } else {
                return None;
            };
            let result = if had_md {
                format!("{new_target}.md")
            } else {
                new_target
            };
            if normalize_key(&result) == normalize_key(&without_ext) {
                None
            } else {
                Some(result)
            }
        } else {
            // Folder rename: rewrite link targets that carry the old folder path.
            let old_prefix = format!("{}/", normalize_key(&self.old_rel));
            if normalized.starts_with(&old_prefix) {
                let suffix = &without_ext[old_prefix.len()..];
                let new_target = format!("{}/{suffix}", self.new_rel.trim_end_matches('/'));
                Some(if had_md {
                    format!("{new_target}.md")
                } else {
                    new_target
                })
            } else {
                None
            }
        }
    }

    fn rewrite_markdown_href(&self, source_rel: &str, raw_href: &str) -> Option<String> {
        let href = raw_href.trim();
        let (bare, fragment) = match href.split_once('#') {
            Some((path, frag)) => (path, Some(frag)),
            None => (href, None),
        };
        if bare.is_empty()
            || bare.starts_with("http://")
            || bare.starts_with("https://")
            || bare.starts_with("mailto:")
            || bare.starts_with('/')
        {
            return None;
        }
        let decoded = percent_decode(bare);
        if !decoded.to_ascii_lowercase().ends_with(".md") {
            return None;
        }
        let resolved = resolve_relative_href(source_rel, &decoded)?;
        let resolved_norm = normalize_key(&resolved);
        let old_norm = normalize_key(&self.old_rel);
        let matched = if self.old_is_file {
            resolved_norm == old_norm
        } else {
            resolved_norm.starts_with(&format!("{old_norm}/"))
        };
        if !matched {
            return None;
        }
        let new_target_rel = if self.old_is_file {
            self.new_rel.clone()
        } else if resolved.len() >= self.old_rel.len() {
            format!("{}{}", self.new_rel, &resolved[self.old_rel.len()..])
        } else {
            return None;
        };
        let new_href = relative_href_between(source_rel, &new_target_rel);
        let encoded = encode_href(&new_href);
        let mut result = encoded;
        if let Some(frag) = fragment {
            result.push('#');
            result.push_str(frag);
        }
        if result == href {
            None
        } else {
            Some(result)
        }
    }
}

fn process_line(ctx: &RenameContext, source_rel: &str, line: &str) -> (String, u32) {
    let wikilink = Regex::new(r"(!?)\[\[([^\[\]\r\n]+)\]\]").unwrap();
    let mdlink = Regex::new(r"(!?)\[([^\]\r\n]*)\]\(([^)\r\n]+)\)").unwrap();
    let mut updated_count = 0u32;

    let process_segment = |segment: &str, count: &mut u32| -> String {
        let with_links = wikilink.replace_all(segment, |caps: &regex::Captures| {
            let bang = &caps[1];
            let inner = &caps[2];
            let (target_and_heading, alias_part) = match inner.split_once('|') {
                Some((t, a)) => (t, Some(a)),
                None => (inner, None),
            };
            let (target_part, heading_part) = match target_and_heading.split_once('#') {
                Some((t, h)) => (t, Some(h)),
                None => (target_and_heading, None),
            };
            let Some(new_target) = ctx.rewrite_wikilink_target(target_part) else {
                return caps[0].to_string();
            };
            *count += 1;
            let mut rebuilt = format!("{bang}[[{new_target}");
            if let Some(heading) = heading_part {
                rebuilt.push('#');
                rebuilt.push_str(heading);
            }
            if let Some(alias) = alias_part {
                rebuilt.push('|');
                rebuilt.push_str(alias);
            }
            rebuilt.push_str("]]");
            rebuilt
        });
        mdlink
            .replace_all(&with_links, |caps: &regex::Captures| {
                let bang = &caps[1];
                let text = &caps[2];
                let href = &caps[3];
                let angle = href.starts_with('<') && href.ends_with('>');
                let trimmed = if angle {
                    &href[1..href.len() - 1]
                } else {
                    href
                };
                let Some(new_href) = ctx.rewrite_markdown_href(source_rel, trimmed) else {
                    return caps[0].to_string();
                };
                *count += 1;
                if angle {
                    format!("{bang}[{text}](<{new_href}>)")
                } else {
                    format!("{bang}[{text}]({new_href})")
                }
            })
            .into_owned()
    };

    // Skip inline code spans (text between matching backticks).
    if !line.contains('`') {
        let replaced = process_segment(line, &mut updated_count);
        return (replaced, updated_count);
    }
    let mut rebuilt = String::new();
    for (index, part) in line.split('`').enumerate() {
        if index > 0 {
            rebuilt.push('`');
        }
        if index % 2 == 0 {
            rebuilt.push_str(&process_segment(part, &mut updated_count));
        } else {
            rebuilt.push_str(part);
        }
    }
    (rebuilt, updated_count)
}

fn rewrite_markdown_content(ctx: &RenameContext, source_rel: &str, content: &str) -> (String, u32) {
    let mut out_lines: Vec<String> = Vec::new();
    let mut in_fence = false;
    let mut total = 0u32;
    for line in content.split('\n') {
        let trimmed = line.trim_start();
        if trimmed.starts_with("```") || trimmed.starts_with("~~~") {
            in_fence = !in_fence;
            out_lines.push(line.to_string());
            continue;
        }
        if in_fence {
            out_lines.push(line.to_string());
            continue;
        }
        let (updated, count) = process_line(ctx, source_rel, line);
        total += count;
        out_lines.push(updated);
    }
    (out_lines.join("\n"), total)
}

fn build_context(vault: &Arc<Vault>, old_rel: &str, new_rel: &str) -> Result<RenameContext> {
    let filters = IgnoreFilters::load(&vault.root);
    let scan = scan_tree(&vault.root, &filters)?;
    let mut stem_counts: HashMap<String, usize> = HashMap::new();
    for entry in &scan.entries {
        if entry.kind == FileKind::File && is_markdown_path(&entry.path) {
            let stem = normalize_key(&basename_without_ext(&entry.path));
            *stem_counts.entry(stem).or_insert(0) += 1;
        }
    }
    Ok(RenameContext {
        old_rel: old_rel.to_string(),
        new_rel: new_rel.to_string(),
        old_stem: basename_without_ext(old_rel),
        new_stem: basename_without_ext(new_rel),
        old_is_file: is_markdown_path(old_rel),
        stem_counts,
    })
}

/// Rewrites links in all Markdown notes after an own rename. Returns the
/// number of link references changed.
pub fn rewrite_links_after_rename(vault: &Arc<Vault>, old_rel: &str, new_rel: &str) -> Result<u32> {
    let ctx = build_context(vault, old_rel, new_rel)?;
    let filters = IgnoreFilters::load(&vault.root);
    let scan = scan_tree(&vault.root, &filters)?;
    let mut files: Vec<FileEntry> = scan
        .entries
        .into_iter()
        .filter(|e| e.kind == FileKind::File && is_markdown_path(&e.path))
        .collect();
    files.sort_by(|a, b| a.path.cmp(&b.path));
    let mut updated = 0u32;
    let mut seen: HashSet<String> = HashSet::new();
    for file in files {
        if !seen.insert(file.path.clone()) {
            continue;
        }
        let full = full_path(vault, &file.path);
        let Ok(raw) = fs::read(&full) else { continue };
        let text_bytes = strip_bom(&raw);
        let Ok(content) = String::from_utf8(text_bytes.to_vec()) else {
            continue;
        };
        let (rewritten, count) = rewrite_markdown_content(&ctx, &file.path, &content);
        if count == 0 || rewritten == content {
            continue;
        }
        recovery::save_snapshot(&vault.id, &file.path, &raw)?;
        atomic_write(&full, rewritten.as_bytes())?;
        let meta = fs::metadata(&full)?;
        let entry = FileEntry {
            path: file.path.clone(),
            kind: FileKind::File,
            size: meta.len() as i64,
            mtime_ms: system_time_to_ms(meta.modified()),
        };
        vault.known.lock().unwrap().insert(file.path.clone(), entry);
        set_realpath(vault, &file.path, &file.path);
        updated += count;
    }
    Ok(updated)
}
