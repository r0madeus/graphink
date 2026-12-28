use std::fs;
use std::path::Path;

use rust_lib_locus::api::note_api::RelationOrigin;
use rust_lib_locus::doc::parser::{parse_content, utf16_to_byte};
use rust_lib_locus::index::search::{
    all_properties, backlinks, note_outline, outgoing_links, quick_switch, search_notes,
    tags_with_counts, unlinked_mentions,
};
use rust_lib_locus::index::sync::sync_vault_notes;
use rust_lib_locus::vault::open_vault;
use tempfile::tempdir;

fn write_file(root: &Path, rel: &str, content: &str) {
    let path = root.join(rel);
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).unwrap();
    }
    fs::write(path, content).unwrap();
}

fn build_vault() -> (tempfile::TempDir, String) {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(
        root,
        "Hukuk/Anayasa.md",
        "---\ntitle: Anayasa Hukuku\naliases: [Anayasa, Temel Kanun]\ntags: [hukuk/anayasa]\nsummary: Anayasa özeti\ndate: 2026-12-26\n---\n# Anayasa\n\nİstisna hâli ve kuvvetler ayrılığı ilkesi.\n\nDayanak: [[Kanun]] ve [[Yok]].\n\n## Madde 1\n\nBu bölümde istisna kelimesi geçer.\n",
    );
    write_file(
        root,
        "Hukuk/Kanun.md",
        "---\ntitle: Kanun\ntags: [hukuk]\n---\n# Kanun\n\n[[Anayasa Hukuku]] ve yargı düzeni.\n^blok-1\n",
    );
    write_file(
        root,
        "Notlar/Diğer.md",
        "# Diğer\n\nBurada Anayasa hukuku anılıyor ama bağlantı yok.\n",
    );
    write_file(root, "notlar.txt", "yok sayılır");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    sync_vault_notes(&info.vault_id).unwrap();
    (dir, info.vault_id)
}

fn snippet_for(raw: &str, start_u16: i64, end_u16: i64) -> &str {
    let start = utf16_to_byte(raw, start_u16);
    let end = utf16_to_byte(raw, end_u16);
    &raw[start..end]
}

#[test]
fn parser_ranges_are_utf16_accurate_with_turkish_and_emoji() {
    let content = "---\ntitle: Test\n---\n# Başlık 🎯\n\nMerhaba dünya, [[Hedef|takma]] ve ikinci [[İkinci]].\n";
    let note = parse_content("Notlar/Test.md", content).unwrap();
    assert_eq!(note.headings.len(), 1);
    assert_eq!(note.headings[0].text, "Başlık 🎯");
    let emoji = content.find("🎯").unwrap();
    let emoji_u16 = content[..emoji].encode_utf16().count() as i64;
    assert!(note.headings[0].start_u16 < emoji_u16);
    let link = note.relations.iter().find(|r| r.target == "Hedef").unwrap();
    assert_eq!(
        snippet_for(content, link.start_u16, link.end_u16),
        "[[Hedef|takma]]"
    );
    assert_eq!(link.origin, RelationOrigin::Wikilink);
    assert_eq!(link.alias.as_deref(), Some("takma"));
    let second = note
        .relations
        .iter()
        .find(|r| r.target == "İkinci")
        .unwrap();
    assert_eq!(
        snippet_for(content, second.start_u16, second.end_u16),
        "[[İkinci]]"
    );
}

