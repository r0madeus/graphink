use anyhow::{Context, Result};
use std::fs;
use std::path::{Path, PathBuf};

use crate::vault::store::sha256_hex;

/// Locates the per-user runtime directory used for the MCP bridge endpoint.
///
/// Both the app process and the `locus-mcp` stdio shim resolve the same
/// directory independently, so no configuration file is needed to connect.
pub fn runtime_dir() -> PathBuf {
    if let Ok(custom) = std::env::var("LOCUS_MCP_SOCKET_DIR") {
        let trimmed = custom.trim();
        if !trimmed.is_empty() {
            return PathBuf::from(trimmed);
        }
    }
    #[cfg(unix)]
    {
        if let Ok(rt) = std::env::var("XDG_RUNTIME_DIR") {
            if rt.starts_with('/') {
                return PathBuf::from(rt).join("locus").join("mcp");
            }
        }
    }
    std::env::temp_dir().join("locus-mcp")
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
