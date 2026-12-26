use std::fs;
use std::path::Path;
use std::thread;
use std::time::Duration;

use rust_lib_graphink::api::vault_api::WriteStatus;
use rust_lib_graphink::index::sync::{list_notes, refresh_note, sync_vault, sync_vault_notes};
use rust_lib_graphink::vault::{
    move_to_trash, open_vault, rename_entry, restore_from_trash, write_note,
};
use tempfile::tempdir;

fn write_file(root: &Path, rel: &str, content: &str) {
    let path = root.join(rel);
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).unwrap();
    }
    fs::write(path, content).unwrap();
}

fn open_vault_id(root: &Path) -> String {
    open_vault(root.to_str().unwrap()).unwrap().vault_id
}

#[test]
fn sync_indexes_notes_incrementally_and_removes_deleted_notes() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(
        root,
        "Hukuk/Anayasa.md",
        "---\ntitle: Anayasa\ntags:\n  - hukuk/anayasa\nsummary: Temel kanun\n---\n# Anayasa\n\n[[Kanun]] ve [[Eksik]]\n",
    );
    write_file(root, "Hukuk/Kanun.md", "# Kanun\n\nAçıklama metni.\n");
    write_file(
        root,
        ".obsidian/app.json",
        r#"{"userIgnoreFilters": ["Templates/"]}"#,
    );
    write_file(root, "Templates/Tpl.md", "# Template\n");
    write_file(root, "notlar.txt", "not a markdown note");

    let vault_id = open_vault_id(root);
    let notes = sync_vault_notes(&vault_id).unwrap();
    assert_eq!(notes.len(), 2);
    let anayasa = notes.iter().find(|n| n.path == "Hukuk/Anayasa.md").unwrap();
    assert_eq!(anayasa.title, "Anayasa");
    assert_eq!(anayasa.tags, vec!["hukuk/anayasa".to_string()]);
    assert_eq!(anayasa.summary, "Temel kanun");
    assert_eq!(anayasa.relations.len(), 2);
    assert_eq!(anayasa.word_count, 5);

    // Second sync is a no-op.
    let second = sync_vault(&vault_id).unwrap();
    assert_eq!(second.indexed, 0);
    assert_eq!(second.removed, 0);
    assert_eq!(second.total, 2);

    // External modification is picked up incrementally.
    thread::sleep(Duration::from_millis(20));
    write_file(
        root,
        "Hukuk/Kanun.md",
        "# Kanun\n\nGüncellenmiş metin [[Anayasa]].\n",
    );
    let third = sync_vault(&vault_id).unwrap();
    assert_eq!(third.indexed, 1);
    let updated = list_notes(&vault_id)
        .unwrap()
        .into_iter()
        .find(|n| n.path == "Hukuk/Kanun.md")
        .unwrap();
    assert!(updated.relations.iter().any(|r| r.target == "Anayasa"));

    // External deletion removes the note from the index.
    fs::remove_file(root.join("Hukuk/Kanun.md")).unwrap();
    let fourth = sync_vault(&vault_id).unwrap();
    assert_eq!(fourth.removed, 1);
    assert_eq!(fourth.total, 1);
    assert!(!list_notes(&vault_id)
        .unwrap()
        .iter()
        .any(|n| n.path == "Hukuk/Kanun.md"));
}

#[test]
fn refresh_note_updates_single_index_entry_and_handles_delete() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(root, "A.md", "# A\n");
    let vault_id = open_vault_id(root);
    assert_eq!(sync_vault_notes(&vault_id).unwrap().len(), 1);

    thread::sleep(Duration::from_millis(20));
    write_file(root, "A.md", "# A\n\nyeni [[B]] bağlantısı\n");
    let refreshed = refresh_note(&vault_id, "A.md").unwrap().expect("note");
    assert_eq!(refreshed.relations.len(), 1);
    assert_eq!(refreshed.relations[0].target, "B");
    assert_eq!(list_notes(&vault_id).unwrap()[0].relations.len(), 1);

    fs::remove_file(root.join("A.md")).unwrap();
    assert!(refresh_note(&vault_id, "A.md").unwrap().is_none());
    assert!(list_notes(&vault_id).unwrap().is_empty());
}

#[test]
fn vault_ops_keep_index_in_sync() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(root, "Kaynak.md", "Bak: [[Hedef]]\n");
    write_file(root, "Hedef.md", "# Hedef\n");
    let vault_id = open_vault_id(root);
    sync_vault_notes(&vault_id).unwrap();

    // Write through ops updates the index.
    let read = rust_lib_graphink::vault::read_text(&vault_id, "Hedef.md").unwrap();
    let write = write_note(
        &vault_id,
        "Hedef.md",
        "# Hedef\n\nYeni içerik [[Kaynak]]\n",
        Some(read.sha256),
    )
    .unwrap();
    assert_eq!(write.status, WriteStatus::Written);
    let hedef = list_notes(&vault_id)
        .unwrap()
        .into_iter()
        .find(|n| n.path == "Hedef.md")
        .unwrap();
    assert_eq!(hedef.relations.len(), 1);

    // Rename rewrites links and updates index paths.
    rename_entry(&vault_id, "Hedef.md", "Yeni Hedef.md", true).unwrap();
    let notes = list_notes(&vault_id).unwrap();
    assert!(notes.iter().any(|n| n.path == "Yeni Hedef.md"));
    assert!(!notes.iter().any(|n| n.path == "Hedef.md"));
    let kaynak = notes.iter().find(|n| n.path == "Kaynak.md").unwrap();
    assert!(kaynak.relations.iter().any(|r| r.target == "Yeni Hedef"));

    // Trash removes from index, restore brings it back.
    let trashed = move_to_trash(&vault_id, "Yeni Hedef.md").unwrap();
    assert!(!list_notes(&vault_id)
        .unwrap()
        .iter()
        .any(|n| n.path == "Yeni Hedef.md"));
    restore_from_trash(&vault_id, &trashed.trash_path, None).unwrap();
    assert!(list_notes(&vault_id)
        .unwrap()
        .iter()
        .any(|n| n.path == "Yeni Hedef.md"));
}

#[test]
fn corrupt_index_database_is_recreated_automatically() {
    use rust_lib_graphink::index::IndexStore;
    let id = format!("corrupt-test-{}", std::process::id());
    let cache_root = std::env::temp_dir().join("graphink_core_cache");
    let db_dir = cache_root.join("vaults").join(&id);
    fs::create_dir_all(&db_dir).unwrap();
    fs::write(db_dir.join("index.sqlite"), b"not a sqlite database").unwrap();
    let store = IndexStore::open(&id).expect("index should recover from corrupt file");
    let summary = store.find_existing_paths().unwrap();
    assert!(summary.is_empty());
    let _ = fs::remove_dir_all(db_dir);
}
