use anyhow::{bail, Result};
use regex::{Regex, RegexBuilder};
use rusqlite::params_from_iter;
use std::collections::{BTreeMap, HashMap, HashSet};
use std::time::{Duration, Instant};

use crate::api::note_api::{
    BacklinkEntry, OutgoingLinkEntry, ParsedNote, PropertySummary, QuickSwitchEntry, SearchHit,
    SearchResults, SearchSpan, TagCount, UnlinkedMentionEntry,
};
use crate::api::note_api::{HeadingInfo, OutlineEntry, RelationOrigin};
use crate::doc::parser;
use crate::index::fold::{fold_text, fold_with_map, folded_range_to_original};
use crate::index::store::IndexStore;
use crate::vault::paths::{normalize_key, normalize_rel_path};
use crate::vault::store::get_vault;

fn with_index<T>(vault_id: &str, f: impl FnOnce(&mut IndexStore) -> Result<T>) -> Result<T> {
    let vault = get_vault(vault_id)?;
    let mut guard = vault.index.lock().unwrap();
    if guard.is_none() {
        *guard = Some(IndexStore::open(&vault.id)?);
    }
    f(guard.as_mut().unwrap())
}

// ---------------------------------------------------------------------------
// Query lexer / parser
// ---------------------------------------------------------------------------

#[derive(Clone, Debug)]
enum RawTok {
    LParen,
    RParen,
    Minus,
    Word(String),
    Phrase(String),
    Regex(String, bool),
}

#[derive(Clone, Debug)]
enum FilterKind {
    Path,
    File,
    Tag,
}

#[derive(Clone, Debug)]
enum ScopeKind {
    Line,
    Section,
    Block,
}

#[derive(Clone, Debug)]
enum Expr {
    Word(String),
    Phrase(Vec<String>),
    Filter(FilterKind, String),
    Content(Box<Expr>),
    Exact(String),
    Task {
        done: Option<bool>,
        inner: Box<Expr>,
    },
    Property {
        key: String,
        query: String,
    },
    Scope(ScopeKind, Box<Expr>),
    Regex(Regex),
    Not(Box<Expr>),
    And(Vec<Expr>),
    Or(Vec<Expr>),
}

fn lex(input: &str) -> Vec<RawTok> {
    let chars: Vec<char> = input.chars().collect();
    let mut tokens = Vec::new();
    let mut i = 0usize;
    let len = chars.len();
    while i < len {
        let c = chars[i];
        if c.is_whitespace() {
            i += 1;
            continue;
        }
        match c {
            '(' => {
                tokens.push(RawTok::LParen);
                i += 1;
            }
            ')' => {
                tokens.push(RawTok::RParen);
                i += 1;
            }
            '"' => {
                i += 1;
                let mut phrase = String::new();
                while i < len {
                    if chars[i] == '\\' && i + 1 < len {
                        phrase.push(chars[i + 1]);
                        i += 2;
                        continue;
                    }
                    if chars[i] == '"' {
                        i += 1;
                        break;
                    }
                    phrase.push(chars[i]);
                    i += 1;
                }
                tokens.push(RawTok::Phrase(phrase));
            }
            '[' => {
                let mut word = String::new();
                word.push('[');
                i += 1;
                while i < len {
                    word.push(chars[i]);
                    let closed = chars[i] == ']';
                    i += 1;
                    if closed {
                        break;
                    }
                }
                tokens.push(RawTok::Word(word));
            }
            '-' if i + 1 < len && !chars[i + 1].is_whitespace() && chars[i + 1] != ')' => {
                tokens.push(RawTok::Minus);
                i += 1;
            }
            '/' => {
                // Try regex literal `/pattern/flags`; otherwise treat as word.
                let mut j = i + 1;
                let mut pattern = String::new();
                let mut closed = false;
                while j < len {
                    if chars[j] == '\\' && j + 1 < len {
                        pattern.push(chars[j]);
                        pattern.push(chars[j + 1]);
                        j += 2;
                        continue;
                    }
                    if chars[j] == '/' {
                        closed = true;
                        j += 1;
                        break;
                    }
                    pattern.push(chars[j]);
                    j += 1;
                }
                if closed {
                    let mut flags = String::new();
                    while j < len && chars[j].is_alphabetic() {
                        flags.push(chars[j]);
                        j += 1;
                    }
                    tokens.push(RawTok::Regex(pattern, flags.contains('i')));
                    i = j;
                } else {
                    let mut word = String::new();
                    while i < len
                        && !chars[i].is_whitespace()
                        && chars[i] != '('
                        && chars[i] != ')'
                        && chars[i] != '"'
                    {
                        word.push(chars[i]);
                        i += 1;
                    }
                    tokens.push(RawTok::Word(word));
                }
            }
            _ => {
                let mut word = String::new();
                while i < len
                    && !chars[i].is_whitespace()
                    && chars[i] != '('
                    && chars[i] != ')'
                    && chars[i] != '"'
                {
                    word.push(chars[i]);
                    i += 1;
                }
                tokens.push(RawTok::Word(word));
            }
        }
    }
    tokens
}

fn folded_tokens(text: &str) -> Vec<String> {
    let folded = fold_text(text);
    let mut out = Vec::new();
    let mut current = String::new();
    for ch in folded.chars() {
        if ch.is_alphanumeric() {
            current.push(ch);
        } else if !current.is_empty() {
            out.push(std::mem::take(&mut current));
        }
    }
    if !current.is_empty() {
        out.push(current);
    }
    out
}

fn lexical_expr(folded: &str) -> Expr {
    let tokens = folded_tokens(folded);
    match tokens.len() {
        0 => Expr::Word(String::new()),
        1 => Expr::Word(tokens[0].clone()),
        _ => Expr::Phrase(tokens),
    }
}

struct QueryParser {
    tokens: Vec<RawTok>,
    pos: usize,
}

impl QueryParser {
    fn new(tokens: Vec<RawTok>) -> Self {
        Self { tokens, pos: 0 }
    }

    fn peek(&self) -> Option<&RawTok> {
        self.tokens.get(self.pos)
    }

    fn next(&mut self) -> Option<RawTok> {
        let tok = self.tokens.get(self.pos).cloned();
        if tok.is_some() {
            self.pos += 1;
        }
        tok
    }

    fn peek_word_is(&self, value: &str) -> bool {
        matches!(self.peek(), Some(RawTok::Word(w)) if w == value)
    }

    fn parse_or(&mut self) -> Result<Expr> {
        let mut items = vec![self.parse_and()?];
        while self.peek_word_is("OR") {
            self.pos += 1;
            items.push(self.parse_and()?);
        }
        Ok(if items.len() == 1 {
            items.pop().unwrap()
        } else {
            Expr::Or(items)
        })
    }

    fn parse_and(&mut self) -> Result<Expr> {
        let mut items = vec![self.parse_unary()?];
        loop {
            if self.peek_word_is("AND") {
                self.pos += 1;
            }
            if self.pos >= self.tokens.len()
                || matches!(self.peek(), Some(RawTok::RParen))
                || self.peek_word_is("OR")
            {
                break;
            }
            items.push(self.parse_unary()?);
        }
        Ok(if items.len() == 1 {
            items.pop().unwrap()
        } else {
            Expr::And(items)
        })
    }

    fn parse_unary(&mut self) -> Result<Expr> {
        if matches!(self.peek(), Some(RawTok::Minus)) {
            self.pos += 1;
            return Ok(Expr::Not(Box::new(self.parse_unary()?)));
        }
        if self.peek_word_is("NOT") {
            self.pos += 1;
            return Ok(Expr::Not(Box::new(self.parse_unary()?)));
        }
        self.parse_primary()
    }

