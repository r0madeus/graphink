use serde::{Deserialize, Serialize};

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum McpMode {
    Reader,
    Proposer,
    Writer,
}

impl McpMode {
    pub fn as_str(self) -> &'static str {
        match self {
            McpMode::Reader => "reader",
            McpMode::Proposer => "proposer",
            McpMode::Writer => "writer",
        }
    }

    pub fn parse(raw: &str) -> Option<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "reader" | "okuyucu" => Some(McpMode::Reader),
            "proposer" | "oneren" | "öneren" => Some(McpMode::Proposer),
            "writer" | "yazan" => Some(McpMode::Writer),
            _ => None,
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct McpClient {
    pub id: String,
    pub name: String,
    pub token_hash: String,
    pub mode: McpMode,
    #[serde(default)]
    pub write_scope: Vec<String>,
    pub created_at_ms: i64,
    #[serde(default)]
    pub last_used_at_ms: Option<i64>,
    #[serde(default)]
    pub revoked: bool,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct McpConfig {
    #[serde(default)]
    pub enabled: bool,
    #[serde(default)]
    pub clients: Vec<McpClient>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ProposalKind {
    Edit,
    Create,
    Append,
    Rename,
    Trash,
}

impl ProposalKind {
    pub fn as_str(self) -> &'static str {
        match self {
            ProposalKind::Edit => "edit",
            ProposalKind::Create => "create",
            ProposalKind::Append => "append",
            ProposalKind::Rename => "rename",
            ProposalKind::Trash => "trash",
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ProposalStatus {
    Pending,
    Accepted,
    Rejected,
    Failed,
}

impl ProposalStatus {
    pub fn as_str(self) -> &'static str {
        match self {
            ProposalStatus::Pending => "pending",
            ProposalStatus::Accepted => "accepted",
            ProposalStatus::Rejected => "rejected",
            ProposalStatus::Failed => "failed",
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct McpProposal {
    pub id: String,
    pub created_at_ms: i64,
    pub client_id: String,
    pub client_name: String,
    pub kind: ProposalKind,
    pub path: String,
    #[serde(default)]
    pub new_path: Option<String>,
    pub summary: String,
    #[serde(default)]
    pub base_sha256: Option<String>,
    #[serde(default)]
    pub old_content: Option<String>,
    #[serde(default)]
    pub new_content: Option<String>,
    pub diff_stats: String,
    pub status: ProposalStatus,
    #[serde(default)]
    pub resolved_at_ms: Option<i64>,
    #[serde(default)]
    pub resolution_note: Option<String>,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct McpAuditEntry {
    pub id: String,
    pub timestamp_ms: i64,
    pub client_id: String,
    pub client_name: String,
    pub tool: String,
    pub mode: String,
    pub summary: String,
    pub status: String,
    #[serde(default)]
    pub message: Option<String>,
    #[serde(default)]
    pub proposal_id: Option<String>,
    #[serde(default)]
    pub undoable: bool,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum McpUndo {
    RestoreFile {
        path: String,
        previous_content: String,
        after_sha256: String,
    },
    RemoveCreated {
        path: String,
        after_sha256: String,
    },
    Rename {
        old_path: String,
        new_path: String,
    },
    Trash {
        path: String,
        trash_path: String,
    },
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct McpCommandInfo {
    pub id: String,
    pub title: String,
    #[serde(default)]
    pub group: Option<String>,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct ActiveContext {
    #[serde(default)]
    pub path: Option<String>,
    #[serde(default)]
    pub title: Option<String>,
    #[serde(default)]
    pub selection_start: Option<i64>,
    #[serde(default)]
    pub selection_end: Option<i64>,
    #[serde(default)]
    pub selection_text: Option<String>,
    #[serde(default)]
    pub commands: Vec<McpCommandInfo>,
}
