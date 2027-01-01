use std::sync::OnceLock;

use regex::Regex;

use crate::feeds::parser::{decode_html_entities, parse_xml_attributes, resolve_url};

fn strip_non_content_tags(html: &str) -> String {
    static COMMENT: OnceLock<Regex> = OnceLock::new();
    static TAGS: OnceLock<[Regex; 6]> = OnceLock::new();
    let mut s = COMMENT
        .get_or_init(|| Regex::new(r"(?s)<!--[\s\S]*?-->").unwrap())
        .replace_all(html, "")
        .into_owned();
    let tags = TAGS.get_or_init(|| {
        ["script", "style", "noscript", "svg", "iframe", "head"]
            .map(|tag| Regex::new(&format!(r"(?is)<{tag}\b[\s\S]*?</{tag}>")).unwrap())
    });
    for re in tags {
        s = re.replace_all(&s, "").into_owned();
    }
    s
}

fn strip_tags(input: &str) -> String {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"<[^>]+>").unwrap())
        .replace_all(input, "")
        .into_owned()
}

fn plain_text_length(html: &str) -> usize {
    static WS: OnceLock<Regex> = OnceLock::new();
    WS.get_or_init(|| Regex::new(r"\s+").unwrap())
        .replace_all(strip_tags(html).trim(), " ")
        .trim()
        .encode_utf16()
        .count()
}

fn strip_boilerplate(html: &str) -> String {
    static TAGS: OnceLock<[Regex; 5]> = OnceLock::new();
    let mut s = strip_non_content_tags(html);
    let tags = TAGS.get_or_init(|| {
        ["nav", "header", "footer", "aside", "form"]
            .map(|tag| Regex::new(&format!(r"(?is)<{tag}\b[\s\S]*?</{tag}>")).unwrap())
    });
    for re in tags {
        s = re.replace_all(&s, "").into_owned();
    }
    s
}

fn pick_best_tag_block(html: &str, tag: &str) -> Option<String> {
    static ARTICLE: OnceLock<Regex> = OnceLock::new();
    static MAIN: OnceLock<Regex> = OnceLock::new();
    let re = if tag == "article" {
        ARTICLE.get_or_init(|| Regex::new(r"(?is)<article\b[^>]*>([\s\S]*?)</article>").unwrap())
    } else {
        MAIN.get_or_init(|| Regex::new(r"(?is)<main\b[^>]*>([\s\S]*?)</main>").unwrap())
    };
    let mut best: Option<String> = None;
    let mut best_len = 0;
    for caps in re.captures_iter(html) {
        let inner = caps.get(1).map(|m| m.as_str()).unwrap_or("");
        let len = plain_text_length(inner);
        if len > best_len {
            best_len = len;
            best = Some(inner.to_string());
        }
    }
    best
}

fn is_negative_class_or_id(attrs: &str) -> bool {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r"(?i)\b(sidebar|comment|footer|header|nav|menu|breadcrumb|related|share|social|cookie|banner|advert|promo)\b").unwrap()
    })
    .is_match(attrs)
}

fn score_candidate(html: &str) -> i64 {
    let text_len = plain_text_length(html) as i64;
    static P_RE: OnceLock<Regex> = OnceLock::new();
    let p_count = P_RE
        .get_or_init(|| Regex::new(r"(?i)<p\b").unwrap())
        .find_iter(html)
        .count() as i64;
    static A_RE: OnceLock<Regex> = OnceLock::new();
    let link_len: i64 = A_RE
        .get_or_init(|| Regex::new(r"(?is)<a\b[^>]*>([\s\S]*?)</a>").unwrap())
        .captures_iter(html)
        .map(|caps| plain_text_length(caps.get(1).map(|m| m.as_str()).unwrap_or("")) as i64)
        .sum();
    let penalty = if text_len > 0 && link_len * 2 > text_len {
        500
    } else {
        0
    };
    text_len + p_count * 40 - penalty
}

