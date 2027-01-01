use anyhow::{bail, Context, Result};
use regex::Regex;
use serde_json::{json, Value};
use std::collections::HashSet;
use std::fs;
use std::sync::OnceLock;
use std::time::{SystemTime, UNIX_EPOCH};

use crate::index::sync;
use crate::vault::store::get_vault;

const DATE_KEYS: [&str; 10] = [
    "date",
    "due",
    "due_date",
    "deadline",
    "exam_date",
    "teslim",
    "start_date",
    "end_date",
    "sinav",
    "sinav_tarihi",
];

#[derive(Clone, Debug)]
pub struct ParsedTask {
    pub path: String,
    pub line: i64,
    pub done: bool,
    pub text: String,
    pub due: Option<String>,
    pub has_time: bool,
}

fn task_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"^\s*[-*+]\s+\[([ xX])\]\s+(.*)$").unwrap())
}

fn due_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r"(?i)(?:due::|📅)\s*(\d{4}-\d{2}-\d{2})(?:[ T](\d{2}:\d{2}))?").unwrap()
    })
}

fn task_date_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r"(?i)((?:due::|📅)\s*)(\d{4})-(\d{2})-(\d{2})([ T](\d{2}):(\d{2}))?").unwrap()
    })
}

fn open_task_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"^(\s*[-*+]\s+\[) (\]\s+.*)$").unwrap())
}

fn datetime_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?").unwrap())
}

pub fn is_leap(year: i64) -> bool {
    (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

pub fn days_in_month(year: i64, month: i64) -> i64 {
    match month {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        2 => {
            if is_leap(year) {
                29
            } else {
                28
            }
        }
        _ => 0,
    }
}

pub fn validate_date(raw: &str) -> Result<String> {
    let text = raw.trim();
    let parts: Vec<&str> = text.split('-').collect();
    if parts.len() != 3 || parts[0].len() != 4 || parts[1].len() != 2 || parts[2].len() != 2 {
        bail!("Invalid date (expected YYYY-MM-DD): {raw}");
    }
    let year: i64 = parts[0]
        .parse()
        .map_err(|_| anyhow::anyhow!("Invalid year: {raw}"))?;
    let month: i64 = parts[1]
        .parse()
        .map_err(|_| anyhow::anyhow!("Invalid month: {raw}"))?;
    let day: i64 = parts[2]
        .parse()
        .map_err(|_| anyhow::anyhow!("Invalid day: {raw}"))?;
    if !(1..=12).contains(&month) || day < 1 || day > days_in_month(year, month) {
        bail!("Invalid calendar date: {raw}");
    }
    Ok(format!("{year:04}-{month:02}-{day:02}"))
}

pub fn validate_time(raw: &str) -> Result<String> {
    let text = raw.trim();
    let parts: Vec<&str> = text.split(':').collect();
    if parts.len() != 2 || parts[0].len() != 2 || parts[1].len() != 2 {
        bail!("Invalid time (expected HH:MM): {raw}");
    }
    let hour: i64 = parts[0]
        .parse()
        .map_err(|_| anyhow::anyhow!("Invalid hour: {raw}"))?;
    let minute: i64 = parts[1]
        .parse()
        .map_err(|_| anyhow::anyhow!("Invalid minute: {raw}"))?;
    if !(0..=23).contains(&hour) || !(0..=59).contains(&minute) {
        bail!("Invalid time: {raw}");
    }
    Ok(format!("{hour:02}:{minute:02}"))
}

fn civil_from_days(days: i64) -> (i64, i64, i64) {
    let z = days + 719468;
    let era = if z >= 0 { z } else { z - 146096 } / 146097;
    let doe = z - era * 146097;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    let y = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = mp + if mp < 10 { 3 } else { -9 };
    (if m <= 2 { y + 1 } else { y }, m, d)
}

fn days_from_civil(year: i64, month: i64, day: i64) -> i64 {
    let y = if month <= 2 { year - 1 } else { year };
    let era = if y >= 0 { y } else { y - 399 } / 400;
    let yoe = y - era * 400;
    let mp = if month > 2 { month - 3 } else { month + 9 };
    let doy = (153 * mp + 2) / 5 + day - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146097 + doe - 719468
}

pub fn add_days(date: &str, delta: i64) -> Result<String> {
    let normalized = validate_date(date)?;
    let parts: Vec<i64> = normalized.split('-').map(|p| p.parse().unwrap()).collect();
    let days = days_from_civil(parts[0], parts[1], parts[2]) + delta;
    let (y, m, d) = civil_from_days(days);
    Ok(format!("{y:04}-{m:02}-{d:02}"))
}

pub fn today_date() -> String {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0);
    let days = secs.div_euclid(86400);
    let (y, m, d) = civil_from_days(days);
    format!("{y:04}-{m:02}-{d:02}")
}

pub fn current_time() -> String {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0);
    let rem = secs.rem_euclid(86400);
    format!("{:02}:{:02}", rem / 3600, (rem % 3600) / 60)
}

