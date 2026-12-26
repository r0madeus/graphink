use anyhow::Result;
use regex::Regex;
use serde_json::{Map, Value};
use std::sync::OnceLock;
use unicode_normalization::UnicodeNormalization;

use crate::api::note_api::{HeadingInfo, ParsedNote, ParsedRelation, RelationOrigin};
use crate::vault::paths::normalize_key;

fn re_wikilink() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"\[\[([^\[\]\r\n]+)\]\]").unwrap())
}

fn re_markdown_link() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"\[([^\]\r\n]+)\]\(([^)\r\n]+)\)").unwrap())
}

fn re_line_typed() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r"(?m)^[ \t]*(?:[-*+][ \t]+)?([\p{L}\p{N}_-]+)[ \t]*::[ \t]*(.+)$").unwrap()
    })
}

fn re_bracket_typed() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r"[\[\(]([\p{L}\p{N}_-]+)[ \t]*::[ \t]*(\[\[[^\r\n\]]+\]\])[\]\)]").unwrap()
    })
}

fn re_inline_tag() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(?m)(?:^|[\s(])#([\p{L}][\p{L}\p{N}_/-]*)").unwrap())
}

fn re_inline_code() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"`[^`\r\n]+`").unwrap())
}

fn re_heading() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(?m)^(#{1,6})[ \t]+(.+?)[ \t]*#*[ \t]*$").unwrap())
}

fn re_block_id() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(?m)(?:^|\s)\^([A-Za-z0-9_-]+)[ \t]*$").unwrap())
}

fn re_trailing_note() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"^(?:—|--|;|\|)\s*(.+)$").unwrap())
}

const RESERVED_FRONTMATTER_KEYS: &[&str] = &[
    "title",
    "aliases",
    "alias",
    "tags",
    "tag",
    "relations",
    "iliskiler",
    "created",
    "updated",
    "date",
    "modified",
    "cssclasses",
    "cssclass",
    "publish",
    "draft",
    "visibility",
    "type",
    "status",
    "id",
    "description",
    "summary",
    "ozet",
    "özet",
    "author",
    "url",
];

pub fn utf16_offset(text: &str, byte_idx: usize) -> i64 {
    let mut clamped = byte_idx.min(text.len());
    while clamped > 0 && !text.is_char_boundary(clamped) {
        clamped -= 1;
    }
    text[..clamped].encode_utf16().count() as i64
}

fn strip_bom(input: &str) -> &str {
    input.strip_prefix('\u{FEFF}').unwrap_or(input)
}

struct FrontmatterSplit<'a> {
    frontmatter: Option<String>,
    body: &'a str,
    body_start: usize,
}

fn split_frontmatter(cleaned: &str) -> FrontmatterSplit<'_> {
    let rest = if let Some(rest) = cleaned.strip_prefix("---\n") {
        rest
    } else if let Some(rest) = cleaned.strip_prefix("---\r\n") {
        rest
    } else {
        return FrontmatterSplit {
            frontmatter: None,
            body: cleaned,
            body_start: 0,
        };
    };
    let open_len = cleaned.len() - rest.len();
    let mut search_from = 0usize;
    while let Some(rel_nl) = rest[search_from..].find('\n') {
        let nl = search_from + rel_nl;
        let after_nl = nl + 1;
        let after = &rest[after_nl..];
        let closing = if after.starts_with("---") || after.starts_with("...") {
            Some(3)
        } else {
            None
        };
        if let Some(closing_len) = closing {
            let tail = &after[closing_len..];
            let body_extra = if tail.starts_with("\r\n") {
                Some(4)
            } else if tail.starts_with('\n') {
                Some(3)
            } else if tail.is_empty() {
                Some(closing_len)
            } else {
                None
            };
            if let Some(extra) = body_extra {
                let yaml_end = open_len + nl;
                let yaml = cleaned[open_len..yaml_end].to_string();
                let body_start = if tail.is_empty() && extra == closing_len {
                    cleaned.len()
                } else {
                    open_len + after_nl + extra
                };
                return FrontmatterSplit {
                    frontmatter: Some(yaml),
                    body: &cleaned[body_start..],
                    body_start,
                };
            }
        }
        search_from = after_nl;
    }
    FrontmatterSplit {
        frontmatter: None,
        body: cleaned,
        body_start: 0,
    }
}

