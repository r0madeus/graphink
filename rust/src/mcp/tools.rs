use anyhow::{bail, Context, Result};
use serde_json::{json, Value};
use std::sync::Arc;
use std::time::Duration;

use crate::api::note_api::RelationOrigin;
use crate::api::vault_api::WriteStatus;
use crate::doc::parser;
use crate::index::search;
use crate::index::sync;
use crate::mcp::model::*;
use crate::mcp::planning;
use crate::mcp::runtime::{self, McpVaultState};
use crate::mcp::store;
use crate::vault;
use crate::vault::fs_atomic::now_ms;
use crate::vault::health;
use crate::vault::paths::{is_markdown_path, normalize_rel_path, validate_new_path};
use crate::vault::store::{get_vault, sha256_hex};

pub struct ToolOutcome {
    pub value: Value,
    pub is_error: bool,
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum ToolAccess {
    Read,
    Propose,
    Write,
    UiNavigate,
    UiWrite,
}

fn access_for(name: &str) -> Option<ToolAccess> {
    match name {
        "search_notes" | "get_note" | "list_notes" | "list_folders" | "get_relations"
        | "get_backlinks" | "get_outline" | "vault_health" | "get_active_note"
        | "get_selection" | "list_commands" | "list_tasks" | "get_calendar" | "list_templates" => {
            Some(ToolAccess::Read)
        }
        "propose_edit" => Some(ToolAccess::Propose),
        "create_note"
        | "append_note"
        | "edit_note"
        | "rename_note"
        | "trash_note"
        | "add_task"
        | "complete_task"
        | "reschedule_task"
        | "create_note_from_template" => Some(ToolAccess::Write),
        "open_note" => Some(ToolAccess::UiNavigate),
        "insert_at_selection" | "run_command" => Some(ToolAccess::UiWrite),
        _ => None,
    }
}

fn mode_allows(mode: McpMode, access: ToolAccess) -> bool {
    match access {
        ToolAccess::Read | ToolAccess::UiNavigate => true,
        ToolAccess::Propose | ToolAccess::Write => mode != McpMode::Reader,
        ToolAccess::UiWrite => mode == McpMode::Writer,
    }
}

fn schema_object(properties: Value, required: &[&str]) -> Value {
    json!({
        "type": "object",
        "properties": properties,
        "required": required,
        "additionalProperties": false
    })
}

pub fn list_tools(mode: McpMode) -> Vec<Value> {
    let mut tools = vec![
        json!({
            "name": "search_notes",
            "description": "Full-text search over the vault using Locus's Turkish-aware FTS5 index (terms, phrases, path:/file:/tag:, boolean, negation, regex).",
            "inputSchema": schema_object(json!({
                "query": {"type": "string", "description": "Search query"},
                "limit": {"type": "integer", "minimum": 1, "maximum": 100, "default": 20},
                "offset": {"type": "integer", "minimum": 0, "default": 0}
            }), &["query"])
        }),
        json!({
            "name": "get_note",
            "description": "Read a note. Returns content, SHA-256 hash and metadata. Long notes are chunked by lines (max 400 lines per call) to keep responses small.",
            "inputSchema": schema_object(json!({
                "path": {"type": "string", "description": "Vault-relative path (e.g. 'Ders Notlari/Hukuk.md')"},
                "start_line": {"type": "integer", "minimum": 1},
                "end_line": {"type": "integer", "minimum": 1}
            }), &["path"])
        }),
        json!({
            "name": "list_notes",
            "description": "List notes in the vault, optionally filtered by folder or tag.",
            "inputSchema": schema_object(json!({
                "folder": {"type": "string"},
                "tag": {"type": "string"},
                "limit": {"type": "integer", "minimum": 1, "maximum": 500, "default": 100},
                "offset": {"type": "integer", "minimum": 0, "default": 0}
            }), &[])
        }),
        json!({
            "name": "list_folders",
            "description": "List folders in the vault.",
            "inputSchema": schema_object(json!({}), &[])
        }),
        json!({
            "name": "get_relations",
            "description": "Traverse the contextual graph around a note (outgoing and incoming links, optionally filtered by relation type such as 'dayanak', 'istisna', 'üst kavram', 'alt kavram').",
            "inputSchema": schema_object(json!({
                "note": {"type": "string", "description": "Note path"},
                "kind": {"type": "string", "description": "Optional relation type filter"},
                "depth": {"type": "integer", "minimum": 1, "maximum": 3, "default": 1}
            }), &["note"])
        }),
        json!({
            "name": "get_backlinks",
            "description": "List notes that link to the given note.",
            "inputSchema": schema_object(json!({
                "path": {"type": "string"}
            }), &["path"])
        }),
        json!({
            "name": "get_outline",
            "description": "Return the heading outline of a note.",
            "inputSchema": schema_object(json!({
                "path": {"type": "string"}
            }), &["path"])
        }),
        json!({
            "name": "vault_health",
            "description": "Report vault health: broken links, missing attachments, orphan notes, empty notes.",
            "inputSchema": schema_object(json!({}), &[])
        }),
        json!({
            "name": "get_active_note",
            "description": "Return the note currently active in the Locus window, if any.",
            "inputSchema": schema_object(json!({}), &[])
        }),
        json!({
            "name": "get_selection",
            "description": "Return the current editor selection in the Locus window.",
            "inputSchema": schema_object(json!({}), &[])
        }),
        json!({
            "name": "list_commands",
            "description": "List app commands that can be invoked with run_command.",
            "inputSchema": schema_object(json!({}), &[])
        }),
        json!({
            "name": "propose_edit",
            "description": "Create a pending edit proposal shown in Locus for explicit user approval. Always asks the user, regardless of client mode.",
            "inputSchema": schema_object(json!({
                "path": {"type": "string"},
                "new_content": {"type": "string", "description": "Full replacement content"},
                "old_text": {"type": "string"},
                "new_text": {"type": "string"},
                "summary": {"type": "string"}
            }), &["path"])
        }),
        json!({
            "name": "create_note",
            "description": "Create a new markdown note. In proposer mode this becomes a pending proposal; in writer mode it writes immediately.",
            "inputSchema": schema_object(json!({
                "path": {"type": "string"},
                "content": {"type": "string"}
            }), &["path", "content"])
        }),
        json!({
            "name": "append_note",
            "description": "Append text to an existing note. In proposer mode this becomes a pending proposal; in writer mode it writes immediately.",
            "inputSchema": schema_object(json!({
                "path": {"type": "string"},
                "content": {"type": "string"},
                "expected_sha256": {"type": "string"}
            }), &["path", "content"])
        }),
        json!({
            "name": "edit_note",
            "description": "Replace the full content of a note (requires expected_sha256 from get_note). In proposer mode this becomes a pending proposal; in writer mode it writes immediately.",
            "inputSchema": schema_object(json!({
                "path": {"type": "string"},
                "content": {"type": "string"},
                "expected_sha256": {"type": "string"}
            }), &["path", "content", "expected_sha256"])
        }),
        json!({
            "name": "rename_note",
            "description": "Rename or move a note; link rewriting is enabled unless update_links is false. In proposer mode this becomes a pending proposal; in writer mode it applies immediately.",
            "inputSchema": schema_object(json!({
                "old_path": {"type": "string"},
                "new_path": {"type": "string"},
                "update_links": {"type": "boolean", "default": true}
            }), &["old_path", "new_path"])
        }),
        json!({
            "name": "trash_note",
            "description": "Move a note to the vault trash (recoverable; permanent deletion is never exposed). In proposer mode this becomes a pending proposal; in writer mode it applies immediately.",
            "inputSchema": schema_object(json!({
                "path": {"type": "string"}
            }), &["path"])
        }),
        json!({
            "name": "list_tasks",
            "description": "List Markdown checklist tasks (open, done or all), optionally filtered by due date range or folder. Dated tasks use the same due:: / 📅 syntax as Locus reminders and the calendar.",
            "inputSchema": schema_object(json!({
                "status": {"type": "string", "enum": ["open", "done", "all"], "default": "open"},
                "due_from": {"type": "string", "description": "YYYY-MM-DD (inclusive)"},
                "due_to": {"type": "string", "description": "YYYY-MM-DD (inclusive)"},
                "folder": {"type": "string"},
                "limit": {"type": "integer", "minimum": 1, "maximum": 500, "default": 100},
                "offset": {"type": "integer", "minimum": 0, "default": 0}
            }), &[])
        }),
        json!({
            "name": "get_calendar",
            "description": "List calendar entries between two dates (inclusive): daily notes, open dated tasks, frontmatter date fields and cached external .ics events.",
            "inputSchema": schema_object(json!({
                "from": {"type": "string", "description": "YYYY-MM-DD (default today)"},
                "to": {"type": "string", "description": "YYYY-MM-DD (default from + 30 days)"}
            }), &[])
        }),
        json!({
            "name": "list_templates",
            "description": "List template notes in the configured templates folder.",
            "inputSchema": schema_object(json!({}), &[])
        }),
        json!({
            "name": "add_task",
            "description": "Add a dated checklist task to a daily note (default) or an existing note. Uses - [ ] Title 📅 YYYY-MM-DD (or due:: YYYY-MM-DD HH:MM when time is given).",
            "inputSchema": schema_object(json!({
                "title": {"type": "string"},
                "date": {"type": "string", "description": "YYYY-MM-DD (default today)"},
                "time": {"type": "string", "description": "HH:MM (optional)"},
                "path": {"type": "string", "description": "Existing note path; omit to use the daily note for date"}
            }), &["title"])
        }),
        json!({
            "name": "complete_task",
            "description": "Mark an open task checkbox as completed ([ ] → [x]) at a raw note line.",
            "inputSchema": schema_object(json!({
                "path": {"type": "string"},
                "line": {"type": "integer", "minimum": 1}
            }), &["path", "line"])
        }),
        json!({
            "name": "reschedule_task",
            "description": "Change the date (and optionally time) of a dated task line in place.",
            "inputSchema": schema_object(json!({
                "path": {"type": "string"},
                "line": {"type": "integer", "minimum": 1},
                "date": {"type": "string", "description": "YYYY-MM-DD"},
                "time": {"type": "string", "description": "HH:MM (optional; omit to keep existing time)"}
            }), &["path", "line", "date"])
        }),
        json!({
            "name": "create_note_from_template",
            "description": "Create a new note from a template (renders {{title}}, {{date}}, {{time}}). In proposer mode this becomes a pending proposal.",
            "inputSchema": schema_object(json!({
                "template": {"type": "string", "description": "Template path or title"},
                "path": {"type": "string", "description": "Target vault path; default <title>.md"},
                "title": {"type": "string"},
                "date": {"type": "string", "description": "YYYY-MM-DD (default today)"},
                "time": {"type": "string", "description": "HH:MM (default now)"}
            }), &["template"])
        }),
        json!({
            "name": "open_note",
            "description": "Open a note in the Locus window.",
            "inputSchema": schema_object(json!({
                "path": {"type": "string"}
            }), &["path"])
        }),
        json!({
            "name": "insert_at_selection",
            "description": "Insert text at the current editor selection (writer mode only).",
            "inputSchema": schema_object(json!({
                "text": {"type": "string"}
            }), &["text"])
        }),
        json!({
            "name": "run_command",
            "description": "Run an application command by id from list_commands (writer mode only).",
            "inputSchema": schema_object(json!({
                "command_id": {"type": "string"}
            }), &["command_id"])
        }),
    ];
    tools.retain(|tool| {
        let Some(name) = tool.get("name").and_then(Value::as_str) else {
            return false;
        };
        access_for(name)
            .map(|access| mode_allows(mode, access))
            .unwrap_or(false)
    });
    for tool in &mut tools {
        let Some(name) = tool.get("name").and_then(Value::as_str).map(str::to_string) else {
            continue;
        };
        let (title, read_only, destructive, idempotent) = tool_metadata(&name);
        if let Some(object) = tool.as_object_mut() {
            object.insert("title".to_string(), json!(title));
            object.insert(
                "annotations".to_string(),
                json!({
                    "readOnlyHint": read_only,
                    "destructiveHint": destructive,
                    "idempotentHint": idempotent,
                    "openWorldHint": false
                }),
            );
            object.insert(
                "outputSchema".to_string(),
                json!({"type": "object", "additionalProperties": true}),
            );
        }
    }
    tools
}

/// (title, readOnlyHint, destructiveHint, idempotentHint) per tool. All Locus
/// tools operate on the local vault only, so openWorldHint is always false.
fn tool_metadata(name: &str) -> (&'static str, bool, bool, bool) {
    match name {
        "search_notes" => ("Search notes", true, false, true),
        "get_note" => ("Read note", true, false, true),
        "list_notes" => ("List notes", true, false, true),
        "list_folders" => ("List folders", true, false, true),
        "get_relations" => ("Get graph relations", true, false, true),
        "get_backlinks" => ("Get backlinks", true, false, true),
        "get_outline" => ("Get note outline", true, false, true),
        "vault_health" => ("Vault health", true, false, true),
        "get_active_note" => ("Get active note", true, false, true),
        "get_selection" => ("Get editor selection", true, false, true),
        "list_commands" => ("List app commands", true, false, true),
        "list_tasks" => ("List tasks", true, false, true),
        "get_calendar" => ("Get calendar", true, false, true),
        "list_templates" => ("List templates", true, false, true),
        "open_note" => ("Open note", false, false, true),
        "propose_edit" => ("Propose edit", false, false, false),
        "create_note" => ("Create note", false, false, false),
        "append_note" => ("Append to note", false, false, false),
        "edit_note" => ("Edit note", false, false, false),
        "rename_note" => ("Rename note", false, false, false),
        "trash_note" => ("Move note to trash", false, true, false),
        "add_task" => ("Add task", false, false, false),
        "complete_task" => ("Complete task", false, false, false),
        "reschedule_task" => ("Reschedule task", false, false, false),
        "create_note_from_template" => ("Create note from template", false, false, false),
        "insert_at_selection" => ("Insert at editor selection", false, false, false),
        "run_command" => ("Run app command", false, true, false),
        _ => ("Locus tool", true, false, true),
    }
}

struct ToolExec {
    value: Value,
    status: &'static str,
    proposal: Option<McpProposal>,
    undo: Option<McpUndo>,
    message: Option<String>,
    summary: String,
}

impl ToolExec {
    fn ok(value: Value, summary: String) -> Self {
        ToolExec {
            value,
            status: "ok",
            proposal: None,
            undo: None,
            message: None,
            summary,
        }
    }
}

pub fn call_tool(
    state: &Arc<McpVaultState>,
    client: &McpClient,
    name: &str,
    args: &Value,
) -> ToolOutcome {
    let audit_id = store::new_id("a");
    let summary = summarize_args(args);
    let Some(access) = access_for(name) else {
        let _ = append_audit(
            state,
            &audit_id,
            client,
            name,
            &summary,
            "error",
            Some(format!("Unknown tool: {name}")),
            None,
            false,
        );
        return tool_error(format!("Unknown tool: {name}"));
    };
    if !mode_allows(client.mode, access) {
        let message = format!(
            "Mode '{}' is not allowed to call '{}'",
            client.mode.as_str(),
            name
        );
        let _ = append_audit(
            state,
            &audit_id,
            client,
            name,
            &summary,
            "denied",
            Some(message.clone()),
            None,
            false,
        );
        return tool_error(message);
    }
    match execute_tool(state, client, name, args) {
        Ok(exec) => {
            let mut audit_status = exec.status;
            let mut proposal_id: Option<String> = None;
            if let Some(proposal) = &exec.proposal {
                if let Err(err) = store::save_proposal(&state.vault_id, proposal) {
                    let _ = append_audit(
                        state,
                        &audit_id,
                        client,
                        name,
                        &exec.summary,
                        "error",
                        Some(format!("Failed to save proposal: {err}")),
                        None,
                        false,
                    );
                    return tool_error(format!("Failed to save proposal: {err}"));
                }
                proposal_id = Some(proposal.id.clone());
                audit_status = "proposed";
            }
            let mut undoable = false;
            if let Some(undo) = &exec.undo {
                if store::save_undo(&state.vault_id, &audit_id, undo).is_ok() {
                    undoable = true;
                }
            }
            let _ = append_audit(
                state,
                &audit_id,
                client,
                name,
                &exec.summary,
                audit_status,
                exec.message,
                proposal_id,
                undoable,
            );
            ToolOutcome {
                value: exec.value,
                is_error: false,
            }
        }
        Err(err) => {
            let message = format!("{err:#}");
            let _ = append_audit(
                state,
                &audit_id,
                client,
                name,
                &summary,
                "error",
                Some(message.clone()),
                None,
                false,
            );
            tool_error(message)
        }
    }
}

fn summarize_args(args: &Value) -> String {
    let text = serde_json::to_string(args).unwrap_or_else(|_| "{}".to_string());
    let mut out: String = text.chars().take(220).collect();
    if text.chars().count() > 220 {
        out.push('…');
    }
    out
}

#[allow(clippy::too_many_arguments)]
fn append_audit(
    state: &Arc<McpVaultState>,
    audit_id: &str,
    client: &McpClient,
    tool: &str,
    summary: &str,
    status: &str,
    message: Option<String>,
    proposal_id: Option<String>,
    undoable: bool,
) -> Result<()> {
    let entry = McpAuditEntry {
        id: audit_id.to_string(),
        timestamp_ms: now_ms(),
        client_id: client.id.clone(),
        client_name: client.name.clone(),
        tool: tool.to_string(),
        mode: client.mode.as_str().to_string(),
        summary: summary.to_string(),
        status: status.to_string(),
        message,
        proposal_id,
        undoable,
    };
    store::append_audit(&state.vault_id, &entry)
}

fn tool_error(message: String) -> ToolOutcome {
    ToolOutcome {
        value: json!({"error": message}),
        is_error: true,
    }
}

fn str_arg<'a>(args: &'a Value, key: &str) -> Option<&'a str> {
    args.get(key).and_then(Value::as_str)
}

