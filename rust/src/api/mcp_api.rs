use anyhow::Result;

use crate::mcp::model::{
    ActiveContext, McpAuditEntry, McpClient, McpCommandInfo, McpMode, McpProposal,
};
use crate::mcp::{runtime, store, tools};

#[derive(Clone, Debug)]
pub struct McpClientInfo {
    pub id: String,
    pub name: String,
    pub mode: String,
    pub write_scope: Vec<String>,
    pub created_at_ms: i64,
    pub last_used_at_ms: Option<i64>,
    pub revoked: bool,
}

#[derive(Clone, Debug)]
pub struct McpCreatedClient {
    pub client: McpClientInfo,
    pub token: String,
}

#[derive(Clone, Debug)]
pub struct McpPendingConnectionInfo {
    pub id: String,
    pub client_name: String,
    pub created_at_ms: i64,
}

#[derive(Clone, Debug)]
pub struct McpProposalInfo {
    pub id: String,
    pub kind: String,
    pub status: String,
    pub path: String,
    pub new_path: Option<String>,
    pub summary: String,
    pub base_sha256: Option<String>,
    pub old_content: Option<String>,
    pub new_content: Option<String>,
    pub diff_stats: String,
    pub client_id: String,
    pub client_name: String,
    pub created_at_ms: i64,
    pub resolved_at_ms: Option<i64>,
    pub resolution_note: Option<String>,
}

#[derive(Clone, Debug)]
pub struct McpAuditInfo {
    pub id: String,
    pub timestamp_ms: i64,
    pub client_id: String,
    pub client_name: String,
    pub tool: String,
    pub mode: String,
    pub summary: String,
    pub status: String,
    pub message: Option<String>,
    pub proposal_id: Option<String>,
    pub undoable: bool,
}

#[derive(Clone, Debug)]
pub struct McpStatusInfo {
    pub enabled: bool,
    pub running: bool,
    pub endpoint: Option<String>,
    pub client_count: i32,
    pub pending_connections: i32,
    pub pending_proposals: i32,
}

#[derive(Clone, Debug)]
pub struct McpUiActionInfo {
    pub id: String,
    pub kind: String,
    pub args_json: String,
}

async fn blocking<T, F>(f: F) -> Result<T>
where
    T: Send + 'static,
    F: FnOnce() -> Result<T> + Send + 'static,
{
    flutter_rust_bridge::spawn_blocking_with(f, || unreachable!())
        .await
        .map_err(|err| anyhow::anyhow!("Rust task failed: {err}"))?
}

fn parse_mode(raw: &str) -> Result<McpMode> {
    McpMode::parse(raw).ok_or_else(|| {
        anyhow::anyhow!("Invalid MCP mode '{raw}'. Expected: reader, proposer or writer")
    })
}

fn client_info(client: McpClient) -> McpClientInfo {
    McpClientInfo {
        id: client.id,
        name: client.name,
        mode: client.mode.as_str().to_string(),
        write_scope: client.write_scope,
        created_at_ms: client.created_at_ms,
        last_used_at_ms: client.last_used_at_ms,
        revoked: client.revoked,
    }
}

fn proposal_info(proposal: McpProposal) -> McpProposalInfo {
    McpProposalInfo {
        id: proposal.id,
        kind: proposal.kind.as_str().to_string(),
        status: proposal.status.as_str().to_string(),
        path: proposal.path,
        new_path: proposal.new_path,
        summary: proposal.summary,
        base_sha256: proposal.base_sha256,
        old_content: proposal.old_content,
        new_content: proposal.new_content,
        diff_stats: proposal.diff_stats,
        client_id: proposal.client_id,
        client_name: proposal.client_name,
        created_at_ms: proposal.created_at_ms,
        resolved_at_ms: proposal.resolved_at_ms,
        resolution_note: proposal.resolution_note,
    }
}

