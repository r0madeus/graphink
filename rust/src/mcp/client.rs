use anyhow::{bail, Context, Result};
use serde_json::{json, Value};
use std::fs;
use std::io::{BufRead, BufReader, Write};
use std::path::{Path, PathBuf};

use crate::mcp::{endpoint, transport};

fn config_dir() -> PathBuf {
    if let Ok(custom) = std::env::var("LOCUS_MCP_CONFIG_DIR") {
        if !custom.trim().is_empty() {
            return PathBuf::from(custom.trim());
        }
    }
    #[cfg(windows)]
    {
        if let Ok(appdata) = std::env::var("APPDATA") {
            return PathBuf::from(appdata).join("locus");
        }
    }
    if let Ok(xdg) = std::env::var("XDG_CONFIG_HOME") {
        if xdg.starts_with('/') {
            return PathBuf::from(xdg).join("locus");
        }
    }
    if let Ok(home) = std::env::var("HOME") {
        return PathBuf::from(home).join(".config").join("locus");
    }
    std::env::temp_dir().join("locus-config")
}

fn tokens_path() -> PathBuf {
    config_dir().join("mcp").join("tokens.json")
}

fn read_tokens_value() -> Option<Value> {
    let raw = fs::read(tokens_path()).ok()?;
    let raw = transport::unprotect_secret(&raw).ok()?;
    serde_json::from_slice(&raw).ok()
}

fn write_tokens_value(value: &Value) -> Result<()> {
    let path = tokens_path();
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let _ = fs::set_permissions(parent, fs::Permissions::from_mode(0o700));
        }
    }
    let serialized = serde_json::to_vec_pretty(value)?;
    let protected = transport::protect_secret(&serialized)?;
    let tmp = path.with_extension(format!("tmp-{}", std::process::id()));
    fs::write(&tmp, &protected)?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let _ = fs::set_permissions(&tmp, fs::Permissions::from_mode(0o600));
    }
    fs::rename(&tmp, &path)?;
    Ok(())
}

fn load_token(vault_id: &str, name: &str) -> Option<String> {
    if let Ok(token) = std::env::var("LOCUS_MCP_TOKEN") {
        if !token.trim().is_empty() {
            return Some(token.trim().to_string());
        }
    }
    let value = read_tokens_value()?;
    value
        .get(vault_id)?
        .get(name)?
        .as_str()
        .map(|token| token.to_string())
}

fn save_token(vault_id: &str, name: &str, token: &str) -> Result<()> {
    if std::env::var("LOCUS_MCP_TOKEN").is_ok() {
        return Ok(());
    }
    let mut value = read_tokens_value().unwrap_or_else(|| json!({}));
    if !value.is_object() {
        value = json!({});
    }
    if let Some(map) = value.as_object_mut() {
        let vault_entry = map.entry(vault_id.to_string()).or_insert_with(|| json!({}));
        if !vault_entry.is_object() {
            *vault_entry = json!({});
        }
        if let Some(vault_map) = vault_entry.as_object_mut() {
            vault_map.insert(name.to_string(), Value::String(token.to_string()));
        }
    }
    write_tokens_value(&value)
}

fn drop_token(vault_id: &str, name: &str) {
    let Some(mut value) = read_tokens_value() else {
        return;
    };
    let Some(map) = value.as_object_mut() else {
        return;
    };
    let Some(vault_entry) = map.get_mut(vault_id).and_then(Value::as_object_mut) else {
        return;
    };
    if vault_entry.remove(name).is_some() {
        let _ = write_tokens_value(&value);
    }
}

struct Options {
    vault: String,
    name: String,
    endpoint: Option<PathBuf>,
}

fn parse_args() -> Result<Options> {
    let mut vault: Option<String> = None;
    let mut name = "MCP client".to_string();
    let mut endpoint_override: Option<PathBuf> = None;
    let mut args = std::env::args().skip(1);
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--vault" | "-v" => {
                vault = args.next();
            }
            "--name" | "-n" => {
                if let Some(value) = args.next() {
                    name = value;
                }
            }
            "--endpoint" | "-e" => {
                endpoint_override = args.next().map(PathBuf::from);
            }
            "--help" | "-h" => {
                println!(
                    "locus-mcp - Locus MCP stdio bridge\n\nUsage: locus-mcp --vault <path> [--name <client name>] [--endpoint <path>]\n\nThe Locus app must be open with the vault loaded and Settings → AI Access enabled.\nThe first connection asks for approval inside Locus (default mode: proposer)."
                );
                std::process::exit(0);
            }
            other => {
                if vault.is_none() && !other.starts_with('-') {
                    vault = Some(other.to_string());
                } else {
                    bail!("Unknown argument: {other}");
                }
            }
        }
    }
    let vault = vault.context("Missing --vault <path>")?;
    Ok(Options {
        vault,
        name,
        endpoint: endpoint_override,
    })
}