#[test]
fn search_supports_terms_filters_boolean_scopes_and_regex() {
    let (_dir, vault_id) = build_vault();

    // Turkish case/diacritic folding: İSTİSNA/istisna.
    let result = search_notes(&vault_id, "istisna", 50, 0).unwrap();
    assert_eq!(result.total, 2);
    assert!(result.hits.iter().all(|h| h.path == "Hukuk/Anayasa.md"));
    assert!(result.hits.iter().all(|h| !h.spans.is_empty()));

    // tag filter matches hierarchical tags (#hukuk -> hukuk/anayasa).
    let result = search_notes(&vault_id, "tag:hukuk istisna", 50, 0).unwrap();
    assert_eq!(result.total, 2);
    let result = search_notes(&vault_id, "tag:hukuk/yok", 50, 0).unwrap();
    assert_eq!(result.total, 0);

    // path and file filters.
    let result = search_notes(&vault_id, "path:Hukuk file:Kanun", 50, 0).unwrap();
    assert_eq!(result.total, 1);
    assert_eq!(result.hits[0].path, "Hukuk/Kanun.md");

    // Quoted phrase and Turkish folding.
    let result = search_notes(&vault_id, "\"kuvvetler ayriligi\"", 50, 0).unwrap();
    assert_eq!(result.total, 1);
    assert_eq!(result.hits[0].path, "Hukuk/Anayasa.md");

    // Scope operators: line / section.
    let result = search_notes(&vault_id, "line:(istisna kuvvetler)", 50, 0).unwrap();
    assert_eq!(result.total, 1);
    let result = search_notes(&vault_id, "line:(istisna yargi)", 50, 0).unwrap();
    assert_eq!(
        result.total, 0,
        "line scope must require both terms on one line"
    );
    let result = search_notes(&vault_id, "section:(istisna kuvvetler)", 50, 0).unwrap();
    assert_eq!(result.total, 1);
    let result = search_notes(&vault_id, "block:(kuvvetler ayriligi)", 50, 0).unwrap();
    assert_eq!(result.total, 1);

    // Boolean OR / negation / parentheses.
    let result = search_notes(&vault_id, "istisna OR yargi", 50, 0).unwrap();
    assert!(result.total >= 2);
    let result = search_notes(&vault_id, "tag:hukuk -kuvvetler", 50, 0).unwrap();
    assert!(result.hits.iter().all(|h| h.path != "Hukuk/Anayasa.md"));
    let result = search_notes(&vault_id, "(yargi OR istisna) path:Hukuk/Anayasa", 50, 0).unwrap();
    assert_eq!(result.total, 2);

    // Regex query and invalid regex error.
    let result = search_notes(&vault_id, "/kuvvetler.*ayr/", 50, 0).unwrap();
    assert_eq!(result.total, 1);
    assert!(search_notes(&vault_id, "/[/", 50, 0).is_err());

    // Pagination.
    let page1 = search_notes(&vault_id, "istisna", 1, 0).unwrap();
    let page2 = search_notes(&vault_id, "istisna", 1, 1).unwrap();
    assert_eq!(page1.total, 2);
    assert_eq!(page1.hits.len(), 1);
    assert_eq!(page2.hits.len(), 1);
    assert_ne!(page1.hits[0].line, page2.hits[0].line);

    // Empty query.
    let empty = search_notes(&vault_id, "   ", 50, 0).unwrap();
    assert_eq!(empty.total, 0);
}

#[test]
fn quick_switch_fuzzy_matches_titles_aliases_and_recency() {
    let (_dir, vault_id) = build_vault();

    let results = quick_switch(&vault_id, "anh", Vec::new(), 10).unwrap();
    assert!(!results.is_empty());
    assert!(results.iter().any(|r| r.path == "Hukuk/Anayasa.md"));

    let results = quick_switch(&vault_id, "temel", Vec::new(), 10).unwrap();
    assert_eq!(results[0].path, "Hukuk/Anayasa.md"); // alias match

    let results = quick_switch(&vault_id, "", vec!["Hukuk/Kanun.md".to_string()], 10).unwrap();
    assert_eq!(results[0].path, "Hukuk/Kanun.md");
    assert_eq!(results.len(), 3);
}

