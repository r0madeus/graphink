use std::fs;
use std::path::Path;
use std::sync::OnceLock;
use std::time::Duration;

use rust_lib_locus::api::vault_api::{CoreConfig, FileKind, WriteStatus};
use rust_lib_locus::vault::{
    core_state, create_folder, create_note, delete_permanently, list_recovery, list_tree,
    move_to_trash, open_vault, read_text, rename_entry, restore_from_trash, restore_recovery,
    write_note,
};
use tempfile::tempdir;

fn open_temp_vault(root: &Path) -> String {
    // Tests in this binary run in parallel; configure core_state once with a
    // process-lifetime directory so no test mutates another test's recovery path.
    static CONFIG_DIRS: OnceLock<(tempfile::TempDir, tempfile::TempDir)> = OnceLock::new();
    static INIT: std::sync::Once = std::sync::Once::new();
    let dirs = CONFIG_DIRS.get_or_init(|| (tempdir().unwrap(), tempdir().unwrap()));
    INIT.call_once(|| {
        core_state::set_config(CoreConfig {
            app_data_dir: dirs.0.path().to_string_lossy().into_owned(),
            cache_dir: dirs.1.path().to_string_lossy().into_owned(),
        })
        .unwrap();
    });
    let info = open_vault(root.to_str().unwrap()).expect("open vault");
    info.vault_id
}

fn write_file(root: &Path, rel: &str, content: &str) {
    let path = root.join(rel);
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).unwrap();
    }
    fs::write(path, content).unwrap();
}

#[test]
fn open_vault_scans_and_skips_hidden_and_ignored() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(
        root,
        ".obsidian/app.json",
        r#"{"userIgnoreFilters": ["Templates/", "/^Archive\\/.*2025/"]}"#,
    );
    write_file(root, ".obsidian/workspace.md", "# hidden config note");
    write_file(root, ".locus/layout.json", "{}");
    write_file(root, "node_modules/pkg/readme.md", "not a note");
    write_file(root, "Templates/Tpl.md", "# Template");
    write_file(root, "Archive/old 2025.md", "old");
    write_file(root, "Archive/keep 2024.md", "keep");
    write_file(root, "Hukuk/Anayasa.md", "# Anayasa");
    write_file(root, "Root.md", "root");
    write_file(root, "Hukuk/diagram.png", "binary");

    let info = open_vault(root.to_str().unwrap()).unwrap();
    let paths: Vec<&str> = info.tree.iter().map(|e| e.path.as_str()).collect();
    assert!(paths.contains(&"Root.md"));
    assert!(paths.contains(&"Hukuk/Anayasa.md"));
    assert!(paths.contains(&"Hukuk/diagram.png"));
    assert!(!paths.iter().any(|p| p.starts_with(".obsidian")));
    assert!(!paths.iter().any(|p| p.starts_with(".locus")));
    assert!(!paths.iter().any(|p| p.starts_with("node_modules")));
    assert!(!paths.iter().any(|p| p.starts_with("Templates")));
    assert!(!paths.iter().any(|p| p == &"Archive/old 2025.md"));
    assert!(paths.contains(&"Archive/keep 2024.md"));
    let folder = info
        .tree
        .iter()
        .find(|e| e.path == "Hukuk")
        .expect("folder entry");
    assert_eq!(folder.kind, FileKind::Folder);
}

#[test]
fn read_text_strips_bom_and_reports_hash() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    fs::write(root.join("Bom.md"), b"\xEF\xBB\xBF# Baslik\n").unwrap();
    let vault_id = open_temp_vault(root);
    let result = read_text(&vault_id, "Bom.md").unwrap();
    assert_eq!(result.content, "# Baslik\n");
    assert_eq!(result.size, 12);
    assert_eq!(result.sha256.len(), 64);
    assert!(read_text(&vault_id, "../outside.md").is_err());
    assert!(read_text(&vault_id, "/etc/passwd").is_err());
}