fn audit_info(entry: McpAuditEntry) -> McpAuditInfo {
    McpAuditInfo {
        id: entry.id,
        timestamp_ms: entry.timestamp_ms,
        client_id: entry.client_id,
        client_name: entry.client_name,
        tool: entry.tool,
        mode: entry.mode,
        summary: entry.summary,
        status: entry.status,
        message: entry.message,
        proposal_id: entry.proposal_id,
        undoable: entry.undoable,
    }
}

pub async fn mcp_status(vault_id: String) -> Result<McpStatusInfo> {
    blocking(move || {
        let config = store::load_config(&vault_id)?;
        let state = runtime::state_for(&vault_id);
        let (pending_connections, endpoint, running) = runtime::pending_status(&state);
        Ok(McpStatusInfo {
            enabled: config.enabled,
            running,
            endpoint,
            client_count: config.clients.iter().filter(|c| !c.revoked).count() as i32,
            pending_connections,
            pending_proposals: store::count_pending_proposals(&vault_id),
        })
    })
    .await
}

pub async fn mcp_ensure_server(vault_id: String) -> Result<McpStatusInfo> {
    blocking(move || {
        runtime::ensure_server(&vault_id)?;
        let config = store::load_config(&vault_id)?;
        let state = runtime::state_for(&vault_id);
        let (pending_connections, endpoint, running) = runtime::pending_status(&state);
        Ok(McpStatusInfo {
            enabled: config.enabled,
            running,
            endpoint,
            client_count: config.clients.iter().filter(|c| !c.revoked).count() as i32,
            pending_connections,
            pending_proposals: store::count_pending_proposals(&vault_id),
        })
    })
    .await
}

pub async fn mcp_set_enabled(vault_id: String, enabled: bool) -> Result<McpStatusInfo> {
    blocking(move || {
        runtime::set_enabled(&vault_id, enabled)?;
        let config = store::load_config(&vault_id)?;
        let state = runtime::state_for(&vault_id);
        let (pending_connections, endpoint, running) = runtime::pending_status(&state);
        Ok(McpStatusInfo {
            enabled: config.enabled,
            running,
            endpoint,
            client_count: config.clients.iter().filter(|c| !c.revoked).count() as i32,
            pending_connections,
            pending_proposals: store::count_pending_proposals(&vault_id),
        })
    })
    .await
}

pub async fn mcp_list_clients(vault_id: String) -> Result<Vec<McpClientInfo>> {
    blocking(move || {
        let config = store::load_config(&vault_id)?;
        Ok(config.clients.into_iter().map(client_info).collect())
    })
    .await
}

pub async fn mcp_add_client(
    vault_id: String,
    name: String,
    mode: String,
    write_scope: Vec<String>,
) -> Result<McpCreatedClient> {
    blocking(move || {
        let parsed = parse_mode(&mode)?;
        let (client, token) = store::add_client(&vault_id, &name, parsed, &write_scope)?;
        Ok(McpCreatedClient {
            client: client_info(client),
            token,
        })
    })
    .await
}

pub async fn mcp_update_client(
    vault_id: String,
    client_id: String,
    mode: String,
    write_scope: Vec<String>,
) -> Result<McpClientInfo> {
    blocking(move || {
        let parsed = parse_mode(&mode)?;
        let client = store::update_client(&vault_id, &client_id, parsed, &write_scope)?;
        Ok(client_info(client))
    })
    .await
}

pub async fn mcp_set_client_revoked(
    vault_id: String,
    client_id: String,
    revoked: bool,
) -> Result<McpClientInfo> {
    blocking(move || {
        let client = store::set_client_revoked(&vault_id, &client_id, revoked)?;
        Ok(client_info(client))
    })
    .await
}

pub async fn mcp_remove_client(vault_id: String, client_id: String) -> Result<()> {
    blocking(move || store::remove_client(&vault_id, &client_id)).await
}

