use std::collections::{HashMap, HashSet};
use std::sync::OnceLock;

use anyhow::{bail, Context, Result};
use regex::Regex;
use serde_json::Value;
use sha2::{Digest, Sha256};

use crate::api::syndication_api::{
    ParsedFeedData, RssDiscoveredLink, RssEnclosureData, RssItemData,
};

fn sha256_hex(input: &str) -> String {
    let mut hasher = Sha256::new();
    hasher.update(input.as_bytes());
    hex::encode(hasher.finalize())
}

fn strip_bom(input: &str) -> &str {
    input.strip_prefix('\u{FEFF}').unwrap_or(input)
}

fn named_entities() -> &'static HashMap<&'static str, &'static str> {
    static MAP: OnceLock<HashMap<&'static str, &'static str>> = OnceLock::new();
    MAP.get_or_init(|| {
        HashMap::from([
            ("amp", "&"),
            ("lt", "<"),
            ("gt", ">"),
            ("quot", "\""),
            ("apos", "'"),
            ("nbsp", " "),
            ("mdash", "—"),
            ("ndash", "–"),
            ("hellip", "…"),
            ("lsquo", "‘"),
            ("rsquo", "’"),
            ("ldquo", "“"),
            ("rdquo", "”"),
            ("copy", "©"),
            ("reg", "®"),
            ("trade", "™"),
            ("bull", "•"),
        ])
    })
}

pub fn decode_html_entities(input: &str) -> String {
    if !input.contains('&') {
        return input.to_string();
    }
    static RE: OnceLock<Regex> = OnceLock::new();
    let re = RE.get_or_init(|| Regex::new(r"&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);").unwrap());
    re.replace_all(input, |caps: &regex::Captures| {
        let token = caps.get(1).map(|m| m.as_str()).unwrap_or("");
        let original = caps.get(0).map(|m| m.as_str()).unwrap_or("");
        if let Some(hex) = token
            .strip_prefix("#x")
            .or_else(|| token.strip_prefix("#X"))
        {
            return u32::from_str_radix(hex, 16)
                .ok()
                .filter(|code| *code > 0 && *code <= 0x10FFFF)
                .and_then(char::from_u32)
                .map(|c| c.to_string())
                .unwrap_or_else(|| original.to_string());
        }
        if let Some(dec) = token.strip_prefix('#') {
            return dec
                .parse::<u32>()
                .ok()
                .filter(|code| *code > 0 && *code <= 0x10FFFF)
                .and_then(char::from_u32)
                .map(|c| c.to_string())
                .unwrap_or_else(|| original.to_string());
        }
        named_entities()
            .get(token)
            .map(|value| (*value).to_string())
            .unwrap_or_else(|| original.to_string())
    })
    .into_owned()
}

