use std::io::Cursor;

use anyhow::{bail, Result};
use quick_xml::events::{BytesStart, Event};
use quick_xml::Reader;
use zip::ZipArchive;

use crate::api::archive_api::DocxConversionResult;
use crate::archive::zip_safe::read_zip_entry;

const MAX_DOCX_BYTES: usize = 50 * 1024 * 1024;
const MAX_DOCUMENT_XML_BYTES: u64 = 20 * 1024 * 1024;

#[derive(Clone, Debug, Default)]
struct XmlNode {
    name: String,
    attrs: Vec<(String, String)>,
    text: String,
    children: Vec<XmlNode>,
}

impl XmlNode {
    fn attr(&self, local_name: &str) -> Option<&str> {
        self.attrs
            .iter()
            .find(|(key, _)| key == local_name)
            .map(|(_, value)| value.as_str())
    }

    fn descendants<'a>(&'a self, name: &str, out: &mut Vec<&'a XmlNode>) {
        for child in &self.children {
            if child.name == name {
                out.push(child);
            }
            child.descendants(name, out);
        }
    }

    fn first_descendant<'a>(&'a self, name: &str) -> Option<&'a XmlNode> {
        for child in &self.children {
            if child.name == name {
                return Some(child);
            }
            if let Some(found) = child.first_descendant(name) {
                return Some(found);
            }
        }
        None
    }
}

fn local_name(raw: &str) -> String {
    raw.rsplit(':').next().unwrap_or(raw).to_string()
}

fn node_from_start(element: &BytesStart<'_>) -> Result<XmlNode> {
    let name = local_name(element.name().as_ref());
    let mut attrs = Vec::new();
    for attr in element.attributes().with_checks(false) {
        let attr = attr.map_err(|err| anyhow::anyhow!("Invalid DOCX XML: {err}"))?;
        let key = local_name(attr.key.as_ref());
        let value = attr
            .normalized_value(quick_xml::XmlVersion::Implicit1_0)
            .map_err(|err| anyhow::anyhow!("Invalid DOCX XML: {err}"))?
            .into_owned();
        attrs.push((key, value));
    }
    Ok(XmlNode {
        name,
        attrs,
        text: String::new(),
        children: Vec::new(),
    })
}

fn parse_xml(xml: &str) -> Result<XmlNode> {
    let mut reader = Reader::from_str(xml);
    let mut stack: Vec<XmlNode> = Vec::new();
    let mut root: Option<XmlNode> = None;
    loop {
        let event = reader
            .read_event()
            .map_err(|err| anyhow::anyhow!("Invalid DOCX XML: {err}"))?;
        match event {
            Event::Start(element) => {
                stack.push(node_from_start(&element)?);
            }
            Event::Empty(element) => {
                let node = node_from_start(&element)?;
                if let Some(parent) = stack.last_mut() {
                    parent.children.push(node);
                } else {
                    root = Some(node);
                }
            }
            Event::End(_) => {
                if let Some(node) = stack.pop() {
                    if let Some(parent) = stack.last_mut() {
                        parent.children.push(node);
                    } else {
                        root = Some(node);
                    }
                }
            }
            Event::Text(text) => {
                if let Some(parent) = stack.last_mut() {
                    parent.text.push_str(&text.xml10_content());
                }
            }
            Event::CData(text) => {
                if let Some(parent) = stack.last_mut() {
                    parent.text.push_str(&text.xml10_content());
                }
            }
            Event::GeneralRef(reference) => {
                let resolved = match reference
                    .resolve_char_ref()
                    .map_err(|err| anyhow::anyhow!("Invalid DOCX XML: {err}"))?
                {
                    Some(ch) => ch.to_string(),
                    None => match reference.as_ref() {
                        "amp" => "&".to_string(),
                        "lt" => "<".to_string(),
                        "gt" => ">".to_string(),
                        "quot" => "\"".to_string(),
                        "apos" => "'".to_string(),
                        other => format!("&{other};"),
                    },
                };
                if let Some(parent) = stack.last_mut() {
                    parent.text.push_str(&resolved);
                }
            }
            Event::Eof => break,
            _ => {}
        }
    }
    root.ok_or_else(|| anyhow::anyhow!("Invalid DOCX XML: missing root element"))
}

fn is_truthy_toggle(element: &XmlNode) -> bool {
    let Some(value) = element.attr("val") else {
        return true;
    };
    let lower = value.trim().to_lowercase();
    lower != "0" && lower != "false" && lower != "off"
}

fn has_direct_descendant(run: &XmlNode, local: &str) -> bool {
    for child in &run.children {
        if child.name == local {
            return is_truthy_toggle(child);
        }
        if child.name == "rPr" {
            for inner in &child.children {
                if inner.name == local {
                    return is_truthy_toggle(inner);
                }
            }
        }
    }
    false
}

enum InlineItem<'a> {
    Text(String, Option<&'a XmlNode>),
    Tab,
    Break,
}