    fn consume_scalar(&mut self) -> Result<String> {
        match self.next() {
            Some(RawTok::Word(value)) => Ok(value),
            Some(RawTok::Phrase(value)) => Ok(value),
            _ => bail!("Expected a value after filter prefix"),
        }
    }

    fn parse_primary(&mut self) -> Result<Expr> {
        match self.next() {
            None => bail!("Unexpected end of query"),
            Some(RawTok::LParen) => {
                let inner = self.parse_or()?;
                match self.next() {
                    Some(RawTok::RParen) => Ok(inner),
                    _ => bail!("Unclosed parenthesis in query"),
                }
            }
            Some(RawTok::RParen) => bail!("Unexpected ')' in query"),
            Some(RawTok::Minus) => Ok(Expr::Not(Box::new(self.parse_unary()?))),
            Some(RawTok::Phrase(text)) => Ok(lexical_expr(&fold_text(&text))),
            Some(RawTok::Regex(pattern, ci)) => {
                let regex = RegexBuilder::new(&pattern)
                    .case_insensitive(ci)
                    .build()
                    .map_err(|err| anyhow::anyhow!("Invalid regex: {err}"))?;
                Ok(Expr::Regex(regex))
            }
            Some(RawTok::Word(word)) => self.parse_word(word),
        }
    }

    fn parse_word(&mut self, word: String) -> Result<Expr> {
        if word.starts_with('[') && word.ends_with(']') && word.len() >= 2 {
            let inner = &word[1..word.len() - 1];
            let (key, query) = match inner.find(':') {
                Some(idx) => (inner[..idx].trim(), inner[idx + 1..].trim()),
                None => (inner.trim(), ""),
            };
            if key.is_empty() {
                bail!("Empty property query");
            }
            return Ok(Expr::Property {
                key: fold_text(key),
                query: query.to_string(),
            });
        }
        if let Some(colon) = word.find(':') {
            let prefix = word[..colon].to_ascii_lowercase();
            let rest = word[colon + 1..].to_string();
            match prefix.as_str() {
                "path" | "file" | "tag" => {
                    let value = if rest.is_empty() {
                        self.consume_scalar()?
                    } else {
                        rest
                    };
                    let value = value.trim().trim_start_matches('#').to_string();
                    let kind = match prefix.as_str() {
                        "path" => FilterKind::Path,
                        "file" => FilterKind::File,
                        _ => FilterKind::Tag,
                    };
                    return Ok(Expr::Filter(kind, fold_text(&value)));
                }
                "content" => {
                    if rest.is_empty() && matches!(self.peek(), Some(RawTok::LParen)) {
                        self.pos += 1;
                        let inner = self.parse_or()?;
                        match self.next() {
                            Some(RawTok::RParen) => {
                                return Ok(Expr::Content(Box::new(inner)));
                            }
                            _ => bail!("Unclosed content parenthesis in query"),
                        }
                    }
                    let value = if rest.is_empty() {
                        self.consume_scalar()?
                    } else {
                        rest
                    };
                    return Ok(Expr::Content(Box::new(lexical_expr(&fold_text(&value)))));
                }
                "match-case" => {
                    let value = if rest.is_empty() {
                        self.consume_scalar()?
                    } else {
                        rest
                    };
                    if value.is_empty() {
                        bail!("Empty match-case query");
                    }
                    return Ok(Expr::Exact(value));
                }
                "ignore-case" => {
                    let value = if rest.is_empty() {
                        self.consume_scalar()?
                    } else {
                        rest
                    };
                    return Ok(Expr::Content(Box::new(lexical_expr(&fold_text(&value)))));
                }
                "task" | "task-todo" | "task-done" => {
                    let done = match prefix.as_str() {
                        "task-todo" => Some(false),
                        "task-done" => Some(true),
                        _ => None,
                    };
                    let inner = if rest.is_empty() {
                        if matches!(self.peek(), Some(RawTok::LParen)) {
                            self.pos += 1;
                            let inner = self.parse_or()?;
                            match self.next() {
                                Some(RawTok::RParen) => inner,
                                _ => bail!("Unclosed task scope parenthesis in query"),
                            }
                        } else {
                            let value = self.consume_scalar()?;
                            lexical_expr(&fold_text(&value))
                        }
                    } else {
                        lexical_expr(&fold_text(&rest))
                    };
                    return Ok(Expr::Task {
                        done,
                        inner: Box::new(inner),
                    });
                }
                "line" | "section" | "block" => {
                    let kind = match prefix.as_str() {
                        "line" => ScopeKind::Line,
                        "section" => ScopeKind::Section,
                        _ => ScopeKind::Block,
                    };
                    if rest.is_empty() {
                        if matches!(self.peek(), Some(RawTok::LParen)) {
                            self.pos += 1;
                            let inner = self.parse_or()?;
                            match self.next() {
                                Some(RawTok::RParen) => {
                                    return Ok(Expr::Scope(kind, Box::new(inner)));
                                }
                                _ => bail!("Unclosed scope parenthesis in query"),
                            }
                        }
                        let value = self.consume_scalar()?;
                        return Ok(Expr::Scope(
                            kind,
                            Box::new(lexical_expr(&fold_text(&value))),
                        ));
                    }
                    return Ok(Expr::Scope(kind, Box::new(lexical_expr(&fold_text(&rest)))));
                }
                _ => {}
            }
        }
        Ok(lexical_expr(&fold_text(&word)))
    }
}

fn parse_query(input: &str) -> Result<Expr> {
    let tokens = lex(input);
    if tokens.is_empty() {
        bail!("Empty query");
    }
    let mut parser = QueryParser::new(tokens);
    let expr = parser.parse_or()?;
    if parser.pos < parser.tokens.len() {
        bail!("Unexpected token in query");
    }
    Ok(expr)
}

// ---------------------------------------------------------------------------
// Evaluation
// ---------------------------------------------------------------------------

#[derive(Clone, Debug)]
struct FoldedToken {
    text: String,
    orig_start: usize,
    orig_end: usize,
}

#[derive(Clone)]
struct EvalSlice<'a> {
    text: &'a str,
    tokens: Vec<FoldedToken>,
    base: usize,
}

impl<'a> EvalSlice<'a> {
    fn new(text: &'a str, base: usize) -> Self {
        let (folded, map) = fold_with_map(text);
        let mut tokens = Vec::new();
        let bytes = folded.as_bytes();
        let mut i = 0usize;
        while i < bytes.len() {
            let ch = folded[i..].chars().next().unwrap();
            if ch.is_alphanumeric() {
                let start = i;
                i += ch.len_utf8();
                while i < bytes.len() {
                    let next = folded[i..].chars().next().unwrap();
                    if next.is_alphanumeric() {
                        i += next.len_utf8();
                    } else {
                        break;
                    }
                }
                let end = i;
                let (orig_start, orig_end) = folded_range_to_original(&map, start, end);
                tokens.push(FoldedToken {
                    text: folded[start..end].to_string(),
                    orig_start,
                    orig_end,
                });
            } else {
                i += ch.len_utf8();
            }
        }
        Self { text, tokens, base }
    }
}

struct EvalCtx<'a> {
    note: &'a ParsedNote,
    folded_path: String,
    folded_file: String,
    folded_tags: Vec<String>,
    frontmatter: serde_json::Value,
}