pub fn parse_xml_attributes(raw: &str) -> HashMap<String, String> {
    static RE: OnceLock<Regex> = OnceLock::new();
    let re = RE.get_or_init(|| {
        Regex::new(r#"(?i)([a-zA-Z0-9_:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+))"#).unwrap()
    });
    let mut result = HashMap::new();
    for caps in re.captures_iter(raw) {
        let key = caps
            .get(1)
            .map(|m| m.as_str().to_ascii_lowercase())
            .unwrap_or_default();
        let value = caps
            .get(2)
            .or_else(|| caps.get(3))
            .or_else(|| caps.get(4))
            .map(|m| m.as_str())
            .unwrap_or("");
        result.insert(key, decode_html_entities(value));
    }
    result
}

fn days_from_civil(year: i64, month: i64, day: i64) -> i64 {
    let y = year - if month <= 2 { 1 } else { 0 };
    let era = if y >= 0 { y } else { y - 399 } / 400;
    let yoe = y - era * 400;
    let mp = month + if month > 2 { -3 } else { 9 };
    let doy = (153 * mp + 2) / 5 + day - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146097 + doe - 719468
}

fn civil_from_days(days: i64) -> (i64, i64, i64) {
    let z = days + 719468;
    let era = if z >= 0 { z } else { z - 146096 } / 146097;
    let doe = z - era * 146097;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    let y = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let day = doy - (153 * mp + 2) / 5 + 1;
    let month = mp + if mp < 10 { 3 } else { -9 };
    let year = y + if month <= 2 { 1 } else { 0 };
    (year, month, day)
}

#[allow(clippy::too_many_arguments)]
fn utc_millis_from_parts(
    year: i64,
    month: i64,
    day: i64,
    hour: i64,
    minute: i64,
    second: i64,
    millis: i64,
    offset_minutes: i64,
) -> Option<i64> {
    if !(1..=12).contains(&month) || !(1..=31).contains(&day) {
        return None;
    }
    let days = days_from_civil(year, month, day);
    let seconds = days * 86_400 + hour * 3600 + minute * 60 + second - offset_minutes * 60;
    Some(seconds * 1000 + millis)
}

pub fn format_iso_utc_ms(ms: i64) -> String {
    let total_seconds = ms.div_euclid(1000);
    let millis = ms.rem_euclid(1000);
    let days = total_seconds.div_euclid(86_400);
    let rem = total_seconds.rem_euclid(86_400);
    let (year, month, day) = civil_from_days(days);
    let hour = rem / 3600;
    let minute = (rem % 3600) / 60;
    let second = rem % 60;
    format!("{year:04}-{month:02}-{day:02}T{hour:02}:{minute:02}:{second:02}.{millis:03}Z")
}

pub fn parse_feed_date(raw: Option<&str>) -> Option<i64> {
    let raw = raw?.trim();
    if raw.is_empty() {
        return None;
    }
    static ISO: OnceLock<Regex> = OnceLock::new();
    let iso_re = ISO.get_or_init(|| {
        Regex::new(
            r"^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d+))?)?)?(Z|[+-]\d{2}:?\d{2})?$",
        )
        .unwrap()
    });
    if let Some(caps) = iso_re.captures(raw) {
        let parse =
            |i: usize| -> Option<i64> { caps.get(i).and_then(|m| m.as_str().parse::<i64>().ok()) };
        let year = parse(1)?;
        let month = parse(2)?;
        let day = parse(3)?;
        let hour = parse(4).unwrap_or(0);
        let minute = parse(5).unwrap_or(0);
        let second = parse(6).unwrap_or(0);
        let millis = caps
            .get(7)
            .map(|m| {
                let text = m.as_str();
                let frac: String = text.chars().chain(std::iter::repeat('0')).take(3).collect();
                frac.parse::<i64>().unwrap_or(0)
            })
            .unwrap_or(0);
        let offset = caps
            .get(8)
            .map(|m| m.as_str())
            .filter(|tz| *tz != "Z")
            .map(|tz| {
                let sign = if tz.starts_with('-') { -1 } else { 1 };
                let digits = tz[1..].replace(':', "");
                let hh = digits
                    .get(0..2)
                    .and_then(|s| s.parse::<i64>().ok())
                    .unwrap_or(0);
                let mm = digits
                    .get(2..4)
                    .and_then(|s| s.parse::<i64>().ok())
                    .unwrap_or(0);
                sign * (hh * 60 + mm)
            })
            .unwrap_or(0);
        return utc_millis_from_parts(year, month, day, hour, minute, second, millis, offset);
    }

    static RFC: OnceLock<Regex> = OnceLock::new();
    let rfc_re = RFC.get_or_init(|| {
        Regex::new(
            r"(?i)^(?:[A-Za-z]{3,9},\s*)?(\d{1,2})\s+([A-Za-z]{3})\s+(\d{2,4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?(?:\s+([+-]\d{4}|[A-Za-z]{2,5}))?$",
        )
        .unwrap()
    });
    let caps = rfc_re.captures(raw)?;
    let day = caps.get(1)?.as_str().parse::<i64>().ok()?;
    let month = match caps.get(2)?.as_str().to_ascii_lowercase().as_str() {
        "jan" => 1,
        "feb" => 2,
        "mar" => 3,
        "apr" => 4,
        "may" => 5,
        "jun" => 6,
        "jul" => 7,
        "aug" => 8,
        "sep" => 9,
        "oct" => 10,
        "nov" => 11,
        "dec" => 12,
        _ => return None,
    };
    let mut year = caps.get(3)?.as_str().parse::<i64>().ok()?;
    if year < 100 {
        year += if year >= 70 { 1900 } else { 2000 };
    }
    let hour = caps
        .get(4)
        .and_then(|m| m.as_str().parse().ok())
        .unwrap_or(0);
    let minute = caps
        .get(5)
        .and_then(|m| m.as_str().parse().ok())
        .unwrap_or(0);
    let second = caps
        .get(6)
        .and_then(|m| m.as_str().parse().ok())
        .unwrap_or(0);
    let tz = caps
        .get(7)
        .map(|m| m.as_str().to_ascii_uppercase())
        .unwrap_or_else(|| "UTC".to_string());
    let offset = if tz.starts_with('+') || tz.starts_with('-') {
        let sign = if tz.starts_with('-') { -1 } else { 1 };
        let hh = tz
            .get(1..3)
            .and_then(|s| s.parse::<i64>().ok())
            .unwrap_or(0);
        let mm = tz
            .get(3..5)
            .and_then(|s| s.parse::<i64>().ok())
            .unwrap_or(0);
        sign * (hh * 60 + mm)
    } else {
        match tz.as_str() {
            "EST" => -300,
            "EDT" => -240,
            "CST" => -360,
            "CDT" => -300,
            "MST" => -420,
            "MDT" => -360,
            "PST" => -480,
            "PDT" => -420,
            "CET" => 60,
            "CEST" => 120,
            "TRT" => 180,
            _ => 0,
        }
    };
    utc_millis_from_parts(year, month, day, hour, minute, second, 0, offset)
}

fn extract_tag_blocks(xml: &str, tag: &str) -> Vec<String> {
    let escaped = regex::escape(tag);
    let pattern = format!(r"(?is)<{escaped}(?:\s[^>]*)?>([\s\S]*?)</{escaped}>");
    let Ok(re) = Regex::new(&pattern) else {
        return Vec::new();
    };
    re.captures_iter(xml)
        .map(|caps| {
            caps.get(1)
                .map(|m| m.as_str().to_string())
                .unwrap_or_default()
        })
        .collect()
}

fn extract_first_tag_content(xml: &str, tag: &str) -> Option<String> {
    extract_tag_blocks(xml, tag).into_iter().next()
}

fn extract_all_tag_contents(xml: &str, tag: &str) -> Vec<String> {
    extract_tag_blocks(xml, tag)
}

fn unwrap_cdata(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.starts_with("<![CDATA[") && trimmed.ends_with("]]>") && trimmed.len() >= 12 {
        trimmed[9..trimmed.len() - 3].trim().to_string()
    } else {
        decode_html_entities(trimmed)
    }
}

fn clean_text(raw: &str) -> String {
    static WS: OnceLock<Regex> = OnceLock::new();
    let unwrapped = unwrap_cdata(raw);
    WS.get_or_init(|| Regex::new(r"\s+").unwrap())
        .replace_all(&unwrapped, " ")
        .trim()
        .to_string()
}

fn has_scheme(url: &str) -> bool {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"^[A-Za-z][A-Za-z0-9+.-]*:").unwrap())
        .is_match(url)
}