fn req_str(args: &Value, key: &str) -> Result<String> {
    str_arg(args, key)
        .map(|value| value.to_string())
        .with_context(|| format!("Missing required argument: {key}"))
}

fn int_arg(args: &Value, key: &str) -> Option<i64> {
    args.get(key).and_then(Value::as_i64)
}

fn ensure_write_scope(client: &McpClient, rel: &str) -> Result<()> {
    if !store::path_in_scope(&client.write_scope, rel) {
        bail!("Path is outside this client's write scope: {rel}");
    }
    Ok(())
}

fn validate_markdown_path(raw: &str, for_create: bool) -> Result<String> {
    let rel = if for_create {
        validate_new_path(raw)?
    } else {
        normalize_rel_path(raw, false)?
    };
    if !is_markdown_path(&rel) {
        bail!("Only Markdown (.md) notes are supported: {rel}");
    }
    Ok(rel)
}

fn parse_tags(args: &Value) -> Option<String> {
    args.get("tag")
        .and_then(Value::as_str)
        .map(|tag| tag.trim().trim_start_matches('#').to_lowercase())
        .filter(|tag| !tag.is_empty())
}

fn diff_stats(old: &str, new: &str) -> String {
    let a: Vec<&str> = old.lines().collect();
    let b: Vec<&str> = new.lines().collect();
    let mut start = 0usize;
    while start < a.len() && start < b.len() && a[start] == b[start] {
        start += 1;
    }
    let mut end_a = a.len();
    let mut end_b = b.len();
    while end_a > start && end_b > start && a[end_a - 1] == b[end_b - 1] {
        end_a -= 1;
        end_b -= 1;
    }
    let removed = end_a - start;
    let added = end_b - start;
    format!("+{added} / -{removed}")
}