impl<'a> EvalCtx<'a> {
    fn new(note: &'a ParsedNote) -> Self {
        let file = note.path.rsplit('/').next().unwrap_or(&note.path);
        let frontmatter =
            serde_json::from_str(&note.frontmatter_json).unwrap_or(serde_json::Value::Null);
        Self {
            note,
            folded_path: fold_text(&note.path),
            folded_file: fold_text(file),
            folded_tags: note.tags.iter().map(|t| fold_text(t)).collect(),
            frontmatter,
        }
    }
}

fn property_strings(value: &serde_json::Value) -> Vec<String> {
    match value {
        serde_json::Value::String(text) => vec![text.clone()],
        serde_json::Value::Number(num) => vec![num.to_string()],
        serde_json::Value::Bool(flag) => vec![flag.to_string()],
        serde_json::Value::Array(items) => items.iter().flat_map(property_strings).collect(),
        _ => vec![],
    }
}

fn property_has_value(value: Option<&serde_json::Value>) -> bool {
    match value {
        None | Some(serde_json::Value::Null) => false,
        Some(serde_json::Value::String(text)) => !text.trim().is_empty(),
        Some(serde_json::Value::Array(items)) => !items.is_empty(),
        _ => true,
    }
}

fn eval_property(ctx: &EvalCtx<'_>, key: &str, query: &str) -> bool {
    let value = match &ctx.frontmatter {
        serde_json::Value::Object(map) => map
            .iter()
            .find(|(k, _)| fold_text(k) == key)
            .map(|(_, v)| v),
        _ => None,
    };
    if query.trim().is_empty() {
        return property_has_value(value);
    }
    let alternatives: Vec<&str> = query
        .split(" OR ")
        .flat_map(|part| part.split(" or "))
        .map(|part| part.trim())
        .filter(|part| !part.is_empty())
        .collect();
    if alternatives.is_empty() {
        return property_has_value(value);
    }
    for alt in alternatives {
        if alt.eq_ignore_ascii_case("null") {
            if value.is_some() && !property_has_value(value) {
                return true;
            }
            continue;
        }
        let Some(val) = value else { continue };
        let strings = property_strings(val);
        let (op, operand) = if let Some(rest) = alt.strip_prefix(">=") {
            (">=", rest.trim())
        } else if let Some(rest) = alt.strip_prefix("<=") {
            ("<=", rest.trim())
        } else if let Some(rest) = alt.strip_prefix('>') {
            (">", rest.trim())
        } else if let Some(rest) = alt.strip_prefix('<') {
            ("<", rest.trim())
        } else {
            ("", alt)
        };
        if !op.is_empty() {
            let needle = operand.parse::<f64>().ok();
            let mut compared = false;
            for item in &strings {
                if let (Some(left), Some(right)) = (item.parse::<f64>().ok(), needle) {
                    compared = true;
                    let ok = match op {
                        ">=" => left >= right,
                        "<=" => left <= right,
                        ">" => left > right,
                        "<" => left < right,
                        _ => false,
                    };
                    if ok {
                        return true;
                    }
                }
            }
            if !compared {
                let folded_operand = fold_text(operand);
                let bound_ok = strings.iter().any(|item| {
                    let folded = fold_text(item);
                    match op {
                        ">=" => folded >= folded_operand,
                        "<=" => folded <= folded_operand,
                        ">" => folded > folded_operand,
                        "<" => folded < folded_operand,
                        _ => false,
                    }
                });
                if bound_ok {
                    return true;
                }
            }
            continue;
        }
        let needle = fold_text(alt);
        if strings.iter().any(|item| {
            let folded = fold_text(item);
            folded == needle || folded.contains(&needle)
        }) {
            return true;
        }
    }
    false
}

fn eval_task(ctx: &EvalCtx<'_>, done_filter: Option<bool>, inner: &Expr) -> EvalResult {
    let body = &ctx.note.body;
    let mut matched = false;
    let mut spans = Vec::new();
    let mut line_start = 0usize;
    for line in body.split('\n') {
        let line_len = line.len();
        let line_end = line_start + line_len;
        let trimmed = line.trim_start();
        if let Some(rest) = trimmed
            .strip_prefix("- [")
            .or_else(|| trimmed.strip_prefix("* ["))
            .or_else(|| trimmed.strip_prefix("+ ["))
        {
            if let Some((marker, content_raw)) = rest.split_once("] ") {
                if marker.chars().count() == 1 {
                    let checked = marker.eq_ignore_ascii_case("x");
                    let passes_filter = match done_filter {
                        Some(expected) => checked == expected,
                        None => true,
                    };
                    if passes_filter {
                        let content = content_raw.trim_start();
                        let content_offset =
                            line_start + (content.as_ptr() as usize - line.as_ptr() as usize);
                        let slice = EvalSlice::new(content, content_offset);
                        let inner_res = eval_expr(inner, ctx, &slice);
                        if inner_res.matched {
                            matched = true;
                            if inner_res.spans.is_empty() {
                                spans.push((line_start, line_end));
                            } else {
                                spans.extend(inner_res.spans);
                            }
                        }
                    }
                }
            }
        }
        line_start = line_end.saturating_add(1);
    }
    EvalResult { matched, spans }
}

#[derive(Clone, Debug, Default)]
struct EvalResult {
    matched: bool,
    spans: Vec<(usize, usize)>,
}

// ---------------------------------------------------------------------------
// Turkish-friendly lexical matching (suffix + softening + typo tolerance)
// ---------------------------------------------------------------------------

fn soften_last(word: &str) -> Option<String> {
    let mut chars: Vec<char> = word.chars().collect();
    let last = chars.pop()?;
    let replacement = match last {
        'p' => 'b',
        't' => 'd',
        'k' => 'g',
        _ => return None,
    };
    chars.push(replacement);
    Some(chars.into_iter().collect())
}

fn variant_forms(word: &str) -> Vec<String> {
    let mut out = vec![word.to_string()];
    if let Some(soft) = soften_last(word) {
        out.push(soft);
    }
    out
}

fn edit_distance_within(a: &str, b: &str, max: usize) -> bool {
    let a: Vec<char> = a.chars().collect();
    let b: Vec<char> = b.chars().collect();
    if a.len().abs_diff(b.len()) > max {
        return false;
    }
    if a.is_empty() {
        return b.len() <= max;
    }
    if b.is_empty() {
        return a.len() <= max;
    }
    let mut prev: Vec<usize> = (0..=b.len()).collect();
    let mut cur = vec![0usize; b.len() + 1];
    for (i, ca) in a.iter().enumerate() {
        cur[0] = i + 1;
        for (j, cb) in b.iter().enumerate() {
            let cost = if ca == cb { 0 } else { 1 };
            cur[j + 1] = (prev[j + 1] + 1).min(cur[j] + 1).min(prev[j] + cost);
        }
        std::mem::swap(&mut prev, &mut cur);
    }
    prev[b.len()] <= max
}