fn normalize_path(path: &str) -> String {
    let leading = path.starts_with('/');
    let mut segments: Vec<&str> = Vec::new();
    for segment in path.split('/') {
        match segment {
            "" | "." => {}
            ".." => {
                segments.pop();
            }
            other => segments.push(other),
        }
    }
    let joined = segments.join("/");
    if leading {
        format!("/{joined}")
    } else {
        joined
    }
}

pub(crate) fn resolve_url(raw: &str, base_url: Option<&str>) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    if has_scheme(trimmed) {
        return Some(trimmed.to_string());
    }
    let Some(base) = base_url.map(str::trim).filter(|b| !b.is_empty()) else {
        return Some(trimmed.to_string());
    };
    if let Some(without_scheme) = trimmed.strip_prefix("//") {
        let scheme = base.split("://").next().unwrap_or("https");
        return Some(format!("{scheme}://{without_scheme}"));
    }
    let (scheme, rest) = match base.split_once("://") {
        Some((scheme, rest)) => (scheme, rest),
        None => return Some(trimmed.to_string()),
    };
    let (authority, base_path) = match rest.find('/') {
        Some(index) => (&rest[..index], &rest[index..]),
        None => (rest, "/"),
    };
    let (base_path, base_query_fragment) = match base_path.find(['?', '#']) {
        Some(index) => (&base_path[..index], &base_path[index..]),
        None => (base_path, ""),
    };
    if trimmed.starts_with('/') {
        return Some(format!("{scheme}://{authority}{trimmed}"));
    }
    if trimmed.starts_with('?') {
        return Some(format!("{scheme}://{authority}{base_path}{trimmed}"));
    }
    if trimmed.starts_with('#') {
        return Some(format!(
            "{scheme}://{authority}{base_path}{base_query_fragment}{trimmed}"
        ));
    }
    let base_dir = match base_path.rfind('/') {
        Some(index) => &base_path[..=index],
        None => "/",
    };
    let (raw_path, suffix) = match trimmed.find(['?', '#']) {
        Some(index) => (&trimmed[..index], &trimmed[index..]),
        None => (trimmed, ""),
    };
    let joined = normalize_path(&format!("{base_dir}{raw_path}"));
    let joined = if joined.starts_with('/') {
        joined
    } else {
        format!("/{joined}")
    };
    Some(format!("{scheme}://{authority}{joined}{suffix}"))
}

fn canonicalize_url(raw: Option<&str>) -> Option<String> {
    let raw = raw?;
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    if !has_scheme(trimmed) {
        return Some(trimmed.to_string());
    }
    let (scheme, rest) = trimmed.split_once("://")?;
    let (authority, path_query) = match rest.find(['/', '?', '#']) {
        Some(index) => (&rest[..index], &rest[index..]),
        None => (rest, "/"),
    };
    let (before_frag, fragment) = match path_query.find('#') {
        Some(index) => (&path_query[..index], &path_query[index..]),
        None => (path_query, ""),
    };
    let (path, query) = match before_frag.find('?') {
        Some(index) => (&before_frag[..index], &before_frag[index + 1..]),
        None => (before_frag, ""),
    };
    let mut path = path.to_string();
    if path.len() > 1 && path.ends_with('/') {
        path.pop();
    }
    let mut kept: Vec<(String, String)> = Vec::new();
    for pair in query.split('&').filter(|p| !p.is_empty()) {
        let (key, value) = match pair.split_once('=') {
            Some((k, v)) => (k, v),
            None => (pair, ""),
        };
        let lower = key.to_ascii_lowercase();
        if lower.starts_with("utm_")
            || matches!(lower.as_str(), "fbclid" | "gclid" | "mc_cid" | "mc_eid")
        {
            continue;
        }
        kept.push((key.to_string(), value.to_string()));
    }
    let mut out = format!(
        "{}://{}",
        scheme.to_ascii_lowercase(),
        authority.to_ascii_lowercase()
    );
    out.push_str(&path);
    if !kept.is_empty() {
        out.push('?');
        out.push_str(
            &kept
                .iter()
                .map(|(k, v)| {
                    if v.is_empty() {
                        k.clone()
                    } else {
                        format!("{k}={v}")
                    }
                })
                .collect::<Vec<_>>()
                .join("&"),
        );
    }
    out.push_str(fragment);
    Some(out)
}

