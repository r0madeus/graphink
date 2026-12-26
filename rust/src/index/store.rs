use anyhow::{Context, Result};
use rusqlite::{params, Connection, OptionalExtension};
use serde_json::Value;
use std::collections::HashMap;
use std::fs;
use std::time::Duration;

use crate::api::note_api::{HeadingInfo, ParsedNote, ParsedRelation, RelationOrigin};
use crate::doc::parser;
use crate::index::fold::fold_text;
use crate::vault::core_state;

pub const SCHEMA_VERSION: &str = "1";

#[derive(Clone, Debug)]
pub struct FileRow {
    pub size: i64,
    pub mtime_ms: i64,
    pub content_hash: String,
}

pub struct IndexStore {
    conn: Connection,
}

impl IndexStore {
    pub fn open(vault_id: &str) -> Result<Self> {
        let dir = core_state::cache_dir_or_temp()
            .join("vaults")
            .join(vault_id);
        fs::create_dir_all(&dir)
            .with_context(|| format!("Failed to create index directory: {}", dir.display()))?;
        let db_path = dir.join("index.sqlite");
        match Self::open_and_migrate(&db_path) {
            Ok(store) => Ok(store),
            Err(first_err) => {
                // Derived cache is always safe to rebuild: delete a corrupt or
                // incompatible database once and retry from a clean file.
                let _ = fs::remove_file(&db_path);
                let _ = fs::remove_file(dir.join("index.sqlite-wal"));
                let _ = fs::remove_file(dir.join("index.sqlite-shm"));
                Self::open_and_migrate(&db_path).with_context(|| {
                    format!("Index database could not be recreated after error: {first_err}")
                })
            }
        }
    }

    fn open_and_migrate(db_path: &std::path::Path) -> Result<Self> {
        let conn = Connection::open(db_path)
            .with_context(|| format!("Failed to open index database: {}", db_path.display()))?;
        conn.busy_timeout(Duration::from_millis(5000))?;
        conn.pragma_update(None, "journal_mode", "WAL")?;
        conn.pragma_update(None, "synchronous", "NORMAL")?;
        let mut store = Self { conn };
        store.migrate()?;
        Ok(store)
    }

