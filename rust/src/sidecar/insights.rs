use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{bail, Result};
use serde_json::{Map, Value};

use crate::api::sidecar_api::{InsightsDayData, InsightsLoadResult, InsightsMapEntry};
use crate::vault::fs_atomic::atomic_write;

#[derive(Clone, Debug, Default)]
struct DayLine {
    date_key: String,
    hourly: [i32; 24],
    created: i32,
    edited: i32,
    opened: i32,
    words_added: i32,
    words_deleted: i32,
    links: i32,
    tasks_done: i32,
    focus_minutes: i32,
    relations: BTreeMap<String, i32>,
    modules: BTreeMap<String, i32>,
}

impl DayLine {
    fn add_delta(&mut self, other: &DayLine) {
        self.created += other.created;
        self.edited += other.edited;
        self.opened += other.opened;
        self.words_added += other.words_added;
        self.words_deleted += other.words_deleted;
        self.links += other.links;
        self.tasks_done += other.tasks_done;
        self.focus_minutes += other.focus_minutes;
        for i in 0..24 {
            self.hourly[i] += other.hourly[i];
        }
        for (key, value) in &other.relations {
            *self.relations.entry(key.clone()).or_insert(0) += *value;
        }
        for (key, value) in &other.modules {
            *self.modules.entry(key.clone()).or_insert(0) += *value;
        }
    }

    fn to_data(&self) -> InsightsDayData {
        InsightsDayData {
            date_key: self.date_key.clone(),
            hourly: self.hourly.to_vec(),
            created: self.created,
            edited: self.edited,
            opened: self.opened,
            words_added: self.words_added,
            words_deleted: self.words_deleted,
            links: self.links,
            tasks_done: self.tasks_done,
            focus_minutes: self.focus_minutes,
            relations: self
                .relations
                .iter()
                .map(|(key, value)| InsightsMapEntry {
                    key: key.clone(),
                    value: *value,
                })
                .collect(),
            modules: self
                .modules
                .iter()
                .map(|(key, value)| InsightsMapEntry {
                    key: key.clone(),
                    value: *value,
                })
                .collect(),
        }
    }

    fn from_data(data: &InsightsDayData) -> DayLine {
        let mut hourly = [0i32; 24];
        for (i, value) in data.hourly.iter().take(24).enumerate() {
            hourly[i] = *value;
        }
        DayLine {
            date_key: data.date_key.clone(),
            hourly,
            created: data.created,
            edited: data.edited,
            opened: data.opened,
            words_added: data.words_added,
            words_deleted: data.words_deleted,
            links: data.links,
            tasks_done: data.tasks_done,
            focus_minutes: data.focus_minutes,
            relations: data
                .relations
                .iter()
                .map(|entry| (entry.key.clone(), entry.value))
                .collect(),
            modules: data
                .modules
                .iter()
                .map(|entry| (entry.key.clone(), entry.value))
                .collect(),
        }
    }

    fn to_json(&self) -> Value {
        let mut map = Map::new();
        map.insert("d".to_string(), Value::String(self.date_key.clone()));
        map.insert(
            "h".to_string(),
            Value::Array(self.hourly.iter().map(|v| Value::from(*v)).collect()),
        );
        for (key, value) in [
            ("cr", self.created),
            ("ed", self.edited),
            ("op", self.opened),
            ("wa", self.words_added),
            ("wd", self.words_deleted),
            ("lk", self.links),
        ] {
            if value != 0 {
                map.insert(key.to_string(), Value::from(value));
            }
        }
        if !self.relations.is_empty() {
            let mut rel = Map::new();
            for (key, value) in &self.relations {
                rel.insert(key.clone(), Value::from(*value));
            }
            map.insert("rel".to_string(), Value::Object(rel));
        }
        for (key, value) in [("tk", self.tasks_done), ("fm", self.focus_minutes)] {
            if value != 0 {
                map.insert(key.to_string(), Value::from(value));
            }
        }
        if !self.modules.is_empty() {
            let mut modules = Map::new();
            for (key, value) in &self.modules {
                modules.insert(key.clone(), Value::from(*value));
            }
            map.insert("mod".to_string(), Value::Object(modules));
        }
        Value::Object(map)
    }
}

fn value_to_i32(value: &Value) -> i32 {
    match value {
        Value::Number(num) => num
            .as_i64()
            .map(|v| v as i32)
            .or_else(|| num.as_f64().map(|v| v as i32))
            .unwrap_or(0),
        Value::String(text) => text.trim().parse::<i64>().map(|v| v as i32).unwrap_or(0),
        _ => 0,
    }
}