fn item_id(
    feed_id: &str,
    guid: Option<&str>,
    url: Option<&str>,
    title: &str,
    published_at_ms: Option<i64>,
) -> String {
    if let Some(clean_guid) = guid.map(str::trim).filter(|g| !g.is_empty()) {
        return sha256_hex(&format!("guid:{feed_id}|{clean_guid}"))[..24].to_string();
    }
    if let Some(clean_url) = canonicalize_url(url).filter(|u| !u.is_empty()) {
        return sha256_hex(&format!("url:{feed_id}|{clean_url}"))[..24].to_string();
    }
    let date_key = published_at_ms.map(format_iso_utc_ms).unwrap_or_default();
    let normalized_title = title.trim().to_lowercase();
    sha256_hex(&format!("fallback:{feed_id}|{normalized_title}|{date_key}"))[..24].to_string()
}

fn extract_attrs_self_closing(block: &str, regex: &Regex) -> Vec<HashMap<String, String>> {
    regex
        .captures_iter(block)
        .map(|caps| parse_xml_attributes(caps.get(1).map(|m| m.as_str()).unwrap_or("")))
        .collect()
}

fn extract_atom_link(block: &str, base_url: Option<&str>, rel: &str) -> Option<String> {
    static RE: OnceLock<Regex> = OnceLock::new();
    let re = RE.get_or_init(|| Regex::new(r"(?i)<link\b([^>]*)/?>").unwrap());
    let mut fallback = None;
    for attrs in extract_attrs_self_closing(block, re) {
        let Some(href) = attrs
            .get("href")
            .map(|s| s.trim())
            .filter(|h| !h.is_empty())
        else {
            continue;
        };
        let link_rel = attrs
            .get("rel")
            .map(|r| r.trim().to_ascii_lowercase())
            .unwrap_or_else(|| "alternate".to_string());
        if link_rel == rel {
            return resolve_url(href, base_url);
        }
        if fallback.is_none() {
            fallback = resolve_url(href, base_url);
        }
    }
    fallback
}

fn extract_atom_enclosure(block: &str, base_url: Option<&str>) -> Option<RssEnclosureData> {
    static RE: OnceLock<Regex> = OnceLock::new();
    let re = RE.get_or_init(|| Regex::new(r"(?i)<link\b([^>]*)/?>").unwrap());
    for attrs in extract_attrs_self_closing(block, re) {
        if attrs
            .get("rel")
            .map(|r| r.trim().to_ascii_lowercase())
            .as_deref()
            != Some("enclosure")
        {
            continue;
        }
        let href = resolve_url(
            attrs.get("href").map(|s| s.as_str()).unwrap_or(""),
            base_url,
        )?;
        return Some(RssEnclosureData {
            url: href,
            mime_type: attrs
                .get("type")
                .map(|s| s.trim().to_string())
                .filter(|s| !s.is_empty()),
            length_bytes: attrs
                .get("length")
                .and_then(|v| v.trim().parse::<i64>().ok()),
        });
    }
    None
}

fn extract_xml_enclosure(block: &str, base_url: Option<&str>) -> Option<RssEnclosureData> {
    static RE: OnceLock<Regex> = OnceLock::new();
    let re =
        RE.get_or_init(|| Regex::new(r"(?i)<(?:enclosure|media:content)\b([^>]*)/?>").unwrap());
    for attrs in extract_attrs_self_closing(block, re) {
        let raw_url = attrs.get("url").map(|s| s.trim()).unwrap_or("");
        let Some(resolved) = resolve_url(raw_url, base_url) else {
            continue;
        };
        let length = attrs
            .get("length")
            .or_else(|| attrs.get("filesize"))
            .and_then(|v| v.trim().parse::<i64>().ok());
        return Some(RssEnclosureData {
            url: resolved,
            mime_type: attrs
                .get("type")
                .map(|s| s.trim().to_string())
                .filter(|s| !s.is_empty()),
            length_bytes: length,
        });
    }
    None
}

fn extract_atom_categories(block: &str) -> Vec<String> {
    static RE: OnceLock<Regex> = OnceLock::new();
    let re = RE.get_or_init(|| Regex::new(r"(?i)<category\b([^>]*)/?>").unwrap());
    let mut out = Vec::new();
    for attrs in extract_attrs_self_closing(block, re) {
        let label = attrs
            .get("label")
            .or_else(|| attrs.get("term"))
            .map(|s| s.trim())
            .unwrap_or("");
        if !label.is_empty() {
            out.push(label.to_string());
        }
    }
    out
}