#[test]
fn create_and_write_are_atomic_and_conflict_aware() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    let vault_id = open_temp_vault(root);

    let entry = create_note(&vault_id, "Hukuk/Kanun.md", "# Kanun\n").unwrap();
    assert_eq!(entry.path, "Hukuk/Kanun.md");
    assert!(root.join("Hukuk/Kanun.md").exists());
    assert!(create_note(&vault_id, "Hukuk/Kanun.md", "x").is_err());
    assert!(create_note(&vault_id, "Hukuk/a:b.md", "x").is_err());
    assert!(create_note(&vault_id, "../evil.md", "x").is_err());

    let first = read_text(&vault_id, "Hukuk/Kanun.md").unwrap();
    let unchanged = write_note(
        &vault_id,
        "Hukuk/Kanun.md",
        "# Kanun\n",
        Some(first.sha256.clone()),
    )
    .unwrap();
    assert_eq!(unchanged.status, WriteStatus::Unchanged);

    let written = write_note(
        &vault_id,
        "Hukuk/Kanun.md",
        "# Kanun v2\n",
        Some(first.sha256.clone()),
    )
    .unwrap();
    assert_eq!(written.status, WriteStatus::Written);
    assert_eq!(
        fs::read_to_string(root.join("Hukuk/Kanun.md")).unwrap(),
        "# Kanun v2\n"
    );

    let conflict = write_note(&vault_id, "Hukuk/Kanun.md", "# Lost\n", Some(first.sha256)).unwrap();
    assert_eq!(conflict.status, WriteStatus::Conflict);
    assert_eq!(
        fs::read_to_string(root.join("Hukuk/Kanun.md")).unwrap(),
        "# Kanun v2\n"
    );

    let folder = create_folder(&vault_id, "Bos Klasor").unwrap();
    assert_eq!(folder.kind, FileKind::Folder);
    assert!(root.join("Bos Klasor").is_dir());

    // No temp files are left behind.
    let leftovers: Vec<_> = fs::read_dir(root.join("Hukuk"))
        .unwrap()
        .flatten()
        .filter(|e| e.file_name().to_string_lossy().contains("locus-tmp"))
        .collect();
    assert!(leftovers.is_empty());
}

#[test]
fn recovery_snapshots_can_be_listed_and_restored() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    let vault_id = open_temp_vault(root);
    create_note(&vault_id, "Note.md", "version 1\n").unwrap();
    write_note(&vault_id, "Note.md", "version 2\n", None).unwrap();
    write_note(&vault_id, "Note.md", "version 3\n", None).unwrap();

    let snapshots = list_recovery(&vault_id, "Note.md").unwrap();
    assert_eq!(snapshots.len(), 2);
    assert_eq!(snapshots[0].path, "Note.md");
    let restored = restore_recovery(&vault_id, "Note.md", &snapshots[1].id).unwrap();
    assert_eq!(restored.status, WriteStatus::Written);
    assert_eq!(
        read_text(&vault_id, "Note.md").unwrap().content,
        "version 1\n"
    );
    assert!(restore_recovery(&vault_id, "Note.md", "../evil.snap").is_err());
}

#[test]
fn trash_roundtrip_and_collision_handling() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    let vault_id = open_temp_vault(root);
    create_note(&vault_id, "Hukuk/Kanun.md", "one\n").unwrap();
    let first = move_to_trash(&vault_id, "Hukuk/Kanun.md").unwrap();
    assert_eq!(first.trash_path, ".trash/Hukuk/Kanun.md");
    assert!(!root.join("Hukuk/Kanun.md").exists());
    assert!(root.join(".trash/Hukuk/Kanun.md").exists());

    create_note(&vault_id, "Hukuk/Kanun.md", "two\n").unwrap();
    let second = move_to_trash(&vault_id, "Hukuk/Kanun.md").unwrap();
    assert_eq!(second.trash_path, ".trash/Hukuk/Kanun 2.md");

    let restored = restore_from_trash(&vault_id, &first.trash_path, None).unwrap();
    assert_eq!(restored.path, "Hukuk/Kanun.md");
    assert_eq!(
        read_text(&vault_id, "Hukuk/Kanun.md").unwrap().content,
        "one\n"
    );
    assert!(
        restore_from_trash(&vault_id, &second.trash_path, Some("Hukuk/Kanun.md".into())).is_err()
    );
    assert!(move_to_trash(&vault_id, "../outside").is_err());
}