fn yaml_to_json(value: &serde_yaml_ng::Value) -> Value {
    match value {
        serde_yaml_ng::Value::Null => Value::Null,
        serde_yaml_ng::Value::Bool(b) => Value::Bool(*b),
        serde_yaml_ng::Value::Number(n) => {
            if let Some(i) = n.as_i64() {
                Value::from(i)
            } else if let Some(u) = n.as_u64() {
                Value::from(u)
            } else if let Some(f) = n.as_f64() {
                Value::from(f)
            } else {
                Value::Null
            }
        }
        serde_yaml_ng::Value::String(s) => Value::String(s.clone()),
        serde_yaml_ng::Value::Sequence(items) => {
            Value::Array(items.iter().map(yaml_to_json).collect())
        }
        serde_yaml_ng::Value::Mapping(map) => {
            let mut out = Map::new();
            for (key, val) in map {
                let key_string = match key {
                    serde_yaml_ng::Value::String(s) => s.clone(),
                    serde_yaml_ng::Value::Number(n) => n.to_string(),
                    serde_yaml_ng::Value::Bool(b) => b.to_string(),
                    _ => continue,
                };
                out.insert(key_string, yaml_to_json(val));
            }
            Value::Object(out)
        }
        serde_yaml_ng::Value::Tagged(tagged) => yaml_to_json(&tagged.value),
    }
}

fn parse_yaml_map(source: &str) -> Value {
    match serde_yaml_ng::from_str::<serde_yaml_ng::Value>(source) {
        Ok(serde_yaml_ng::Value::Mapping(_)) => yaml_to_json(
            &serde_yaml_ng::from_str::<serde_yaml_ng::Value>(source).unwrap_or_default(),
        ),
        _ => Value::Object(Map::new()),
    }
}

fn extract_string_list(raw: Option<&Value>) -> Vec<String> {
    match raw {
        Some(Value::String(s)) => {
            let trimmed = s.trim();
            if trimmed.is_empty() {
                vec![]
            } else {
                vec![trimmed.to_string()]
            }
        }
        Some(Value::Array(items)) => items
            .iter()
            .filter_map(|item| match item {
                Value::String(s) => {
                    let t = s.trim();
                    if t.is_empty() {
                        None
                    } else {
                        Some(t.to_string())
                    }
                }
                Value::Number(n) => Some(n.to_string()),
                Value::Bool(b) => Some(b.to_string()),
                _ => None,
            })
            .collect(),
        _ => vec![],
    }
}

fn normalize_tag(raw: &str) -> String {
    raw.trim().trim_start_matches('#').trim().to_string()
}

fn unwrap_wikilink(raw: &str) -> String {
    let trimmed = raw.trim();
    if let Some(inner) = trimmed
        .strip_prefix("[[")
        .and_then(|s| s.strip_suffix("]]"))
    {
        inner.trim().to_string()
    } else {
        trimmed.to_string()
    }
}

fn extract_trailing_note(trailing: &str) -> Option<String> {
    let trimmed = trailing.trim();
    if trimmed.is_empty() {
        return None;
    }
    re_trailing_note()
        .captures(trimmed)
        .and_then(|caps| caps.get(1))
        .map(|m| m.as_str().trim().to_string())
        .filter(|s| !s.is_empty())
}

type WikilinkParts = (String, Option<String>, Option<String>, Option<String>);

