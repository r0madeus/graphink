use std::path::PathBuf;
use std::time::Instant;

use rust_lib_graphink::vault::{open_vault, read_markdown_files};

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
    println!(
        "vault={} notes={} bytes={} open_ms={:.1} read_all_ms={:.1} total_ms={:.1}",
        info.root,
        files.len(),
        total_bytes,
        open_elapsed.as_secs_f64() * 1000.0,
        read_elapsed.as_secs_f64() * 1000.0,
        started.elapsed().as_secs_f64() * 1000.0,
    );
}