fn word_token_matches(token: &str, term: &str) -> bool {
    if token == term {
        return true;
    }
    if token.is_empty() || term.is_empty() {
        return false;
    }
    let term_len = term.chars().count();
    let token_len = token.chars().count();
    // Prefix matching covers Turkish suffixes appended to a root query
    // (istisna -> istisnanın). Reverse matching helps when the query itself
    // carries a suffix (istisnanın -> istisna).
    if term_len >= 2 && token.starts_with(term) {
        return true;
    }
    if token_len >= 4 && term.starts_with(token) {
        return true;
    }
    // Final consonant softening (kitap -> kitabı, ağaç -> ağacı, renk -> rengi).
    let term_variants = variant_forms(term);
    let token_variants = variant_forms(token);
    if term_len >= 3 {
        for t in &term_variants {
            for k in &token_variants {
                if k.starts_with(t.as_str()) {
                    return true;
                }
                if t.chars().count() >= 4 && k.chars().count() >= 4 && t.starts_with(k.as_str()) {
                    return true;
                }
            }
        }
    }
    // Typo tolerance (1 edit for 4-7 chars, 2 for >= 8 chars), including a
    // suffix attached after the misspelled root.
    let max_edits = if term_len >= 8 {
        2
    } else if term_len >= 4 {
        1
    } else {
        0
    };
    if max_edits > 0 {
        for t in &term_variants {
            if edit_distance_within(t, token, max_edits) {
                return true;
            }
            let tlen = t.chars().count();
            if token_len > tlen {
                let upper = (tlen + max_edits).min(token_len);
                let lower = tlen.saturating_sub(max_edits).max(1);
                for plen in lower..=upper {
                    let prefix: String = token.chars().take(plen).collect();
                    if edit_distance_within(t, &prefix, max_edits) {
                        return true;
                    }
                }
            }
        }
    }
    false
}

fn eval_expr(expr: &Expr, ctx: &EvalCtx, slice: &EvalSlice) -> EvalResult {
    match expr {
        Expr::Word(term) => {
            if term.is_empty() {
                return EvalResult::default();
            }
            let spans: Vec<(usize, usize)> = slice
                .tokens
                .iter()
                .filter(|token| word_token_matches(&token.text, term))
                .map(|token| (token.orig_start + slice.base, token.orig_end + slice.base))
                .collect();
            EvalResult {
                matched: !spans.is_empty(),
                spans,
            }
        }
        Expr::Phrase(terms) => {
            if terms.is_empty() {
                return EvalResult::default();
            }
            let mut spans = Vec::new();
            if slice.tokens.len() >= terms.len() {
                for start in 0..=slice.tokens.len() - terms.len() {
                    let matches = terms.iter().enumerate().all(|(offset, term)| {
                        word_token_matches(&slice.tokens[start + offset].text, term)
                    });
                    if matches {
                        let first = &slice.tokens[start];
                        let last = &slice.tokens[start + terms.len() - 1];
                        spans.push((first.orig_start + slice.base, last.orig_end + slice.base));
                    }
                }
            }
            EvalResult {
                matched: !spans.is_empty(),
                spans,
            }
        }
        Expr::Filter(kind, value) => {
            if value.is_empty() {
                return EvalResult {
                    matched: true,
                    spans: vec![],
                };
            }
            let matched = match kind {
                FilterKind::Path => ctx.folded_path.contains(value.as_str()),
                FilterKind::File => ctx.folded_file.contains(value.as_str()),
                FilterKind::Tag => ctx
                    .folded_tags
                    .iter()
                    .any(|tag| tag == value || tag.starts_with(&format!("{value}/"))),
            };
            EvalResult {
                matched,
                spans: vec![],
            }
        }
        Expr::Content(inner) => eval_expr(inner, ctx, slice),
        Expr::Exact(needle) => {
            let mut spans = Vec::new();
            if !needle.is_empty() {
                for (start, _) in slice.text.match_indices(needle).take(100) {
                    spans.push((start + slice.base, start + needle.len() + slice.base));
                }
            }
            EvalResult {
                matched: !spans.is_empty(),
                spans,
            }
        }
        Expr::Task { done, inner } => eval_task(ctx, *done, inner),
        Expr::Property { key, query } => EvalResult {
            matched: eval_property(ctx, key, query),
            spans: vec![],
        },
        Expr::Regex(regex) => {
            let mut spans = Vec::new();
            for match_result in regex.find_iter(slice.text).take(100) {
                if match_result.end() <= match_result.start() {
                    continue;
                }
                spans.push((
                    match_result.start() + slice.base,
                    match_result.end() + slice.base,
                ));
            }
            EvalResult {
                matched: !spans.is_empty(),
                spans,
            }
        }
        Expr::Not(inner) => {
            let result = eval_expr(inner, ctx, slice);
            EvalResult {
                matched: !result.matched,
                spans: vec![],
            }
        }
        Expr::And(items) => {
            let mut all_matched = true;
            let mut spans = Vec::new();
            for item in items {
                let result = eval_expr(item, ctx, slice);
                if !result.matched {
                    all_matched = false;
                    break;
                }
                spans.extend(result.spans);
            }
            if all_matched {
                EvalResult {
                    matched: true,
                    spans,
                }
            } else {
                EvalResult::default()
            }
        }
        Expr::Or(items) => {
            let mut any_matched = false;
            let mut spans = Vec::new();
            for item in items {
                let result = eval_expr(item, ctx, slice);
                if result.matched {
                    any_matched = true;
                    spans.extend(result.spans);
                }
            }
            EvalResult {
                matched: any_matched,
                spans,
            }
        }
        Expr::Scope(kind, inner) => {
            let ranges = split_scopes(ctx.note.body.as_str(), kind);
            let mut any_matched = false;
            let mut spans = Vec::new();
            for (start, end) in ranges {
                if start > end || end > ctx.note.body.len() {
                    continue;
                }
                let slice_text = &ctx.note.body[start..end];
                let scoped = EvalSlice::new(slice_text, start);
                let result = eval_expr(inner, ctx, &scoped);
                if result.matched {
                    any_matched = true;
                    spans.extend(result.spans);
                }
            }
            EvalResult {
                matched: any_matched,
                spans,
            }
        }
    }
}

fn is_heading_line(line: &str) -> bool {
    let trimmed = line.trim_start();
    let hashes = trimmed.bytes().take_while(|b| *b == b'#').count();
    (1..=6).contains(&hashes) && matches!(trimmed.as_bytes().get(hashes), Some(b' ') | Some(b'\t'))
}

fn split_scopes(body: &str, kind: &ScopeKind) -> Vec<(usize, usize)> {
    match kind {
        ScopeKind::Line => {
            let mut ranges = Vec::new();
            let mut offset = 0usize;
            for line in body.split_inclusive('\n') {
                ranges.push((offset, offset + line.len()));
                offset += line.len();
            }
            if ranges.is_empty() {
                ranges.push((0, 0));
            }
            ranges
        }
        ScopeKind::Section => {
            let mut ranges = Vec::new();
            let mut section_start = 0usize;
            let mut offset = 0usize;
            for line in body.split_inclusive('\n') {
                if is_heading_line(line) && offset > section_start {
                    ranges.push((section_start, offset));
                    section_start = offset;
                }
                offset += line.len();
            }
            ranges.push((section_start, body.len()));
            ranges
        }
        ScopeKind::Block => {
            let mut ranges = Vec::new();
            let mut block_start: Option<usize> = None;
            let mut offset = 0usize;
            for line in body.split_inclusive('\n') {
                let is_blank = line.trim().is_empty();
                if is_blank {
                    if let Some(start) = block_start.take() {
                        if start < offset {
                            ranges.push((start, offset));
                        }
                    }
                } else if block_start.is_none() {
                    block_start = Some(offset);
                }
                offset += line.len();
            }
            if let Some(start) = block_start {
                ranges.push((start, body.len()));
            }
            if ranges.is_empty() {
                ranges.push((0, 0));
            }
            ranges
        }
    }
}

struct NoteEval {
    matched: bool,
    title_only: bool,
    spans: Vec<(usize, usize)>,
}

fn is_pure_lexical(expr: &Expr) -> bool {
    match expr {
        Expr::Word(_) | Expr::Phrase(_) => true,
        Expr::And(items) | Expr::Or(items) => items.iter().all(is_pure_lexical),
        Expr::Not(_)
        | Expr::Filter(_, _)
        | Expr::Scope(_, _)
        | Expr::Regex(_)
        | Expr::Content(_)
        | Expr::Exact(_)
        | Expr::Task { .. }
        | Expr::Property { .. } => false,
    }
}