fn origin_label(origin: &RelationOrigin) -> &'static str {
    match origin {
        RelationOrigin::Frontmatter => "frontmatter",
        RelationOrigin::InlineTyped => "inline_typed",
        RelationOrigin::Wikilink => "wikilink",
    }
}

fn execute_tool(
    state: &Arc<McpVaultState>,
    client: &McpClient,
    name: &str,
    args: &Value,
) -> Result<ToolExec> {
    let vault_id = state.vault_id.clone();
    match name {
        "search_notes" => {
            let query = req_str(args, "query")?;
            let limit = int_arg(args, "limit").unwrap_or(20).clamp(1, 100) as i32;
            let offset = int_arg(args, "offset").unwrap_or(0).max(0) as i32;
            sync::sync_vault(&vault_id)?;
            let results = search::search_notes(&vault_id, &query, limit, offset)?;
            let hits: Vec<Value> = results
                .hits
                .iter()
                .map(|hit| {
                    json!({
                        "path": hit.path,
                        "title": hit.title,
                        "line": hit.line,
                        "line_text": hit.line_text,
                        "score": hit.score,
                        "spans": hit.spans.iter().map(|span| json!({
                            "start_u16": span.start_u16,
                            "end_u16": span.end_u16
                        })).collect::<Vec<_>>()
                    })
                })
                .collect();
            Ok(ToolExec::ok(
                json!({
                    "query": query,
                    "total": results.total,
                    "hits": hits,
                    "took_ms": results.took_ms
                }),
                format!("query={query} limit={limit} offset={offset}"),
            ))
        }
        "get_note" => {
            let raw_path = req_str(args, "path")?;
            let rel = validate_markdown_path(&raw_path, false)?;
            let result = vault::read_text(&vault_id, &rel)?;
            let content = result.content;
            let total_lines = content.lines().count().max(1) as i64;
            let start = int_arg(args, "start_line").unwrap_or(1).max(1);
            let default_end = (start + 399).min(total_lines);
            let end = int_arg(args, "end_line")
                .unwrap_or(default_end)
                .clamp(start, total_lines);
            let max_lines = 400i64;
            let end = end.min(start + max_lines - 1);
            let truncated = start > 1 || end < total_lines;
            let body = if !truncated {
                content.clone()
            } else {
                let lines: Vec<&str> = content.lines().collect();
                let from = (start - 1) as usize;
                let to = (end as usize).min(lines.len());
                lines[from..to].join("\n")
            };
            let parsed = parser::parse_content(&rel, &content).ok();
            Ok(ToolExec::ok(
                json!({
                    "path": rel,
                    "sha256": result.sha256,
                    "size": result.size,
                    "title": parsed.as_ref().map(|note| note.title.clone()),
                    "tags": parsed.as_ref().map(|note| note.tags.clone()).unwrap_or_default(),
                    "content": body,
                    "start_line": start,
                    "end_line": end,
                    "total_lines": total_lines,
                    "truncated": truncated
                }),
                format!("path={rel} lines={start}-{end}"),
            ))
        }
        "list_notes" => {
            sync::sync_vault(&vault_id)?;
            let notes = sync::list_notes(&vault_id)?;
            let folder = str_arg(args, "folder")
                .map(|value| value.trim().trim_matches('/').to_string())
                .filter(|value| !value.is_empty());
            let tag = parse_tags(args);
            let limit = int_arg(args, "limit").unwrap_or(100).clamp(1, 500) as usize;
            let offset = int_arg(args, "offset").unwrap_or(0).max(0) as usize;
            let mut filtered: Vec<Value> = Vec::new();
            for note in notes {
                if let Some(folder) = &folder {
                    if note.path != *folder
                        && !note.path.starts_with(&format!("{folder}/"))
                        && note.path.split('/').next() != Some(folder.as_str())
                    {
                        continue;
                    }
                }
                if let Some(tag) = &tag {
                    let has_tag = note
                        .tags
                        .iter()
                        .any(|candidate| candidate.trim_start_matches('#').to_lowercase() == *tag);
                    if !has_tag {
                        continue;
                    }
                }
                filtered.push(json!({
                    "path": note.path,
                    "title": note.title,
                    "tags": note.tags,
                    "summary": note.summary,
                    "modified_at_ms": note.modified_at_ms
                }));
            }
            let total = filtered.len();
            let page: Vec<Value> = filtered.into_iter().skip(offset).take(limit).collect();
            Ok(ToolExec::ok(
                json!({"total": total, "offset": offset, "notes": page}),
                format!("folder={folder:?} tag={tag:?} limit={limit} offset={offset}"),
            ))
        }
        "list_folders" => {
            let entries = vault::list_tree(&vault_id)?;
            let mut folders: Vec<String> = entries
                .into_iter()
                .filter(|entry| entry.kind == crate::api::vault_api::FileKind::Folder)
                .map(|entry| entry.path)
                .collect();
            folders.sort();
            Ok(ToolExec::ok(
                json!({"folders": folders}),
                "list folders".to_string(),
            ))
        }
        "get_relations" => {
            let raw_path = req_str(args, "note")?;
            let rel = validate_markdown_path(&raw_path, false)?;
            let kind = str_arg(args, "kind")
                .map(|value| value.trim().to_lowercase())
                .filter(|value| !value.is_empty());
            let depth = int_arg(args, "depth").unwrap_or(1).clamp(1, 3);
            sync::sync_vault(&vault_id)?;
            let mut frontier: Vec<String> = vec![rel.clone()];
            let mut visited: std::collections::HashSet<String> =
                std::collections::HashSet::from([rel.clone()]);
            let mut edges: Vec<Value> = Vec::new();
            for level in 1..=depth {
                let mut next: Vec<String> = Vec::new();
                for current in &frontier {
                    for link in search::outgoing_links(&vault_id, current)? {
                        let relation_ok = kind.as_ref().is_none_or(|wanted| {
                            link.relation_type
                                .as_deref()
                                .map(|value| value.to_lowercase() == *wanted)
                                .unwrap_or(false)
                        });
                        if !relation_ok {
                            continue;
                        }
                        edges.push(json!({
                            "depth": level,
                            "direction": "outgoing",
                            "from": current,
                            "to": link.resolved_path,
                            "target": link.target,
                            "relation_type": link.relation_type,
                            "note": link.note,
                            "alias": link.alias,
                            "heading": link.heading,
                            "line": link.line,
                            "context": link.context,
                            "origin": origin_label(&link.origin)
                        }));
                        if let Some(path) = link.resolved_path {
                            if visited.insert(path.clone()) {
                                next.push(path);
                            }
                        }
                    }
                    for link in search::backlinks(&vault_id, current)? {
                        let relation_ok = kind.as_ref().is_none_or(|wanted| {
                            link.relation_type
                                .as_deref()
                                .map(|value| value.to_lowercase() == *wanted)
                                .unwrap_or(false)
                        });
                        if !relation_ok {
                            continue;
                        }
                        edges.push(json!({
                            "depth": level,
                            "direction": "incoming",
                            "from": link.source_path,
                            "to": current,
                            "relation_type": link.relation_type,
                            "note": link.note,
                            "alias": link.alias,
                            "heading": link.heading,
                            "line": link.line,
                            "context": link.context,
                            "origin": origin_label(&link.origin)
                        }));
                        if visited.insert(link.source_path.clone()) {
                            next.push(link.source_path);
                        }
                    }
                }
                frontier = next;
                if frontier.is_empty() || edges.len() >= 200 {
                    edges.truncate(200);
                    break;
                }
            }
            Ok(ToolExec::ok(
                json!({"note": rel, "kind": kind, "depth": depth, "relations": edges}),
                format!("note={rel} kind={kind:?} depth={depth}"),
            ))
        }
        "get_backlinks" => {
            let raw_path = req_str(args, "path")?;
            let rel = validate_markdown_path(&raw_path, false)?;
            sync::sync_vault(&vault_id)?;
            let links = search::backlinks(&vault_id, &rel)?;
            let out: Vec<Value> = links
                .iter()
                .map(|entry| {
                    json!({
                        "source_path": entry.source_path,
                        "source_title": entry.source_title,
                        "relation_type": entry.relation_type,
                        "note": entry.note,
                        "alias": entry.alias,
                        "heading": entry.heading,
                        "line": entry.line,
                        "context": entry.context,
                        "origin": origin_label(&entry.origin)
                    })
                })
                .collect();
            Ok(ToolExec::ok(
                json!({"path": rel, "backlinks": out}),
                format!("path={rel}"),
            ))
        }
        "get_outline" => {
            let raw_path = req_str(args, "path")?;
            let rel = validate_markdown_path(&raw_path, false)?;
            sync::sync_vault(&vault_id)?;
            let outline = search::note_outline(&vault_id, &rel)?;
            let out: Vec<Value> = outline
                .iter()
                .map(|entry| {
                    json!({
                        "level": entry.level,
                        "text": entry.text,
                        "start_u16": entry.start_u16
                    })
                })
                .collect();
            Ok(ToolExec::ok(
                json!({"path": rel, "outline": out}),
                format!("path={rel}"),
            ))
        }
        "vault_health" => {
            let report = health::check_vault_health(&vault_id)?;
            let issues: Vec<Value> = report
                .issues
                .iter()
                .take(200)
                .map(|issue| {
                    json!({
                        "kind": issue.kind,
                        "source_path": issue.source_path,
                        "target": issue.target,
                        "detail": issue.detail
                    })
                })
                .collect();
            Ok(ToolExec::ok(
                json!({
                    "note_count": report.note_count,
                    "file_count": report.file_count,
                    "broken_link_count": report.broken_link_count,
                    "missing_attachment_count": report.missing_attachment_count,
                    "orphan_note_count": report.orphan_note_count,
                    "empty_note_count": report.empty_note_count,
                    "issues": issues
                }),
                "vault health".to_string(),
            ))
        }
        "get_active_note" => {
            let context = runtime::active_context(state);
            Ok(ToolExec::ok(
                json!({"path": context.path, "title": context.title}),
                "active note".to_string(),
            ))
        }
        "get_selection" => {
            let context = runtime::active_context(state);
            Ok(ToolExec::ok(
                json!({
                    "path": context.path,
                    "start_u16": context.selection_start,
                    "end_u16": context.selection_end,
                    "text": context.selection_text
                }),
                "selection".to_string(),
            ))
        }
        "list_commands" => {
            let context = runtime::active_context(state);
            Ok(ToolExec::ok(
                json!({"commands": context.commands}),
                "list commands".to_string(),
            ))
        }
        "propose_edit" => {
            if client.mode == McpMode::Reader {
                bail!("Reader mode cannot create proposals");
            }
            let raw_path = req_str(args, "path")?;
            let rel = validate_markdown_path(&raw_path, false)?;
            ensure_write_scope(client, &rel)?;
            let current = vault::read_text(&vault_id, &rel)?;
            let new_content = if let Some(content) = str_arg(args, "new_content") {
                content.to_string()
            } else {
                let old_text = req_str(args, "old_text")?;
                let new_text = str_arg(args, "new_text")
                    .ok_or_else(|| anyhow::anyhow!("Missing required argument: new_text"))?;
                let matches = current.content.matches(&old_text).count();
                if matches == 0 {
                    bail!("old_text was not found in {rel}");
                }
                if matches > 1 {
                    bail!(
                        "old_text matches {matches} times in {rel}; provide a longer unique snippet or new_content"
                    );
                }
                current.content.replacen(&old_text, new_text, 1)
            };
            if new_content == current.content {
                bail!("Proposed content is identical to the current note");
            }
            let proposal = build_proposal(
                ProposalKind::Edit,
                client,
                &rel,
                None,
                str_arg(args, "summary")
                    .map(|s| s.to_string())
                    .unwrap_or_else(|| format!("Edit {rel}")),
                Some(current.sha256.clone()),
                Some(current.content.clone()),
                Some(new_content),
            );
            proposal_response(proposal)
        }
        "create_note" => {
            let raw_path = req_str(args, "path")?;
            let content = req_str(args, "content")?;
            let rel = validate_markdown_path(&raw_path, true)?;
            ensure_write_scope(client, &rel)?;
            if vault::read_text(&vault_id, &rel).is_ok() {
                bail!("AlreadyExists: {rel}");
            }
            if client.mode == McpMode::Proposer {
                let proposal = build_proposal(
                    ProposalKind::Create,
                    client,
                    &rel,
                    None,
                    format!("Create {rel}"),
                    None,
                    None,
                    Some(content),
                );
                return proposal_response(proposal);
            }
            let entry = vault::create_note(&vault_id, &rel, &content)?;
            let after_sha = sha256_hex(content.as_bytes());
            let mut exec = ToolExec::ok(
                json!({
                    "status": "created",
                    "path": rel,
                    "sha256": after_sha,
                    "size": entry.size
                }),
                format!("path={rel} bytes={}", content.len()),
            );
            exec.undo = Some(McpUndo::RemoveCreated {
                path: rel,
                after_sha256: after_sha,
            });
            Ok(exec)
        }
        "append_note" => {
            let raw_path = req_str(args, "path")?;
            let content = req_str(args, "content")?;
            let rel = validate_markdown_path(&raw_path, false)?;
            ensure_write_scope(client, &rel)?;
            let current = vault::read_text(&vault_id, &rel)?;
            if let Some(expected) = str_arg(args, "expected_sha256") {
                if !expected.trim().eq_ignore_ascii_case(&current.sha256) {
                    bail!(
                        "Conflict: note changed (current sha256: {})",
                        current.sha256
                    );
                }
            }
            let new_content = format!("{}{}", current.content, content);
            if client.mode == McpMode::Proposer {
                let proposal = build_proposal(
                    ProposalKind::Append,
                    client,
                    &rel,
                    None,
                    format!("Append to {rel}"),
                    Some(current.sha256.clone()),
                    Some(current.content.clone()),
                    Some(new_content),
                );
                return proposal_response(proposal);
            }
            let write =
                vault::write_note(&vault_id, &rel, &new_content, Some(current.sha256.clone()))?;
            if write.status == WriteStatus::Conflict {
                bail!("Conflict: note changed since it was read");
            }
            let after_sha = write
                .sha256
                .clone()
                .unwrap_or_else(|| sha256_hex(new_content.as_bytes()));
            let mut exec = ToolExec::ok(
                json!({
                    "status": "written",
                    "path": rel,
                    "sha256": after_sha
                }),
                format!("path={rel} append_bytes={}", content.len()),
            );
            exec.undo = Some(McpUndo::RestoreFile {
                path: rel,
                previous_content: current.content,
                after_sha256: after_sha,
            });
            Ok(exec)
        }
        "edit_note" => {
            let raw_path = req_str(args, "path")?;
            let content = req_str(args, "content")?;
            let expected = req_str(args, "expected_sha256")?;
            let rel = validate_markdown_path(&raw_path, false)?;
            ensure_write_scope(client, &rel)?;
            let current = vault::read_text(&vault_id, &rel)?;
            if !expected.trim().eq_ignore_ascii_case(&current.sha256) {
                bail!(
                    "Conflict: expected_sha256 does not match current note (current sha256: {})",
                    current.sha256
                );
            }
            if content == current.content {
                return Ok(ToolExec::ok(
                    json!({
                        "status": "unchanged",
                        "path": rel,
                        "sha256": current.sha256
                    }),
                    format!("path={rel} unchanged"),
                ));
            }
            if client.mode == McpMode::Proposer {
                let proposal = build_proposal(
                    ProposalKind::Edit,
                    client,
                    &rel,
                    None,
                    format!("Edit {rel}"),
                    Some(current.sha256.clone()),
                    Some(current.content.clone()),
                    Some(content),
                );
                return proposal_response(proposal);
            }
            let write = vault::write_note(&vault_id, &rel, &content, Some(expected))?;
            if write.status == WriteStatus::Conflict {
                bail!("Conflict: note changed since it was read");
            }
            let after_sha = write
                .sha256
                .clone()
                .unwrap_or_else(|| sha256_hex(content.as_bytes()));
            let mut exec = ToolExec::ok(
                json!({
                    "status": "written",
                    "path": rel,
                    "sha256": after_sha
                }),
                format!("path={rel} bytes={}", content.len()),
            );
            exec.undo = Some(McpUndo::RestoreFile {
                path: rel,
                previous_content: current.content,
                after_sha256: after_sha,
            });
            Ok(exec)
        }
        "rename_note" => {
            let old_raw = req_str(args, "old_path")?;
            let new_raw = req_str(args, "new_path")?;
            let old_rel = validate_markdown_path(&old_raw, false)?;
            let new_rel = validate_markdown_path(&new_raw, true)?;
            ensure_write_scope(client, &old_rel)?;
            ensure_write_scope(client, &new_rel)?;
            let update_links = args
                .get("update_links")
                .and_then(Value::as_bool)
                .unwrap_or(true);
            if old_rel == new_rel {
                bail!("old_path and new_path are identical");
            }
            let _ = vault::read_text(&vault_id, &old_rel)?;
            if vault::read_text(&vault_id, &new_rel).is_ok() {
                bail!("AlreadyExists: {new_rel}");
            }
            if client.mode == McpMode::Proposer {
                let proposal = build_proposal(
                    ProposalKind::Rename,
                    client,
                    &old_rel,
                    Some(new_rel.clone()),
                    format!("Rename {old_rel} -> {new_rel}"),
                    None,
                    None,
                    None,
                );
                return proposal_response(proposal);
            }
            let result = vault::rename_entry(&vault_id, &old_rel, &new_rel, update_links)?;
            let mut exec = ToolExec::ok(
                json!({
                    "status": "renamed",
                    "old_path": old_rel,
                    "new_path": new_rel,
                    "updated_links": result.updated_links
                }),
                format!("old={old_rel} new={new_rel}"),
            );
            exec.undo = Some(McpUndo::Rename {
                old_path: old_rel,
                new_path: new_rel,
            });
            Ok(exec)
        }
        "trash_note" => {
            let raw_path = req_str(args, "path")?;
            let rel = validate_markdown_path(&raw_path, false)?;
            ensure_write_scope(client, &rel)?;
            let _ = vault::read_text(&vault_id, &rel)?;
            if client.mode == McpMode::Proposer {
                let proposal = build_proposal(
                    ProposalKind::Trash,
                    client,
                    &rel,
                    None,
                    format!("Move to trash: {rel}"),
                    None,
                    None,
                    None,
                );
                return proposal_response(proposal);
            }
            let result = vault::move_to_trash(&vault_id, &rel)?;
            let mut exec = ToolExec::ok(
                json!({
                    "status": "trashed",
                    "path": rel,
                    "trash_path": result.trash_path,
                    "restorable": true
                }),
                format!("path={rel}"),
            );
            exec.undo = Some(McpUndo::Trash {
                path: rel,
                trash_path: result.trash_path,
            });
            Ok(exec)
        }
        "list_tasks" => {
            let status = str_arg(args, "status")
                .map(|value| value.trim().to_lowercase())
                .unwrap_or_else(|| "open".to_string());
            if !matches!(status.as_str(), "open" | "done" | "all") {
                bail!("status must be one of: open, done, all");
            }
            let due_from = match str_arg(args, "due_from") {
                Some(raw) if !raw.trim().is_empty() => Some(planning::validate_date(raw)?),
                _ => None,
            };
            let due_to = match str_arg(args, "due_to") {
                Some(raw) if !raw.trim().is_empty() => Some(planning::validate_date(raw)?),
                _ => None,
            };
            let folder = str_arg(args, "folder")
                .map(|value| value.trim().trim_matches('/').to_string())
                .filter(|value| !value.is_empty());
            let limit = int_arg(args, "limit").unwrap_or(100).clamp(1, 500) as usize;
            let offset = int_arg(args, "offset").unwrap_or(0).max(0) as usize;
            sync::sync_vault(&vault_id)?;
            let notes = sync::list_notes(&vault_id)?;
            let mut tasks: Vec<Value> = Vec::new();
            for note in &notes {
                if let Some(folder) = &folder {
                    if !planning::path_in_folder(&note.path, folder) {
                        continue;
                    }
                }
                for task in planning::parse_tasks(&note.path, &note.raw_content) {
                    let status_ok = match status.as_str() {
                        "open" => !task.done,
                        "done" => task.done,
                        _ => true,
                    };
                    if !status_ok {
                        continue;
                    }
                    if due_from.is_some() || due_to.is_some() {
                        let Some(due) = &task.due else { continue };
                        let Some((date, _)) = planning::parse_datetime(due) else {
                            continue;
                        };
                        if let Some(from) = &due_from {
                            if date < *from {
                                continue;
                            }
                        }
                        if let Some(to) = &due_to {
                            if date > *to {
                                continue;
                            }
                        }
                    }
                    tasks.push(json!({
                        "path": task.path,
                        "line": task.line,
                        "done": task.done,
                        "text": task.text,
                        "due": task.due,
                        "has_time": task.has_time
                    }));
                }
            }
            tasks.sort_by(|a, b| {
                let a_due = a.get("due").and_then(Value::as_str).unwrap_or("~");
                let b_due = b.get("due").and_then(Value::as_str).unwrap_or("~");
                a_due
                    .cmp(b_due)
                    .then_with(|| {
                        a.get("path")
                            .and_then(Value::as_str)
                            .unwrap_or("")
                            .cmp(b.get("path").and_then(Value::as_str).unwrap_or(""))
                    })
                    .then_with(|| {
                        a.get("line")
                            .and_then(Value::as_i64)
                            .unwrap_or(0)
                            .cmp(&b.get("line").and_then(Value::as_i64).unwrap_or(0))
                    })
            });
            let total = tasks.len();
            let page: Vec<Value> = tasks.into_iter().skip(offset).take(limit).collect();
            Ok(ToolExec::ok(
                json!({"total": total, "offset": offset, "tasks": page}),
                format!("status={status} folder={folder:?} limit={limit} offset={offset}"),
            ))
        }
        "get_calendar" => {
            let from = match str_arg(args, "from").filter(|v| !v.trim().is_empty()) {
                Some(raw) => planning::validate_date(raw)?,
                None => planning::today_date(),
            };
            let to = match str_arg(args, "to").filter(|v| !v.trim().is_empty()) {
                Some(raw) => planning::validate_date(raw)?,
                None => planning::add_days(&from, 30)?,
            };
            let events = planning::calendar_events(&vault_id, &from, &to)?;
            Ok(ToolExec::ok(
                json!({"from": from, "to": to, "total": events.len(), "events": events}),
                format!("from={from} to={to}"),
            ))
        }
        "list_templates" => {
            sync::sync_vault(&vault_id)?;
            let notes = sync::list_notes(&vault_id)?;
            let (_, templates_folder) = planning::vault_folders(&vault_id);
            let templates: Vec<Value> = notes
                .iter()
                .filter(|note| planning::path_in_folder(&note.path, &templates_folder))
                .map(|note| {
                    json!({
                        "path": note.path,
                        "title": note.title,
                        "summary": note.summary
                    })
                })
                .collect();
            Ok(ToolExec::ok(
                json!({"folder": templates_folder, "templates": templates}),
                "list templates".to_string(),
            ))
        }
        "add_task" => {
            let title = req_str(args, "title")?;
            let date_raw = str_arg(args, "date")
                .filter(|value| !value.trim().is_empty())
                .map(str::to_string)
                .unwrap_or_else(planning::today_date);
            let date = planning::validate_date(&date_raw)?;
            let time_raw = str_arg(args, "time")
                .filter(|value| !value.trim().is_empty())
                .map(planning::validate_time)
                .transpose()?;
            let path_arg = str_arg(args, "path")
                .map(|value| value.trim().to_string())
                .filter(|value| !value.is_empty());
            let (daily_folder, _) = planning::vault_folders(&vault_id);
            let (rel, existed, current_content, current_sha) = match path_arg {
                Some(raw) => {
                    let rel = validate_markdown_path(&raw, false)?;
                    let current = vault::read_text(&vault_id, &rel)?;
                    (rel, true, current.content, Some(current.sha256))
                }
                None => {
                    let rel = validate_markdown_path(
                        &planning::daily_note_path(&daily_folder, &date),
                        true,
                    )?;
                    match vault::read_text(&vault_id, &rel) {
                        Ok(current) => (rel, true, current.content, Some(current.sha256)),
                        Err(_) => (rel, false, String::new(), None),
                    }
                }
            };
            ensure_write_scope(client, &rel)?;
            let base_content = if existed {
                current_content
            } else {
                format!("# {date}\n\n")
            };
            let new_content =
                planning::append_task_content(&base_content, &title, &date, time_raw.as_deref())?;
            let due_label = match &time_raw {
                Some(time) => format!("{date} {time}"),
                None => date.clone(),
            };
            if !existed {
                if client.mode == McpMode::Proposer {
                    let proposal = build_proposal(
                        ProposalKind::Create,
                        client,
                        &rel,
                        None,
                        format!("Add task to {rel}"),
                        None,
                        None,
                        Some(new_content),
                    );
                    return proposal_response(proposal);
                }
                let created = vault::create_note(&vault_id, &rel, &new_content)?;
                let after_sha = sha256_hex(new_content.as_bytes());
                let mut exec = ToolExec::ok(
                    json!({
                        "status": "created",
                        "path": rel,
                        "sha256": after_sha,
                        "size": created.size,
                        "task": {"title": title, "due": due_label}
                    }),
                    format!("path={rel} date={date}"),
                );
                exec.undo = Some(McpUndo::RemoveCreated {
                    path: rel,
                    after_sha256: after_sha,
                });
                return Ok(exec);
            }
            if client.mode == McpMode::Proposer {
                let proposal = build_proposal(
                    ProposalKind::Append,
                    client,
                    &rel,
                    None,
                    format!("Add task to {rel}"),
                    current_sha.clone(),
                    Some(base_content.clone()),
                    Some(new_content),
                );
                return proposal_response(proposal);
            }
            let expected = current_sha
                .clone()
                .context("Missing current sha for existing note")?;
            let write = vault::write_note(&vault_id, &rel, &new_content, Some(expected))?;
            if write.status == WriteStatus::Conflict {
                bail!("Conflict: note changed since it was read");
            }
            let after_sha = write
                .sha256
                .clone()
                .unwrap_or_else(|| sha256_hex(new_content.as_bytes()));
            let mut exec = ToolExec::ok(
                json!({
                    "status": "written",
                    "path": rel,
                    "sha256": after_sha,
                    "task": {"title": title, "due": due_label}
                }),
                format!("path={rel} date={date}"),
            );
            exec.undo = Some(McpUndo::RestoreFile {
                path: rel,
                previous_content: base_content,
                after_sha256: after_sha,
            });
            Ok(exec)
        }
        "complete_task" => {
            let raw_path = req_str(args, "path")?;
            let line = int_arg(args, "line").context("Missing required argument: line")?;
            let rel = validate_markdown_path(&raw_path, false)?;
            ensure_write_scope(client, &rel)?;
            let current = vault::read_text(&vault_id, &rel)?;
            let new_content = planning::complete_task_content(&current.content, line)?;
            if client.mode == McpMode::Proposer {
                let proposal = build_proposal(
                    ProposalKind::Edit,
                    client,
                    &rel,
                    None,
                    format!("Complete task at {rel}:{line}"),
                    Some(current.sha256.clone()),
                    Some(current.content.clone()),
                    Some(new_content),
                );
                return proposal_response(proposal);
            }
            let write =
                vault::write_note(&vault_id, &rel, &new_content, Some(current.sha256.clone()))?;
            if write.status == WriteStatus::Conflict {
                bail!("Conflict: note changed since it was read");
            }
            let after_sha = write
                .sha256
                .clone()
                .unwrap_or_else(|| sha256_hex(new_content.as_bytes()));
            let mut exec = ToolExec::ok(
                json!({"status": "written", "path": rel, "line": line, "sha256": after_sha}),
                format!("path={rel} line={line}"),
            );
            exec.undo = Some(McpUndo::RestoreFile {
                path: rel,
                previous_content: current.content,
                after_sha256: after_sha,
            });
            Ok(exec)
        }
        "reschedule_task" => {
            let raw_path = req_str(args, "path")?;
            let line = int_arg(args, "line").context("Missing required argument: line")?;
            let date = req_str(args, "date")?;
            let time = str_arg(args, "time");
            let rel = validate_markdown_path(&raw_path, false)?;
            ensure_write_scope(client, &rel)?;
            let current = vault::read_text(&vault_id, &rel)?;
            let new_content =
                planning::reschedule_task_content(&current.content, line, &date, time)?;
            if client.mode == McpMode::Proposer {
                let proposal = build_proposal(
                    ProposalKind::Edit,
                    client,
                    &rel,
                    None,
                    format!("Reschedule task at {rel}:{line} -> {date}"),
                    Some(current.sha256.clone()),
                    Some(current.content.clone()),
                    Some(new_content),
                );
                return proposal_response(proposal);
            }
            let write =
                vault::write_note(&vault_id, &rel, &new_content, Some(current.sha256.clone()))?;
            if write.status == WriteStatus::Conflict {
                bail!("Conflict: note changed since it was read");
            }
            let after_sha = write
                .sha256
                .clone()
                .unwrap_or_else(|| sha256_hex(new_content.as_bytes()));
            let mut exec = ToolExec::ok(
                json!({"status": "written", "path": rel, "line": line, "sha256": after_sha}),
                format!("path={rel} line={line} date={date}"),
            );
            exec.undo = Some(McpUndo::RestoreFile {
                path: rel,
                previous_content: current.content,
                after_sha256: after_sha,
            });
            Ok(exec)
        }
        "create_note_from_template" => {
            let template_query = req_str(args, "template")?;
            let (_, templates_folder) = planning::vault_folders(&vault_id);
            sync::sync_vault(&vault_id)?;
            let notes = sync::list_notes(&vault_id)?;
            let template_note =
                planning::find_template(&notes, &templates_folder, &template_query)?;
            let title = str_arg(args, "title")
                .map(|value| value.trim().to_string())
                .filter(|value| !value.is_empty())
                .unwrap_or_else(|| template_note.title.clone());
            let rel = match str_arg(args, "path").filter(|value| !value.trim().is_empty()) {
                Some(raw) => validate_markdown_path(raw, true)?,
                None => {
                    let safe_title = title.replace(['/', '\\'], "-");
                    validate_markdown_path(&format!("{safe_title}.md"), true)?
                }
            };
            ensure_write_scope(client, &rel)?;
            if vault::read_text(&vault_id, &rel).is_ok() {
                bail!("AlreadyExists: {rel}");
            }
            let date = match str_arg(args, "date").filter(|value| !value.trim().is_empty()) {
                Some(raw) => planning::validate_date(raw)?,
                None => planning::today_date(),
            };
            let time = match str_arg(args, "time").filter(|value| !value.trim().is_empty()) {
                Some(raw) => planning::validate_time(raw)?,
                None => planning::current_time(),
            };
            let content =
                planning::render_template(&template_note.raw_content, &title, &date, &time);
            if client.mode == McpMode::Proposer {
                let proposal = build_proposal(
                    ProposalKind::Create,
                    client,
                    &rel,
                    None,
                    format!("Create {rel} from template {}", template_note.path),
                    None,
                    None,
                    Some(content),
                );
                return proposal_response(proposal);
            }
            let created = vault::create_note(&vault_id, &rel, &content)?;
            let after_sha = sha256_hex(content.as_bytes());
            let mut exec = ToolExec::ok(
                json!({
                    "status": "created",
                    "path": rel,
                    "template": template_note.path,
                    "title": title,
                    "sha256": after_sha,
                    "size": created.size
                }),
                format!("template={} path={rel}", template_note.path),
            );
            exec.undo = Some(McpUndo::RemoveCreated {
                path: rel,
                after_sha256: after_sha,
            });
            Ok(exec)
        }
        "open_note" => {
            let raw_path = req_str(args, "path")?;
            let rel = validate_markdown_path(&raw_path, false)?;
            let _ = vault::read_text(&vault_id, &rel)?;
            let result = runtime::submit_ui_action(
                state,
                "open_note",
                json!({"path": rel}),
                Duration::from_secs(15),
            )?;
            Ok(ToolExec::ok(
                json!({"status": "opened", "path": rel, "result": result}),
                format!("path={rel}"),
            ))
        }
        "insert_at_selection" => {
            let text = req_str(args, "text")?;
            let active_path = runtime::active_context(state).path;
            if let Some(path) = active_path {
                let rel = normalize_rel_path(&path, false)?;
                ensure_write_scope(client, &rel)?;
            }
            let result = runtime::submit_ui_action(
                state,
                "insert_at_selection",
                json!({"text": text}),
                Duration::from_secs(20),
            )?;
            Ok(ToolExec::ok(
                json!({"status": "inserted", "result": result}),
                format!("insert_chars={}", text.len()),
            ))
        }
        "run_command" => {
            let command_id = req_str(args, "command_id")?;
            let context = runtime::active_context(state);
            if !context.commands.iter().any(|c| c.id == command_id) {
                bail!("Unknown command id: {command_id}");
            }
            let result = runtime::submit_ui_action(
                state,
                "run_command",
                json!({"command_id": command_id}),
                Duration::from_secs(30),
            )?;
            Ok(ToolExec::ok(
                json!({"status": "ran", "command_id": command_id, "result": result}),
                format!("command_id={command_id}"),
            ))
        }
        _ => bail!("Unknown tool: {name}"),
    }
}