pub async fn mcp_list_pending_connections(
    vault_id: String,
) -> Result<Vec<McpPendingConnectionInfo>> {
    blocking(move || {
        let state = runtime::state_for(&vault_id);
        Ok(runtime::list_pending(&state)
            .into_iter()
            .map(|pending| McpPendingConnectionInfo {
                id: pending.id,
                client_name: pending.client_name,
                created_at_ms: pending.created_at_ms,
            })
            .collect())
    })
    .await
}

pub async fn mcp_approve_connection(
    vault_id: String,
    pending_id: String,
    mode: String,
    write_scope: Vec<String>,
) -> Result<McpClientInfo> {
    blocking(move || {
        let parsed = parse_mode(&mode)?;
        let client = runtime::approve_connection(&vault_id, &pending_id, parsed, &write_scope)?;
        Ok(client_info(client))
    })
    .await
}

pub async fn mcp_reject_connection(vault_id: String, pending_id: String) -> Result<()> {
    blocking(move || runtime::reject_connection(&vault_id, &pending_id)).await
}

pub async fn mcp_list_proposals(
    vault_id: String,
    status_filter: Option<String>,
) -> Result<Vec<McpProposalInfo>> {
    blocking(move || {
        let list = store::list_proposals(&vault_id, status_filter.as_deref())?;
        Ok(list.into_iter().map(proposal_info).collect())
    })
    .await
}

pub async fn mcp_accept_proposal(vault_id: String, proposal_id: String) -> Result<McpProposalInfo> {
    blocking(move || {
        let proposal = tools::accept_proposal(&vault_id, &proposal_id)?;
        Ok(proposal_info(proposal))
    })
    .await
}

pub async fn mcp_reject_proposal(vault_id: String, proposal_id: String) -> Result<McpProposalInfo> {
    blocking(move || {
        let proposal = tools::reject_proposal(&vault_id, &proposal_id)?;
        Ok(proposal_info(proposal))
    })
    .await
}

pub async fn mcp_list_audit(vault_id: String, limit: i32) -> Result<Vec<McpAuditInfo>> {
    blocking(move || {
        let list = store::list_audit(&vault_id, limit)?;
        Ok(list.into_iter().map(audit_info).collect())
    })
    .await
}

pub async fn mcp_undo_audit(vault_id: String, audit_id: String) -> Result<McpAuditInfo> {
    blocking(move || {
        let entry = tools::undo_audit(&vault_id, &audit_id)?;
        Ok(audit_info(entry))
    })
    .await
}

pub async fn mcp_take_ui_actions(vault_id: String) -> Result<Vec<McpUiActionInfo>> {
    blocking(move || {
        let state = runtime::state_for(&vault_id);
        Ok(runtime::take_ui_actions(&state)
            .into_iter()
            .map(|action| McpUiActionInfo {
                id: action.id,
                kind: action.kind,
                args_json: action.args.to_string(),
            })
            .collect())
    })
    .await
}

pub async fn mcp_complete_ui_action(
    vault_id: String,
    action_id: String,
    ok: bool,
    result_json: String,
    error: Option<String>,
) -> Result<()> {
    blocking(move || {
        let state = runtime::state_for(&vault_id);
        runtime::complete_ui_action(&state, &action_id, ok, &result_json, error)
    })
    .await
}

pub async fn mcp_set_active_context(
    vault_id: String,
    path: Option<String>,
    title: Option<String>,
    selection_start: Option<i64>,
    selection_end: Option<i64>,
    selection_text: Option<String>,
    commands_json: String,
) -> Result<()> {
    blocking(move || {
        let commands: Vec<McpCommandInfo> = if commands_json.trim().is_empty() {
            Vec::new()
        } else {
            serde_json::from_str(&commands_json).unwrap_or_default()
        };
        runtime::set_active_context(
            &vault_id,
            ActiveContext {
                path,
                title,
                selection_start,
                selection_end,
                selection_text,
                commands,
            },
        );
        Ok(())
    })
    .await
}