/// Parses a `YYYY-MM-DD` or `YYYY-MM-DD HH:MM` value into (date, time).
pub fn parse_datetime(raw: &str) -> Option<(String, Option<String>)> {
    let caps = datetime_re().captures(raw.trim())?;
    let year: i64 = caps.get(1)?.as_str().parse().ok()?;
    let month: i64 = caps.get(2)?.as_str().parse().ok()?;
    let day: i64 = caps.get(3)?.as_str().parse().ok()?;
    if !(1..=12).contains(&month) || day < 1 || day > days_in_month(year, month) {
        return None;
    }
    let date = format!("{year:04}-{month:02}-{day:02}");
    let time = match (caps.get(4), caps.get(5)) {
        (Some(h), Some(m)) => {
            let hour: i64 = h.as_str().parse().ok()?;
            let minute: i64 = m.as_str().parse().ok()?;
            if !(0..=23).contains(&hour) || !(0..=59).contains(&minute) {
                return None;
            }
            Some(format!("{hour:02}:{minute:02}"))
        }
        _ => None,
    };
    Some((date, time))
}

/// Reads the daily-notes and templates folders from `.locus/settings.json`.
pub fn vault_folders(vault_id: &str) -> (String, String) {
    let Ok(vault) = get_vault(vault_id) else {
        return ("Günlük".to_string(), "Templates".to_string());
    };
    let path = vault.root.join(".locus").join("settings.json");
    let value: Value = fs::read_to_string(path)
        .ok()
        .and_then(|raw| serde_json::from_str(&raw).ok())
        .unwrap_or_else(|| json!({}));
    let clean = |key: &str, default: &str| -> String {
        value
            .get(key)
            .and_then(Value::as_str)
            .map(|raw| raw.trim().replace('\\', "/"))
            .map(|raw| raw.trim_matches('/').to_string())
            .filter(|raw| !raw.is_empty())
            .unwrap_or_else(|| default.to_string())
    };
    (
        clean("dailyFolder", "Günlük"),
        clean("templatesFolder", "Templates"),
    )
}

pub fn daily_note_path(daily_folder: &str, date: &str) -> String {
    if daily_folder.is_empty() {
        format!("{date}.md")
    } else {
        format!("{daily_folder}/{date}.md")
    }
}

pub fn path_in_folder(path: &str, folder: &str) -> bool {
    if folder.is_empty() {
        return true;
    }
    path == folder || path.starts_with(&format!("{folder}/"))
}

fn body_start_line(content: &str) -> usize {
    let normalized = content.replace("\r\n", "\n");
    let lines: Vec<&str> = normalized.split('\n').collect();
    if lines.first().map(|line| line.trim()) == Some("---") {
        for (index, line) in lines.iter().enumerate().skip(1) {
            if line.trim() == "---" {
                return index + 1;
            }
        }
    }
    0
}