pub fn extract_main_content_html(full_page_html: &str) -> String {
    if full_page_html.trim().is_empty() {
        return String::new();
    }
    let mut cleaned = strip_boilerplate(full_page_html);
    if let Some(article) = pick_best_tag_block(&cleaned, "article") {
        if plain_text_length(&article) >= 120 {
            return article.trim().to_string();
        }
    }
    if let Some(main) = pick_best_tag_block(&cleaned, "main") {
        if plain_text_length(&main) >= 120 {
            return main.trim().to_string();
        }
    }
    static BODY: OnceLock<Regex> = OnceLock::new();
    if let Some(caps) = BODY
        .get_or_init(|| Regex::new(r"(?is)<body\b[^>]*>([\s\S]*?)</body>").unwrap())
        .captures(&cleaned)
    {
        cleaned = caps
            .get(1)
            .map(|m| m.as_str().to_string())
            .unwrap_or(cleaned);
    }
    let mut candidates: Vec<String> = Vec::new();
    static CANDIDATE_RES: OnceLock<[Regex; 2]> = OnceLock::new();
    let candidate_res = CANDIDATE_RES.get_or_init(|| {
        ["section", "div"]
            .map(|tag| Regex::new(&format!(r"(?is)<{tag}\b([^>]*)>([\s\S]*?)</{tag}>")).unwrap())
    });
    static P_TAG: OnceLock<Regex> = OnceLock::new();
    let has_p = P_TAG.get_or_init(|| Regex::new(r"(?i)<p\b").unwrap());
    for re in candidate_res {
        for caps in re.captures_iter(&cleaned) {
            let attrs = caps.get(1).map(|m| m.as_str()).unwrap_or("").to_lowercase();
            if is_negative_class_or_id(&attrs) {
                continue;
            }
            let inner = caps.get(2).map(|m| m.as_str()).unwrap_or("");
            if plain_text_length(inner) >= 160 && has_p.is_match(inner) {
                candidates.push(inner.to_string());
            }
        }
    }
    if !candidates.is_empty() {
        candidates.sort_by_key(|candidate| std::cmp::Reverse(score_candidate(candidate)));
        return candidates[0].trim().to_string();
    }
    cleaned.trim().to_string()
}

fn extract_code_language(class_attr: &str) -> String {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(?:language-|lang-)([a-zA-Z0-9_+-]+)").unwrap())
        .captures(class_attr)
        .and_then(|caps| caps.get(1).map(|m| m.as_str().to_string()))
        .unwrap_or_default()
}

fn resolve_or_raw(raw: &str, base_url: Option<&str>) -> String {
    resolve_url(raw, base_url).unwrap_or_else(|| raw.to_string())
}

fn convert_list(inner_html: &str, ordered: bool, base_url: Option<&str>) -> String {
    static LI: OnceLock<Regex> = OnceLock::new();
    let li_re = LI.get_or_init(|| Regex::new(r"(?is)<li\b[^>]*>([\s\S]*?)</li>").unwrap());
    static WS: OnceLock<Regex> = OnceLock::new();
    let ws = WS.get_or_init(|| Regex::new(r"\s+").unwrap());
    let mut lines = Vec::new();
    let mut index = 1;
    for caps in li_re.captures_iter(inner_html) {
        let inner = caps.get(1).map(|m| m.as_str()).unwrap_or("");
        let converted = inline_to_markdown(inner, base_url);
        let text = decode_html_entities(&strip_tags(&converted));
        let text = ws.replace_all(&text, " ").trim().to_string();
        if text.is_empty() {
            continue;
        }
        if ordered {
            lines.push(format!("{index}. {text}"));
            index += 1;
        } else {
            lines.push(format!("- {text}"));
        }
    }
    lines.join("\n")
}

fn convert_table(table_html: &str, base_url: Option<&str>) -> String {
    static TR: OnceLock<Regex> = OnceLock::new();
    let tr_re = TR.get_or_init(|| Regex::new(r"(?is)<tr\b[^>]*>([\s\S]*?)</tr>").unwrap());
    static CELL: OnceLock<Regex> = OnceLock::new();
    let cell_re =
        CELL.get_or_init(|| Regex::new(r"(?is)<t[hd]\b[^>]*>([\s\S]*?)</t[hd]>").unwrap());
    static WS: OnceLock<Regex> = OnceLock::new();
    let ws = WS.get_or_init(|| Regex::new(r"\s+").unwrap());
    let mut rows: Vec<Vec<String>> = Vec::new();
    for row in tr_re.captures_iter(table_html) {
        let row_inner = row.get(1).map(|m| m.as_str()).unwrap_or("");
        let mut cells = Vec::new();
        for cell in cell_re.captures_iter(row_inner) {
            let inner = cell.get(1).map(|m| m.as_str()).unwrap_or("");
            let converted = inline_to_markdown(inner, base_url);
            let text = decode_html_entities(&strip_tags(&converted));
            let cleaned = ws
                .replace_all(&text, " ")
                .replace('|', "\\|")
                .trim()
                .to_string();
            cells.push(cleaned);
        }
        if !cells.is_empty() {
            rows.push(cells);
        }
    }
    if rows.is_empty() {
        return String::new();
    }
    let col_count = rows.iter().map(Vec::len).max().unwrap_or(0);
    let mut out = String::new();
    for (i, row) in rows.iter().enumerate() {
        let padded: Vec<&str> = (0..col_count)
            .map(|c| row.get(c).map(String::as_str).unwrap_or(""))
            .collect();
        out.push_str(&format!("| {} |\n", padded.join(" | ")));
        if i == 0 {
            out.push_str(&format!("| {} |\n", vec!["---"; col_count].join(" | ")));
        }
    }
    out.trim().to_string()
}