fn read_int(object: &Map<String, Value>, key: &str) -> i32 {
    object.get(key).map(value_to_i32).unwrap_or(0)
}

fn read_map(object: &Map<String, Value>, key: &str) -> BTreeMap<String, i32> {
    let mut out = BTreeMap::new();
    let Some(Value::Object(raw)) = object.get(key) else {
        return out;
    };
    for (k, v) in raw {
        let value = value_to_i32(v);
        if value != 0 {
            out.insert(k.clone(), value);
        }
    }
    out
}

fn parse_day(value: &Value) -> Option<DayLine> {
    let object = value.as_object()?;
    let date_key = object
        .get("d")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .trim()
        .to_string();
    let mut hourly = [0i32; 24];
    if let Some(Value::Array(raw_hourly)) = object.get("h") {
        for (i, raw) in raw_hourly.iter().take(24).enumerate() {
            hourly[i] = value_to_i32(raw);
        }
    }
    Some(DayLine {
        date_key,
        hourly,
        created: read_int(object, "cr"),
        edited: read_int(object, "ed"),
        opened: read_int(object, "op"),
        words_added: read_int(object, "wa"),
        words_deleted: read_int(object, "wd"),
        links: read_int(object, "lk"),
        tasks_done: read_int(object, "tk"),
        focus_minutes: read_int(object, "fm"),
        relations: read_map(object, "rel"),
        modules: read_map(object, "mod"),
    })
}

fn days_in_month(year: i32, month: i32) -> i32 {
    match month {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        2 => {
            let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
            if leap {
                29
            } else {
                28
            }
        }
        _ => 0,
    }
}

fn valid_date_key(key: &str) -> bool {
    let parts: Vec<&str> = key.split('-').collect();
    if parts.len() != 3 {
        return false;
    }
    let Ok(year) = parts[0].parse::<i32>() else {
        return false;
    };
    let Ok(month) = parts[1].parse::<i32>() else {
        return false;
    };
    let Ok(day) = parts[2].parse::<i32>() else {
        return false;
    };
    if !(1..=12).contains(&month) {
        return false;
    }
    (1..=days_in_month(year, month)).contains(&day)
}

fn insights_dir(vault_root: &str) -> PathBuf {
    Path::new(vault_root).join(".locus").join("insights")
}

fn validate_device_id(device_id: &str) -> Result<()> {
    if device_id.is_empty()
        || device_id.starts_with('.')
        || device_id.contains('/')
        || device_id.contains('\\')
        || !device_id
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '-'))
    {
        bail!("Invalid device id: {device_id}");
    }
    Ok(())
}

/// Loads and merges all device JSONL files, keeping this device's days
/// separate so Dart can flush only its own lines.
pub fn load_insights(vault_root: &str, device_id: &str) -> Result<InsightsLoadResult> {
    let mut own: BTreeMap<String, DayLine> = BTreeMap::new();
    let mut merged: BTreeMap<String, DayLine> = BTreeMap::new();
    if vault_root.trim().is_empty() {
        return Ok(InsightsLoadResult {
            own: Vec::new(),
            merged: Vec::new(),
        });
    }
    let own_file_name = format!("{device_id}.jsonl");
    let entries = match fs::read_dir(insights_dir(vault_root)) {
        Ok(entries) => entries,
        Err(_) => {
            return Ok(InsightsLoadResult {
                own: Vec::new(),
                merged: Vec::new(),
            })
        }
    };
    for entity in entries.flatten() {
        let Ok(file_type) = entity.file_type() else {
            continue;
        };
        if !file_type.is_file() {
            continue;
        }
        let name = entity.file_name();
        let Some(name_str) = name.to_str() else {
            continue;
        };
        if !name_str.ends_with(".jsonl") {
            continue;
        }
        let Ok(content) = fs::read_to_string(entity.path()) else {
            continue;
        };
        let mut per_device: BTreeMap<String, DayLine> = BTreeMap::new();
        for raw_line in content.lines() {
            let line = raw_line.trim();
            if line.is_empty() {
                continue;
            }
            let Ok(decoded) = serde_json::from_str::<Value>(line) else {
                continue;
            };
            if !decoded.is_object() {
                continue;
            }
            let Some(day) = parse_day(&decoded) else {
                continue;
            };
            if day.date_key.is_empty() || !valid_date_key(&day.date_key) {
                continue;
            }
            per_device.insert(day.date_key.clone(), day);
        }
        if name_str == own_file_name {
            for (key, value) in &per_device {
                own.insert(key.clone(), value.clone());
            }
        }
        for (key, value) in per_device {
            match merged.get_mut(&key) {
                Some(existing) => existing.add_delta(&value),
                None => {
                    merged.insert(key, value);
                }
            }
        }
    }
    Ok(InsightsLoadResult {
        own: own.values().map(DayLine::to_data).collect(),
        merged: merged.values().map(DayLine::to_data).collect(),
    })
}

