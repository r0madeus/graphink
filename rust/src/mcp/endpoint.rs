use anyhow::{Context, Result};
use std::fs;
use std::path::{Path, PathBuf};

use crate::vault::store::sha256_hex;

fn safe_flatpak_id(raw: &str) -> Option<&str> {
    let trimmed = raw.trim();
    if trimmed.is_empty()
        || trimmed.contains("..")
        || trimmed.len() > 128
        || !trimmed
            .chars()
            .all(|ch| ch.is_ascii_alphanumeric() || matches!(ch, '.' | '_' | '-'))
    {
        return None;
    }
    Some(trimmed)
}

/// Pure runtime-directory resolver (kept separate so it can be unit-tested).
///
/// Inside a Flatpak sandbox `$XDG_RUNTIME_DIR` itself is a private tmpfs; the
/// host-visible directory shared between all instances of the app is
/// `$XDG_RUNTIME_DIR/app/<flatpak-id>/`. Placing the bridge socket there lets
/// the sandboxed `locus-mcp` shim (started via `flatpak run --command=...`)
/// connect to the running Locus instance.
fn resolve_runtime_dir(
    custom: Option<&str>,
    xdg_runtime_dir: Option<&str>,
    flatpak_id: Option<&str>,
    temp_dir: &Path,
) -> PathBuf {
    if let Some(custom) = custom.map(str::trim).filter(|value| !value.is_empty()) {
        return PathBuf::from(custom);
    }
    if let Some(rt) = xdg_runtime_dir
        .map(str::trim)
        .filter(|rt| rt.starts_with('/'))
    {
        let base = PathBuf::from(rt);
        if let Some(app_id) = flatpak_id.and_then(safe_flatpak_id) {
            return base.join("app").join(app_id).join("locus").join("mcp");
        }
        return base.join("locus").join("mcp");
    }
    temp_dir.join("locus-mcp")
}

/// Locates the per-user runtime directory used for the MCP bridge endpoint.
///
/// Both the app process and the `locus-mcp` stdio shim resolve the same
/// directory independently, so no configuration file is needed to connect.
pub fn runtime_dir() -> PathBuf {
    let custom = std::env::var("LOCUS_MCP_SOCKET_DIR").ok();
    #[cfg(unix)]
    let (xdg, flatpak) = (
        std::env::var("XDG_RUNTIME_DIR").ok(),
        std::env::var("FLATPAK_ID").ok(),
    );
    #[cfg(not(unix))]
    let (xdg, flatpak): (Option<String>, Option<String>) = (None, None);
    resolve_runtime_dir(
        custom.as_deref(),
        xdg.as_deref(),
        flatpak.as_deref(),
        &std::env::temp_dir(),
    )
}

pub fn ensure_runtime_dir() -> Result<PathBuf> {
    let dir = runtime_dir();
    fs::create_dir_all(&dir)
        .with_context(|| format!("Failed to create MCP runtime dir: {}", dir.display()))?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let _ = fs::set_permissions(&dir, fs::Permissions::from_mode(0o700));
    }
    Ok(dir)
}

pub fn vault_id_for_root(root: &str) -> Result<String> {
    let canonical = fs::canonicalize(root).unwrap_or_else(|_| PathBuf::from(root));
    let text = canonical.to_string_lossy();
    Ok(sha256_hex(text.as_bytes())[..16].to_string())
}

#[cfg(unix)]
pub fn endpoint_path(vault_id: &str, dir: &Path) -> PathBuf {
    dir.join(format!("{vault_id}.sock"))
}

/// Resolves the local IPC endpoint for a vault: a Unix domain socket on
/// Unix-like systems, a per-user named pipe (`\\.\pipe\...`) on Windows.
pub fn endpoint_for_vault(vault_id: &str) -> Result<PathBuf> {
    #[cfg(unix)]
    {
        let dir = ensure_runtime_dir()?;
        Ok(endpoint_path(vault_id, &dir))
    }
    #[cfg(not(unix))]
    {
        Ok(PathBuf::from(crate::mcp::transport::pipe_name(vault_id)?))
    }
}

pub fn endpoint_display(endpoint: &Path) -> String {
    endpoint.to_string_lossy().into_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn runtime_dir_respects_override_and_flatpak_app_runtime() {
        let temp = Path::new("/tmp");
        assert_eq!(
            resolve_runtime_dir(Some("/custom/mcp"), Some("/run/user/1000"), None, temp),
            PathBuf::from("/custom/mcp")
        );
        assert_eq!(
            resolve_runtime_dir(None, Some("/run/user/1000"), None, temp),
            PathBuf::from("/run/user/1000/locus/mcp")
        );
        assert_eq!(
            resolve_runtime_dir(
                None,
                Some("/run/user/1000"),
                Some("io.github.r0madeus.Locus"),
                temp
            ),
            PathBuf::from("/run/user/1000/app/io.github.r0madeus.Locus/locus/mcp")
        );
        // Unsafe Flatpak IDs fall back to the regular runtime directory.
        assert_eq!(
            resolve_runtime_dir(None, Some("/run/user/1000"), Some("../../escape"), temp),
            PathBuf::from("/run/user/1000/locus/mcp")
        );
        assert_eq!(
            resolve_runtime_dir(None, None, None, temp),
            PathBuf::from("/tmp/locus-mcp")
        );
    }
}