pub fn parse_tasks(path: &str, content: &str) -> Vec<ParsedTask> {
    let lines: Vec<&str> = content.split('\n').collect();
    let start = body_start_line(content);
    let mut in_fence = false;
    let mut out = Vec::new();
    for (index, line) in lines.iter().enumerate().skip(start) {
        let trimmed = line.trim_start();
        if trimmed.starts_with("```") || trimmed.starts_with("~~~") {
            in_fence = !in_fence;
            continue;
        }
        if in_fence {
            continue;
        }
        let Some(caps) = task_re().captures(line) else {
            continue;
        };
        let done = !caps[1].trim().is_empty();
        let raw_text = caps[2].to_string();
        let due_match = due_re().captures(&raw_text);
        let (due, has_time, cleaned) = match due_match {
            Some(due_caps) => {
                let date = validate_date(due_caps.get(1).unwrap().as_str()).ok();
                let time = due_caps.get(2).map(|m| m.as_str().to_string());
                let without = due_re().replace_all(&raw_text, "");
                let cleaned = without.split_whitespace().collect::<Vec<_>>().join(" ");
                let text = if cleaned.is_empty() {
                    raw_text.trim().to_string()
                } else {
                    cleaned
                };
                let due_value = date.map(|date| match &time {
                    Some(time) => format!("{date} {time}"),
                    None => date,
                });
                (due_value, time.is_some(), text)
            }
            None => (None, false, raw_text.trim().to_string()),
        };
        out.push(ParsedTask {
            path: path.to_string(),
            line: (index + 1) as i64,
            done,
            text: cleaned,
            due,
            has_time,
        });
    }
    out
}

pub fn complete_task_content(content: &str, line: i64) -> Result<String> {
    if line < 1 {
        bail!("line must be >= 1");
    }
    let mut lines: Vec<String> = content.split('\n').map(str::to_string).collect();
    let index = (line - 1) as usize;
    let Some(current) = lines.get(index) else {
        bail!("Line {line} is out of range");
    };
    let Some(caps) = open_task_re().captures(current) else {
        bail!("No open task checkbox at line {line}");
    };
    lines[index] = format!("{}x{}", &caps[1], &caps[2]);
    Ok(lines.join("\n"))
}

pub fn reschedule_task_content(
    content: &str,
    line: i64,
    date: &str,
    time: Option<&str>,
) -> Result<String> {
    if line < 1 {
        bail!("line must be >= 1");
    }
    let date = validate_date(date)?;
    let time = match time {
        Some(raw) if !raw.trim().is_empty() => Some(validate_time(raw)?),
        _ => None,
    };
    let mut lines: Vec<String> = content.split('\n').map(str::to_string).collect();
    let index = (line - 1) as usize;
    let Some(current) = lines.get(index) else {
        bail!("Line {line} is out of range");
    };
    let Some(caps) = task_date_re().captures(current) else {
        bail!("No dated task (due:: or 📅) at line {line}");
    };
    let whole = caps.get(0).unwrap();
    let prefix = caps.get(1).unwrap().as_str();
    let existing_time = caps.get(5).map(|m| m.as_str().trim().to_string());
    let replacement = match (&time, &existing_time) {
        (Some(time), _) => format!("{prefix}{date} {time}"),
        (None, Some(existing)) => format!("{prefix}{date} {existing}"),
        (None, None) => format!("{prefix}{date}"),
    };
    let mut updated = String::new();
    updated.push_str(&current[..whole.start()]);
    updated.push_str(&replacement);
    updated.push_str(&current[whole.end()..]);
    if updated == *current {
        bail!("Task date is unchanged");
    }
    lines[index] = updated;
    Ok(lines.join("\n"))
}