#[test]
fn backlinks_outgoing_unlinked_mentions_tags_outline_properties() {
    let (dir, vault_id) = build_vault();

    let out = outgoing_links(&vault_id, "Hukuk/Anayasa.md").unwrap();
    assert_eq!(out.len(), 2);
    let kanun_link = out.iter().find(|l| l.target == "Kanun").unwrap();
    assert_eq!(kanun_link.resolved_path.as_deref(), Some("Hukuk/Kanun.md"));
    let ghost = out.iter().find(|l| l.target == "Yok").unwrap();
    assert!(ghost.resolved_path.is_none());

    // Add a title-based link source and verify backlinks across path/title/alias forms.
    write_file(
        dir.path(),
        "Notlar/Geri.md",
        "# Geri\n\nBak [[Anayasa]] ve [[Hukuk/Anayasa|metin]].\n",
    );
    let info = open_vault(dir.path().to_str().unwrap()).unwrap();
    sync_vault_notes(&info.vault_id).unwrap();
    let back = backlinks(&vault_id, "Hukuk/Anayasa.md").unwrap();
    let sources: Vec<&str> = back.iter().map(|b| b.source_path.as_str()).collect();
    assert!(sources.contains(&"Hukuk/Kanun.md"));
    assert!(sources.contains(&"Notlar/Geri.md"));
    assert!(back.iter().all(|b| !b.context.is_empty() && b.line >= 1));
    let geri_links: Vec<_> = back
        .iter()
        .filter(|b| b.source_path == "Notlar/Geri.md")
        .collect();
    assert_eq!(geri_links.len(), 2);

    // Unlinked mention: Diğer.md mentions the title but has no link; Geri/Kanun are linked.
    let mentions = unlinked_mentions(&vault_id, "Hukuk/Anayasa.md").unwrap();
    let mention_paths: Vec<&str> = mentions.iter().map(|m| m.path.as_str()).collect();
    assert!(mention_paths.contains(&"Notlar/Diğer.md"));
    assert!(!mention_paths.contains(&"Hukuk/Kanun.md"));
    assert!(!mention_paths.contains(&"Notlar/Geri.md"));

    let tags = tags_with_counts(&vault_id).unwrap();
    assert!(tags
        .iter()
        .any(|t| t.tag == "hukuk/anayasa" && t.count == 1));
    assert!(tags.iter().any(|t| t.tag == "hukuk" && t.count == 1));

    let outline = note_outline(&vault_id, "Hukuk/Anayasa.md").unwrap();
    let texts: Vec<&str> = outline.iter().map(|o| o.text.as_str()).collect();
    assert_eq!(texts, vec!["Anayasa", "Madde 1"]);
    assert_eq!(outline[0].level, 1);
    assert_eq!(outline[1].level, 2);

    let props = all_properties(&vault_id).unwrap();
    let title_prop = props.iter().find(|p| p.key == "title").unwrap();
    assert_eq!(title_prop.count, 2);
    let date_prop = props.iter().find(|p| p.key == "date").unwrap();
    assert_eq!(date_prop.types, vec!["date".to_string()]);
}

#[test]
fn search_supports_obsidian_operator_extensions() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(
        root,
        "Notlar/Gorev.md",
        "---\ntitle: Görev Notu\nstatus: Draft\nduration: 3\ntags: [is]\nempty:\n---\n# Görev\n\n- [ ] call Sam\n- [x] email Alex\n\nHappyCat burada ama happycat değil.\n",
    );
    write_file(
        root,
        "Notlar/Diger.md",
        "---\ntitle: Diğer\nstatus: Published\nduration: 12\n---\n# Diğer\n\n- [ ] call Alex\n\nsadece kucuk harf happycat.\n",
    );
    let info = open_vault(root.to_str().unwrap()).unwrap();
    sync_vault_notes(&info.vault_id).unwrap();
    let id = info.vault_id;

    // content: only matches body; match-case: exact case; ignore-case: folded.
    let result = search_notes(&id, "content:(happycat)", 50, 0).unwrap();
    assert!(result
        .hits
        .iter()
        .all(|h| h.path == "Notlar/Gorev.md" || h.path == "Notlar/Diger.md"));
    let result = search_notes(&id, "match-case:HappyCat", 50, 0).unwrap();
    assert!(result.hits.iter().any(|h| h.path == "Notlar/Gorev.md"));
    assert!(result
        .hits
        .iter()
        .all(|h| h.path != "Notlar/Gorev.md" || h.line_text.contains("HappyCat")));
    let result = search_notes(&id, "ignore-case:HAPPYCAT", 50, 0).unwrap();
    assert!(result.total >= 2);

    // task operators.
    let todo = search_notes(&id, "task-todo:call", 50, 0).unwrap();
    assert!(todo.hits.iter().any(|h| h.path == "Notlar/Gorev.md"));
    assert!(todo.hits.iter().any(|h| h.path == "Notlar/Diger.md"));
    assert!(todo
        .hits
        .iter()
        .all(|h| h.path != "Notlar/Gorev.md" || !h.line_text.is_empty()));
    let done = search_notes(&id, "task-done:email", 50, 0).unwrap();
    assert_eq!(done.total, 1);
    assert_eq!(done.hits[0].path, "Notlar/Gorev.md");
    let any_task = search_notes(&id, "task:Alex", 50, 0).unwrap();
    assert!(any_task.hits.iter().any(|h| h.path == "Notlar/Diger.md"));

    // property queries.
    let draft = search_notes(&id, "[status:Draft]", 50, 0).unwrap();
    assert_eq!(draft.total, 1);
    assert_eq!(draft.hits[0].path, "Notlar/Gorev.md");
    let either = search_notes(&id, "[status:Draft OR Published]", 50, 0).unwrap();
    assert_eq!(
        either
            .hits
            .iter()
            .map(|h| h.path.as_str())
            .collect::<std::collections::BTreeSet<_>>()
            .len(),
        2
    );
    let short = search_notes(&id, "[duration:<5]", 50, 0).unwrap();
    assert_eq!(short.hits[0].path, "Notlar/Gorev.md");
    let empty = search_notes(&id, "[empty:null]", 50, 0).unwrap();
    assert_eq!(empty.total, 1);
    assert_eq!(empty.hits[0].path, "Notlar/Gorev.md");
    let has_prop = search_notes(&id, "[duration]", 50, 0).unwrap();
    assert_eq!(
        has_prop
            .hits
            .iter()
            .map(|h| h.path.as_str())
            .collect::<std::collections::BTreeSet<_>>()
            .len(),
        2
    );
}

