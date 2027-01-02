use std::collections::{HashMap, HashSet};
use std::io::{Read, Write};
use std::net::{TcpStream, ToSocketAddrs};
use std::time::Duration;

use serde_json::{json, Value};

const DEFAULT_TIMEOUT_MS: u64 = 5_000;
const MAX_TIMEOUT_MS: u64 = 15_000;
const DEFAULT_MAX_BYTES: usize = 1024 * 1024;
const HARD_MAX_BYTES: usize = 2 * 1024 * 1024;
const MAX_HEADER_BYTES: usize = 64 * 1024;

pub struct HttpRequestOptions {
    pub method: String,
    pub headers: HashMap<String, String>,
    pub body: Option<String>,
    pub timeout: Duration,
    pub max_bytes: usize,
}

impl Default for HttpRequestOptions {
    fn default() -> Self {
        Self {
            method: "GET".to_string(),
            headers: HashMap::new(),
            body: None,
            timeout: Duration::from_millis(DEFAULT_TIMEOUT_MS),
            max_bytes: DEFAULT_MAX_BYTES,
        }
    }
}

pub fn parse_options(options_json: &str) -> Result<HttpRequestOptions, String> {
    if options_json.trim().is_empty() || options_json.trim() == "null" {
        return Ok(HttpRequestOptions::default());
    }
    let value: Value = serde_json::from_str(options_json)
        .map_err(|err| format!("Invalid fetch options: {err}"))?;
    let Some(obj) = value.as_object() else {
        return Err("Fetch options must be a JSON object".to_string());
    };
    let mut opts = HttpRequestOptions::default();
    if let Some(method) = obj.get("method").and_then(|v| v.as_str()) {
        let upper = method.trim().to_ascii_uppercase();
        if !matches!(
            upper.as_str(),
            "GET" | "POST" | "PUT" | "DELETE" | "PATCH" | "HEAD"
        ) {
            return Err(format!("Unsupported HTTP method: {upper}"));
        }
        opts.method = upper;
    }
    if let Some(headers) = obj.get("headers").and_then(|v| v.as_object()) {
        for (k, v) in headers {
            if k.is_empty()
                || !k
                    .bytes()
                    .all(|b| b.is_ascii_alphanumeric() || b"!#$%&'*+-.^_`|~".contains(&b))
            {
                return Err(format!("Invalid header name: {k}"));
            }
            let val = v.as_str().unwrap_or_default();
            if val
                .chars()
                .any(|c| c == '\r' || c == '\n' || c.is_control())
            {
                return Err(format!("Invalid header value for {k}"));
            }
            opts.headers.insert(k.clone(), val.to_string());
        }
    }
    if let Some(body) = obj.get("body") {
        if let Some(s) = body.as_str() {
            opts.body = Some(s.to_string());
        } else if !body.is_null() {
            opts.body = Some(body.to_string());
        }
    }
    if let Some(ms) = obj.get("timeoutMs").and_then(|v| v.as_u64()) {
        opts.timeout = Duration::from_millis(ms.clamp(100, MAX_TIMEOUT_MS));
    }
    if let Some(max_b) = obj.get("maxBytes").and_then(|v| v.as_u64()) {
        opts.max_bytes = (max_b as usize).clamp(1024, HARD_MAX_BYTES);
    }
    Ok(opts)
}

struct ParsedUrl {
    scheme: String,
    host: String,
    port: u16,
    host_header: String,
    path_and_query: String,
}

fn parse_url(url: &str) -> Result<ParsedUrl, String> {
    if url.chars().any(|c| c.is_control() || c == ' ' || c == '\t') {
        return Err("Invalid URL: whitespace or control characters".to_string());
    }
    let trimmed = url.trim();
    let Some((scheme, rest)) = trimmed.split_once("://") else {
        return Err("Invalid URL: missing scheme".to_string());
    };
    let scheme_lower = scheme.to_ascii_lowercase();
    if scheme_lower != "http" && scheme_lower != "https" {
        return Err(format!("Unsupported URL scheme: {scheme_lower}"));
    }
    let (authority, path_and_query) = match rest.find('/') {
        Some(idx) => (&rest[..idx], rest[idx..].to_string()),
        None => (rest, "/".to_string()),
    };
    if authority.is_empty() || authority.contains('@') {
        return Err("Invalid URL authority".to_string());
    }
    let default_port = if scheme_lower == "https" { 443 } else { 80 };
    let (host, port) = if let Some(stripped) = authority.strip_prefix('[') {
        let Some(end) = stripped.find(']') else {
            return Err("Invalid IPv6 host".to_string());
        };
        let host = stripped[..end].to_string();
        let after = &stripped[end + 1..];
        let port = if let Some(p) = after.strip_prefix(':') {
            p.parse::<u16>().map_err(|_| "Invalid port".to_string())?
        } else if after.is_empty() {
            default_port
        } else {
            return Err("Invalid authority".to_string());
        };
        (host, port)
    } else if let Some((h, p)) = authority.rsplit_once(':') {
        let port = p.parse::<u16>().map_err(|_| "Invalid port".to_string())?;
        (h.to_string(), port)
    } else {
        (authority.to_string(), default_port)
    };
    if host.is_empty() || host.contains('\r') || host.contains('\n') {
        return Err("Invalid URL host".to_string());
    }
    let host_header = if port == default_port {
        host.clone()
    } else {
        format!("{host}:{port}")
    };
    Ok(ParsedUrl {
        scheme: scheme_lower,
        host,
        port,
        host_header,
        path_and_query,
    })
}