fn inline_to_markdown(fragment: &str, base_url: Option<&str>) -> String {
    let mut s = fragment.to_string();

    static IMG: OnceLock<Regex> = OnceLock::new();
    s = IMG
        .get_or_init(|| Regex::new(r"(?is)<img\b([^>]*)/?>").unwrap())
        .replace_all(&s, |caps: &regex::Captures| {
            let attrs = parse_xml_attributes(caps.get(1).map(|m| m.as_str()).unwrap_or(""));
            let src = attrs
                .get("src")
                .or_else(|| attrs.get("data-src"))
                .map(|s| s.trim())
                .unwrap_or("");
            if src.is_empty() || src.starts_with("data:") {
                return String::new();
            }
            let resolved = resolve_or_raw(src, base_url);
            let alt = attrs
                .get("alt")
                .map(|s| s.replace('\n', " ").trim().to_string())
                .unwrap_or_default();
            format!("![{alt}]({resolved})")
        })
        .into_owned();

    static LINK: OnceLock<Regex> = OnceLock::new();
    let link_re = LINK.get_or_init(|| Regex::new(r"(?is)<a\b([^>]*)>([\s\S]*?)</a>").unwrap());
    static WS: OnceLock<Regex> = OnceLock::new();
    let ws = WS.get_or_init(|| Regex::new(r"\s+").unwrap());
    s = link_re
        .replace_all(&s, |caps: &regex::Captures| {
            let attrs = parse_xml_attributes(caps.get(1).map(|m| m.as_str()).unwrap_or(""));
            let href = attrs.get("href").map(|s| s.trim()).unwrap_or("");
            let inner = caps.get(2).map(|m| m.as_str()).unwrap_or("");
            let label = ws
                .replace_all(&inline_to_markdown(inner, base_url), " ")
                .trim()
                .to_string();
            if href.is_empty() || href.starts_with("javascript:") {
                return label;
            }
            let resolved = resolve_or_raw(href, base_url);
            if label.is_empty() {
                resolved
            } else {
                format!("[{label}]({resolved})")
            }
        })
        .into_owned();

    static CODE: OnceLock<Regex> = OnceLock::new();
    s = CODE
        .get_or_init(|| Regex::new(r"(?is)<code\b[^>]*>([\s\S]*?)</code>").unwrap())
        .replace_all(&s, |caps: &regex::Captures| {
            let inner = caps.get(1).map(|m| m.as_str()).unwrap_or("");
            let inner = decode_html_entities(&strip_tags(inner));
            let inner = inner.trim();
            if inner.is_empty() {
                String::new()
            } else {
                format!("`{inner}`")
            }
        })
        .into_owned();

    static BOLD: OnceLock<Regex> = OnceLock::new();
    s = BOLD
        .get_or_init(|| Regex::new(r"(?is)<(?:strong|b)\b[^>]*>([\s\S]*?)</(?:strong|b)>").unwrap())
        .replace_all(&s, |caps: &regex::Captures| {
            let inner = caps.get(1).map(|m| m.as_str()).unwrap_or("");
            let inner = strip_tags(inner).trim().to_string();
            if inner.is_empty() {
                String::new()
            } else {
                format!("**{inner}**")
            }
        })
        .into_owned();

    static ITALIC: OnceLock<Regex> = OnceLock::new();
    s = ITALIC
        .get_or_init(|| Regex::new(r"(?is)<(?:em|i)\b[^>]*>([\s\S]*?)</(?:em|i)>").unwrap())
        .replace_all(&s, |caps: &regex::Captures| {
            let inner = caps.get(1).map(|m| m.as_str()).unwrap_or("");
            let inner = strip_tags(inner).trim().to_string();
            if inner.is_empty() {
                String::new()
            } else {
                format!("*{inner}*")
            }
        })
        .into_owned();

    static DEL: OnceLock<Regex> = OnceLock::new();
    s = DEL
        .get_or_init(|| {
            Regex::new(r"(?is)<(?:del|s|strike)\b[^>]*>([\s\S]*?)</(?:del|s|strike)>").unwrap()
        })
        .replace_all(&s, |caps: &regex::Captures| {
            let inner = caps.get(1).map(|m| m.as_str()).unwrap_or("");
            let inner = strip_tags(inner).trim().to_string();
            if inner.is_empty() {
                String::new()
            } else {
                format!("~~{inner}~~")
            }
        })
        .into_owned();

    s
}