fn send_line(stream: &mut transport::Conn, value: &Value) -> Result<()> {
    let text = serde_json::to_string(value)?;
    stream.write_all(text.as_bytes())?;
    stream.write_all(b"\n")?;
    stream.flush()?;
    Ok(())
}

fn open_with_hello(
    endpoint_path: &Path,
    client_name: &str,
    token: Option<&str>,
) -> Result<(BufReader<transport::Conn>, Value)> {
    let mut stream = transport::Conn::connect(endpoint_path)
        .with_context(|| format!("Could not connect to Locus at {}", endpoint_path.display()))?;
    if !stream.peer_is_same_user() {
        bail!("Refusing to connect: Locus MCP endpoint belongs to a different user");
    }
    let hello = json!({
        "type": "hello",
        "client_name": client_name,
        "token": token,
    });
    send_line(&mut stream, &hello)?;
    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    let read = reader.read_line(&mut line)?;
    if read == 0 {
        bail!("Locus closed the MCP bridge connection");
    }
    let response: Value = serde_json::from_str(line.trim()).context("Invalid bridge response")?;
    Ok((reader, response))
}

pub fn run_cli() -> i32 {
    match run() {
        Ok(()) => 0,
        Err(err) => {
            eprintln!("locus-mcp: {err:#}");
            1
        }
    }
}

fn run() -> Result<()> {
    let options = parse_args()?;
    let vault_id = endpoint::vault_id_for_root(&options.vault)?;
    let endpoint_path = match options.endpoint {
        Some(path) => path,
        None => endpoint::endpoint_for_vault(&vault_id)?,
    };
    let token = load_token(&vault_id, &options.name);
    let (mut reader, response) = if token.is_some() {
        let (reader, response) = open_with_hello(&endpoint_path, &options.name, token.as_deref())?;
        if response.get("type").and_then(Value::as_str) == Some("error")
            && response.get("code").and_then(Value::as_str) == Some("invalid_token")
        {
            drop_token(&vault_id, &options.name);
            eprintln!("locus-mcp: stored token is no longer valid; requesting approval again...");
            let (reader, response) = open_with_hello(&endpoint_path, &options.name, None)?;
            (reader, response)
        } else {
            (reader, response)
        }
    } else {
        eprintln!(
            "locus-mcp: waiting for approval in Locus (Settings → AI Access) for '{}'...",
            options.name
        );
        let (reader, response) = open_with_hello(&endpoint_path, &options.name, None)?;
        (reader, response)
    };

    if response.get("type").and_then(Value::as_str) != Some("welcome") {
        let message = response
            .get("message")
            .and_then(Value::as_str)
            .unwrap_or("Connection rejected");
        bail!("{message}");
    }
    if let Some(new_token) = response.get("token").and_then(Value::as_str) {
        let _ = save_token(&vault_id, &options.name, new_token);
    }

    let mut writer = reader.get_ref().try_clone_conn()?;
    let _stdout_thread = std::thread::spawn(move || -> Result<()> {
        let mut line = String::new();
        let stdout = std::io::stdout();
        let mut out = stdout.lock();
        loop {
            line.clear();
            match reader.read_line(&mut line) {
                Ok(0) => break,
                Ok(_) => {
                    out.write_all(line.as_bytes())?;
                    out.flush()?;
                }
                Err(_) => break,
            }
        }
        Ok(())
    });

    let stdin = std::io::stdin();
    let mut stdin_reader = BufReader::new(stdin.lock());
    let mut line = String::new();
    loop {
        line.clear();
        let read = stdin_reader.read_line(&mut line)?;
        if read == 0 {
            break;
        }
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        // Sanity parse so garbage from the MCP client is not forwarded silently.
        if serde_json::from_str::<Value>(trimmed).is_err() {
            continue;
        }
        writer.write_all(trimmed.as_bytes())?;
        writer.write_all(b"\n")?;
        writer.flush()?;
    }
    Ok(())
}