fn eval_note(expr: &Expr, ctx: &EvalCtx) -> NoteEval {
    let body_slice = EvalSlice::new(&ctx.note.body, 0);
    let result = eval_expr(expr, ctx, &body_slice);
    if result.matched {
        return NoteEval {
            matched: true,
            title_only: false,
            spans: result.spans,
        };
    }
    // Pure lexical queries also match the note title (e.g. searching a note by
    // its title when the body does not repeat it). Filters/negations must be
    // evaluated only on the body so they cannot be bypassed by the title.
    if is_pure_lexical(expr) {
        let title_slice = EvalSlice::new(&ctx.note.title, 0);
        let title_result = eval_expr(expr, ctx, &title_slice);
        if title_result.matched {
            return NoteEval {
                matched: true,
                title_only: true,
                spans: vec![],
            };
        }
    }
    NoteEval {
        matched: false,
        title_only: false,
        spans: vec![],
    }
}

// ---------------------------------------------------------------------------
// Candidate selection and hit building
// ---------------------------------------------------------------------------

fn exact_fts_terms(needle: &str) -> Vec<String> {
    fold_text(needle)
        .split(|c: char| !c.is_alphanumeric() && c != '_')
        .filter(|s| !s.is_empty())
        .map(str::to_string)
        .collect()
}

fn collect_positive_terms(expr: &Expr, out: &mut Vec<String>) {
    match expr {
        Expr::Word(term) => {
            if !term.is_empty() {
                out.push(term.clone());
            }
        }
        Expr::Phrase(terms) => {
            if !terms.is_empty() {
                out.push(terms.join(" "));
            }
        }
        Expr::Exact(needle) => {
            let terms = exact_fts_terms(needle);
            if !terms.is_empty() {
                out.push(terms.join(" "));
            }
        }
        Expr::Not(_) => {}
        Expr::And(items) | Expr::Or(items) => {
            for item in items {
                collect_positive_terms(item, out);
            }
        }
        Expr::Scope(_, inner) | Expr::Content(inner) => collect_positive_terms(inner, out),
        Expr::Task { inner, .. } => collect_positive_terms(inner, out),
        Expr::Filter(_, _) | Expr::Regex(_) | Expr::Property { .. } => {}
    }
}

fn can_match_without_lexical(expr: &Expr) -> bool {
    match expr {
        Expr::Word(term) => term.is_empty(),
        Expr::Phrase(terms) => terms.is_empty(),
        Expr::Exact(needle) => exact_fts_terms(needle).is_empty(),
        Expr::Task { inner, .. } => can_match_without_lexical(inner),
        Expr::Filter(_, _) | Expr::Regex(_) | Expr::Property { .. } => true,
        Expr::Not(_) => true,
        Expr::Scope(_, inner) | Expr::Content(inner) => can_match_without_lexical(inner),
        Expr::And(items) => items.iter().all(can_match_without_lexical),
        Expr::Or(items) => items.iter().any(can_match_without_lexical),
    }
}

fn needs_all_notes(expr: &Expr) -> bool {
    // Filters, regexes, negations and OR branches that can match without a
    // positive lexical term require evaluating every note.
    can_match_without_lexical(expr)
}

fn all_note_paths(index: &IndexStore) -> Result<Vec<String>> {
    let mut stmt = index
        .connection()
        .prepare("SELECT path FROM notes ORDER BY path")?;
    let paths = stmt
        .query_map([], |row| row.get::<_, String>(0))?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    Ok(paths)
}

fn fts_candidates(index: &IndexStore, terms: &[String]) -> Result<Vec<(String, f64)>> {
    if terms.is_empty() {
        return Ok(Vec::new());
    }
    let mut clauses = Vec::new();
    for term in terms {
        if term.is_empty() {
            continue;
        }
        let escaped = term.replace('"', "\"\"");
        clauses.push(format!("\"{escaped}\""));
        // Prefix FTS terms retrieve Turkish suffix forms as candidates.
        if term.chars().count() >= 3 && term.chars().all(|c| c.is_alphanumeric() || c == '_') {
            clauses.push(format!("{term}*"));
        }
    }
    if clauses.is_empty() {
        return Ok(Vec::new());
    }
    let query = clauses.join(" OR ");
    let mut stmt = index.connection().prepare(
        "SELECT path, bm25(fts_notes) AS rank FROM fts_notes WHERE fts_notes MATCH ?1 ORDER BY rank",
    )?;
    let rows = stmt
        .query_map([&query], |row| {
            Ok((row.get::<_, String>(0)?, row.get::<_, f64>(1)?))
        })?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    Ok(rows
        .into_iter()
        .map(|(path, rank)| (path, (-rank).max(0.0)))
        .collect())
}

fn line_info(raw: &str, byte_offset: usize) -> (i32, usize, usize) {
    let mut offset = byte_offset.min(raw.len());
    while offset > 0 && !raw.is_char_boundary(offset) {
        offset -= 1;
    }
    let line = raw[..offset].bytes().filter(|b| *b == b'\n').count() as i32 + 1;
    let line_start = raw[..offset].rfind('\n').map(|i| i + 1).unwrap_or(0);
    let line_end = raw[offset..]
        .find('\n')
        .map(|i| offset + i)
        .unwrap_or(raw.len());
    (line, line_start, line_end)
}

fn context_at_utf16(raw: &str, start_u16: i64) -> (i32, String) {
    let byte = parser::utf16_to_byte(raw, start_u16);
    let (line, line_start, line_end) = line_info(raw, byte);
    let text = raw[line_start..line_end]
        .trim_end_matches('\r')
        .trim()
        .to_string();
    (line, text)
}

fn first_content_line(note: &ParsedNote) -> (i32, String) {
    for line in note.body.lines() {
        let trimmed = line.trim();
        if !trimmed.is_empty() {
            // Locate this line inside raw content to get its line number.
            if let Some(pos) = note.raw_content.find(line) {
                let (number, _, _) = line_info(&note.raw_content, pos);
                return (number, trimmed.to_string());
            }
            return (1, trimmed.to_string());
        }
    }
    (1, note.title.clone())
}

fn build_hits(
    note: &ParsedNote,
    spans_body: Vec<(usize, usize)>,
    title_only: bool,
    base_score: f64,
) -> Vec<SearchHit> {
    let raw = &note.raw_content;
    let body_start = parser::body_offset(raw);
    if title_only {
        return vec![SearchHit {
            path: note.path.clone(),
            title: note.title.clone(),
            line: 1,
            line_text: note.title.clone(),
            spans: vec![],
            score: base_score + 2.0,
        }];
    }
    let mut dedup: Vec<(usize, usize)> = spans_body
        .into_iter()
        .filter(|(s, e)| e > s && *e <= note.body.len())
        .collect();
    dedup.sort();
    dedup.dedup();

    let mut by_line: BTreeMap<i32, (usize, usize, Vec<SearchSpan>)> = BTreeMap::new();
    for (start, end) in dedup {
        let abs_start = (body_start + start).min(raw.len());
        let abs_end = (body_start + end).min(raw.len());
        if abs_end <= abs_start {
            continue;
        }
        let (line, line_start, line_end) = line_info(raw, abs_start);
        let entry = by_line
            .entry(line)
            .or_insert((line_start, line_end, Vec::new()));
        entry.2.push(SearchSpan {
            start_u16: parser::utf16_offset(raw, abs_start),
            end_u16: parser::utf16_offset(raw, abs_end),
        });
    }
    if by_line.is_empty() {
        let (line, line_text) = first_content_line(note);
        return vec![SearchHit {
            path: note.path.clone(),
            title: note.title.clone(),
            line,
            line_text,
            spans: vec![],
            score: base_score,
        }];
    }
    let mut hits = Vec::new();
    for (line, (line_start, line_end, spans)) in by_line {
        let line_text = raw[line_start..line_end].trim_end_matches('\r').to_string();
        hits.push(SearchHit {
            path: note.path.clone(),
            title: note.title.clone(),
            line,
            line_text,
            spans: spans.clone(),
            score: base_score + spans.len() as f64 * 0.01,
        });
    }
    hits
}