pub fn append_task_content(
    existing: &str,
    title: &str,
    date: &str,
    time: Option<&str>,
) -> Result<String> {
    let clean_title = title.split_whitespace().collect::<Vec<_>>().join(" ");
    if clean_title.is_empty() {
        bail!("Task title must not be empty");
    }
    let date = validate_date(date)?;
    let time = match time {
        Some(raw) if !raw.trim().is_empty() => Some(validate_time(raw)?),
        _ => None,
    };
    let due = match time {
        Some(time) => format!("due:: {date} {time}"),
        None => format!("📅 {date}"),
    };
    let line = format!("- [ ] {clean_title} {due}");
    let trimmed = existing.trim_end();
    Ok(if trimmed.is_empty() {
        format!("{line}\n")
    } else {
        format!("{trimmed}\n{line}\n")
    })
}

pub fn render_template(content: &str, title: &str, date: &str, time: &str) -> String {
    content
        .replace("{{title}}", title)
        .replace("{{date}}", date)
        .replace("{{time}}", time)
}

fn in_range(date: &str, from: &str, to: &str) -> bool {
    date >= from && date <= to
}

fn daily_note_date(path: &str, daily_folder: &str) -> Option<String> {
    let prefix = if daily_folder.is_empty() {
        String::new()
    } else {
        format!("{daily_folder}/")
    };
    let rest = path.strip_prefix(&prefix)?;
    if rest.contains('/') {
        return None;
    }
    let stem = rest.strip_suffix(".md")?;
    let normalized = validate_date(stem).ok()?;
    if normalized != stem {
        return None;
    }
    Some(normalized)
}

/// Aggregates local calendar sources (daily notes, open dated tasks, frontmatter
/// date fields) plus cached external `.ics` events for a date range.
pub fn calendar_events(vault_id: &str, from: &str, to: &str) -> Result<Vec<Value>> {
    let from = validate_date(from)?;
    let to = validate_date(to)?;
    if from > to {
        bail!("from date must not be after to date");
    }
    let (daily_folder, _) = vault_folders(vault_id);
    sync::sync_vault(vault_id)?;
    let notes = sync::list_notes(vault_id)?;
    let mut events: Vec<Value> = Vec::new();
    for note in &notes {
        if let Some(date) = daily_note_date(&note.path, &daily_folder) {
            if in_range(&date, &from, &to) {
                events.push(json!({
                    "kind": "daily_note",
                    "path": note.path,
                    "title": note.title,
                    "start": date,
                    "all_day": true
                }));
            }
        }
        for task in parse_tasks(&note.path, &note.raw_content) {
            if task.done {
                continue;
            }
            let Some(due) = &task.due else {
                continue;
            };
            let Some((date, time)) = parse_datetime(due) else {
                continue;
            };
            if !in_range(&date, &from, &to) {
                continue;
            }
            let all_day = time.is_none();
            let start = match time.as_deref() {
                Some(time) => format!("{date} {time}"),
                None => date.clone(),
            };
            events.push(json!({
                "kind": "task",
                "path": note.path,
                "line": task.line,
                "title": task.text,
                "start": start,
                "date": date,
                "all_day": all_day
            }));
        }
        let Ok(frontmatter) = serde_json::from_str::<Value>(&note.frontmatter_json) else {
            continue;
        };
        let Some(map) = frontmatter.as_object() else {
            continue;
        };
        for (key, value) in map {
            let lower = key.trim().to_lowercase();
            if !DATE_KEYS.contains(&lower.as_str()) {
                continue;
            }
            let values: Vec<&Value> = match value {
                Value::Array(items) => items.iter().collect(),
                other => vec![other],
            };
            for (part, item) in values.iter().enumerate() {
                let Some(raw) = item.as_str() else {
                    continue;
                };
                let Some((date, time)) = parse_datetime(raw) else {
                    continue;
                };
                if !in_range(&date, &from, &to) {
                    continue;
                }
                let all_day = match &time {
                    None => true,
                    Some(time) => time == "00:00",
                };
                events.push(json!({
                    "kind": "frontmatter",
                    "path": note.path,
                    "title": note.title,
                    "property": key,
                    "part": part + 1,
                    "start": match &time { Some(time) => format!("{date} {time}"), None => date.clone() },
                    "date": date,
                    "all_day": all_day
                }));
            }
        }
    }
    // Cached external subscription events (read-only). Recurrence is passed
    // through at the base occurrence; the app UI expands full RRULE series.
    if let Ok(vault) = get_vault(vault_id) {
        let events_dir = vault.root.join(".locus").join("calendar").join("events");
        if let Ok(entries) = fs::read_dir(&events_dir) {
            let mut seen: HashSet<String> = HashSet::new();
            for entry in entries.flatten() {
                let path = entry.path();
                if path.extension().and_then(|e| e.to_str()) != Some("json") {
                    continue;
                }
                let Ok(raw) = fs::read_to_string(&path) else {
                    continue;
                };
                let Ok(parsed) = serde_json::from_str::<Value>(&raw) else {
                    continue;
                };
                let Some(list) = parsed.get("events").and_then(Value::as_array) else {
                    continue;
                };
                for event in list {
                    let Some(start_raw) = event.get("start").and_then(Value::as_str) else {
                        continue;
                    };
                    let Some((date, time)) = parse_datetime(start_raw) else {
                        continue;
                    };
                    if !in_range(&date, &from, &to) {
                        continue;
                    }
                    let id = event
                        .get("id")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_string();
                    if !id.is_empty() && !seen.insert(id.clone()) {
                        continue;
                    }
                    let all_day = event
                        .get("allDay")
                        .and_then(Value::as_bool)
                        .unwrap_or(time.is_none());
                    events.push(json!({
                        "kind": "external_ics",
                        "id": id,
                        "title": event.get("title").and_then(Value::as_str).unwrap_or(""),
                        "start": match &time { Some(time) => format!("{date} {time}"), None => date.clone() },
                        "date": date,
                        "all_day": all_day,
                        "end": event.get("end").and_then(Value::as_str),
                        "location": event.get("location"),
                        "calendar_name": event.get("calendarName"),
                        "subscription_id": event.get("subscriptionId"),
                        "recurrence": event.get("recurrence")
                    }));
                }
            }
        }
    }
    events.sort_by(|a, b| {
        let a_start = a.get("start").and_then(Value::as_str).unwrap_or("");
        let b_start = b.get("start").and_then(Value::as_str).unwrap_or("");
        a_start.cmp(b_start).then_with(|| {
            a.get("title")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_lowercase()
                .cmp(
                    &b.get("title")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_lowercase(),
                )
        })
    });
    Ok(events)
}