    fn migrate(&mut self) -> Result<()> {
        self.conn.execute_batch(
            "CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);",
        )?;
        let version: Option<String> = self
            .conn
            .query_row(
                "SELECT value FROM meta WHERE key = 'schema_version'",
                [],
                |row| row.get(0),
            )
            .optional()?;
        if version.as_deref() != Some(SCHEMA_VERSION) {
            self.drop_schema()?;
        }
        self.conn.execute_batch(
            "CREATE TABLE IF NOT EXISTS files (
                path TEXT PRIMARY KEY,
                size INTEGER NOT NULL,
                mtime_ms INTEGER NOT NULL,
                content_hash TEXT NOT NULL,
                indexed_at INTEGER NOT NULL
            );
            CREATE TABLE IF NOT EXISTS notes (
                path TEXT PRIMARY KEY,
                note_id TEXT NOT NULL,
                title TEXT NOT NULL,
                aliases_json TEXT NOT NULL,
                tags_json TEXT NOT NULL,
                body TEXT NOT NULL,
                raw_content TEXT NOT NULL,
                frontmatter_json TEXT NOT NULL,
                summary TEXT NOT NULL,
                modified_at_ms INTEGER NOT NULL,
                word_count INTEGER NOT NULL,
                char_count INTEGER NOT NULL
            );
            CREATE TABLE IF NOT EXISTS links (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                source_path TEXT NOT NULL,
                target_raw TEXT NOT NULL,
                target_norm TEXT NOT NULL,
                relation_type TEXT,
                alias TEXT,
                heading TEXT,
                note TEXT,
                origin TEXT NOT NULL,
                start_u16 INTEGER NOT NULL,
                end_u16 INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_links_source ON links(source_path);
            CREATE INDEX IF NOT EXISTS idx_links_target_norm ON links(target_norm);
            CREATE TABLE IF NOT EXISTS tags (
                note_path TEXT NOT NULL,
                tag TEXT NOT NULL,
                PRIMARY KEY (note_path, tag)
            );
            CREATE INDEX IF NOT EXISTS idx_tags_tag ON tags(tag);
            CREATE TABLE IF NOT EXISTS headings (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                note_path TEXT NOT NULL,
                level INTEGER NOT NULL,
                text TEXT NOT NULL,
                start_u16 INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_headings_path ON headings(note_path);
            CREATE TABLE IF NOT EXISTS blocks (
                note_path TEXT NOT NULL,
                block_id TEXT NOT NULL,
                start_u16 INTEGER NOT NULL
            );
            CREATE TABLE IF NOT EXISTS properties (
                note_path TEXT NOT NULL,
                key TEXT NOT NULL,
                value_json TEXT NOT NULL,
                prop_type TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_properties_key ON properties(key);
            CREATE VIRTUAL TABLE IF NOT EXISTS fts_notes USING fts5(
                path UNINDEXED,
                title,
                body,
                tokenize = 'unicode61 remove_diacritics 0'
            );",
        )?;
        self.conn.execute(
            "INSERT OR REPLACE INTO meta(key, value) VALUES ('schema_version', ?1)",
            params![SCHEMA_VERSION],
        )?;
        Ok(())
    }

    fn drop_schema(&mut self) -> Result<()> {
        self.conn.execute_batch(
            "DROP TABLE IF EXISTS fts_notes;
             DROP TABLE IF EXISTS properties;
             DROP TABLE IF EXISTS blocks;
             DROP TABLE IF EXISTS headings;
             DROP TABLE IF EXISTS tags;
             DROP TABLE IF EXISTS links;
             DROP TABLE IF EXISTS notes;
             DROP TABLE IF EXISTS files;",
        )?;
        Ok(())
    }

    pub fn clear(&mut self) -> Result<()> {
        let tx = self.conn.transaction()?;
        tx.execute_batch(
            "DELETE FROM fts_notes; DELETE FROM properties; DELETE FROM blocks;
             DELETE FROM headings; DELETE FROM tags; DELETE FROM links;
             DELETE FROM notes; DELETE FROM files;",
        )?;
        tx.commit()?;
        Ok(())
    }

    pub fn find_existing_paths(&self) -> Result<HashMap<String, FileRow>> {
        let mut stmt = self
            .conn
            .prepare("SELECT path, size, mtime_ms, content_hash FROM files")?;
        let rows = stmt.query_map([], |row| {
            Ok((
                row.get::<_, String>(0)?,
                FileRow {
                    size: row.get(1)?,
                    mtime_ms: row.get(2)?,
                    content_hash: row.get(3)?,
                },
            ))
        })?;
        let mut out = HashMap::new();
        for row in rows {
            let (path, meta) = row?;
            out.insert(path, meta);
        }
        Ok(out)
    }

    pub fn remove_path(&mut self, path: &str) -> Result<()> {
        let tx = self.conn.transaction()?;
        for table in [
            "fts_notes",
            "properties",
            "blocks",
            "headings",
            "tags",
            "links",
            "notes",
            "files",
        ] {
            let column = if table.starts_with("fts_") {
                "path"
            } else if table == "links" {
                "source_path"
            } else if table == "files" || table == "notes" {
                "path"
            } else {
                "note_path"
            };
            tx.execute(
                &format!("DELETE FROM {table} WHERE {column} = ?1"),
                params![path],
            )?;
        }
        tx.commit()?;
        Ok(())
    }

    pub fn upsert_note(&mut self, note: &ParsedNote, raw_hash: &str) -> Result<()> {
        let tx = self.conn.transaction()?;
        for (table, column) in [
            ("fts_notes", "path"),
            ("properties", "note_path"),
            ("blocks", "note_path"),
            ("headings", "note_path"),
            ("tags", "note_path"),
            ("links", "source_path"),
        ] {
            tx.execute(
                &format!("DELETE FROM {table} WHERE {column} = ?1"),
                params![note.path],
            )?;
        }
        tx.execute(
            "INSERT OR REPLACE INTO files(path, size, mtime_ms, content_hash, indexed_at)
             VALUES (?1, ?2, ?3, ?4, ?5)",
            params![
                note.path,
                note.raw_content.len() as i64,
                note.modified_at_ms,
                raw_hash,
                crate::vault::fs_atomic::now_ms()
            ],
        )?;
        tx.execute(
            "INSERT OR REPLACE INTO notes(
                path, note_id, title, aliases_json, tags_json, body, raw_content,
                frontmatter_json, summary, modified_at_ms, word_count, char_count
             ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12)",
            params![
                note.path,
                note.id,
                note.title,
                serde_json::to_string(&note.aliases)?,
                serde_json::to_string(&note.tags)?,
                note.body,
                note.raw_content,
                note.frontmatter_json,
                note.summary,
                note.modified_at_ms,
                note.word_count,
                note.char_count,
            ],
        )?;
        for relation in &note.relations {
            tx.execute(
                "INSERT INTO links(
                    source_path, target_raw, target_norm, relation_type, alias,
                    heading, note, origin, start_u16, end_u16
                 ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)",
                params![
                    note.path,
                    relation.target,
                    crate::vault::paths::normalize_key(&relation.target),
                    relation.relation_type,
                    relation.alias,
                    relation.heading,
                    relation.note,
                    origin_to_str(&relation.origin),
                    relation.start_u16,
                    relation.end_u16,
                ],
            )?;
        }
        for tag in &note.tags {
            tx.execute(
                "INSERT OR IGNORE INTO tags(note_path, tag) VALUES (?1, ?2)",
                params![note.path, tag],
            )?;
        }
        for heading in &note.headings {
            tx.execute(
                "INSERT INTO headings(note_path, level, text, start_u16) VALUES (?1, ?2, ?3, ?4)",
                params![note.path, heading.level, heading.text, heading.start_u16],
            )?;
        }
        let (body, body_start) = parser::split_frontmatter_body(&note.raw_content);
        let block_ids = parser::extract_block_ids(&body, body_start, &note.raw_content);
        for (block_id, start_u16) in &block_ids {
            tx.execute(
                "INSERT INTO blocks(note_path, block_id, start_u16) VALUES (?1, ?2, ?3)",
                params![note.path, block_id, start_u16],
            )?;
        }
        if let Ok(Value::Object(map)) = serde_json::from_str::<Value>(&note.frontmatter_json) {
            for (key, value) in map {
                tx.execute(
                    "INSERT INTO properties(note_path, key, value_json, prop_type) VALUES (?1, ?2, ?3, ?4)",
                    params![note.path, key, value.to_string(), classify_prop_type(&value)],
                )?;
            }
        }
        let folded_title = fold_text(&note.title);
        let folded_body = fold_text(&note.body);
        tx.execute(
            "INSERT INTO fts_notes(path, title, body) VALUES (?1, ?2, ?3)",
            params![note.path, folded_title, folded_body],
        )?;
        tx.commit()?;
        Ok(())
    }