pub fn search_notes(vault_id: &str, query: &str, limit: i32, offset: i32) -> Result<SearchResults> {
    let started = Instant::now();
    let trimmed = query.trim();
    if trimmed.is_empty() {
        return Ok(SearchResults {
            total: 0,
            hits: Vec::new(),
            took_ms: 0.0,
        });
    }
    let expr = parse_query(trimmed)?;
    let limit = if limit <= 0 { 50 } else { limit.min(500) } as usize;
    let offset = offset.max(0) as usize;

    with_index(vault_id, |index| {
        let mut candidates: Vec<(String, f64)> = if needs_all_notes(&expr) {
            all_note_paths(index)?
                .into_iter()
                .map(|path| (path, 0.0))
                .collect()
        } else {
            let mut terms = Vec::new();
            collect_positive_terms(&expr, &mut terms);
            terms.sort();
            terms.dedup();
            if terms.is_empty() {
                return Ok(SearchResults {
                    total: 0,
                    hits: Vec::new(),
                    took_ms: started.elapsed().as_secs_f64() * 1000.0,
                });
            }
            // Start from FTS matches for ranking, then append every remaining
            // note so tolerant matching (Turkish suffixes + typo tolerance)
            // never misses notes the exact FTS index does not rank.
            let fts_rows = fts_candidates(index, &terms).unwrap_or_default();
            let mut seen: std::collections::HashSet<String> =
                fts_rows.iter().map(|(path, _)| path.clone()).collect();
            let mut merged = fts_rows;
            for path in all_note_paths(index)? {
                if seen.insert(path.clone()) {
                    merged.push((path, 0.0));
                }
            }
            merged
        };
        candidates.sort_by(|a, b| b.1.partial_cmp(&a.1).unwrap_or(std::cmp::Ordering::Equal));
        let mut all_hits: Vec<SearchHit> = Vec::new();
        for (path, score) in candidates {
            let Some(note) = index.load_note(&path)? else {
                continue;
            };
            let ctx = EvalCtx::new(&note);
            let evaluation = eval_note(&expr, &ctx);
            if !evaluation.matched {
                continue;
            }
            all_hits.extend(build_hits(
                &note,
                evaluation.spans,
                evaluation.title_only,
                score,
            ));
        }
        all_hits.sort_by(|a, b| {
            b.score
                .partial_cmp(&a.score)
                .unwrap_or(std::cmp::Ordering::Equal)
                .then_with(|| a.path.cmp(&b.path))
                .then_with(|| a.line.cmp(&b.line))
        });
        let total = all_hits.len() as i32;
        let hits = all_hits.into_iter().skip(offset).take(limit).collect();
        Ok(SearchResults {
            total,
            hits,
            took_ms: started.elapsed().as_secs_f64() * 1000.0,
        })
    })
}

// ---------------------------------------------------------------------------
// Quick switcher
// ---------------------------------------------------------------------------

fn is_word_char(ch: char) -> bool {
    ch.is_alphanumeric()
}

fn fuzzy_score(query: &str, target: &str) -> Option<f64> {
    if query.is_empty() {
        return Some(0.0);
    }
    let query_chars: Vec<char> = query.chars().filter(|c| !c.is_whitespace()).collect();
    if query_chars.is_empty() {
        return Some(0.0);
    }
    let target_chars: Vec<char> = target.chars().collect();
    if let Some(pos) = target.find(query) {
        let mut score = 100.0;
        if pos == 0 {
            score += 20.0;
        } else {
            let char_idx = target[..pos].chars().count();
            if char_idx == 0 || !is_word_char(target_chars[char_idx - 1]) {
                score += 8.0;
            }
        }
        score -= (target_chars.len().saturating_sub(query_chars.len())) as f64 * 0.15;
        return Some(score.max(1.0));
    }
    let mut ti = 0usize;
    let mut prev_match: Option<usize> = None;
    let mut score = 0.0f64;
    for &qc in &query_chars {
        let mut found = None;
        let mut j = ti;
        while j < target_chars.len() {
            if target_chars[j] == qc {
                found = Some(j);
                break;
            }
            j += 1;
        }
        let j = found?;
        score += 10.0;
        if let Some(prev) = prev_match {
            if prev + 1 == j {
                score += 15.0;
            }
        }
        if j == 0 || !is_word_char(target_chars[j - 1]) {
            score += 8.0;
        }
        score -= j as f64 * 0.05;
        prev_match = Some(j);
        ti = j + 1;
    }
    let coverage = query_chars.len() as f64 / target_chars.len().max(1) as f64;
    score += 25.0 * coverage;
    Some(score.max(1.0))
}

fn basename_without_ext(path: &str) -> String {
    let name = path.rsplit('/').next().unwrap_or(path);
    name.strip_suffix(".md").unwrap_or(name).to_string()
}