/// Finds a template note by exact path or case-insensitive title match.
pub fn find_template(
    notes: &[crate::api::note_api::ParsedNote],
    templates_folder: &str,
    query: &str,
) -> Result<crate::api::note_api::ParsedNote> {
    let query = query.trim();
    if query.is_empty() {
        bail!("template must not be empty");
    }
    let normalized_query = query.replace('\\', "/");
    let candidates: Vec<&crate::api::note_api::ParsedNote> = notes
        .iter()
        .filter(|note| {
            templates_folder.is_empty()
                || note.path == templates_folder
                || note.path.starts_with(&format!("{templates_folder}/"))
        })
        .collect();
    if let Some(found) = candidates
        .iter()
        .find(|note| note.path.eq_ignore_ascii_case(&normalized_query))
    {
        return Ok((*found).clone());
    }
    let lower = query.to_lowercase();
    for note in &candidates {
        if note.title.to_lowercase() == lower {
            return Ok((*note).clone());
        }
        let stem = note
            .path
            .rsplit('/')
            .next()
            .unwrap_or(&note.path)
            .trim_end_matches(".md")
            .to_lowercase();
        if stem == lower {
            return Ok((*note).clone());
        }
    }
    bail!(
        "Template not found in '{}': {query}",
        if templates_folder.is_empty() {
            "vault"
        } else {
            templates_folder
        }
    )
}

pub fn ensure_scope_path(raw: &str) -> Result<String> {
    crate::vault::paths::normalize_rel_path(raw, false)
        .with_context(|| format!("Invalid vault path: {raw}"))
}