fn parse_wikilink_inner(inner: &str, note: Option<String>) -> Option<WikilinkParts> {
    let trimmed = inner.trim();
    if trimmed.is_empty() {
        return None;
    }
    let (mut target_part, alias) = match trimmed.split_once('|') {
        Some((target, raw_alias)) => {
            let alias = raw_alias.trim();
            (
                target.trim().to_string(),
                if alias.is_empty() {
                    None
                } else {
                    Some(alias.to_string())
                },
            )
        }
        None => (trimmed.to_string(), None),
    };
    let mut heading = None;
    if let Some((target, raw_heading)) = target_part.clone().split_once('#') {
        let raw_heading = raw_heading.trim();
        if !raw_heading.is_empty() {
            heading = Some(raw_heading.to_string());
        }
        target_part = target.trim().to_string();
    }
    if target_part.is_empty() {
        return None;
    }
    if target_part.to_ascii_lowercase().ends_with(".md") {
        target_part.truncate(target_part.len() - 3);
    }
    Some((target_part, alias, heading, note))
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

fn normalize_posix_relative(base_dir: &str, path: &str) -> Option<String> {
    let mut stack: Vec<&str> = if base_dir.is_empty() || base_dir == "." {
        Vec::new()
    } else {
        base_dir.split('/').collect()
    };
    for segment in path.split('/') {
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

fn parse_markdown_link(
    label: &str,
    raw_href: &str,
    note_dir: &str,
) -> Option<(String, Option<String>, Option<String>)> {
    let mut href = raw_href.trim().to_string();
    if href.is_empty() {
        return None;
    }
    if href.starts_with('<') {
        if let Some(close) = href.find('>') {
            if close > 1 {
                href = href[1..close].trim().to_string();
            }
        }
    } else {
        // Strip optional Markdown link title: `Note.md "Tooltip"`.
        let mut split_at = None;
        let bytes = href.as_bytes();
        for i in 0..bytes.len() {
            if bytes[i] == b' ' || bytes[i] == b'\t' {
                let rest = href[i..].trim_start();
                if rest.starts_with('"') || rest.starts_with('\'') {
                    split_at = Some(i);
                    break;
                }
            }
        }
        if let Some(i) = split_at {
            href = href[..i].trim().to_string();
        }
    }
    let lower = href.to_ascii_lowercase();
    for prefix in [
        "#",
        "http://",
        "https://",
        "mailto:",
        "file://",
        "obsidian://",
        "tel:",
    ] {
        if lower.starts_with(prefix) {
            return None;
        }
    }
    let mut heading = None;
    if let Some((path_part, raw_heading)) = href.split_once('#') {
        let raw_heading = raw_heading.trim();
        if !raw_heading.is_empty() {
            heading = Some(percent_decode(raw_heading));
        }
        href = path_part.trim().to_string();
    }
    if !href.to_ascii_lowercase().ends_with(".md") {
        return None;
    }
    let decoded = percent_decode(&href).replace('\\', "/");
    let mut resolved = decoded.clone();
    if resolved.starts_with("./") || resolved.starts_with("../") {
        resolved = normalize_posix_relative(note_dir, &resolved)?;
    }
    while let Some(stripped) = resolved.strip_prefix('/') {
        resolved = stripped.to_string();
    }
    if resolved.to_ascii_lowercase().ends_with(".md") {
        resolved.truncate(resolved.len() - 3);
    }
    if resolved.is_empty() || resolved.starts_with("..") {
        return None;
    }
    let alias = label.trim();
    Some((
        resolved,
        if alias.is_empty() {
            None
        } else {
            Some(alias.to_string())
        },
        heading,
    ))
}

fn mask_range(bytes: &mut [u8], start: usize, end: usize) {
    let end = end.min(bytes.len());
    for byte in &mut bytes[start..end] {
        if *byte != b'\n' && *byte != b'\r' {
            *byte = b' ';
        }
    }
}

/// Masks fenced code blocks and inline code spans while preserving byte
/// offsets and line breaks, so links/tags inside code never produce edges.
pub fn mask_code(source: &str) -> String {
    let mut bytes = source.as_bytes().to_vec();
    let mut in_fence = false;
    let mut pos = 0usize;
    for line in source.split_inclusive('\n') {
        let end = pos + line.len();
        let trimmed = line.trim_start();
        let is_fence = trimmed.starts_with("```") || trimmed.starts_with("~~~");
        if in_fence || is_fence {
            mask_range(&mut bytes, pos, end);
            if is_fence {
                in_fence = !in_fence;
            }
        }
        pos = end;
    }
    let Ok(stage) = String::from_utf8(bytes) else {
        return source.to_string();
    };
    let matches: Vec<(usize, usize)> = re_inline_code()
        .find_iter(&stage)
        .map(|m| (m.start(), m.end()))
        .collect();
    let mut bytes = stage.into_bytes();
    for (start, end) in matches {
        mask_range(&mut bytes, start, end);
    }
    String::from_utf8(bytes).unwrap_or_else(|_| source.to_string())
}

fn extract_summary(frontmatter: &Value, body: &str) -> String {
    for key in ["summary", "ozet", "özet"] {
        if let Some(Value::String(raw)) = frontmatter.get(key) {
            if !raw.trim().is_empty() {
                return clean_summary_line(raw);
            }
        }
    }
    let mut in_fence = false;
    let mut paragraph_lines: Vec<String> = Vec::new();
    for raw_line in body.split('\n') {
        let line = raw_line.trim_end_matches('\r');
        let trimmed = line.trim();
        if trimmed.starts_with("```") || trimmed.starts_with("~~~") {
            in_fence = !in_fence;
            continue;
        }
        if in_fence {
            continue;
        }
        if trimmed.is_empty() {
            if !paragraph_lines.is_empty() {
                break;
            }
            continue;
        }
        if trimmed.starts_with('#')
            || trimmed == "---"
            || trimmed == "***"
            || trimmed.starts_with("![[")
            || trimmed.starts_with("![")
        {
            if !paragraph_lines.is_empty() {
                break;
            }
            continue;
        }
        if re_line_typed().is_match(trimmed) {
            if !paragraph_lines.is_empty() {
                break;
            }
            continue;
        }
        paragraph_lines.push(trimmed.to_string());
        if paragraph_lines.len() >= 2 {
            break;
        }
    }
    if paragraph_lines.is_empty() {
        return String::new();
    }
    clean_summary_line(&paragraph_lines.join(" "))
}

fn clean_summary_line(raw: &str) -> String {
    let mut s = raw.to_string();
    // Strip blockquote/bullet prefixes.
    let mut changed = true;
    while changed {
        changed = false;
        for prefix in ["> ", ">", "- ", "* ", "+ "] {
            if let Some(rest) = s.strip_prefix(prefix) {
                s = rest.to_string();
                changed = true;
            }
        }
    }
    // Replace `[[Target|Alias]]` -> Alias, then `[[Target#Heading]]` -> Target.
    let mut out = String::new();
    let mut rest = s.as_str();
    while let Some(start) = rest.find("[[") {
        out.push_str(&rest[..start]);
        if let Some(end_rel) = rest[start + 2..].find("]]") {
            let inner = &rest[start + 2..start + 2 + end_rel];
            if let Some((_, alias)) = inner.split_once('|') {
                out.push_str(alias);
            } else if let Some((target, _)) = inner.split_once('#') {
                out.push_str(target);
            } else {
                out.push_str(inner);
            }
            rest = &rest[start + 2 + end_rel + 2..];
        } else {
            out.push_str(&rest[start..]);
            rest = "";
            break;
        }
    }
    out.push_str(rest);
    s = out;
    // Replace `[Label](url)` -> Label.
    let md = Regex::new(r"\[([^\]]+)\]\([^)]+\)").unwrap();
    s = md.replace_all(&s, "$1").into_owned();
    for marker in ["*", "_", "`", "~"] {
        s = s.replace(marker, "");
    }
    s = s.split_whitespace().collect::<Vec<_>>().join(" ");
    if s.chars().count() > 160 {
        let prefix: String = s.chars().take(157).collect();
        s = format!("{}…", prefix.trim_end());
    }
    s
}

fn push_wikilink_relations(
    inner: &str,
    relation_type: Option<&str>,
    origin: RelationOrigin,
    note: Option<String>,
    start_u16: i64,
    end_u16: i64,
    out: &mut Vec<ParsedRelation>,
) {
    if let Some((target, alias, heading, note)) = parse_wikilink_inner(inner, note) {
        out.push(ParsedRelation {
            target,
            relation_type: relation_type.map(|s| s.to_string()),
            alias,
            heading,
            note,
            origin,
            start_u16,
            end_u16,
        });
    }
}

fn frontmatter_relations(frontmatter: &Value, raw: &str, out: &mut Vec<ParsedRelation>) {
    let find_range = |inner: &str| -> (i64, i64) {
        let needle = format!("[[{inner}]]");
        match raw.find(&needle) {
            Some(byte_start) => (
                utf16_offset(raw, byte_start),
                utf16_offset(raw, byte_start + needle.len()),
            ),
            None => (0, 0),
        }
    };

    // Legacy/nested frontmatter typed relations (`relations:` / `iliskiler:`).
    for container_key in ["relations", "iliskiler"] {
        let Some(Value::Object(map)) = frontmatter.get(container_key) else {
            continue;
        };
        for (type_key, val) in map {
            let relation_type = type_key.trim();
            if relation_type.is_empty() {
                continue;
            }
            for raw_target in extract_string_list(Some(val)) {
                let cleaned = unwrap_wikilink(&raw_target);
                let (start, end) = find_range(&cleaned);
                push_wikilink_relations(
                    &cleaned,
                    Some(relation_type),
                    RelationOrigin::Frontmatter,
                    None,
                    start,
                    end,
                    out,
                );
            }
        }
    }

    // Top-level Obsidian-native Properties containing `[[wikilinks]]`.
    if let Value::Object(map) = frontmatter {
        for (key, val) in map {
            let relation_type = key.trim();
            if relation_type.is_empty()
                || RESERVED_FRONTMATTER_KEYS.contains(&relation_type.to_ascii_lowercase().as_str())
            {
                continue;
            }
            for raw_value in extract_string_list(Some(val)) {
                let matches: Vec<&str> = re_wikilink()
                    .captures_iter(&raw_value)
                    .filter_map(|caps| caps.get(1).map(|m| m.as_str()))
                    .collect();
                if matches.is_empty() {
                    continue;
                }
                // Trailing note after the last wikilink in the raw value.
                let last = re_wikilink().find_iter(&raw_value).last();
                let trailing_note = last
                    .map(|m| extract_trailing_note(&raw_value[m.end()..]))
                    .unwrap_or(None);
                for inner in matches {
                    let (start, end) = find_range(inner.trim());
                    push_wikilink_relations(
                        inner,
                        Some(relation_type),
                        RelationOrigin::Frontmatter,
                        trailing_note.clone(),
                        start,
                        end,
                        out,
                    );
                }
            }
        }
    }
}

pub fn parse_content(relative_path: &str, raw_content: &str) -> Result<ParsedNote> {
    let cleaned = strip_bom(raw_content).to_string();
    let posix_relative = relative_path.replace('\\', "/");
    let file_stem = basename_without_ext(&posix_relative);

    let split = split_frontmatter(&cleaned);
    let frontmatter = split
        .frontmatter
        .as_deref()
        .map(parse_yaml_map)
        .unwrap_or_else(|| Value::Object(Map::new()));

    let title = frontmatter
        .get("title")
        .and_then(|v| v.as_str())
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| file_stem.clone());

    let aliases = extract_string_list(
        frontmatter
            .get("aliases")
            .or_else(|| frontmatter.get("alias")),
    );
    let mut tag_set: std::collections::BTreeSet<String> =
        extract_string_list(frontmatter.get("tags").or_else(|| frontmatter.get("tag")))
            .into_iter()
            .map(|t| normalize_tag(&t))
            .filter(|t| !t.is_empty())
            .collect();

    let body = split.body;
    let body_start = split.body_start;
    let mut relations: Vec<ParsedRelation> = Vec::new();

    // Frontmatter relations (ranges relative to the whole raw content).
    frontmatter_relations(&frontmatter, &cleaned, &mut relations);

    let masked_body = mask_code(body);
    let mut consumed_spans: Vec<(usize, usize)> = Vec::new();

    // Bracketed inline typed fields: `[type:: [[Target]]]`.
    for caps in re_bracket_typed().captures_iter(&masked_body) {
        let Some(type_match) = caps.get(1) else {
            continue;
        };
        let Some(link_match) = caps.get(2) else {
            continue;
        };
        let Some(whole) = caps.get(0) else { continue };
        let relation_type = type_match.as_str().trim();
        if relation_type.is_empty() {
            continue;
        }
        let inner = link_match.as_str().trim();
        let inner = inner
            .strip_prefix("[[")
            .and_then(|s| s.strip_suffix("]]"))
            .unwrap_or(inner);
        let start_byte = body_start + whole.start();
        let end_byte = body_start + whole.end();
        push_wikilink_relations(
            inner,
            Some(relation_type),
            RelationOrigin::InlineTyped,
            None,
            utf16_offset(&cleaned, start_byte),
            utf16_offset(&cleaned, end_byte),
            &mut relations,
        );
        consumed_spans.push((whole.start(), whole.end()));
    }

    // Line-level Dataview typed fields: `type:: [[A]], [[B]] — condition`.
    for caps in re_line_typed().captures_iter(&masked_body) {
        let Some(type_match) = caps.get(1) else {
            continue;
        };
        let Some(value_match) = caps.get(2) else {
            continue;
        };
        let relation_type = type_match.as_str().trim();
        if relation_type.is_empty() || value_match.as_str().is_empty() {
            continue;
        }
        let value_slice = value_match.as_str();
        let value_start = value_match.start();
        let link_matches: Vec<(usize, usize, &str)> = re_wikilink()
            .captures_iter(value_slice)
            .filter_map(|c| {
                let whole = c.get(0)?;
                let inner = c.get(1)?;
                Some((whole.start(), whole.end(), inner.as_str()))
            })
            .collect();
        if link_matches.is_empty() {
            continue;
        }
        let last_end = link_matches.last().map(|m| m.1).unwrap_or(0);
        let trailing_note = extract_trailing_note(&value_slice[last_end..]);
        for (link_start, link_end, inner) in link_matches {
            let abs_start = value_start + link_start;
            let abs_end = value_start + link_end;
            if consumed_spans
                .iter()
                .any(|(s, e)| abs_start >= *s && abs_end <= *e)
            {
                continue;
            }
            let start_byte = body_start + abs_start;
            let end_byte = body_start + abs_end;
            push_wikilink_relations(
                inner,
                Some(relation_type),
                RelationOrigin::InlineTyped,
                trailing_note.clone(),
                utf16_offset(&cleaned, start_byte),
                utf16_offset(&cleaned, end_byte),
                &mut relations,
            );
            consumed_spans.push((abs_start, abs_end));
        }
    }

    // Remaining plain Obsidian wikilinks (skipping embeds `![[...]]`).
    for caps in re_wikilink().captures_iter(&masked_body) {
        let Some(whole) = caps.get(0) else { continue };
        let Some(inner) = caps.get(1) else { continue };
        if masked_body[..whole.start()].ends_with('!') {
            continue;
        }
        if consumed_spans
            .iter()
            .any(|(s, e)| whole.start() >= *s && whole.end() <= *e)
        {
            continue;
        }
        let start_byte = body_start + whole.start();
        let end_byte = body_start + whole.end();
        push_wikilink_relations(
            inner.as_str(),
            None,
            RelationOrigin::Wikilink,
            None,
            utf16_offset(&cleaned, start_byte),
            utf16_offset(&cleaned, end_byte),
            &mut relations,
        );
        consumed_spans.push((whole.start(), whole.end()));
    }

    // Standard Markdown relative `.md` links (skip images `![...]`).
    let note_dir = posix_dirname(&posix_relative);
    for caps in re_markdown_link().captures_iter(&masked_body) {
        let Some(whole) = caps.get(0) else { continue };
        let Some(label) = caps.get(1) else { continue };
        let Some(href) = caps.get(2) else { continue };
        if masked_body[..whole.start()].ends_with('!') {
            continue;
        }
        if consumed_spans
            .iter()
            .any(|(s, e)| whole.start() >= *s && whole.end() <= *e)
        {
            continue;
        }
        if let Some((target, alias, heading)) =
            parse_markdown_link(label.as_str(), href.as_str(), &note_dir)
        {
            let start_byte = body_start + whole.start();
            let end_byte = body_start + whole.end();
            relations.push(ParsedRelation {
                target,
                relation_type: None,
                alias,
                heading,
                note: None,
                origin: RelationOrigin::Wikilink,
                start_u16: utf16_offset(&cleaned, start_byte),
                end_u16: utf16_offset(&cleaned, end_byte),
            });
        }
    }

    // Inline tags from masked body.
    for caps in re_inline_tag().captures_iter(&masked_body) {
        if let Some(tag_match) = caps.get(1) {
            let tag = normalize_tag(tag_match.as_str());
            if !tag.is_empty() {
                tag_set.insert(tag);
            }
        }
    }

    let relative_without_md = if let Some(stripped) = posix_relative.strip_suffix(".md") {
        stripped.to_string()
    } else {
        posix_relative.clone()
    };
    let id = normalize_key(&relative_without_md);

    // Headings and block ids from masked body.
    let mut headings = Vec::new();
    for caps in re_heading().captures_iter(&masked_body) {
        let Some(whole) = caps.get(0) else { continue };
        let Some(marks) = caps.get(1) else { continue };
        let Some(text) = caps.get(2) else { continue };
        let level = marks.as_str().len() as i32;
        let heading_text = text.as_str().trim().trim_end_matches('#').trim();
        if heading_text.is_empty() {
            continue;
        }
        headings.push(HeadingInfo {
            level,
            text: heading_text.to_string(),
            start_u16: utf16_offset(&cleaned, body_start + whole.start()),
        });
    }

    let word_count = body.split_whitespace().count() as i32;
    let char_count = body.chars().count() as i32;
    let summary = extract_summary(&frontmatter, body);

    Ok(ParsedNote {
        id,
        path: posix_relative,
        title,
        body: body.to_string(),
        raw_content: cleaned,
        modified_at_ms: 0,
        aliases,
        tags: tag_set.into_iter().collect(),
        relations,
        frontmatter_json: frontmatter.to_string(),
        summary,
        headings,
        word_count,
        char_count,
    })
}

fn basename_without_ext(path: &str) -> String {
    let name = path.rsplit('/').next().unwrap_or(path);
    if let Some(stripped) = name.strip_suffix(".md") {
        // `.md` suffix is the common case; keep other extensions handled below.
        return stripped.to_string();
    }
    match name.rfind('.') {
        Some(index) if index > 0 => name[..index].to_string(),
        _ => name.to_string(),
    }
}

fn posix_dirname(path: &str) -> String {
    match path.rfind('/') {
        Some(index) if index > 0 => path[..index].to_string(),
        _ => String::new(),
    }
}

/// Parses Markdown body block ids (`^id`) for indexing.
pub fn extract_block_ids(body: &str, body_start_byte: usize, raw: &str) -> Vec<(String, i64)> {
    let masked = mask_code(body);
    let mut out = Vec::new();
    for caps in re_block_id().captures_iter(&masked) {
        let Some(whole) = caps.get(0) else { continue };
        let Some(id) = caps.get(1) else { continue };
        let caret_rel = whole.as_str().rfind('^').unwrap_or(0);
        let byte = body_start_byte + whole.start() + caret_rel;
        out.push((id.as_str().to_string(), utf16_offset(raw, byte)));
    }
    out
}

/// Returns the body and its byte offset within the cleaned raw content, used
/// by index helpers.
pub fn split_frontmatter_body(raw: &str) -> (String, usize) {
    let cleaned = strip_bom(raw);
    let split = split_frontmatter(cleaned);
    (split.body.to_string(), split.body_start)
}

/// Normalizes a tag the same way the parser does.
pub fn normalize_tag_public(raw: &str) -> String {
    normalize_tag(raw)
}

/// Unicode NFC helper exposed for parser parity tests.
pub fn nfc(input: &str) -> String {
    input.nfc().collect()
}

/// Converts a UTF-16 code-unit offset (Dart string indexing) into a byte
/// offset in `text`, clamping to valid character boundaries.
pub fn utf16_to_byte(text: &str, u16_offset: i64) -> usize {
    if u16_offset <= 0 {
        return 0;
    }
    let target = u16_offset as usize;
    let mut units = 0usize;
    for (byte_idx, ch) in text.char_indices() {
        if units >= target {
            return byte_idx;
        }
        units += ch.len_utf16();
    }
    text.len()
}

/// Byte offset where the Markdown body starts (after frontmatter).
pub fn body_offset(raw: &str) -> usize {
    let cleaned = strip_bom(raw);
    split_frontmatter(cleaned).body_start
}