pub fn check_network_permission(
    permissions: &HashSet<String>,
    host: &str,
    port: u16,
) -> Result<(), String> {
    let has_any =
        permissions.contains("network") || permissions.iter().any(|p| p.starts_with("network:"));
    if !has_any {
        return Err("Missing permission: network".to_string());
    }
    let host_port = format!("{host}:{port}");
    let allowed = permissions.contains("network")
        || permissions.contains("network:*")
        || permissions.contains(&format!("network:{host}"))
        || permissions.contains(&format!("network:{host_port}"));
    if !allowed {
        return Err(format!("Network host is not allowed: {host}"));
    }
    Ok(())
}

pub fn execute_fetch(
    permissions: &HashSet<String>,
    url: &str,
    options_json: &str,
) -> Result<Value, String> {
    let parsed = parse_url(url)?;
    check_network_permission(permissions, &parsed.host, parsed.port)?;
    let opts = parse_options(options_json)?;

    let addrs: Vec<_> = (parsed.host.as_str(), parsed.port)
        .to_socket_addrs()
        .map_err(|err| format!("DNS resolution failed: {err}"))?
        .collect();
    if addrs.is_empty() {
        return Err("DNS resolution returned no addresses".to_string());
    }

    let mut stream_opt = None;
    let mut last_err = String::new();
    for addr in addrs {
        match TcpStream::connect_timeout(&addr, opts.timeout) {
            Ok(s) => {
                stream_opt = Some(s);
                break;
            }
            Err(err) => last_err = err.to_string(),
        }
    }
    let mut tcp = stream_opt.ok_or_else(|| format!("Connection failed: {last_err}"))?;
    let _ = tcp.set_read_timeout(Some(opts.timeout));
    let _ = tcp.set_write_timeout(Some(opts.timeout));

    let body_bytes = opts.body.as_deref().unwrap_or("").as_bytes();
    let mut req = format!(
        "{} {} HTTP/1.1\r\nHost: {}\r\nUser-Agent: Locus-Plugin/2\r\nConnection: close\r\n",
        opts.method, parsed.path_and_query, parsed.host_header
    );
    let mut has_content_length = false;
    for (k, v) in &opts.headers {
        if k.eq_ignore_ascii_case("content-length") {
            has_content_length = true;
        }
        if k.eq_ignore_ascii_case("host") || k.eq_ignore_ascii_case("connection") {
            continue;
        }
        req.push_str(&format!("{k}: {v}\r\n"));
    }
    if !body_bytes.is_empty() && !has_content_length {
        req.push_str(&format!("Content-Length: {}\r\n", body_bytes.len()));
    }
    req.push_str("\r\n");

    let limit = opts.max_bytes.saturating_add(MAX_HEADER_BYTES);
    let raw = if parsed.scheme == "https" {
        let mut root_store = rustls::RootCertStore::empty();
        root_store.extend(webpki_roots::TLS_SERVER_ROOTS.iter().cloned());
        // `ring` is intentionally used over `aws-lc-rs` to keep Linux/Windows/Android
        // cross-compilation free of CMake/NASM/bindgen requirements.
        #[allow(deprecated)]
        let crypto_provider = rustls::crypto::ring::default_provider();
        let config =
            rustls::ClientConfig::builder_with_provider(std::sync::Arc::new(crypto_provider))
                .with_safe_default_protocol_versions()
                .map_err(|err| format!("TLS config error: {err}"))?
                .with_root_certificates(root_store)
                .with_no_client_auth();
        let server_name = rustls::pki_types::ServerName::try_from(parsed.host.clone())
            .map_err(|err| format!("Invalid TLS server name: {err}"))?;
        let conn = rustls::ClientConnection::new(std::sync::Arc::new(config), server_name)
            .map_err(|err| format!("TLS handshake init failed: {err}"))?;
        let mut tls = rustls::StreamOwned::new(conn, tcp);
        exchange_http(&mut tls, req.as_bytes(), body_bytes, limit, opts.max_bytes)?
    } else {
        exchange_http(&mut tcp, req.as_bytes(), body_bytes, limit, opts.max_bytes)?
    };

    let Some(header_end) = find_header_end(&raw) else {
        return Err("Malformed HTTP response: missing header terminator".to_string());
    };
    let header_str = String::from_utf8_lossy(&raw[..header_end]);
    let mut lines = header_str.split("\r\n");
    let status_line = lines.next().unwrap_or_default();
    let status = status_line
        .split_whitespace()
        .nth(1)
        .and_then(|s| s.parse::<u16>().ok())
        .ok_or_else(|| format!("Malformed HTTP status line: {status_line}"))?;

    let mut headers = serde_json::Map::new();
    let mut is_chunked = false;
    for line in lines {
        if let Some((name, val)) = line.split_once(':') {
            let key = name.trim().to_ascii_lowercase();
            let value = val.trim().to_string();
            if key == "transfer-encoding" && value.to_ascii_lowercase().contains("chunked") {
                is_chunked = true;
            }
            headers.insert(key, Value::String(value));
        }
    }

    let body_slice = &raw[header_end + 4..];
    let decoded_body = if is_chunked {
        decode_chunked(body_slice, opts.max_bytes)?
    } else {
        if body_slice.len() > opts.max_bytes {
            return Err(format!(
                "Response body exceeds maximum size limit ({} bytes)",
                opts.max_bytes
            ));
        }
        body_slice.to_vec()
    };

    let body_text = String::from_utf8_lossy(&decoded_body).to_string();
    Ok(json!({
        "status": status,
        "ok": (200..300).contains(&status),
        "headers": Value::Object(headers),
        "body": body_text,
    }))
}

