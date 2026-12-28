use anyhow::{bail, Context, Result};
use regex::Regex;
use std::collections::HashSet;
use std::path::{Path, PathBuf};
use std::sync::OnceLock;

/// On-disk manifest (`locus-plugin.json`) for a local plugin. Legacy
/// `graphink-plugin.json` manifests are still accepted during migration.
#[derive(Clone, Debug)]
pub struct PluginManifest {
    pub id: String,
    pub name: String,
    pub version: String,
    pub api_version: i32,
    pub min_locus_version: Option<String>,
    pub description: String,
    pub author: String,
    pub main: String,
    pub permissions: Vec<String>,
}

pub const MANIFEST_FILE: &str = "locus-plugin.json";
pub const LEGACY_MANIFEST_FILE: &str = "graphink-plugin.json";

/// Returns the plugin manifest path inside [dir], preferring the current
/// filename and falling back to the legacy Graphink filename.
pub fn manifest_path(dir: &Path) -> Option<PathBuf> {
    let current = dir.join(MANIFEST_FILE);
    if current.is_file() {
        return Some(current);
    }
    let legacy = dir.join(LEGACY_MANIFEST_FILE);
    if legacy.is_file() {
        return Some(legacy);
    }
    None
}

fn id_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"^[a-z0-9][a-z0-9_-]*$").unwrap())
}

pub fn load_manifest(dir: &Path) -> Result<PluginManifest> {
    let path = manifest_path(dir).unwrap_or_else(|| dir.join(MANIFEST_FILE));
    let raw = std::fs::read_to_string(&path)
        .with_context(|| format!("Missing or unreadable manifest: {}", path.display()))?;
    let value: serde_json::Value = serde_json::from_str(&raw)
        .with_context(|| format!("Invalid JSON in {}", path.display()))?;
    let folder_name = dir
        .file_name()
        .and_then(|name| name.to_str())
        .unwrap_or_default()
        .to_string();
    parse_manifest(&value, &folder_name)
}

pub fn parse_manifest(value: &serde_json::Value, folder_name: &str) -> Result<PluginManifest> {
    let Some(obj) = value.as_object() else {
        bail!("Manifest must be a JSON object");
    };
    let get_str = |key: &str| -> Result<String> {
        match obj.get(key).and_then(|v| v.as_str()) {
            Some(text) if !text.trim().is_empty() => Ok(text.trim().to_string()),
            _ => bail!("Manifest field '{key}' must be a non-empty string"),
        }
    };
    let id = get_str("id")?;
    if !id_regex().is_match(&id) {
        bail!("Invalid plugin id: {id}");
    }
    if !folder_name.is_empty() && id != folder_name {
        bail!("Plugin id '{id}' must match its folder name '{folder_name}'");
    }
    let name = get_str("name")?;
    let version = get_str("version")?;
    let api_version = obj.get("apiVersion").and_then(|v| v.as_i64()).unwrap_or(1) as i32;
    if api_version != 1 && api_version != 2 {
        bail!("Unsupported plugin apiVersion: {api_version} (host supports 1 or 2)");
    }
    let main = obj
        .get("main")
        .and_then(|v| v.as_str())
        .unwrap_or("main.js")
        .trim()
        .to_string();
    if main.is_empty()
        || main.contains('/')
        || main.contains('\\')
        || main.contains("..")
        || !main.ends_with(".js")
    {
        bail!("Invalid plugin entry file: {main}");
    }
    let mut permissions: Vec<String> = Vec::new();
    if let Some(raw_permissions) = obj.get("permissions") {
        let Some(list) = raw_permissions.as_array() else {
            bail!("Manifest 'permissions' must be an array of strings");
        };
        let allowed_exact = [
            "vault.read",
            "vault.write",
            "vault.create",
            "vault.delete",
            "notifications",
            "commands",
            "views",
            "settings",
            "network",
            "editor.read",
            "editor.write",
            "events",
            "keybindings",
            "codeblocks",
            "media",
            "capture",
        ];
        let mut seen = HashSet::new();
        for item in list {
            let Some(permission) = item.as_str() else {
                bail!("Manifest 'permissions' must contain only strings");
            };
            let permission = permission.trim();
            let valid = if let Some(host) = permission.strip_prefix("network:") {
                !host.is_empty()
            } else {
                allowed_exact.contains(&permission)
            };
            if !valid {
                bail!("Unknown plugin permission: {permission}");
            }
            if seen.insert(permission.to_string()) {
                permissions.push(permission.to_string());
            }
        }
    }
    Ok(PluginManifest {
        id,
        name,
        version,
        api_version,
        min_locus_version: obj
            .get("minLocusVersion")
            .or_else(|| obj.get("minGraphinkVersion"))
            .and_then(|v| v.as_str())
            .map(|s| s.to_string()),
        description: obj
            .get("description")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string(),
        author: obj
            .get("author")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string(),
        main,
        permissions,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn legacy_manifest_file_and_version_key_are_supported() {
        let dir = tempfile::tempdir().unwrap();
        let plugin_dir = dir.path().join("legacy");
        std::fs::create_dir_all(&plugin_dir).unwrap();
        std::fs::write(
            plugin_dir.join(LEGACY_MANIFEST_FILE),
            r#"{"id":"legacy","name":"Legacy","version":"1.0.0","minGraphinkVersion":"0.1.0"}"#,
        )
        .unwrap();
        let manifest = load_manifest(&plugin_dir).unwrap();
        assert_eq!(manifest.id, "legacy");
        assert_eq!(manifest.min_locus_version.as_deref(), Some("0.1.0"));
    }

    #[test]
    fn validates_manifest_and_permissions() {
        let manifest = parse_manifest(
            &json!({
                "id": "word-count",
                "name": "Word Count",
                "version": "1.0.0",
                "apiVersion": 1,
                "main": "main.js",
                "permissions": ["vault.read", "commands", "network:api.example.com"]
            }),
            "word-count",
        )
        .unwrap();
        assert_eq!(manifest.id, "word-count");
        assert_eq!(manifest.permissions.len(), 3);

        assert!(parse_manifest(&json!({"id": "Bad Id", "name": "x", "version": "1"}), "").is_err());
        assert!(parse_manifest(
            &json!({"id": "a", "name": "x", "version": "1", "permissions": ["fs.root"]}),
            "a"
        )
        .is_err());
        assert!(parse_manifest(
            &json!({"id": "a", "name": "x", "version": "1", "main": "../evil.js"}),
            "a"
        )
        .is_err());
        assert!(parse_manifest(
            &json!({"id": "a", "name": "x", "version": "1", "apiVersion": 2, "permissions": ["editor.read", "events", "codeblocks", "keybindings"]}),
            "a"
        )
        .is_ok());
        assert!(parse_manifest(
            &json!({"id": "a", "name": "x", "version": "1", "apiVersion": 3}),
            "a"
        )
        .is_err());
    }
}