fn collect_inline<'a>(
    node: &'a XmlNode,
    current_run: Option<&'a XmlNode>,
    out: &mut Vec<InlineItem<'a>>,
) {
    for child in &node.children {
        let run = if child.name == "r" {
            Some(child)
        } else {
            current_run
        };
        match child.name.as_str() {
            "t" => out.push(InlineItem::Text(child.text.clone(), run)),
            "tab" => out.push(InlineItem::Tab),
            "br" | "cr" => out.push(InlineItem::Break),
            _ => collect_inline(child, run, out),
        }
    }
}

fn heading_level(style: Option<&str>) -> Option<usize> {
    let style = style?.trim().to_lowercase();
    if style == "title" {
        return Some(1);
    }
    let rest = style.strip_prefix("heading")?.trim();
    let level: usize = rest.parse().ok()?;
    if (1..=6).contains(&level) {
        Some(level)
    } else {
        None
    }
}

fn paragraph_markdown(paragraph: &XmlNode) -> String {
    let mut is_list = false;
    let mut style: Option<String> = None;
    // Preserve document order for style/numPr overrides by walking all
    // descendants once.
    fn walk_meta(node: &XmlNode, style: &mut Option<String>, is_list: &mut bool) {
        for child in &node.children {
            if child.name == "pStyle" {
                if let Some(value) = child.attr("val") {
                    *style = Some(value.to_string());
                }
            } else if child.name == "numPr" {
                *is_list = true;
            } else {
                walk_meta(child, style, is_list);
            }
        }
    }
    walk_meta(paragraph, &mut style, &mut is_list);

    let mut inline = Vec::new();
    collect_inline(paragraph, None, &mut inline);
    let mut buffer = String::new();
    for item in inline {
        match item {
            InlineItem::Text(mut text, run) => {
                if let Some(run) = run {
                    let bold = has_direct_descendant(run, "b");
                    let italic = has_direct_descendant(run, "i");
                    if bold && !text.trim().is_empty() {
                        text = format!("**{text}**");
                    }
                    if italic && !text.trim().is_empty() {
                        text = format!("*{text}*");
                    }
                }
                buffer.push_str(&text);
            }
            InlineItem::Tab => buffer.push_str("    "),
            InlineItem::Break => buffer.push_str("  \n"),
        }
    }
    let mut line = buffer.trim_end().to_string();
    if line.trim().is_empty() {
        return String::new();
    }
    if let Some(level) = heading_level(style.as_deref()) {
        line = format!("{} {line}", "#".repeat(level));
    } else if is_list {
        line = format!("- {line}");
    }
    line
}

fn collect_paragraphs_in_cell<'a>(cell: &'a XmlNode, out: &mut Vec<&'a XmlNode>) {
    for child in &cell.children {
        if child.name == "tc" {
            continue;
        }
        if child.name == "p" {
            out.push(child);
        }
        collect_paragraphs_in_cell(child, out);
    }
}

fn table_markdown(table: &XmlNode) -> String {
    let mut rows: Vec<Vec<String>> = Vec::new();
    let mut row_nodes = Vec::new();
    table.descendants("tr", &mut row_nodes);
    for tr in row_nodes {
        let mut cells = Vec::new();
        for tc in tr.children.iter().filter(|child| child.name == "tc") {
            let mut paragraphs = Vec::new();
            collect_paragraphs_in_cell(tc, &mut paragraphs);
            let parts: Vec<String> = paragraphs
                .into_iter()
                .map(paragraph_markdown)
                .filter(|text| !text.trim().is_empty())
                .map(|text| text.replace("**", "").replace('|', "\\|"))
                .collect();
            cells.push(parts.join(" ").trim().to_string());
        }
        if cells.iter().any(|cell| !cell.is_empty()) {
            rows.push(cells);
        }
    }
    if rows.is_empty() {
        return String::new();
    }
    let width = rows.iter().map(Vec::len).max().unwrap_or(0);
    for row in &mut rows {
        while row.len() < width {
            row.push(String::new());
        }
    }
    let mut lines = Vec::new();
    lines.push(format!("| {} |", rows[0].join(" | ")));
    lines.push(format!("| {} |", vec!["---"; width].join(" | ")));
    for row in rows.iter().skip(1) {
        lines.push(format!("| {} |", row.join(" | ")));
    }
    lines.join("\n")
}

fn collect_sdt_paragraphs<'a>(node: &'a XmlNode, out: &mut Vec<&'a XmlNode>) {
    for child in &node.children {
        if child.name == "p" && node.name == "sdtContent" {
            out.push(child);
        }
        collect_sdt_paragraphs(child, out);
    }
}

fn walk_body(body: &XmlNode, blocks: &mut Vec<String>, block_count: &mut i32) {
    for child in &body.children {
        match child.name.as_str() {
            "p" => {
                let text = paragraph_markdown(child);
                if !text.trim().is_empty() {
                    blocks.push(text.trim_end().to_string());
                    *block_count += 1;
                }
            }
            "tbl" => {
                let table = table_markdown(child);
                if !table.trim().is_empty() {
                    blocks.push(table);
                    *block_count += 1;
                }
            }
            "sdt" => {
                let mut paragraphs = Vec::new();
                collect_sdt_paragraphs(child, &mut paragraphs);
                for paragraph in paragraphs {
                    let text = paragraph_markdown(paragraph);
                    if !text.trim().is_empty() {
                        blocks.push(text.trim_end().to_string());
                        *block_count += 1;
                    }
                }
            }
            _ => {}
        }
    }
}