#[allow(clippy::too_many_arguments)]
fn build_proposal(
    kind: ProposalKind,
    client: &McpClient,
    path: &str,
    new_path: Option<String>,
    summary: String,
    base_sha256: Option<String>,
    old_content: Option<String>,
    new_content: Option<String>,
) -> McpProposal {
    let stats = match (&old_content, &new_content) {
        (Some(old), Some(new)) => diff_stats(old, new),
        (None, Some(new)) => format!("+{} / -0", new.lines().count()),
        (Some(old), None) => format!("+0 / -{}", old.lines().count()),
        (None, None) => "rename/trash".to_string(),
    };
    McpProposal {
        id: store::new_id("pr"),
        created_at_ms: now_ms(),
        client_id: client.id.clone(),
        client_name: client.name.clone(),
        kind,
        path: path.to_string(),
        new_path,
        summary,
        base_sha256,
        old_content,
        new_content,
        diff_stats: stats,
        status: ProposalStatus::Pending,
        resolved_at_ms: None,
        resolution_note: None,
    }
}

fn proposal_response(proposal: McpProposal) -> Result<ToolExec> {
    let value = json!({
        "status": "proposed",
        "proposal_id": proposal.id,
        "path": proposal.path,
        "new_path": proposal.new_path,
        "summary": proposal.summary,
        "diff_stats": proposal.diff_stats
    });
    let summary = format!(
        "proposal={} path={} {}",
        proposal.id, proposal.path, proposal.diff_stats
    );
    Ok(ToolExec {
        value,
        status: "proposed",
        proposal: Some(proposal),
        undo: None,
        message: None,
        summary,
    })
}