#[test]
fn task_search_returns_task_line_spans_and_rejects_multichar_markers() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(
        root,
        "Tasks.md",
        "# Header line\n\nIntro paragraph.\n\n- [foo] fake task should not match\n- [ ] call Sam about contract\n- [x] email Alex\n",
    );
    write_file(root, "Case.md", "# Case\n\nNormal text.\nHappyCat here.\n");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    sync_vault_notes(&info.vault_id).unwrap();
    let id = info.vault_id;

    let fake = search_notes(&id, "task:fake", 20, 0).unwrap();
    assert_eq!(fake.total, 0);

    let todo = search_notes(&id, "task-todo:call", 20, 0).unwrap();
    assert_eq!(todo.total, 1);
    assert_eq!(todo.hits[0].path, "Tasks.md");
    assert!(
        todo.hits[0].line_text.contains("call Sam"),
        "expected task line, got: {}",
        todo.hits[0].line_text
    );
    assert!(todo.hits[0].line >= 5);
    assert!(!todo.hits[0].spans.is_empty());

    let exact = search_notes(&id, "match-case:HappyCat", 20, 0).unwrap();
    assert_eq!(exact.total, 1);
    assert_eq!(exact.hits[0].path, "Case.md");
    assert!(exact.hits[0].line_text.contains("HappyCat"));
    let wrong_case = search_notes(&id, "match-case:happycat", 20, 0).unwrap();
    assert_eq!(wrong_case.total, 0);
}

#[test]
fn search_tolerates_turkish_suffixes_and_typos() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(
        root,
        "Ders/Not.md",
        "# Not\n\nİstisnanın kapsamı, ağacı ve kitabı incelendi. Hukuk düzeni. Anayasa metni.\n",
    );
    write_file(root, "Ders/Kisa.md", "# Kısa\n\nistisna\n");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    sync_vault_notes(&info.vault_id).unwrap();

    // Root query matches suffixed tokens; query with suffix matches root token.
    let result = search_notes(&info.vault_id, "istisna", 50, 0).unwrap();
    assert!(
        result.hits.iter().any(|h| h.path == "Ders/Not.md"),
        "istisna should match istisnanın"
    );
    let result = search_notes(&info.vault_id, "istisnanın", 50, 0).unwrap();
    assert!(
        result.hits.iter().any(|h| h.path == "Ders/Kisa.md"),
        "istisnanın should match istisna"
    );
    // Final consonant softening: ağaç -> ağacı, kitap -> kitabı, renk -> rengi.
    assert!(search_notes(&info.vault_id, "ağaç", 50, 0).is_ok());
    let result = search_notes(&info.vault_id, "ağaç", 50, 0).unwrap();
    assert!(result.hits.iter().any(|h| h.path == "Ders/Not.md"));
    let result = search_notes(&info.vault_id, "kitap", 50, 0).unwrap();
    assert!(result.hits.iter().any(|h| h.path == "Ders/Not.md"));
    // Prefix suffix match for hukuk -> Hukuk? (case folded) and hukuk root.
    let result = search_notes(&info.vault_id, "hukuuk", 50, 0).unwrap();
    assert!(
        result.hits.iter().any(|h| h.path == "Ders/Not.md"),
        "typo hukuuk should match Hukuk"
    );
    let result = search_notes(&info.vault_id, "anayasaa", 50, 0).unwrap();
    assert!(
        result.hits.iter().any(|h| h.path == "Ders/Not.md"),
        "typo anayasaa should match Anayasa"
    );
    // Unrelated typo must not match.
    let result = search_notes(&info.vault_id, "tamamenolmayan", 50, 0).unwrap();
    assert_eq!(result.total, 0);
}
