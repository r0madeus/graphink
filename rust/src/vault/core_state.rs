use anyhow::{bail, Result};
use std::path::PathBuf;
use std::sync::{Mutex, OnceLock};

use crate::api::vault_api::{CoreConfig, CoreInfo};

static STATE: OnceLock<Mutex<Option<CoreConfig>>> = OnceLock::new();

fn state() -> &'static Mutex<Option<CoreConfig>> {
    STATE.get_or_init(|| Mutex::new(None))
}

pub fn set_config(config: CoreConfig) -> Result<CoreInfo> {
    let app_data = PathBuf::from(config.app_data_dir.trim());
    let cache = PathBuf::from(config.cache_dir.trim());
    if app_data.as_os_str().is_empty() || cache.as_os_str().is_empty() {
        bail!("app_data_dir and cache_dir must be non-empty");
    }
    std::fs::create_dir_all(&app_data)?;
    std::fs::create_dir_all(&cache)?;
    let normalized = CoreConfig {
        app_data_dir: app_data.to_string_lossy().into_owned(),
        cache_dir: cache.to_string_lossy().into_owned(),
    };
    *state().lock().unwrap() = Some(normalized.clone());
    Ok(CoreInfo {
        app_data_dir: normalized.app_data_dir,
        cache_dir: normalized.cache_dir,
    })
}

pub fn ensure_config() -> Result<CoreConfig> {
    let guard = state().lock().unwrap();
    match guard.as_ref() {
        Some(config) => Ok(config.clone()),
        None => bail!("Graphink core is not initialized; call init_core first"),
    }
}

pub fn app_data_dir() -> Result<PathBuf> {
    Ok(PathBuf::from(ensure_config()?.app_data_dir))
}

pub fn cache_dir() -> Result<PathBuf> {
    Ok(PathBuf::from(ensure_config()?.cache_dir))
}

pub fn cache_dir_or_temp() -> PathBuf {
    cache_dir().unwrap_or_else(|_| std::env::temp_dir().join("graphink_core_cache"))
}

pub fn app_data_dir_or_temp() -> PathBuf {
    app_data_dir().unwrap_or_else(|_| std::env::temp_dir().join("graphink_core_data"))
}