// ---------------------------------------------------------------------------
// Proposal resolution (user-initiated from Settings)
// ---------------------------------------------------------------------------

fn audit_for_proposal(
    vault_id: &str,
    proposal: &McpProposal,
    tool: &str,
    status: &str,
    message: Option<String>,
    undoable: bool,
) -> Result<McpAuditEntry> {
    let entry = McpAuditEntry {
        id: store::new_id("a"),
        timestamp_ms: now_ms(),
        client_id: proposal.client_id.clone(),
        client_name: proposal.client_name.clone(),
        tool: tool.to_string(),
        mode: "proposal".to_string(),
        summary: format!("{} ({})", proposal.summary, proposal.path),
        status: status.to_string(),
        message,
        proposal_id: Some(proposal.id.clone()),
        undoable,
    };
    store::append_audit(vault_id, &entry)?;
    Ok(entry)
}

pub fn accept_proposal(vault_id: &str, proposal_id: &str) -> Result<McpProposal> {
    let mut proposal = store::load_proposal(vault_id, proposal_id)?;
    if proposal.status != ProposalStatus::Pending {
        bail!(
            "Proposal is already {}: {proposal_id}",
            proposal.status.as_str()
        );
    }
    let audit_id = store::new_id("a");
    let result: Result<Option<McpUndo>> = (|| match proposal.kind {
        ProposalKind::Create => {
            let content = proposal
                .new_content
                .clone()
                .context("Create proposal has no content")?;
            vault::create_note(vault_id, &proposal.path, &content)?;
            let sha = sha256_hex(content.as_bytes());
            Ok(Some(McpUndo::RemoveCreated {
                path: proposal.path.clone(),
                after_sha256: sha,
            }))
        }
        ProposalKind::Edit | ProposalKind::Append => {
            let new_content = proposal
                .new_content
                .clone()
                .context("Edit proposal has no content")?;
            let current = vault::read_text(vault_id, &proposal.path)?;
            if let Some(base) = &proposal.base_sha256 {
                if !base.eq_ignore_ascii_case(&current.sha256) {
                    bail!("Conflict: note changed since this proposal was created");
                }
            }
            let write = vault::write_note(
                vault_id,
                &proposal.path,
                &new_content,
                proposal.base_sha256.clone(),
            )?;
            if write.status == WriteStatus::Conflict {
                bail!("Conflict: note changed since this proposal was created");
            }
            let after_sha = write
                .sha256
                .clone()
                .unwrap_or_else(|| sha256_hex(new_content.as_bytes()));
            Ok(Some(McpUndo::RestoreFile {
                path: proposal.path.clone(),
                previous_content: current.content,
                after_sha256: after_sha,
            }))
        }
        ProposalKind::Rename => {
            let new_path = proposal
                .new_path
                .clone()
                .context("Rename proposal has no target path")?;
            vault::rename_entry(vault_id, &proposal.path, &new_path, true)?;
            Ok(Some(McpUndo::Rename {
                old_path: proposal.path.clone(),
                new_path,
            }))
        }
        ProposalKind::Trash => {
            let result = vault::move_to_trash(vault_id, &proposal.path)?;
            Ok(Some(McpUndo::Trash {
                path: proposal.path.clone(),
                trash_path: result.trash_path,
            }))
        }
    })();
    match result {
        Ok(undo) => {
            let mut undoable = false;
            if let Some(undo) = &undo {
                undoable = store::save_undo(vault_id, &audit_id, undo).is_ok();
            }
            proposal.status = ProposalStatus::Accepted;
            proposal.resolved_at_ms = Some(now_ms());
            proposal.resolution_note = None;
            store::save_proposal(vault_id, &proposal)?;
            let entry = McpAuditEntry {
                id: audit_id,
                timestamp_ms: now_ms(),
                client_id: proposal.client_id.clone(),
                client_name: proposal.client_name.clone(),
                tool: "proposal.accept".to_string(),
                mode: "proposal".to_string(),
                summary: format!("{} ({})", proposal.summary, proposal.path),
                status: "ok".to_string(),
                message: None,
                proposal_id: Some(proposal.id.clone()),
                undoable,
            };
            store::append_audit(vault_id, &entry)?;
            Ok(proposal)
        }
        Err(err) => {
            let message = format!("{err:#}");
            proposal.status = ProposalStatus::Failed;
            proposal.resolved_at_ms = Some(now_ms());
            proposal.resolution_note = Some(message.clone());
            let _ = store::save_proposal(vault_id, &proposal);
            let _ = audit_for_proposal(
                vault_id,
                &proposal,
                "proposal.accept",
                "error",
                Some(message.clone()),
                false,
            );
            Err(anyhow::anyhow!(message))
        }
    }
}