pub fn convert_docx_bytes(bytes: &[u8]) -> Result<DocxConversionResult> {
    if bytes.is_empty() {
        bail!("Empty DOCX file");
    }
    if bytes.len() > MAX_DOCX_BYTES {
        bail!("DOCX file exceeds 50 MB limit");
    }
    let mut archive = ZipArchive::new(Cursor::new(bytes))
        .map_err(|err| anyhow::anyhow!("Invalid DOCX archive: {err}"))?;
    let mut document_index = None;
    for index in 0..archive.len() {
        let entry = archive
            .by_index_raw(index)
            .map_err(|err| anyhow::anyhow!("Invalid DOCX archive: {err}"))?;
        if entry.is_dir() || entry.is_symlink() {
            continue;
        }
        let Ok(entry_name) = entry.name() else {
            continue;
        };
        if entry_name.as_ref() == "word/document.xml" {
            document_index = Some(index);
            break;
        }
    }
    let Some(index) = document_index else {
        bail!("word/document.xml not found");
    };
    let mut document = archive
        .by_index_raw(index)
        .map_err(|err| anyhow::anyhow!("Invalid DOCX archive: {err}"))?;
    let size = document.size();
    if size > MAX_DOCUMENT_XML_BYTES {
        bail!("word/document.xml exceeds size limit");
    }
    let raw = read_zip_entry(&mut document, MAX_DOCUMENT_XML_BYTES)?;
    if raw.is_empty() || raw.len() as u64 > MAX_DOCUMENT_XML_BYTES {
        bail!("word/document.xml is empty or too large");
    }
    let xml_text = String::from_utf8_lossy(&raw);
    let root = parse_xml(&xml_text)?;
    let body = if root.name == "body" {
        &root
    } else {
        root.first_descendant("body").unwrap_or(&root)
    };
    let mut blocks = Vec::new();
    let mut block_count = 0i32;
    walk_body(body, &mut blocks, &mut block_count);
    let markdown = if blocks.is_empty() {
        String::new()
    } else {
        format!("{}\n", blocks.join("\n\n"))
    };
    Ok(DocxConversionResult {
        markdown,
        block_count,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;

    fn docx_zip(xml: &str) -> Vec<u8> {
        let mut out = Cursor::new(Vec::new());
        {
            let mut writer = zip::ZipWriter::new(&mut out);
            let options = zip::write::SimpleFileOptions::default()
                .compression_method(zip::CompressionMethod::Stored);
            writer.start_file("word/document.xml", options).unwrap();
            writer.write_all(xml.as_bytes()).unwrap();
            writer.finish().unwrap();
        }
        out.into_inner()
    }

    #[test]
    fn converts_paragraphs_tables_and_toggles() {
        let xml = r#"<?xml version="1.0" encoding="UTF-8"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p>
      <w:pPr><w:pStyle w:val="Heading1"/></w:pPr>
      <w:r><w:t>Başlık</w:t></w:r>
    </w:p>
    <w:p>
      <w:r><w:rPr><w:b w:val="0"/></w:rPr><w:t>Plain</w:t></w:r>
      <w:r><w:rPr><w:b/></w:rPr><w:t>Bold</w:t></w:r>
    </w:p>
    <w:tbl>
      <w:tr><w:tc><w:p><w:r><w:t>Ad</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Puan</w:t></w:r></w:p></w:tc></w:tr>
      <w:tr><w:tc><w:p><w:r><w:t>Ali</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>90</w:t></w:r></w:p></w:tc></w:tr>
    </w:tbl>
  </w:body>
</w:document>"#;
        let result = convert_docx_bytes(&docx_zip(xml)).unwrap();
        assert!(result.markdown.starts_with("# Başlık"));
        assert!(result.markdown.contains("Plain**Bold**"));
        assert!(!result.markdown.contains("**Plain**"));
        assert!(result.markdown.contains("| Ad | Puan |"));
        assert!(result.markdown.contains("| --- | --- |"));
        assert_eq!(result.block_count, 3);
    }

    #[test]
    fn rejects_invalid_or_oversized_docx() {
        let err = convert_docx_bytes(b"not a zip").unwrap_err();
        assert!(err.to_string().contains("Invalid DOCX archive"));
        let err = convert_docx_bytes(&docx_zip("<w:document><w:body/></w:document>")).unwrap();
        assert!(err.markdown.is_empty());
        let missing = {
            let mut out = Cursor::new(Vec::new());
            {
                let mut writer = zip::ZipWriter::new(&mut out);
                let options = zip::write::SimpleFileOptions::default()
                    .compression_method(zip::CompressionMethod::Stored);
                writer.start_file("other.txt", options).unwrap();
                writer.write_all(b"x").unwrap();
                writer.finish().unwrap();
            }
            out.into_inner()
        };
        assert!(convert_docx_bytes(&missing)
            .unwrap_err()
            .to_string()
            .contains("word/document.xml not found"));
    }
}