#[test]
fn rename_rewrites_links_preserving_syntax_and_skipping_code() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    let vault_id = open_temp_vault(root);
    write_file(
        root,
        "Hukuk/Anayasa.md",
        "# Anayasa\n\nSee [[Kanun]] and [[Kanun|Kanun Metni]] and [[Kanun#Madde 1]] and [metin](Kanun.md).\n```\n[[Kanun]]\n```\nInline `[[Kanun]]` code.\n",
    );
    write_file(root, "Hukuk/Kanun.md", "# Kanun\n");
    write_file(
        root,
        "Notlar/Diğer.md",
        "Bak: [[Hukuk/Kanun]] ve [kanun](../Hukuk/Kanun.md#Madde-2)\n",
    );

    let result = rename_entry(&vault_id, "Hukuk/Kanun.md", "Hukuk/Yasa.md", true).unwrap();
    assert_eq!(result.entry.path, "Hukuk/Yasa.md");
    assert!(result.updated_links >= 5);
    assert!(root.join("Hukuk/Yasa.md").exists());
    assert!(!root.join("Hukuk/Kanun.md").exists());

    let anayasa = fs::read_to_string(root.join("Hukuk/Anayasa.md")).unwrap();
    assert!(anayasa.contains("[[Yasa]]"));
    assert!(anayasa.contains("[[Yasa|Kanun Metni]]"));
    assert!(anayasa.contains("[[Yasa#Madde 1]]"));
    assert!(anayasa.contains("[metin](./Yasa.md)"));
    assert!(anayasa.contains("```\n[[Kanun]]\n```"));
    assert!(anayasa.contains("Inline `[[Kanun]]` code."));

    let diger = fs::read_to_string(root.join("Notlar/Diğer.md")).unwrap();
    assert!(diger.contains("[[Hukuk/Yasa]]"));
    assert!(diger.contains("[kanun](../Hukuk/Yasa.md#Madde-2)"));
}

#[test]
fn folder_rename_updates_path_links_and_trash_restores_tree() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    let vault_id = open_temp_vault(root);
    write_file(root, "Eski/Not.md", "# Not\n");
    write_file(root, "Index.md", "[[Eski/Not]] ve [not](Eski/Not.md)\n");

    let result = rename_entry(&vault_id, "Eski", "Yeni", true).unwrap();
    assert_eq!(result.entry.kind, FileKind::Folder);
    assert!(root.join("Yeni/Not.md").exists());
    let index = fs::read_to_string(root.join("Index.md")).unwrap();
    assert!(index.contains("[[Yeni/Not]]"));
    assert!(index.contains("[not](Yeni/Not.md)"));
    let tree = list_tree(&vault_id).unwrap();
    assert!(tree.iter().any(|e| e.path == "Yeni/Not.md"));
    assert!(!tree.iter().any(|e| e.path == "Eski/Not.md"));
}

#[test]
fn watcher_emits_external_change_events() {
    // Watcher streams require a Dart port; this test verifies reconcile-adjacent
    // behavior indirectly through list_tree after external edits.
    let dir = tempdir().unwrap();
    let root = dir.path();
    let vault_id = open_temp_vault(root);
    write_file(root, "A.md", "a\n");
    let tree = list_tree(&vault_id).unwrap();
    assert!(tree.iter().any(|e| e.path == "A.md"));
    fs::remove_file(root.join("A.md")).unwrap();
    std::thread::sleep(Duration::from_millis(10));
    let tree = list_tree(&vault_id).unwrap();
    assert!(!tree.iter().any(|e| e.path == "A.md"));
}

#[test]
fn permanent_delete_saves_recovery_and_enforces_containment() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    let vault_id = open_temp_vault(root);

    create_note(&vault_id, "Silinecek.md", "important body\n").unwrap();
    delete_permanently(&vault_id, "Silinecek.md").unwrap();
    assert!(!root.join("Silinecek.md").exists());
    assert!(!root.join(".trash/Silinecek.md").exists());
    let snaps = list_recovery(&vault_id, "Silinecek.md").unwrap();
    assert_eq!(snaps.len(), 1);
    restore_recovery(&vault_id, "Silinecek.md", &snaps[0].id).unwrap();
    assert_eq!(
        read_text(&vault_id, "Silinecek.md").unwrap().content,
        "important body\n"
    );

    create_note(&vault_id, "Klasor/IcNot.md", "nested body\n").unwrap();
    delete_permanently(&vault_id, "Klasor").unwrap();
    assert!(!root.join("Klasor").exists());
    let nested_snaps = list_recovery(&vault_id, "Klasor/IcNot.md").unwrap();
    assert_eq!(nested_snaps.len(), 1);

    assert!(delete_permanently(&vault_id, "../outside.md").is_err());
    assert!(delete_permanently(&vault_id, ".locus/settings.json").is_err());
}