pub fn reject_proposal(vault_id: &str, proposal_id: &str) -> Result<McpProposal> {
    let mut proposal = store::load_proposal(vault_id, proposal_id)?;
    if proposal.status != ProposalStatus::Pending {
        bail!(
            "Proposal is already {}: {proposal_id}",
            proposal.status.as_str()
        );
    }
    proposal.status = ProposalStatus::Rejected;
    proposal.resolved_at_ms = Some(now_ms());
    proposal.resolution_note = None;
    store::save_proposal(vault_id, &proposal)?;
    let _ = audit_for_proposal(vault_id, &proposal, "proposal.reject", "ok", None, false);
    Ok(proposal)
}

// ---------------------------------------------------------------------------
// Undo
// ---------------------------------------------------------------------------

pub fn undo_audit(vault_id: &str, audit_id: &str) -> Result<McpAuditEntry> {
    let Some(undo) = store::load_undo(vault_id, audit_id)? else {
        bail!("This action cannot be undone (no undo record): {audit_id}");
    };
    let apply: Result<()> = match &undo {
        McpUndo::RestoreFile {
            path,
            previous_content,
            after_sha256,
        } => (|| {
            let current = vault::read_text(vault_id, path)?;
            if !current.sha256.eq_ignore_ascii_case(after_sha256) {
                bail!("Note changed since this AI action; undo skipped for safety");
            }
            let write =
                vault::write_note(vault_id, path, previous_content, Some(after_sha256.clone()))?;
            if write.status == WriteStatus::Conflict {
                bail!("Conflict while undoing AI action");
            }
            Ok(())
        })(),
        McpUndo::RemoveCreated { path, after_sha256 } => (|| {
            let current = vault::read_text(vault_id, path)?;
            if !current.sha256.eq_ignore_ascii_case(after_sha256) {
                bail!("Note changed since it was created by AI; undo skipped for safety");
            }
            vault::move_to_trash(vault_id, path)?;
            Ok(())
        })(),
        McpUndo::Rename { old_path, new_path } => {
            vault::rename_entry(vault_id, new_path, old_path, true).map(|_| ())
        }
        McpUndo::Trash { path, trash_path } => {
            vault::restore_from_trash(vault_id, trash_path, Some(path.clone())).map(|_| ())
        }
    };
    match apply {
        Ok(()) => {
            store::delete_undo(vault_id, audit_id)?;
            let entry = McpAuditEntry {
                id: store::new_id("a"),
                timestamp_ms: now_ms(),
                client_id: "user".to_string(),
                client_name: "Locus UI".to_string(),
                tool: "undo".to_string(),
                mode: "user".to_string(),
                summary: format!("Undo action {audit_id}"),
                status: "ok".to_string(),
                message: None,
                proposal_id: None,
                undoable: false,
            };
            store::append_audit(vault_id, &entry)?;
            Ok(entry)
        }
        Err(err) => {
            let message = format!("{err:#}");
            let entry = McpAuditEntry {
                id: store::new_id("a"),
                timestamp_ms: now_ms(),
                client_id: "user".to_string(),
                client_name: "Locus UI".to_string(),
                tool: "undo".to_string(),
                mode: "user".to_string(),
                summary: format!("Undo action {audit_id}"),
                status: "error".to_string(),
                message: Some(message.clone()),
                proposal_id: None,
                undoable: false,
            };
            let _ = store::append_audit(vault_id, &entry);
            Err(anyhow::anyhow!(message))
        }
    }
}

pub fn mark_audit_undoable(vault_id: &str, audit_id: &str, undo: &McpUndo) -> bool {
    store::save_undo(vault_id, audit_id, undo).is_ok()
}

pub fn vault_root_for(vault_id: &str) -> Result<std::path::PathBuf> {
    Ok(get_vault(vault_id)?.root.clone())
}