fn parse_rss2(xml: &str, feed_id: &str, feed_url: Option<&str>, now_ms: i64) -> ParsedFeedData {
    let channel_block =
        extract_first_tag_content(xml, "channel").unwrap_or_else(|| xml.to_string());
    let items_raw = extract_tag_blocks(&channel_block, "item");
    static ITEM_BLOCK: OnceLock<Regex> = OnceLock::new();
    let item_re = ITEM_BLOCK.get_or_init(|| Regex::new(r"(?is)<item\b[\s\S]*?</item>").unwrap());
    let channel_header = item_re.replace_all(&channel_block, "");
    let fallback_title = feed_url.unwrap_or("RSS Feed");
    let channel_title = clean_text(
        &extract_first_tag_content(&channel_header, "title")
            .unwrap_or_else(|| fallback_title.to_string()),
    );
    let channel_link = resolve_url(
        &clean_text(&extract_first_tag_content(&channel_header, "link").unwrap_or_default()),
        feed_url,
    );
    let channel_desc =
        clean_text(&extract_first_tag_content(&channel_header, "description").unwrap_or_default());
    let mut items = Vec::new();
    let mut seen = HashSet::new();
    for block in items_raw {
        let title = clean_text(
            &extract_first_tag_content(&block, "title").unwrap_or_else(|| "(Untitled)".to_string()),
        );
        let raw_link = clean_text(&extract_first_tag_content(&block, "link").unwrap_or_default());
        let url = resolve_url(&raw_link, feed_url);
        let guid = clean_text(&extract_first_tag_content(&block, "guid").unwrap_or_default());
        let author = clean_text(
            &extract_first_tag_content(&block, "dc:creator")
                .or_else(|| extract_first_tag_content(&block, "author"))
                .or_else(|| extract_first_tag_content(&block, "itunes:author"))
                .unwrap_or_default(),
        );
        let published_at = parse_feed_date(
            extract_first_tag_content(&block, "pubDate")
                .or_else(|| extract_first_tag_content(&block, "dc:date"))
                .as_deref(),
        );
        let description =
            unwrap_cdata(&extract_first_tag_content(&block, "description").unwrap_or_default());
        let content_encoded =
            unwrap_cdata(&extract_first_tag_content(&block, "content:encoded").unwrap_or_default());
        let categories: Vec<String> = extract_all_tag_contents(&block, "category")
            .iter()
            .map(|c| clean_text(c))
            .filter(|c| !c.is_empty())
            .collect();
        let enclosure = extract_xml_enclosure(&block, feed_url);
        let id = item_id(
            feed_id,
            if guid.is_empty() { None } else { Some(&guid) },
            url.as_deref(),
            &title,
            published_at,
        );
        if !seen.insert(id.clone()) {
            continue;
        }
        items.push(RssItemData {
            id,
            feed_id: feed_id.to_string(),
            title,
            guid: if guid.is_empty() { None } else { Some(guid) },
            url,
            author: if author.is_empty() {
                None
            } else {
                Some(author)
            },
            published_at_ms: published_at,
            fetched_at_ms: now_ms,
            summary: description.clone(),
            content_html: if content_encoded.is_empty() {
                description
            } else {
                content_encoded
            },
            content_markdown: String::new(),
            enclosure,
            categories,
        });
    }
    ParsedFeedData {
        format: "rss2".to_string(),
        title: channel_title,
        site_url: channel_link,
        description: if channel_desc.is_empty() {
            None
        } else {
            Some(channel_desc)
        },
        items,
    }
}

fn parse_rdf(xml: &str, feed_id: &str, feed_url: Option<&str>, now_ms: i64) -> ParsedFeedData {
    let channel_block = extract_first_tag_content(xml, "channel").unwrap_or_default();
    let fallback_title = feed_url.unwrap_or("RDF Feed");
    let channel_title = clean_text(
        &extract_first_tag_content(&channel_block, "title")
            .unwrap_or_else(|| fallback_title.to_string()),
    );
    let channel_link = resolve_url(
        &clean_text(&extract_first_tag_content(&channel_block, "link").unwrap_or_default()),
        feed_url,
    );
    let channel_desc =
        clean_text(&extract_first_tag_content(&channel_block, "description").unwrap_or_default());
    let mut items = Vec::new();
    let mut seen = HashSet::new();
    for block in extract_tag_blocks(xml, "item") {
        let title = clean_text(
            &extract_first_tag_content(&block, "title").unwrap_or_else(|| "(Untitled)".to_string()),
        );
        let raw_link = clean_text(&extract_first_tag_content(&block, "link").unwrap_or_default());
        let url = resolve_url(&raw_link, feed_url);
        let author =
            clean_text(&extract_first_tag_content(&block, "dc:creator").unwrap_or_default());
        let published_at = parse_feed_date(
            extract_first_tag_content(&block, "dc:date")
                .or_else(|| extract_first_tag_content(&block, "pubDate"))
                .as_deref(),
        );
        let description =
            unwrap_cdata(&extract_first_tag_content(&block, "description").unwrap_or_default());
        let content_encoded =
            unwrap_cdata(&extract_first_tag_content(&block, "content:encoded").unwrap_or_default());
        let id = item_id(
            feed_id,
            url.as_deref(),
            url.as_deref(),
            &title,
            published_at,
        );
        if !seen.insert(id.clone()) {
            continue;
        }
        items.push(RssItemData {
            id,
            feed_id: feed_id.to_string(),
            title,
            guid: url.clone(),
            url,
            author: if author.is_empty() {
                None
            } else {
                Some(author)
            },
            published_at_ms: published_at,
            fetched_at_ms: now_ms,
            summary: description.clone(),
            content_html: if content_encoded.is_empty() {
                description
            } else {
                content_encoded
            },
            content_markdown: String::new(),
            enclosure: None,
            categories: Vec::new(),
        });
    }
    ParsedFeedData {
        format: "rdf".to_string(),
        title: channel_title,
        site_url: channel_link,
        description: if channel_desc.is_empty() {
            None
        } else {
            Some(channel_desc)
        },
        items,
    }
}