pub fn quick_switch(
    vault_id: &str,
    query: &str,
    recent_paths: Vec<String>,
    limit: i32,
) -> Result<Vec<QuickSwitchEntry>> {
    let limit = if limit <= 0 { 20 } else { limit.min(100) } as usize;
    let folded_query = fold_text(query.trim());
    let recent_rank: HashMap<String, usize> = recent_paths
        .iter()
        .enumerate()
        .map(|(i, path)| {
            (
                normalize_rel_path(path, true).unwrap_or_else(|_| path.clone()),
                i,
            )
        })
        .collect();

    with_index(vault_id, |index| {
        let mut stmt = index
            .connection()
            .prepare("SELECT path, title, aliases_json FROM notes ORDER BY path")?;
        let rows = stmt
            .query_map([], |row| {
                Ok((
                    row.get::<_, String>(0)?,
                    row.get::<_, String>(1)?,
                    row.get::<_, String>(2)?,
                ))
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;

        if folded_query.is_empty() {
            let mut entries: Vec<(QuickSwitchEntry, usize)> = rows
                .into_iter()
                .map(|(path, title, _)| {
                    let rank = recent_rank.get(&path).copied().unwrap_or(usize::MAX / 2);
                    (
                        QuickSwitchEntry {
                            path,
                            title,
                            score: 0.0,
                        },
                        rank,
                    )
                })
                .collect();
            entries.sort_by(|a, b| a.1.cmp(&b.1).then_with(|| a.0.path.cmp(&b.0.path)));
            return Ok(entries
                .into_iter()
                .take(limit)
                .map(|(entry, _)| entry)
                .collect());
        }

        let mut scored: Vec<QuickSwitchEntry> = Vec::new();
        for (path, title, aliases_json) in rows {
            let stem = basename_without_ext(&path);
            let aliases: Vec<String> = serde_json::from_str(&aliases_json).unwrap_or_default();
            let mut best: Option<f64> = None;
            let mut consider = |field: &str, weight: f64| {
                if let Some(score) = fuzzy_score(&folded_query, &fold_text(field)) {
                    let weighted = score * weight;
                    best = Some(best.map_or(weighted, |current: f64| current.max(weighted)));
                }
            };
            consider(&title, 1.0);
            consider(&stem, 1.0);
            consider(&path, 0.65);
            for alias in &aliases {
                consider(alias, 0.9);
            }
            let Some(mut score) = best else { continue };
            if let Some(rank) = recent_rank.get(&path) {
                score += 30.0 / (*rank as f64 + 1.0);
            }
            scored.push(QuickSwitchEntry { path, title, score });
        }
        scored.sort_by(|a, b| {
            b.score
                .partial_cmp(&a.score)
                .unwrap_or(std::cmp::Ordering::Equal)
                .then_with(|| a.path.cmp(&b.path))
        });
        scored.truncate(limit);
        Ok(scored)
    })
}

// ---------------------------------------------------------------------------
// Links, backlinks, unlinked mentions
// ---------------------------------------------------------------------------

#[derive(Clone)]
struct NoteMeta {
    path: String,
    note_id: String,
    title: String,
    aliases: Vec<String>,
}

#[derive(Clone)]
struct NoteMetaRow {
    note: NoteMeta,
}

fn load_note_meta(index: &IndexStore) -> Result<Vec<NoteMetaRow>> {
    let mut stmt = index
        .connection()
        .prepare("SELECT path, note_id, title, aliases_json FROM notes ORDER BY path")?;
    let rows = stmt
        .query_map([], |row| {
            Ok((
                row.get::<_, String>(0)?,
                row.get::<_, String>(1)?,
                row.get::<_, String>(2)?,
                row.get::<_, String>(3)?,
            ))
        })?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    Ok(rows
        .into_iter()
        .map(|(path, note_id, title, aliases_json)| NoteMetaRow {
            note: NoteMeta {
                path,
                note_id,
                title,
                aliases: serde_json::from_str(&aliases_json).unwrap_or_default(),
            },
        })
        .collect())
}

struct Resolver {
    by_path: HashMap<String, String>,
    by_stem: HashMap<String, String>,
    by_title: HashMap<String, String>,
    by_alias: HashMap<String, String>,
}

impl Resolver {
    fn from_meta(rows: &[NoteMetaRow]) -> Self {
        let mut by_path = HashMap::new();
        let mut by_stem = HashMap::new();
        let mut by_title = HashMap::new();
        let mut by_alias = HashMap::new();
        for row in rows {
            let note = &row.note;
            by_path
                .entry(note.note_id.clone())
                .or_insert(note.path.clone());
            let stem = normalize_key(&basename_without_ext(&note.path));
            by_stem.entry(stem).or_insert(note.path.clone());
            by_title
                .entry(normalize_key(&note.title))
                .or_insert(note.path.clone());
            for alias in &note.aliases {
                let norm = normalize_key(alias);
                if !norm.is_empty() {
                    by_alias.entry(norm).or_insert(note.path.clone());
                }
            }
        }
        Self {
            by_path,
            by_stem,
            by_title,
            by_alias,
        }
    }

    fn resolve(&self, target_raw: &str) -> Option<String> {
        let norm = normalize_key(target_raw);
        self.by_path
            .get(&norm)
            .or_else(|| self.by_stem.get(&norm))
            .or_else(|| self.by_title.get(&norm))
            .or_else(|| self.by_alias.get(&norm))
            .cloned()
    }
}

fn find_target_meta<'a>(rows: &'a [NoteMetaRow], path: &str) -> Option<&'a NoteMetaRow> {
    let normalized = normalize_rel_path(path, false).unwrap_or_else(|_| path.to_string());
    if let Some(found) = rows.iter().find(|r| r.note.path == normalized) {
        return Some(found);
    }
    let with_md = if normalized.to_ascii_lowercase().ends_with(".md") {
        normalized.clone()
    } else {
        format!("{normalized}.md")
    };
    if let Some(found) = rows.iter().find(|r| r.note.path == with_md) {
        return Some(found);
    }
    let key = normalize_key(normalized.trim_end_matches(".md"));
    rows.iter().find(|r| r.note.note_id == key)
}

fn target_norms(meta: &NoteMeta) -> Vec<String> {
    let mut norms = vec![
        meta.note_id.clone(),
        normalize_key(&basename_without_ext(&meta.path)),
        normalize_key(&meta.title),
    ];
    for alias in &meta.aliases {
        let norm = normalize_key(alias);
        if !norm.is_empty() {
            norms.push(norm);
        }
    }
    norms.sort();
    norms.dedup();
    norms
}

