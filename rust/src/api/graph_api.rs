use anyhow::Result;

use crate::graph;

#[derive(Clone, Debug)]
pub struct GraphRelationInput {
    pub target: String,
    pub relation_type: Option<String>,
    pub note: Option<String>,
}

#[derive(Clone, Debug)]
pub struct GraphNoteInput {
    pub id: String,
    pub path: String,
    pub title: String,
    pub aliases: Vec<String>,
    pub tags: Vec<String>,
    pub relations: Vec<GraphRelationInput>,
}

#[derive(Clone, Debug)]
pub struct GraphNodeData {
    pub id: String,
    pub label: String,
    pub is_ghost: bool,
    pub in_degree: i32,
    pub out_degree: i32,
    pub tags: Vec<String>,
}

#[derive(Clone, Debug)]
pub struct GraphEdgeData {
    pub id: String,
    pub source_id: String,
    pub target_id: String,
    pub category: String,
    pub raw_type: Option<String>,
    pub note: Option<String>,
}

#[derive(Clone, Debug)]
pub struct GraphBuildResult {
    pub nodes: Vec<GraphNodeData>,
    pub edges: Vec<GraphEdgeData>,
    pub relation_types: Vec<String>,
    pub tags: Vec<String>,
}

#[derive(Clone, Debug)]
pub struct GraphDelta {
    pub nodes: Vec<GraphNodeData>,
    pub removed_node_ids: Vec<String>,
    pub edges: Vec<GraphEdgeData>,
    pub removed_edge_ids: Vec<String>,
    pub relation_types: Vec<String>,
    pub tags: Vec<String>,
}

/// Stateless graph build for one snapshot (used by Dart's GraphBuilder facade).
#[flutter_rust_bridge::frb(sync)]
pub fn graph_build(notes: Vec<GraphNoteInput>) -> Result<GraphBuildResult> {
    Ok(graph::build_stateless(&notes))
}

/// Builds or resets a keyed incremental graph session and returns the full
/// graph. Used when a vault opens or folder/tag scope changes.
#[flutter_rust_bridge::frb(sync)]
pub fn graph_session_build(key: String, notes: Vec<GraphNoteInput>) -> Result<GraphBuildResult> {
    Ok(graph::session_build(&key, &notes))
}

/// Applies note upserts/removals to an existing session and returns only the
/// changed nodes/edges (plus current relation types and tags).
#[flutter_rust_bridge::frb(sync)]
pub fn graph_session_update(
    key: String,
    upserts: Vec<GraphNoteInput>,
    removed_ids: Vec<String>,
) -> Result<GraphDelta> {
    graph::session_update(&key, &upserts, &removed_ids)
}

#[flutter_rust_bridge::frb(sync)]
pub fn graph_session_remove(key: String) -> Result<()> {
    graph::session_remove(&key);
    Ok(())
}