fn parse_atom(xml: &str, feed_id: &str, feed_url: Option<&str>, now_ms: i64) -> ParsedFeedData {
    static ENTRY_BLOCK: OnceLock<Regex> = OnceLock::new();
    let entry_re =
        ENTRY_BLOCK.get_or_init(|| Regex::new(r"(?is)<entry\b[\s\S]*?</entry>").unwrap());
    let feed_header = entry_re.replace_all(xml, "");
    let fallback_title = feed_url.unwrap_or("Atom Feed");
    let feed_title = clean_text(
        &extract_first_tag_content(&feed_header, "title")
            .unwrap_or_else(|| fallback_title.to_string()),
    );
    let feed_site_url = extract_atom_link(&feed_header, feed_url, "alternate");
    let feed_subtitle =
        clean_text(&extract_first_tag_content(&feed_header, "subtitle").unwrap_or_default());
    let mut items = Vec::new();
    let mut seen = HashSet::new();
    for entry in extract_tag_blocks(xml, "entry") {
        let title = clean_text(
            &extract_first_tag_content(&entry, "title").unwrap_or_else(|| "(Untitled)".to_string()),
        );
        let guid = clean_text(&extract_first_tag_content(&entry, "id").unwrap_or_default());
        let url = extract_atom_link(&entry, feed_url, "alternate");
        let author_block = extract_first_tag_content(&entry, "author").unwrap_or_default();
        let author =
            clean_text(&extract_first_tag_content(&author_block, "name").unwrap_or(author_block));
        let published_at = parse_feed_date(
            extract_first_tag_content(&entry, "published")
                .or_else(|| extract_first_tag_content(&entry, "updated"))
                .as_deref(),
        );
        let summary = unwrap_cdata(
            &extract_first_tag_content(&entry, "summary")
                .or_else(|| extract_first_tag_content(&entry, "media:description"))
                .unwrap_or_default(),
        );
        let content =
            unwrap_cdata(&extract_first_tag_content(&entry, "content").unwrap_or_default());
        let enclosure = extract_atom_enclosure(&entry, feed_url)
            .or_else(|| extract_xml_enclosure(&entry, feed_url));
        let categories = extract_atom_categories(&entry);
        let id = item_id(
            feed_id,
            if guid.is_empty() { None } else { Some(&guid) },
            url.as_deref(),
            &title,
            published_at,
        );
        if !seen.insert(id.clone()) {
            continue;
        }
        items.push(RssItemData {
            id,
            feed_id: feed_id.to_string(),
            title,
            guid: if guid.is_empty() { None } else { Some(guid) },
            url,
            author: if author.is_empty() {
                None
            } else {
                Some(author)
            },
            published_at_ms: published_at,
            fetched_at_ms: now_ms,
            summary: summary.clone(),
            content_html: if content.is_empty() { summary } else { content },
            content_markdown: String::new(),
            enclosure,
            categories,
        });
    }
    ParsedFeedData {
        format: "atom".to_string(),
        title: feed_title,
        site_url: feed_site_url,
        description: if feed_subtitle.is_empty() {
            None
        } else {
            Some(feed_subtitle)
        },
        items,
    }
}