pub fn backlinks(vault_id: &str, path: &str) -> Result<Vec<BacklinkEntry>> {
    with_index(vault_id, |index| {
        let rows = load_note_meta(index)?;
        let Some(target) = find_target_meta(&rows, path) else {
            return Ok(Vec::new());
        };
        let resolver = Resolver::from_meta(&rows);
        let variants = target_norms(&target.note);
        let placeholders = vec!["?"; variants.len()].join(",");
        let sql = format!(
            "SELECT l.source_path, l.target_raw, l.relation_type, l.alias, l.heading, l.note, l.origin, l.start_u16
             FROM links l WHERE l.target_norm IN ({placeholders})
             ORDER BY l.source_path, l.id"
        );
        let mut stmt = index.connection().prepare(&sql)?;
        let rows_link = stmt
            .query_map(params_from_iter(variants.iter()), |row| {
                Ok((
                    row.get::<_, String>(0)?,
                    row.get::<_, String>(1)?,
                    row.get::<_, Option<String>>(2)?,
                    row.get::<_, Option<String>>(3)?,
                    row.get::<_, Option<String>>(4)?,
                    row.get::<_, Option<String>>(5)?,
                    row.get::<_, String>(6)?,
                    row.get::<_, i64>(7)?,
                ))
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;

        let mut cache: HashMap<String, Option<ParsedNote>> = HashMap::new();
        let mut out = Vec::new();
        for (source_path, target_raw, relation_type, alias, heading, note, origin, start_u16) in
            rows_link
        {
            if source_path == target.note.path {
                continue;
            }
            if resolver.resolve(&target_raw).as_deref() != Some(target.note.path.as_str()) {
                continue;
            }
            let source_note = cache
                .entry(source_path.clone())
                .or_insert_with(|| index.load_note(&source_path).ok().flatten())
                .as_ref();
            let (line, context) = match source_note {
                Some(note) => context_at_utf16(&note.raw_content, start_u16),
                None => (0, String::new()),
            };
            out.push(BacklinkEntry {
                source_path: source_path.clone(),
                source_title: source_note
                    .map(|n| n.title.clone())
                    .unwrap_or_else(|| basename_without_ext(&source_path)),
                relation_type,
                alias,
                heading,
                note,
                origin: origin_from_db(&origin),
                line,
                context,
            });
        }
        Ok(out)
    })
}

pub fn outgoing_links(vault_id: &str, path: &str) -> Result<Vec<OutgoingLinkEntry>> {
    with_index(vault_id, |index| {
        let rows = load_note_meta(index)?;
        let Some(target) = find_target_meta(&rows, path) else {
            return Ok(Vec::new());
        };
        let resolver = Resolver::from_meta(&rows);
        let Some(note) = index.load_note(&target.note.path)? else {
            return Ok(Vec::new());
        };
        let mut stmt = index.connection().prepare(
            "SELECT target_raw, relation_type, alias, heading, note, origin, start_u16
             FROM links WHERE source_path = ?1 ORDER BY id",
        )?;
        let rows_link = stmt
            .query_map([&note.path], |row| {
                Ok((
                    row.get::<_, String>(0)?,
                    row.get::<_, Option<String>>(1)?,
                    row.get::<_, Option<String>>(2)?,
                    row.get::<_, Option<String>>(3)?,
                    row.get::<_, Option<String>>(4)?,
                    row.get::<_, String>(5)?,
                    row.get::<_, i64>(6)?,
                ))
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        let mut out = Vec::new();
        for (target_raw, relation_type, alias, heading, note_text, origin, start_u16) in rows_link {
            let resolved_path = resolver.resolve(&target_raw);
            let (line, context) = context_at_utf16(&note.raw_content, start_u16);
            out.push(OutgoingLinkEntry {
                target: target_raw,
                resolved_path,
                relation_type,
                alias,
                heading,
                note: note_text,
                origin: origin_from_db(&origin),
                line,
                context,
            });
        }
        Ok(out)
    })
}

fn origin_from_db(origin: &str) -> RelationOrigin {
    match origin {
        "frontmatter" => RelationOrigin::Frontmatter,
        "inline_typed" => RelationOrigin::InlineTyped,
        _ => RelationOrigin::Wikilink,
    }
}

pub fn unlinked_mentions(vault_id: &str, path: &str) -> Result<Vec<UnlinkedMentionEntry>> {
    with_index(vault_id, |index| {
        let rows = load_note_meta(index)?;
        let Some(target) = find_target_meta(&rows, path) else {
            return Ok(Vec::new());
        };
        let resolver = Resolver::from_meta(&rows);
        let target_path = target.note.path.clone();

        // Source notes already linking to the target.
        let variants = target_norms(&target.note);
        let placeholders = vec!["?"; variants.len()].join(",");
        let sql = format!(
            "SELECT l.source_path, l.target_raw FROM links l WHERE l.target_norm IN ({placeholders})"
        );
        let mut stmt = index.connection().prepare(&sql)?;
        let linked: HashSet<String> = stmt
            .query_map(params_from_iter(variants.iter()), |row| {
                Ok((row.get::<_, String>(0)?, row.get::<_, String>(1)?))
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?
            .into_iter()
            .filter(|(_, target_raw)| {
                resolver.resolve(target_raw).as_deref() == Some(target_path.as_str())
            })
            .map(|(source_path, _)| source_path)
            .collect();

        let mut needles: Vec<String> = Vec::new();
        for name in std::iter::once(target.note.title.clone())
            .chain(std::iter::once(basename_without_ext(&target.note.path)))
            .chain(target.note.aliases.iter().cloned())
        {
            let folded = fold_text(name.trim());
            if !folded.is_empty() && !needles.contains(&folded) {
                needles.push(folded);
            }
        }
        if needles.is_empty() {
            return Ok(Vec::new());
        }

        // Prefilter with FTS using the target names.
        let fts_query = needles
            .iter()
            .map(|term| format!("\"{}\"", term.replace('"', "\"\"")))
            .collect::<Vec<_>>()
            .join(" OR ");
        let mut candidate_paths: Vec<String> = if let Ok(mut stmt) = index
            .connection()
            .prepare("SELECT path FROM fts_notes WHERE fts_notes MATCH ?1 ORDER BY path")
        {
            stmt.query_map([&fts_query], |row| row.get::<_, String>(0))
                .map(|rows| rows.filter_map(|r| r.ok()).collect())
                .unwrap_or_default()
        } else {
            Vec::new()
        };
        candidate_paths.sort();
        candidate_paths.dedup();

        let mut out = Vec::new();
        for source_path in candidate_paths {
            if source_path == target_path || linked.contains(&source_path) {
                continue;
            }
            let Some(note) = index.load_note(&source_path)? else {
                continue;
            };
            let (folded, map) = fold_with_map(&note.body);
            let raw = &note.raw_content;
            let body_start = parser::body_offset(raw);
            let folded_chars: Vec<char> = folded.chars().collect();
            let mut seen_lines: HashSet<i32> = HashSet::new();
            for needle in &needles {
                let mut search_from = 0usize;
                while let Some(rel) = folded[search_from..].find(needle.as_str()) {
                    let start = search_from + rel;
                    let end = start + needle.len();
                    search_from = end.max(start + 1);
                    // Boundary check on folded text.
                    let before_ok = start == 0 || {
                        let idx = folded[..start].chars().count();
                        idx == 0 || !folded_chars[idx - 1].is_alphanumeric()
                    };
                    let after_ok = end >= folded.len() || {
                        let idx = folded[..end].chars().count();
                        idx >= folded_chars.len() || !folded_chars[idx].is_alphanumeric()
                    };
                    if !before_ok || !after_ok {
                        continue;
                    }
                    let (orig_start, _orig_end) = folded_range_to_original(&map, start, end);
                    let abs_start = (body_start + orig_start).min(raw.len());
                    let (line, line_start, line_end) = line_info(raw, abs_start);
                    if !seen_lines.insert(line) {
                        continue;
                    }
                    let line_text = raw[line_start..line_end]
                        .trim_end_matches('\r')
                        .trim()
                        .to_string();
                    out.push(UnlinkedMentionEntry {
                        path: note.path.clone(),
                        title: note.title.clone(),
                        line,
                        line_text,
                    });
                }
            }
        }
        out.sort_by(|a, b| a.path.cmp(&b.path).then_with(|| a.line.cmp(&b.line)));
        Ok(out)
    })
}

// ---------------------------------------------------------------------------
// Tags, outline, properties
// ---------------------------------------------------------------------------

pub fn tags_with_counts(vault_id: &str) -> Result<Vec<TagCount>> {
    with_index(vault_id, |index| {
        let mut stmt = index
            .connection()
            .prepare("SELECT tag, COUNT(*) FROM tags GROUP BY tag ORDER BY tag")?;
        let rows = stmt
            .query_map([], |row| {
                Ok(TagCount {
                    tag: row.get(0)?,
                    count: row.get(1)?,
                })
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        Ok(rows)
    })
}

pub fn note_outline(vault_id: &str, path: &str) -> Result<Vec<OutlineEntry>> {
    with_index(vault_id, |index| {
        let rows = load_note_meta(index)?;
        let Some(target) = find_target_meta(&rows, path) else {
            return Ok(Vec::new());
        };
        let mut stmt = index.connection().prepare(
            "SELECT level, text, start_u16 FROM headings WHERE note_path = ?1 ORDER BY id",
        )?;
        let headings = stmt
            .query_map([&target.note.path], |row| {
                Ok(HeadingInfo {
                    level: row.get(0)?,
                    text: row.get(1)?,
                    start_u16: row.get(2)?,
                })
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        Ok(headings
            .into_iter()
            .map(|h| OutlineEntry {
                level: h.level,
                text: h.text,
                start_u16: h.start_u16,
            })
            .collect())
    })
}

pub fn all_properties(vault_id: &str) -> Result<Vec<PropertySummary>> {
    with_index(vault_id, |index| {
        let mut stmt = index.connection().prepare(
            "SELECT key, COUNT(*), GROUP_CONCAT(DISTINCT prop_type)
             FROM properties GROUP BY key ORDER BY key",
        )?;
        let rows = stmt
            .query_map([], |row| {
                let key: String = row.get(0)?;
                let count: i64 = row.get(1)?;
                let types_raw: Option<String> = row.get(2)?;
                let mut types: Vec<String> = types_raw
                    .unwrap_or_default()
                    .split(',')
                    .filter(|s| !s.is_empty())
                    .map(|s| s.to_string())
                    .collect();
                types.sort();
                types.dedup();
                Ok(PropertySummary {
                    key,
                    count: count as i32,
                    types,
                })
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        Ok(rows)
    })
}

#[allow(dead_code)]
fn _unused(_: Duration) {}