    pub fn update_file_stat(&self, path: &str, size: i64, mtime_ms: i64) -> Result<()> {
        self.conn.execute(
            "UPDATE files SET size = ?2, mtime_ms = ?3 WHERE path = ?1",
            params![path, size, mtime_ms],
        )?;
        Ok(())
    }

    /// Loads only the fields needed by full-text search evaluation, skipping
    /// relation/heading joins used by the graph and outline APIs.
    pub fn load_note_for_search(&self, path: &str) -> Result<Option<ParsedNote>> {
        let row = self
            .conn
            .query_row(
                "SELECT path, note_id, title, aliases_json, tags_json, body, raw_content,
                        frontmatter_json, summary, modified_at_ms, word_count, char_count
                 FROM notes WHERE path = ?1",
                params![path],
                note_from_row,
            )
            .optional()?;
        Ok(row)
    }

    pub fn load_note(&self, path: &str) -> Result<Option<ParsedNote>> {
        let row = self
            .conn
            .query_row(
                "SELECT path, note_id, title, aliases_json, tags_json, body, raw_content,
                        frontmatter_json, summary, modified_at_ms, word_count, char_count
                 FROM notes WHERE path = ?1",
                params![path],
                note_from_row,
            )
            .optional()?;
        let Some(mut note) = row else {
            return Ok(None);
        };
        let mut stmt = self.conn.prepare(
            "SELECT target_raw, relation_type, alias, heading, note, origin, start_u16, end_u16
             FROM links WHERE source_path = ?1 ORDER BY id",
        )?;
        let relations = stmt
            .query_map(params![path], |row| {
                let origin: String = row.get(5)?;
                Ok(ParsedRelation {
                    target: row.get(0)?,
                    relation_type: row.get(1)?,
                    alias: row.get(2)?,
                    heading: row.get(3)?,
                    note: row.get(4)?,
                    origin: origin_from_str(&origin),
                    start_u16: row.get(6)?,
                    end_u16: row.get(7)?,
                })
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        let mut heading_stmt = self.conn.prepare(
            "SELECT level, text, start_u16 FROM headings WHERE note_path = ?1 ORDER BY id",
        )?;
        let headings = heading_stmt
            .query_map(params![path], |row| {
                Ok(HeadingInfo {
                    level: row.get(0)?,
                    text: row.get(1)?,
                    start_u16: row.get(2)?,
                })
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        note.relations = relations;
        note.headings = headings;
        Ok(Some(note))
    }

    pub fn load_all_notes(&self) -> Result<Vec<ParsedNote>> {
        let mut stmt = self.conn.prepare("SELECT path FROM notes ORDER BY path")?;
        let paths: Vec<String> = stmt
            .query_map([], |row| row.get(0))?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        let mut out = Vec::with_capacity(paths.len());
        for path in paths {
            if let Some(note) = self.load_note(&path)? {
                out.push(note);
            }
        }
        Ok(out)
    }

    pub fn note_count(&self) -> Result<i64> {
        Ok(self
            .conn
            .query_row("SELECT COUNT(*) FROM notes", [], |row| row.get(0))?)
    }

    /// Direct access to the underlying connection for query modules.
    pub fn connection(&self) -> &Connection {
        &self.conn
    }

    pub fn connection_mut(&mut self) -> &mut Connection {
        &mut self.conn
    }
}

fn note_from_row(row: &rusqlite::Row<'_>) -> rusqlite::Result<ParsedNote> {
    let aliases_json: String = row.get(3)?;
    let tags_json: String = row.get(4)?;
    Ok(ParsedNote {
        path: row.get(0)?,
        id: row.get(1)?,
        title: row.get(2)?,
        aliases: serde_json::from_str(&aliases_json).unwrap_or_default(),
        tags: serde_json::from_str(&tags_json).unwrap_or_default(),
        body: row.get(5)?,
        raw_content: row.get(6)?,
        frontmatter_json: row.get(7)?,
        summary: row.get(8)?,
        modified_at_ms: row.get(9)?,
        word_count: row.get(10)?,
        char_count: row.get(11)?,
        relations: Vec::new(),
        headings: Vec::new(),
    })
}

fn origin_to_str(origin: &RelationOrigin) -> &'static str {
    match origin {
        RelationOrigin::Frontmatter => "frontmatter",
        RelationOrigin::InlineTyped => "inline_typed",
        RelationOrigin::Wikilink => "wikilink",
    }
}

fn origin_from_str(value: &str) -> RelationOrigin {
    match value {
        "frontmatter" => RelationOrigin::Frontmatter,
        "inline_typed" => RelationOrigin::InlineTyped,
        _ => RelationOrigin::Wikilink,
    }
}

fn classify_prop_type(value: &Value) -> &'static str {
    match value {
        Value::String(s) => {
            if looks_like_date(s) {
                "date"
            } else {
                "text"
            }
        }
        Value::Number(_) => "number",
        Value::Bool(_) => "checkbox",
        Value::Array(_) => "list",
        Value::Object(_) => "object",
        Value::Null => "unknown",
    }
}

fn looks_like_date(value: &str) -> bool {
    let bytes = value.as_bytes();
    bytes.len() == 10
        && bytes[0..4].iter().all(u8::is_ascii_digit)
        && bytes[4] == b'-'
        && bytes[5..7].iter().all(u8::is_ascii_digit)
        && bytes[7] == b'-'
        && bytes[8..10].iter().all(u8::is_ascii_digit)
}
