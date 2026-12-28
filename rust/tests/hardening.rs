use std::fs;
use std::path::Path;
use std::time::Instant;

use rust_lib_locus::api::vault_api::WriteStatus;
use rust_lib_locus::index::search::search_notes;
use rust_lib_locus::index::sync::sync_vault_notes;
use rust_lib_locus::vault::{
    create_note, list_recovery, open_vault, read_text, restore_recovery, write_note,
};
use tempfile::tempdir;

fn write_file(root: &Path, rel: &str, content: &str) {
    let path = root.join(rel);
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).unwrap();
    }
    fs::write(path, content).unwrap();
}

#[test]
fn large_five_megabyte_note_is_parsed_indexed_and_recovered() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id;
    let mut content = String::with_capacity(5 * 1024 * 1024 + 64);
    content.push_str("# Büyük not\n\nözelkelime burada\n\n#etiket [[Bağlantı]]\n\n");
    while content.len() < 5 * 1024 * 1024 {
        content.push_str("düz metin tekrar eden büyük içerik. ");
    }
    let started = Instant::now();
    create_note(&vault_id, "Büyük Not.md", &content).unwrap();
    let summary = rust_lib_locus::index::sync::sync_vault(&vault_id).unwrap();
    assert_eq!(summary.total, 1);
    assert!(summary.indexed <= 1);
    let notes = sync_vault_notes(&vault_id).unwrap();
    assert_eq!(notes.len(), 1);
    assert!(notes[0].raw_content.len() >= 5 * 1024 * 1024);
    assert!(notes[0].tags.contains(&"etiket".to_string()));
    let results = search_notes(&vault_id, "ozelkelime", 5, 0).unwrap();
    assert_eq!(results.total, 1);
    assert_eq!(results.hits[0].path, "Büyük Not.md");

    // Overwriting a large note snapshots it and can restore it.
    let second = format!("{content}\nSon satır.\n");
    let written = write_note(&vault_id, "Büyük Not.md", &second, None).unwrap();
    assert_eq!(written.status, WriteStatus::Written);
    let snapshots = list_recovery(&vault_id, "Büyük Not.md").unwrap();
    assert!(!snapshots.is_empty());
    restore_recovery(&vault_id, "Büyük Not.md", &snapshots[0].id).unwrap();
    let restored = read_text(&vault_id, "Büyük Not.md").unwrap();
    assert_eq!(restored.content.len(), content.len());
    let elapsed = started.elapsed();
    assert!(
        elapsed.as_secs() < 20,
        "5MB note pipeline took too long: {:?}",
        elapsed
    );
}

#[test]
fn recovery_snapshots_are_capped_to_twenty_per_note() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id;
    create_note(&vault_id, "Note.md", "version 0\n").unwrap();
    for i in 1..26 {
        write_note(&vault_id, "Note.md", &format!("version {i}\n"), None).unwrap();
    }
    let snapshots = list_recovery(&vault_id, "Note.md").unwrap();
    assert_eq!(snapshots.len(), 20);
}

#[cfg(unix)]
#[test]
fn permission_denied_writes_fail_cleanly_without_losing_content() {
    use std::os::unix::fs::PermissionsExt;
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(root, "Hukuk/Not.md", "# Orijinal\n");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id;
    let folder = root.join("Hukuk");
    fs::set_permissions(&folder, fs::Permissions::from_mode(0o555)).unwrap();
    let result = write_note(&vault_id, "Hukuk/Not.md", "# Değişti\n", None);
    let create = create_note(&vault_id, "Hukuk/Yeni.md", "# Yeni\n");
    fs::set_permissions(&folder, fs::Permissions::from_mode(0o755)).unwrap();
    assert!(result.is_err(), "write in read-only dir should fail");
    assert!(create.is_err(), "create in read-only dir should fail");
    assert_eq!(
        fs::read_to_string(root.join("Hukuk/Not.md")).unwrap(),
        "# Orijinal\n"
    );
    let leftovers: Vec<String> = fs::read_dir(&folder)
        .unwrap()
        .flatten()
        .map(|entry| entry.file_name().to_string_lossy().into_owned())
        .filter(|name| name.contains("locus-tmp"))
        .collect();
    assert!(leftovers.is_empty(), "temp files leaked: {:?}", leftovers);
}

#[test]
fn deleting_a_vault_with_broken_index_does_not_block_reading() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(root, "A.md", "# A\n");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id;
    // Simulate a stale/corrupt sidecar without touching the notes.
    write_file(root, ".locus/settings.json", "{not json");
    write_file(root, ".locus/workspace.json", "not json");
    let snapshot = sync_vault_notes(&vault_id).unwrap();
    assert_eq!(snapshot.len(), 1);
    let read = read_text(&vault_id, "A.md").unwrap();
    assert_eq!(read.content, "# A\n");
}

#[cfg(unix)]
#[test]
fn external_symlinks_are_not_scanned_readable_or_writable() {
    use std::os::unix::fs::symlink;
    let dir = tempdir().unwrap();
    let root = dir.path().join("vault");
    fs::create_dir_all(&root).unwrap();
    let outside_dir = tempdir().unwrap();
    let secret = outside_dir.path().join("secret.md");
    fs::write(&secret, "# Secret\n\ntop secret\n").unwrap();
    symlink(&secret, root.join("leak.md")).unwrap();
    write_file(&root, "Inside.md", "# Inside\n");

    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id;
    let tree = rust_lib_locus::vault::list_tree(&vault_id).unwrap();
    assert!(!tree.iter().any(|e| e.path == "leak.md"));
    assert!(read_text(&vault_id, "leak.md").is_err());
    assert!(write_note(&vault_id, "leak.md", "# Hacked\n", None).is_err());
    assert_eq!(
        fs::read_to_string(&secret).unwrap(),
        "# Secret\n\ntop secret\n"
    );
    // Internal symlinks still resolve within the vault.
    symlink(root.join("Inside.md"), root.join("alias.md")).unwrap();
    let info2 = open_vault(root.to_str().unwrap()).unwrap();
    let tree2 = rust_lib_locus::vault::list_tree(&info2.vault_id).unwrap();
    assert!(tree2.iter().any(|e| e.path == "alias.md"));
    assert_eq!(
        read_text(&info2.vault_id, "alias.md").unwrap().content,
        "# Inside\n"
    );
}
