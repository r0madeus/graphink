use std::path::PathBuf;
use std::time::Instant;

use rust_lib_graphink::index::search::{quick_switch, search_notes};
use rust_lib_graphink::index::sync::sync_vault_notes;
use rust_lib_graphink::vault::{open_vault, read_markdown_files, write_note};

fn main() {
    let mut args = std::env::args().skip(1);
    let Some(root) = args.next() else {
        eprintln!("usage: scan_bench <vault-dir>");
        std::process::exit(2);
    };
    let root_path: PathBuf = root.into();
    let started = Instant::now();
    let info = match open_vault(root_path.to_str().unwrap_or_default()) {
        Ok(info) => info,
        Err(err) => {
            eprintln!("open_vault failed: {err}");
            std::process::exit(1);
        }
    };
    let open_elapsed = started.elapsed();
    let read_started = Instant::now();
    let files = match read_markdown_files(&info.vault_id) {
        Ok(files) => files,
        Err(err) => {
            eprintln!("read_markdown_files failed: {err}");
            std::process::exit(1);
        }
    };
    let read_elapsed = read_started.elapsed();
    let total_bytes: usize = files.iter().map(|f| f.content.len()).sum();
    let index_started = Instant::now();
    let notes = sync_vault_notes(&info.vault_id).expect("sync index");
    let index_elapsed = index_started.elapsed();
    let cold_search_started = Instant::now();
    let results = search_notes(&info.vault_id, "performans", 20, 0).expect("search");
    let search_elapsed = cold_search_started.elapsed();
    let quick_started = Instant::now();
    let quick = quick_switch(&info.vault_id, "konu 00042", Vec::new(), 10).expect("quick switch");
    let quick_elapsed = quick_started.elapsed();
    let second_started = Instant::now();
    let _summary = rust_lib_graphink::index::sync::sync_vault(&info.vault_id).expect("resync");
    let resync_elapsed = second_started.elapsed();
    // Incremental update: modify one existing note and re-sync.
    let mut incremental_elapsed = std::time::Duration::ZERO;
    if let Some(target) = quick.first() {
        if let Ok(read) = rust_lib_graphink::vault::read_text(&info.vault_id, &target.path) {
            let updated = format!(
                "{}\nbenchmark guncelleme {}\n",
                read.content,
                quick_elapsed.as_nanos()
            );
            let started = Instant::now();
            let _ = write_note(&info.vault_id, &target.path, &updated, None);
            let _ = rust_lib_graphink::index::sync::sync_vault(&info.vault_id);
            incremental_elapsed = started.elapsed();
        }
    }
    println!(
        "vault={} notes={} indexed_notes={} bytes={} open_ms={:.1} read_all_ms={:.1} index_sync_ms={:.1} resync_noop_ms={:.1} incremental_ms={:.1} search_total={} search_ms={:.1} quick_top={} quick_ms={:.1}",
        info.root,
        files.len(),
        notes.len(),
        total_bytes,
        open_elapsed.as_secs_f64() * 1000.0,
        read_elapsed.as_secs_f64() * 1000.0,
        index_elapsed.as_secs_f64() * 1000.0,
        resync_elapsed.as_secs_f64() * 1000.0,
        incremental_elapsed.as_secs_f64() * 1000.0,
        results.total,
        search_elapsed.as_secs_f64() * 1000.0,
        quick.first().map(|q| q.path.as_str()).unwrap_or("-"),
        quick_elapsed.as_secs_f64() * 1000.0,
    );
}