fn parse_json_feed(
    raw: &str,
    feed_id: &str,
    feed_url: Option<&str>,
    now_ms: i64,
) -> Result<ParsedFeedData> {
    let decoded: Value = serde_json::from_str(raw).context("Invalid JSON Feed root")?;
    let Some(object) = decoded.as_object() else {
        bail!("Invalid JSON Feed root");
    };
    let str_field = |value: Option<&Value>| -> Option<String> {
        value.and_then(|v| v.as_str()).map(|s| s.trim().to_string())
    };
    let title = str_field(object.get("title"))
        .filter(|s| !s.is_empty())
        .or_else(|| feed_url.map(|s| s.to_string()))
        .unwrap_or_else(|| "JSON Feed".to_string());
    let site_url = str_field(object.get("home_page_url")).filter(|s| !s.is_empty());
    let description = str_field(object.get("description")).filter(|s| !s.is_empty());
    let raw_items = object
        .get("items")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let mut items = Vec::new();
    let mut seen = HashSet::new();
    for raw_item in raw_items {
        let Some(item_obj) = raw_item.as_object() else {
            continue;
        };
        let guid = str_field(item_obj.get("id")).filter(|s| !s.is_empty());
        let url = str_field(item_obj.get("url"))
            .filter(|s| !s.is_empty())
            .or_else(|| str_field(item_obj.get("external_url")).filter(|s| !s.is_empty()));
        let item_title = str_field(item_obj.get("title"))
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| "(Untitled)".to_string());
        let published_at = parse_feed_date(
            str_field(item_obj.get("date_published"))
                .or_else(|| str_field(item_obj.get("date_modified")))
                .as_deref(),
        );
        let mut author = None;
        if let Some(authors) = item_obj.get("authors").and_then(|v| v.as_array()) {
            if let Some(first) = authors.first().and_then(|v| v.as_object()) {
                author = str_field(first.get("name")).filter(|s| !s.is_empty());
            }
        }
        if author.is_none() {
            if let Some(author_obj) = item_obj.get("author").and_then(|v| v.as_object()) {
                author = str_field(author_obj.get("name")).filter(|s| !s.is_empty());
            }
        }
        let html = str_field(item_obj.get("content_html")).unwrap_or_default();
        let text = str_field(item_obj.get("content_text")).unwrap_or_default();
        let summary = str_field(item_obj.get("summary")).unwrap_or_default();
        let mut enclosure = None;
        if let Some(attachments) = item_obj.get("attachments").and_then(|v| v.as_array()) {
            for attachment in attachments {
                let Some(att) = attachment.as_object() else {
                    continue;
                };
                if let Some(att_url) = str_field(att.get("url")).filter(|s| !s.is_empty()) {
                    enclosure = Some(RssEnclosureData {
                        url: att_url,
                        mime_type: str_field(att.get("mime_type")).filter(|s| !s.is_empty()),
                        length_bytes: att.get("size_in_bytes").and_then(|v| v.as_i64()),
                    });
                    break;
                }
            }
        }
        let categories: Vec<String> = item_obj
            .get("tags")
            .and_then(|v| v.as_array())
            .map(|tags| {
                tags.iter()
                    .filter_map(|t| t.as_str())
                    .map(|t| t.trim().to_string())
                    .filter(|t| !t.is_empty())
                    .collect()
            })
            .unwrap_or_default();
        let id = item_id(
            feed_id,
            guid.as_deref(),
            url.as_deref(),
            &item_title,
            published_at,
        );
        if !seen.insert(id.clone()) {
            continue;
        }
        let summary_text = if summary.is_empty() {
            text.clone()
        } else {
            summary
        };
        items.push(RssItemData {
            id,
            feed_id: feed_id.to_string(),
            title: item_title,
            guid,
            url,
            author,
            published_at_ms: published_at,
            fetched_at_ms: now_ms,
            summary: summary_text,
            content_markdown: if html.is_empty() { text } else { String::new() },
            content_html: html,
            enclosure,
            categories,
        });
    }
    Ok(ParsedFeedData {
        format: "json".to_string(),
        title,
        site_url,
        description,
        items,
    })
}

pub fn parse_feed(
    raw: &str,
    feed_id: &str,
    feed_url: Option<&str>,
    now_ms: i64,
) -> Result<ParsedFeedData> {
    let trimmed = strip_bom(raw).trim();
    if trimmed.is_empty() {
        bail!("Empty feed payload");
    }
    if trimmed.starts_with('{') {
        return parse_json_feed(trimmed, feed_id, feed_url, now_ms);
    }
    let head_len = trimmed.len().min(600);
    let head = &trimmed[..head_len];
    let lower_head = head.to_lowercase();
    let feed_url = feed_url.map(str::trim).filter(|u| !u.is_empty());
    if lower_head.contains("<feed")
        && (lower_head.contains("http://www.w3.org/2005/atom") || !lower_head.contains("<rss"))
    {
        return Ok(parse_atom(trimmed, feed_id, feed_url, now_ms));
    }
    if lower_head.contains("<rdf:rdf")
        || (!lower_head.contains("<rss") && lower_head.contains("purl.org/rss/1.0/"))
    {
        return Ok(parse_rdf(trimmed, feed_id, feed_url, now_ms));
    }
    if lower_head.contains("<rss") || lower_head.contains("<channel") {
        return Ok(parse_rss2(trimmed, feed_id, feed_url, now_ms));
    }
    bail!("Unrecognized feed format")
}