fn find_header_end(buf: &[u8]) -> Option<usize> {
    buf.windows(4).position(|w| w == b"\r\n\r\n")
}

fn decode_chunked(mut input: &[u8], max_bytes: usize) -> Result<Vec<u8>, String> {
    let mut out = Vec::new();
    loop {
        let Some(crlf) = input.windows(2).position(|w| w == b"\r\n") else {
            return Err("Malformed chunked response".to_string());
        };
        let size_str = std::str::from_utf8(&input[..crlf])
            .map_err(|_| "Invalid chunk size encoding".to_string())?
            .split(';')
            .next()
            .unwrap_or("")
            .trim();
        let size = usize::from_str_radix(size_str, 16)
            .map_err(|_| format!("Invalid hex chunk size: {size_str}"))?;
        input = &input[crlf + 2..];
        if size == 0 {
            break;
        }
        if input.len() < size + 2 {
            return Err("Truncated chunked response".to_string());
        }
        if out.len().saturating_add(size) > max_bytes {
            return Err(format!(
                "Chunked response exceeds maximum size limit ({max_bytes} bytes)"
            ));
        }
        out.extend_from_slice(&input[..size]);
        input = &input[size + 2..];
    }
    Ok(out)
}

fn exchange_http<S: Read + Write>(
    stream: &mut S,
    req_headers: &[u8],
    body_bytes: &[u8],
    limit: usize,
    max_bytes: usize,
) -> Result<Vec<u8>, String> {
    stream
        .write_all(req_headers)
        .map_err(|err| format!("Request write failed: {err}"))?;
    if !body_bytes.is_empty() {
        stream
            .write_all(body_bytes)
            .map_err(|err| format!("Request body write failed: {err}"))?;
    }
    let _ = stream.flush();

    let mut raw = Vec::new();
    let mut buf = [0u8; 8192];
    loop {
        match stream.read(&mut buf) {
            Ok(0) => break,
            Ok(n) => {
                if raw.len().saturating_add(n) > limit {
                    return Err(format!(
                        "Response exceeds maximum size limit ({max_bytes} bytes)"
                    ));
                }
                raw.extend_from_slice(&buf[..n]);
            }
            Err(err)
                if err.kind() == std::io::ErrorKind::WouldBlock
                    || err.kind() == std::io::ErrorKind::TimedOut =>
            {
                return Err("HTTP request timed out".to_string());
            }
            // Some TLS servers close TCP without close_notify after full HTTP response.
            Err(err) if err.kind() == std::io::ErrorKind::UnexpectedEof && !raw.is_empty() => {
                break;
            }
            Err(err) => return Err(format!("Response read failed: {err}")),
        }
    }
    Ok(raw)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_control_characters_in_urls_and_headers() {
        let perms: HashSet<String> = ["network:example.com".to_string()].into_iter().collect();
        assert!(execute_fetch(&perms, "https://example.com/a\r\nX-Evil: 1", "{}").is_err());
        assert!(execute_fetch(&perms, "https://example.com/a b", "{}").is_err());
        assert!(parse_options(r#"{"headers":{"Bad Name":"x"}}"#).is_err());
        assert!(parse_options(r#"{"headers":{"X-Test":"ok\r\nInjected: 1"}}"#).is_err());
    }
}