pub fn html_to_markdown(html: &str, base_url: Option<&str>) -> String {
    if html.trim().is_empty() {
        return String::new();
    }
    let mut text = strip_non_content_tags(html);
    let mut code_blocks: Vec<String> = Vec::new();

    static PRE: OnceLock<Regex> = OnceLock::new();
    text = PRE
        .get_or_init(|| {
            Regex::new(r"(?is)<pre\b[^>]*>\s*(?:<code\b([^>]*)>)?([\s\S]*?)(?:</code>)?\s*</pre>")
                .unwrap()
        })
        .replace_all(&text, |caps: &regex::Captures| {
            let attrs = parse_xml_attributes(caps.get(1).map(|m| m.as_str()).unwrap_or(""));
            let lang = extract_code_language(attrs.get("class").map(String::as_str).unwrap_or(""));
            let raw_code =
                decode_html_entities(&strip_tags(caps.get(2).map(|m| m.as_str()).unwrap_or("")))
                    .trim_end()
                    .to_string();
            let index = code_blocks.len();
            code_blocks.push(format!("\n\n```{lang}\n{raw_code}\n```\n\n"));
            format!("\n\n@@LOCUS_CODE_BLOCK_{index}@@\n\n")
        })
        .into_owned();

    static TABLE: OnceLock<Regex> = OnceLock::new();
    text = TABLE
        .get_or_init(|| Regex::new(r"(?is)<table\b[^>]*>([\s\S]*?)</table>").unwrap())
        .replace_all(&text, |caps: &regex::Captures| {
            let inner = caps.get(1).map(|m| m.as_str()).unwrap_or("");
            format!("\n\n{}\n\n", convert_table(inner, base_url))
        })
        .into_owned();

    static QUOTE: OnceLock<Regex> = OnceLock::new();
    text = QUOTE
        .get_or_init(|| Regex::new(r"(?is)<blockquote\b[^>]*>([\s\S]*?)</blockquote>").unwrap())
        .replace_all(&text, |caps: &regex::Captures| {
            let inner = html_to_markdown(caps.get(1).map(|m| m.as_str()).unwrap_or(""), base_url)
                .trim()
                .to_string();
            if inner.is_empty() {
                return String::new();
            }
            let quoted = inner
                .split('\n')
                .map(|line| {
                    if line.trim().is_empty() {
                        ">".to_string()
                    } else {
                        format!("> {line}")
                    }
                })
                .collect::<Vec<_>>()
                .join("\n");
            format!("\n\n{quoted}\n\n")
        })
        .into_owned();

    static HEADING_RES: OnceLock<[Regex; 6]> = OnceLock::new();
    let heading_res = HEADING_RES.get_or_init(|| {
        std::array::from_fn(|i| {
            let level = i + 1;
            Regex::new(&format!(r"(?is)<h{level}\b[^>]*>([\s\S]*?)</h{level}>")).unwrap()
        })
    });
    for (i, re) in heading_res.iter().enumerate() {
        let level = i + 1;
        text = re
            .replace_all(&text, |caps: &regex::Captures| {
                let inner =
                    inline_to_markdown(caps.get(1).map(|m| m.as_str()).unwrap_or(""), base_url)
                        .trim()
                        .to_string();
                if inner.is_empty() {
                    return String::new();
                }
                format!("\n\n{} {inner}\n\n", "#".repeat(level))
            })
            .into_owned();
    }

    static OL: OnceLock<Regex> = OnceLock::new();
    text = OL
        .get_or_init(|| Regex::new(r"(?is)<ol\b[^>]*>([\s\S]*?)</ol>").unwrap())
        .replace_all(&text, |caps: &regex::Captures| {
            let inner = caps.get(1).map(|m| m.as_str()).unwrap_or("");
            format!("\n\n{}\n\n", convert_list(inner, true, base_url))
        })
        .into_owned();

    static UL: OnceLock<Regex> = OnceLock::new();
    text = UL
        .get_or_init(|| Regex::new(r"(?is)<ul\b[^>]*>([\s\S]*?)</ul>").unwrap())
        .replace_all(&text, |caps: &regex::Captures| {
            let inner = caps.get(1).map(|m| m.as_str()).unwrap_or("");
            format!("\n\n{}\n\n", convert_list(inner, false, base_url))
        })
        .into_owned();

    static HR: OnceLock<Regex> = OnceLock::new();
    text = HR
        .get_or_init(|| Regex::new(r"(?is)<hr\b[^>]*/?>").unwrap())
        .replace_all(&text, "\n\n---\n\n")
        .into_owned();

    static BR: OnceLock<Regex> = OnceLock::new();
    text = BR
        .get_or_init(|| Regex::new(r"(?is)<br\b[^>]*/?>").unwrap())
        .replace_all(&text, "\n")
        .into_owned();

    static P: OnceLock<Regex> = OnceLock::new();
    text = P
        .get_or_init(|| Regex::new(r"(?is)<p\b[^>]*>([\s\S]*?)</p>").unwrap())
        .replace_all(&text, |caps: &regex::Captures| {
            let inner = inline_to_markdown(caps.get(1).map(|m| m.as_str()).unwrap_or(""), base_url)
                .trim()
                .to_string();
            if inner.is_empty() {
                String::new()
            } else {
                format!("\n\n{inner}\n\n")
            }
        })
        .into_owned();

    text = inline_to_markdown(&text, base_url);
    static WRAPPER: OnceLock<Regex> = OnceLock::new();
    text = WRAPPER
        .get_or_init(|| {
            Regex::new(
                r"(?is)</?(?:div|section|article|main|figure|figcaption|span|header|footer)\b[^>]*>",
            )
            .unwrap()
        })
        .replace_all(&text, "\n")
        .into_owned();
    text = strip_tags(&text);
    text = decode_html_entities(&text);

    for (i, block) in code_blocks.iter().enumerate() {
        text = text.replace(&format!("@@LOCUS_CODE_BLOCK_{i}@@"), block);
    }

    let normalized = text.replace("\r\n", "\n").replace('\r', "\n");
    let lines: Vec<String> = normalized
        .split('\n')
        .map(|line| line.trim_end().to_string())
        .collect();
    let joined = lines.join("\n");
    static MULTI: OnceLock<Regex> = OnceLock::new();
    MULTI
        .get_or_init(|| Regex::new(r"\n{3,}").unwrap())
        .replace_all(joined.trim(), "\n\n")
        .trim()
        .to_string()
}