pub fn discover_feeds_from_html(html: &str, page_url: &str) -> Vec<RssDiscoveredLink> {
    let mut results = Vec::new();
    let mut seen = HashSet::new();
    let base_url = page_url.trim();
    if has_scheme(base_url) {
        if let Some((scheme, rest)) = base_url.split_once("://") {
            let authority = rest.split('/').next().unwrap_or(rest);
            let host = authority.split(':').next().unwrap_or(authority);
            if host.ends_with("youtube.com") || host == "youtu.be" {
                let segments: Vec<&str> = base_url
                    .split('?')
                    .next()
                    .unwrap_or("")
                    .split('/')
                    .filter(|s| !s.is_empty())
                    .collect();
                // segments includes scheme "https:" as first; find "channel".
                if let Some(index) = segments.iter().position(|s| *s == "channel") {
                    if let Some(channel_id) = segments.get(index + 1) {
                        let yt_url = format!(
                            "https://www.youtube.com/feeds/videos.xml?channel_id={channel_id}"
                        );
                        if seen.insert(yt_url.clone()) {
                            results.push(RssDiscoveredLink {
                                url: yt_url,
                                mime_type: "application/atom+xml".to_string(),
                                title: Some("YouTube Channel Feed".to_string()),
                            });
                        }
                    }
                }
            }
            let _ = scheme;
        }
    }
    static LINK: OnceLock<Regex> = OnceLock::new();
    let link_re = LINK.get_or_init(|| Regex::new(r"(?i)<link\b([^>]*)/?>").unwrap());
    for caps in link_re.captures_iter(html) {
        let attrs = parse_xml_attributes(caps.get(1).map(|m| m.as_str()).unwrap_or(""));
        let rel = attrs
            .get("rel")
            .map(|s| s.to_lowercase())
            .unwrap_or_default();
        if !rel.split_whitespace().any(|part| part == "alternate") {
            continue;
        }
        let mime = attrs
            .get("type")
            .map(|s| s.to_lowercase().trim().to_string())
            .unwrap_or_default();
        let is_feed_type = matches!(
            mime.as_str(),
            "application/rss+xml"
                | "application/atom+xml"
                | "application/feed+json"
                | "application/json"
                | "text/xml"
                | "application/xml"
        );
        if !is_feed_type {
            continue;
        }
        let Some(href) = attrs
            .get("href")
            .map(|s| s.trim())
            .filter(|h| !h.is_empty())
        else {
            continue;
        };
        let Some(resolved) = resolve_url(href, Some(page_url)) else {
            continue;
        };
        if !seen.insert(resolved.clone()) {
            continue;
        }
        let title = attrs
            .get("title")
            .map(|s| s.trim())
            .filter(|s| !s.is_empty())
            .map(decode_html_entities);
        results.push(RssDiscoveredLink {
            url: resolved,
            mime_type: mime,
            title,
        });
    }
    results
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_rss2_rdf_atom_and_json() {
        let rss = r#"<?xml version="1.0"?><rss version="2.0" xmlns:content="http://purl.org/rss/1.0/modules/content/" xmlns:dc="http://purl.org/dc/elements/1.1/"><channel><title>Hukuk &amp; Teknoloji</title><link>https://example.org</link><description>Haftalık</description><item><title><![CDATA[Karar]]></title><link>https://example.org/p?utm_source=rss&amp;id=42</link><guid isPermaLink="false">aym-42</guid><dc:creator>Melih</dc:creator><pubDate>Mon, 28 Dec 2026 09:30:00 +0300</pubDate><category>Hukuk</category><description><![CDATA[<p>Özet</p>]]></description><content:encoded><![CDATA[<h2>Detay</h2>]]></content:encoded><enclosure url="https://cdn.example.org/ep.mp3" length="123" type="audio/mpeg"/></item><item><title>Dup</title><guid>aym-42</guid></item></channel></rss>"#;
        let parsed =
            parse_feed(rss, "feed-1", Some("https://example.org/rss.xml"), 123456).unwrap();
        assert_eq!(parsed.format, "rss2");
        assert_eq!(parsed.title, "Hukuk & Teknoloji");
        assert_eq!(parsed.items.len(), 1);
        let item = &parsed.items[0];
        assert_eq!(item.title, "Karar");
        assert_eq!(item.author.as_deref(), Some("Melih"));
        assert_eq!(item.published_at_ms, Some(1798439400000));
        assert_eq!(item.enclosure.as_ref().unwrap().length_bytes, Some(123));

        let json = r#"{"version":"https://jsonfeed.org/version/1.1","title":"Dev","home_page_url":"https://dev.example","items":[{"id":"json-1","url":"https://dev.example/1","title":"Local","content_html":"<p>Win</p>","date_published":"2026-12-28T05:00:00Z","authors":[{"name":"Melih"}],"tags":["rust"]}]}"#;
        let parsed = parse_feed(json, "json-feed", None, 100).unwrap();
        assert_eq!(parsed.format, "json");
        assert_eq!(parsed.items[0].author.as_deref(), Some("Melih"));
        assert_eq!(parsed.items[0].categories, vec!["rust"]);
    }

    #[test]
    fn discovery_matches_youtube_and_html_links() {
        let html = r#"<link rel="alternate" type="application/rss+xml" title="Blog" href="/feed.xml"/><link href="https://example.org/atom.xml" type="application/atom+xml" rel="alternate"/>"#;
        let links = discover_feeds_from_html(html, "https://example.org/blog/index.html");
        assert_eq!(links.len(), 2);
        assert_eq!(links[0].url, "https://example.org/feed.xml");
        assert_eq!(links[0].title.as_deref(), Some("Blog"));
        let yt = discover_feeds_from_html("", "https://www.youtube.com/channel/UC123");
        assert_eq!(
            yt[0].url,
            "https://www.youtube.com/feeds/videos.xml?channel_id=UC123"
        );
    }
}