/// Atomically writes this device's daily summary lines (one line per day).
pub fn flush_insights(vault_root: &str, device_id: &str, days: Vec<InsightsDayData>) -> Result<()> {
    if vault_root.trim().is_empty() {
        bail!("Vault root is empty");
    }
    validate_device_id(device_id)?;
    let root = Path::new(vault_root);
    if !root.is_dir() {
        return Ok(());
    }
    let dir = root.join(".locus").join("insights");
    fs::create_dir_all(&dir)?;
    let mut lines: Vec<DayLine> = days.iter().map(DayLine::from_data).collect();
    lines.sort_by(|a, b| a.date_key.cmp(&b.date_key));
    let mut content = String::new();
    for day in &lines {
        content.push_str(&serde_json::to_string(&day.to_json())?);
        content.push('\n');
    }
    let target = dir.join(format!("{device_id}.jsonl"));
    atomic_write(&target, content.as_bytes())
}

pub fn delete_own_insights(vault_root: &str, device_id: &str) -> Result<()> {
    if vault_root.trim().is_empty() {
        bail!("Vault root is empty");
    }
    validate_device_id(device_id)?;
    let target = insights_dir(vault_root).join(format!("{device_id}.jsonl"));
    match fs::remove_file(target) {
        Ok(()) => Ok(()),
        Err(err) if err.kind() == std::io::ErrorKind::NotFound => Ok(()),
        Err(err) => Err(err.into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn day(date_key: &str, created: i32) -> InsightsDayData {
        let mut hourly = vec![0; 24];
        hourly[10] = created;
        InsightsDayData {
            date_key: date_key.to_string(),
            hourly,
            created,
            edited: 1,
            opened: 0,
            words_added: 50,
            words_deleted: 0,
            links: 0,
            tasks_done: 2,
            focus_minutes: 0,
            relations: vec![InsightsMapEntry {
                key: "dayanak".to_string(),
                value: 1,
            }],
            modules: Vec::new(),
        }
    }

    #[test]
    fn flushes_loads_and_merges_device_files() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path().to_string_lossy().to_string();
        fs::create_dir_all(dir.path().join(".locus").join("insights")).unwrap();
        fs::write(
            dir.path().join(".locus/insights/dev002.jsonl"),
            "{\"d\":\"2026-12-30\",\"h\":[0,0,0,0,0,0,0,0,0,3],\"cr\":5,\"rel\":{\"dayanak\":2}}\nnot-json\n",
        )
        .unwrap();

        flush_insights(
            &root,
            "dev001",
            vec![day("2026-12-30", 2), day("2026-12-29", 1)],
        )
        .unwrap();
        let loaded = load_insights(&root, "dev001").unwrap();
        assert_eq!(loaded.own.len(), 2);
        let merged = loaded
            .merged
            .iter()
            .find(|d| d.date_key == "2026-12-30")
            .unwrap();
        assert_eq!(merged.created, 7);
        assert_eq!(merged.edited, 1);
        assert_eq!(merged.words_added, 50);
        assert_eq!(merged.tasks_done, 2);
        assert_eq!(merged.hourly[9], 3);
        assert_eq!(merged.hourly[10], 2);
        assert_eq!(
            merged
                .relations
                .iter()
                .map(|e| (e.key.as_str(), e.value))
                .collect::<Vec<_>>(),
            vec![("dayanak", 3)]
        );

        let raw = fs::read_to_string(dir.path().join(".locus/insights/dev001.jsonl")).unwrap();
        assert_eq!(raw.lines().count(), 2);
        assert!(raw.lines().next().unwrap().contains("\"d\":\"2026-12-29\""));

        delete_own_insights(&root, "dev001").unwrap();
        assert!(!dir.path().join(".locus/insights/dev001.jsonl").exists());
        assert!(dir.path().join(".locus/insights/dev002.jsonl").exists());
    }
}