pub fn extract_markdown_from_page(full_page_html: &str, base_url: Option<&str>) -> String {
    let main_html = extract_main_content_html(full_page_html);
    html_to_markdown(&main_html, base_url)
}

/// Pre-compiles the static HTML/Markdown regex set so the first feed or
/// Readability conversion on the UI path does not pay regex compilation cost.
pub fn warm_up() {
    let _ = extract_main_content_html("<article><p>x</p></article>");
    let _ = html_to_markdown(
        "<p>x</p><table><tr><td>x</td></tr></table><ul><li>x</li></ul>",
        None,
    );
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn extracts_article_and_converts_markdown() {
        let html = r#"<!doctype html><html><head><title>Ignored</title><style>.ad{display:none}</style></head><body><nav><a href="/">Home</a></nav><article><h1>Başlık</h1><p>Bu makalede <strong>temel haklar</strong> ve <em>ölçülülük</em> ilkesi 2026&rsquo;da arttı.</p><blockquote><p>Hukuk devleti öngörülebilirliği gerektirir.</p></blockquote><ul><li>Birinci <a href="/kaynak">kaynak</a></li><li>İkinci madde</li></ul><pre><code class="language-dart">final x = 42;</code></pre><table><tr><th>İlke</th><th>Durum</th></tr><tr><td>Ölçülülük</td><td>Aktif</td></tr></table><p><img src="/img/diagram.png" alt="Şema"/></p></article><footer>Copyright</footer><script>alert("noise")</script></body></html>"#;
        let md = extract_markdown_from_page(html, Some("https://example.org/articles/1"));
        assert!(md.contains("# Başlık"));
        assert!(md.contains("**temel haklar**"));
        assert!(md.contains("*ölçülülük*"));
        assert!(md.contains("2026’da"));
        assert!(md.contains("> Hukuk devleti öngörülebilirliği gerektirir."));
        assert!(md.contains("- Birinci [kaynak](https://example.org/kaynak)"));
        assert!(md.contains("```dart\nfinal x = 42;\n```"));
        assert!(md.contains("| İlke | Durum |"));
        assert!(md.contains("![Şema](https://example.org/img/diagram.png)"));
        assert!(!md.contains("Copyright"));
        assert!(!md.contains("alert"));
    }
}
