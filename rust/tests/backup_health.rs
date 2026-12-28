use std::fs;
use std::io::Write;
use std::path::Path;

use rust_lib_locus::vault::{backup, check_vault_health, create_note, open_vault, write_note};
use tempfile::tempdir;
use zip::write::SimpleFileOptions;
use zip::ZipWriter;

fn write_file(root: &Path, rel: &str, content: &str) {
    let path = root.join(rel);
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).unwrap();
    }
    fs::write(path, content).unwrap();
}

#[test]
fn backup_and_restore_roundtrip_preserves_notes_and_sidecars() {
    let vault_dir = tempdir().unwrap();
    let root = vault_dir.path();
    write_file(root, "Hukuk/Not.md", "# Not\n\n[[Diğer]]\n");
    write_file(root, "Diğer.md", "# Diğer\n");
    write_file(root, "attachments/resim.png", "fake-image-bytes");
    write_file(root, ".locus/settings.json", r#"{"fontScale":1.1}"#);
    write_file(root, ".obsidian/app.json", r#"{"legacy":true}"#);
    write_file(root, ".trash/eski.md", "old");
    write_file(root, ".git/config", "[core]");
    let info = open_vault(root.to_str().unwrap()).unwrap();

    let backup_dir = tempdir().unwrap();
    let backup_path = backup_dir.path().join("kasa-yedegi.zip");
    let backup = backup::backup_vault(&info.vault_id, backup_path.to_str().unwrap()).unwrap();
    assert!(backup_path.is_file());
    assert_eq!(backup.file_count, 5); // 2 notes + attachment + 2 sidecars
    assert!(backup.total_bytes > 0);
    assert!(backup.skipped_symlinks == 0);

    let restore_parent = tempdir().unwrap();
    let target = restore_parent.path().join("restored-vault");
    let restored =
        backup::restore_backup_zip(backup_path.to_str().unwrap(), target.to_str().unwrap())
            .unwrap();
    assert_eq!(restored.file_count, 5);
    assert!(target.join("Hukuk/Not.md").is_file());
    assert_eq!(
        fs::read_to_string(target.join("attachments/resim.png")).unwrap(),
        "fake-image-bytes"
    );
    assert!(target.join(".locus/settings.json").is_file());
    assert!(target.join(".obsidian/app.json").is_file());
    assert!(!target.join(".trash").exists());
    assert!(!target.join(".git").exists());

    // Restoring into an existing folder is refused.
    assert!(
        backup::restore_backup_zip(backup_path.to_str().unwrap(), target.to_str().unwrap())
            .is_err()
    );

    // Backup destination inside the vault is refused.
    assert!(
        backup::backup_vault(&info.vault_id, root.join("inside.zip").to_str().unwrap()).is_err()
    );
}

#[test]
fn restore_rejects_zip_slip_and_symlink_entries() {
    let dir = tempdir().unwrap();
    let bad_zip = dir.path().join("evil.zip");
    {
        let file = fs::File::create(&bad_zip).unwrap();
        let mut zip = ZipWriter::new(file);
        zip.start_file("../escape.md", SimpleFileOptions::default())
            .unwrap();
        zip.write_all(b"evil").unwrap();
        zip.finish().unwrap();
    }
    let target = dir.path().join("target");
    assert!(
        backup::restore_backup_zip(bad_zip.to_str().unwrap(), target.to_str().unwrap()).is_err()
    );
    assert!(!dir.path().join("escape.md").exists());
    assert!(!target.exists());
    let leftovers: Vec<_> = fs::read_dir(dir.path())
        .unwrap()
        .flatten()
        .filter(|e| e.file_name().to_string_lossy().contains(".locus-restore-"))
        .collect();
    assert!(leftovers.is_empty());

    let backslash_zip = dir.path().join("backslash.zip");
    {
        let file = fs::File::create(&backslash_zip).unwrap();
        let mut zip = ZipWriter::new(file);
        zip.start_file("dir\\evil.md", SimpleFileOptions::default())
            .unwrap();
        zip.write_all(b"evil").unwrap();
        zip.finish().unwrap();
    }
    let target2 = dir.path().join("target2");
    assert!(
        backup::restore_backup_zip(backslash_zip.to_str().unwrap(), target2.to_str().unwrap())
            .is_err()
    );
    assert!(!target2.exists());
}

#[test]
fn health_reports_broken_links_missing_attachments_orphans_and_empty_notes() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(
        root,
        "Ana.md",
        "# Ana\n\n[[Hedef]] [[Eksik]]\n\n![resim](yok.png)\n\n![[yok.pdf]]\n",
    );
    write_file(root, "Hedef.md", "# Hedef\n\n[[Ana]]\n");
    write_file(root, "Yetim.md", "# Yetim\n");
    write_file(root, "Bos.md", "");
    write_file(root, "resim.png", "x");
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let report = check_vault_health(&info.vault_id).unwrap();
    assert_eq!(report.note_count, 4);
    assert_eq!(report.file_count, 5);
    assert_eq!(report.broken_link_count, 1);
    assert_eq!(report.missing_attachment_count, 2);
    assert_eq!(report.orphan_note_count, 2); // Yetim + Bos
    assert_eq!(report.empty_note_count, 1);
    assert!(report
        .issues
        .iter()
        .any(|i| i.kind == "broken_link" && i.target == "Eksik"));
    assert!(report.issues.iter().any(|i| i.kind == "missing_attachment"));
    assert!(report.issues.iter().any(|i| i.kind == "orphan_note"));
    assert!(report.issues.iter().any(|i| i.kind == "empty_note"));
}

#[test]
fn health_health_ignores_code_fences_and_self_links_are_not_incoming() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(
        root,
        "Not.md",
        "# Not\n\n```md\n[[Olmayan]] ![[olmayan.png]]\n```\n\n[[Not]]\n",
    );
    let info = open_vault(root.to_str().unwrap()).unwrap();
    create_note(&info.vault_id, "Ek.md", "# Ek\n").unwrap();
    let _ = write_note(&info.vault_id, "Ek.md", "# Ek\n\n[[Not]]\n", None).unwrap();
    let report = check_vault_health(&info.vault_id).unwrap();
    assert_eq!(report.broken_link_count, 0);
    assert_eq!(report.missing_attachment_count, 0);
    assert_eq!(report.orphan_note_count, 1); // Ek has no incoming link
}
