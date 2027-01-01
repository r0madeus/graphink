use std::collections::{BTreeSet, HashMap, HashSet};
use std::sync::{Mutex, OnceLock};

use anyhow::{bail, Result};

use crate::api::graph_api::{
    GraphBuildResult, GraphDelta, GraphEdgeData, GraphNodeData, GraphNoteInput,
};
use crate::vault::paths::normalize_key;

#[derive(Clone, Debug, PartialEq, Eq)]
struct EdgeData {
    id: String,
    source_id: String,
    target_id: String,
    category: String,
    raw_type: Option<String>,
    note: Option<String>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
struct NodeData {
    id: String,
    label: String,
    is_ghost: bool,
    in_degree: i32,
    out_degree: i32,
    tags: Vec<String>,
}

#[derive(Clone, Debug, Default)]
struct ComputedGraph {
    nodes: Vec<NodeData>,
    edges: Vec<EdgeData>,
    relation_types: Vec<String>,
    tags: Vec<String>,
}

struct GraphSession {
    notes: HashMap<String, GraphNoteInput>,
    order: Vec<String>,
    computed: ComputedGraph,
}

static SESSIONS: OnceLock<Mutex<HashMap<String, GraphSession>>> = OnceLock::new();

fn sessions() -> &'static Mutex<HashMap<String, GraphSession>> {
    SESSIONS.get_or_init(|| Mutex::new(HashMap::new()))
}

fn classify_relation(raw_type: Option<&str>) -> &'static str {
    let Some(raw) = raw_type else {
        return "untyped";
    };
    if raw.trim().is_empty() {
        return "untyped";
    }
    let key = normalize_key(raw).replace(['-', ' '], "_");
    match key.as_str() {
        "parent" | "broader" | "super" | "ust" | "ust_kavram" | "üst" | "üst_kavram" | "is_a" => {
            "parent"
        }
        "child" | "narrower" | "sub" | "alt" | "alt_kavram" | "contains" => "child",
        "basis" | "foundation" | "ground" | "source" | "dayanak" | "temel" | "kaynak" => "basis",
        "cause" | "effect" | "leads_to" | "neden" | "neden_sonuc" | "sonuc" | "sonuç" => "cause",
        "exception" | "override" | "limit" | "istisna" | "sinir" | "sınır" => "exception",
        "contrast" | "opposite" | "versus" | "conflict" | "karsit" | "karşıt" | "zit" | "zıt" => {
            "contrast"
        }
        _ => "custom",
    }
}

fn stem_key(path: &str) -> String {
    let base = path.rsplit('/').next().unwrap_or(path);
    let stem = match base.rfind('.') {
        Some(index) => &base[..index],
        None => base,
    };
    normalize_key(stem)
}

fn compute(notes: &[&GraphNoteInput]) -> ComputedGraph {
    // Resolution tables ordered by specificity: path > stem > title > alias.
    let mut by_path: HashMap<String, String> = HashMap::new();
    let mut by_stem: HashMap<String, String> = HashMap::new();
    let mut by_title: HashMap<String, String> = HashMap::new();
    let mut by_alias: HashMap<String, String> = HashMap::new();

    for note in notes {
        by_path.insert(note.id.clone(), note.id.clone());
        let stem = stem_key(&note.path);
        by_stem.entry(stem).or_insert_with(|| note.id.clone());
        by_title
            .entry(normalize_key(&note.title))
            .or_insert_with(|| note.id.clone());
        for alias in &note.aliases {
            let norm_alias = normalize_key(alias);
            if !norm_alias.is_empty() {
                by_alias
                    .entry(norm_alias)
                    .or_insert_with(|| note.id.clone());
            }
        }
    }

    let resolve_target_id = |raw_target: &str| -> String {
        let norm = normalize_key(raw_target);
        if let Some(id) = by_path.get(&norm) {
            return id.clone();
        }
        if let Some(id) = by_stem.get(&norm) {
            return id.clone();
        }
        if let Some(id) = by_title.get(&norm) {
            return id.clone();
        }
        if let Some(id) = by_alias.get(&norm) {
            return id.clone();
        }
        format!("ghost:{norm}")
    };

    let mut ghost_labels: Vec<(String, String)> = Vec::new();
    let mut ghost_seen: HashMap<String, usize> = HashMap::new();
    let mut edges: Vec<EdgeData> = Vec::new();
    let mut edge_index: HashMap<String, usize> = HashMap::new();
    let mut relation_types: BTreeSet<String> = BTreeSet::new();
    let mut all_tags: BTreeSet<String> = BTreeSet::new();
    let mut in_degrees: HashMap<String, i32> = HashMap::new();
    let mut out_degrees: HashMap<String, i32> = HashMap::new();

    for note in notes {
        for tag in &note.tags {
            all_tags.insert(tag.clone());
            let mut search_from = 0usize;
            while let Some(offset) = tag[search_from..].find('/') {
                let slash = search_from + offset;
                let prefix = &tag[..slash];
                if !prefix.is_empty() {
                    all_tags.insert(prefix.to_string());
                }
                search_from = slash + 1;
            }
        }
        for rel in &note.relations {
            let target_id = resolve_target_id(&rel.target);
            if target_id == note.id {
                continue; // Ignore self-loops.
            }
            if target_id.starts_with("ghost:") && !ghost_seen.contains_key(&target_id) {
                ghost_seen.insert(target_id.clone(), ghost_labels.len());
                ghost_labels.push((target_id.clone(), rel.target.trim().to_string()));
            }

            let normalized_type = rel.relation_type.as_ref().map(|t| t.trim().to_string());
            let edge_key = format!(
                "{}->{}:{}",
                note.id,
                target_id,
                normalized_type.as_deref().unwrap_or("")
            );
            if let Some(existing_pos) = edge_index.get(&edge_key).copied() {
                let existing = &mut edges[existing_pos];
                let existing_note_empty =
                    existing.note.as_ref().map(|n| n.is_empty()).unwrap_or(true);
                if existing_note_empty {
                    if let Some(rel_note) = &rel.note {
                        if !rel_note.is_empty() {
                            existing.note = Some(rel_note.clone());
                        }
                    }
                }
                continue;
            }

            let category = classify_relation(normalized_type.as_deref()).to_string();
            let edge = EdgeData {
                id: edge_key.clone(),
                source_id: note.id.clone(),
                target_id: target_id.clone(),
                category,
                raw_type: normalized_type.clone(),
                note: rel.note.clone(),
            };
            if let Some(raw_type) = &normalized_type {
                if !raw_type.is_empty() {
                    relation_types.insert(raw_type.clone());
                }
            }
            *out_degrees.entry(note.id.clone()).or_insert(0) += 1;
            *in_degrees.entry(target_id).or_insert(0) += 1;
            edge_index.insert(edge_key, edges.len());
            edges.push(edge);
        }
    }

    let mut nodes: Vec<NodeData> = Vec::with_capacity(notes.len() + ghost_labels.len());
    for note in notes {
        nodes.push(NodeData {
            id: note.id.clone(),
            label: note.title.clone(),
            is_ghost: false,
            in_degree: *in_degrees.get(&note.id).unwrap_or(&0),
            out_degree: *out_degrees.get(&note.id).unwrap_or(&0),
            tags: note.tags.clone(),
        });
    }
    for (id, label) in ghost_labels {
        nodes.push(NodeData {
            in_degree: *in_degrees.get(&id).unwrap_or(&0),
            out_degree: *out_degrees.get(&id).unwrap_or(&0),
            id,
            label,
            is_ghost: true,
            tags: Vec::new(),
        });
    }

    ComputedGraph {
        nodes,
        edges,
        relation_types: relation_types.into_iter().collect(),
        tags: all_tags.into_iter().collect(),
    }
}

fn compute_from_map(notes: &HashMap<String, GraphNoteInput>, order: &[String]) -> ComputedGraph {
    let ordered: Vec<&GraphNoteInput> = order.iter().filter_map(|id| notes.get(id)).collect();
    compute(&ordered)
}

fn node_to_dto(node: &NodeData) -> GraphNodeData {
    GraphNodeData {
        id: node.id.clone(),
        label: node.label.clone(),
        is_ghost: node.is_ghost,
        in_degree: node.in_degree,
        out_degree: node.out_degree,
        tags: node.tags.clone(),
    }
}

fn edge_to_dto(edge: &EdgeData) -> GraphEdgeData {
    GraphEdgeData {
        id: edge.id.clone(),
        source_id: edge.source_id.clone(),
        target_id: edge.target_id.clone(),
        category: edge.category.clone(),
        raw_type: edge.raw_type.clone(),
        note: edge.note.clone(),
    }
}

fn full_result(computed: &ComputedGraph) -> GraphBuildResult {
    GraphBuildResult {
        nodes: computed.nodes.iter().map(node_to_dto).collect(),
        edges: computed.edges.iter().map(edge_to_dto).collect(),
        relation_types: computed.relation_types.clone(),
        tags: computed.tags.clone(),
    }
}

fn delta_between(
    old: &ComputedGraph,
    new: &ComputedGraph,
    touched_note_ids: &HashSet<String>,
) -> GraphDelta {
    let old_nodes: HashMap<&str, &NodeData> =
        old.nodes.iter().map(|n| (n.id.as_str(), n)).collect();
    let new_nodes: HashMap<&str, &NodeData> =
        new.nodes.iter().map(|n| (n.id.as_str(), n)).collect();

    let removed_node_ids: Vec<String> = old
        .nodes
        .iter()
        .filter(|n| !new_nodes.contains_key(n.id.as_str()))
        .map(|n| n.id.clone())
        .collect();

    let nodes: Vec<GraphNodeData> = new
        .nodes
        .iter()
        .filter(|node| {
            touched_note_ids.contains(&node.id)
                || old_nodes
                    .get(node.id.as_str())
                    .map(|o| *o != *node)
                    .unwrap_or(true)
        })
        .map(node_to_dto)
        .collect();

    let old_edges: HashMap<&str, &EdgeData> =
        old.edges.iter().map(|e| (e.id.as_str(), e)).collect();
    let new_edges: HashMap<&str, &EdgeData> =
        new.edges.iter().map(|e| (e.id.as_str(), e)).collect();

    let removed_edge_ids: Vec<String> = old
        .edges
        .iter()
        .filter(|e| !new_edges.contains_key(e.id.as_str()))
        .map(|e| e.id.clone())
        .collect();

    let edges: Vec<GraphEdgeData> = new
        .edges
        .iter()
        .filter(|edge| {
            old_edges
                .get(edge.id.as_str())
                .map(|o| *o != *edge)
                .unwrap_or(true)
        })
        .map(edge_to_dto)
        .collect();

    GraphDelta {
        nodes,
        removed_node_ids,
        edges,
        removed_edge_ids,
        relation_types: new.relation_types.clone(),
        tags: new.tags.clone(),
    }
}

pub fn build_stateless(notes: &[GraphNoteInput]) -> GraphBuildResult {
    let refs: Vec<&GraphNoteInput> = notes.iter().collect();
    full_result(&compute(&refs))
}

pub fn session_build(key: &str, notes: &[GraphNoteInput]) -> GraphBuildResult {
    let mut map: HashMap<String, GraphNoteInput> = HashMap::new();
    let mut order: Vec<String> = Vec::new();
    for note in notes {
        if !map.contains_key(&note.id) {
            order.push(note.id.clone());
        }
        map.insert(note.id.clone(), note.clone());
    }
    let computed = compute_from_map(&map, &order);
    let result = full_result(&computed);
    let mut guard = sessions().lock().unwrap();
    guard.insert(
        key.to_string(),
        GraphSession {
            notes: map,
            order,
            computed,
        },
    );
    result
}

pub fn session_update(
    key: &str,
    upserts: &[GraphNoteInput],
    removed_ids: &[String],
) -> Result<GraphDelta> {
    let mut guard = sessions().lock().unwrap();
    let Some(session) = guard.get_mut(key) else {
        bail!("Graph session not found: {key}");
    };

    for removed in removed_ids {
        session.notes.remove(removed);
        session.order.retain(|id| id != removed);
    }
    let mut touched_note_ids: HashSet<String> = HashSet::new();
    for note in upserts {
        if !session.notes.contains_key(&note.id) {
            session.order.push(note.id.clone());
        }
        session.notes.insert(note.id.clone(), note.clone());
        touched_note_ids.insert(note.id.clone());
    }

    let next = compute_from_map(&session.notes, &session.order);
    let delta = delta_between(&session.computed, &next, &touched_note_ids);
    session.computed = next;
    Ok(delta)
}

pub fn session_remove(key: &str) {
    let mut guard = sessions().lock().unwrap();
    guard.remove(key);
}

/// Relation classification shared with tests (not exposed via FRB).
pub fn classify_for_test(raw_type: Option<&str>) -> &'static str {
    classify_relation(raw_type)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::api::graph_api::GraphRelationInput;

    fn rel(target: &str, relation_type: Option<&str>, note: Option<&str>) -> GraphRelationInput {
        GraphRelationInput {
            target: target.to_string(),
            relation_type: relation_type.map(str::to_string),
            note: note.map(str::to_string),
        }
    }

    fn note(
        id: &str,
        path: &str,
        title: &str,
        aliases: &[&str],
        tags: &[&str],
        relations: Vec<GraphRelationInput>,
    ) -> GraphNoteInput {
        GraphNoteInput {
            id: id.to_string(),
            path: path.to_string(),
            title: title.to_string(),
            aliases: aliases.iter().map(|s| s.to_string()).collect(),
            tags: tags.iter().map(|s| s.to_string()).collect(),
            relations,
        }
    }

    #[test]
    fn classifies_turkish_and_english_relations() {
        assert_eq!(classify_for_test(None), "untyped");
        assert_eq!(classify_for_test(Some("  ")), "untyped");
        assert_eq!(classify_for_test(Some("exception")), "exception");
        assert_eq!(classify_for_test(Some("istisna")), "exception");
        assert_eq!(classify_for_test(Some("üst_kavram")), "parent");
        assert_eq!(classify_for_test(Some("dayanak")), "basis");
        assert_eq!(classify_for_test(Some("karşıt")), "contrast");
        assert_eq!(classify_for_test(Some("related_to")), "custom");
    }

    #[test]
    fn resolves_targets_by_priority_and_dedupes_edges() {
        let notes = vec![
            note(
                "alpha/target",
                "alpha/Target.md",
                "Path Node Title",
                &[],
                &[],
                vec![],
            ),
            note(
                "beta/stemname",
                "beta/StemName.md",
                "Different Stem Title",
                &[],
                &[],
                vec![],
            ),
            note(
                "gamma/fileone",
                "gamma/FileOne.md",
                "StemName",
                &["SharedName"],
                &[],
                vec![],
            ),
            note(
                "delta/filetwo",
                "delta/FileTwo.md",
                "Distinct Title",
                &["Unique Alias"],
                &[],
                vec![],
            ),
            note(
                "source",
                "Source.md",
                "Source",
                &[],
                &["topic/child"],
                vec![
                    rel("alpha/Target", Some("by_path"), None),
                    rel("StemName", Some("by_stem"), None),
                    rel("Different Stem Title", Some("by_title"), None),
                    rel("Unique Alias", Some("by_alias"), None),
                    rel("alpha/Target", Some("by_path"), Some("qualification")),
                ],
            ),
        ];
        let result = build_stateless(&notes);
        let source_edges: Vec<&GraphEdgeData> = result
            .edges
            .iter()
            .filter(|e| e.source_id == "source")
            .collect();
        assert_eq!(source_edges.len(), 4);
        let by_type: HashMap<&str, &str> = source_edges
            .iter()
            .map(|e| (e.raw_type.as_deref().unwrap_or(""), e.target_id.as_str()))
            .collect();
        assert_eq!(by_type["by_path"], "alpha/target");
        assert_eq!(by_type["by_stem"], "beta/stemname");
        assert_eq!(by_type["by_title"], "beta/stemname");
        assert_eq!(by_type["by_alias"], "delta/filetwo");
        let qualified = source_edges
            .iter()
            .find(|e| e.raw_type.as_deref() == Some("by_path"))
            .unwrap();
        assert_eq!(qualified.note.as_deref(), Some("qualification"));
        assert!(result.tags.contains(&"topic".to_string()));
        assert!(result.tags.contains(&"topic/child".to_string()));
        assert_eq!(result.nodes.len(), 5);
    }

    #[test]
    fn ignores_self_loops_and_creates_ghost_nodes() {
        let notes = vec![note(
            "concept",
            "Concept.md",
            "Main Concept",
            &["Self Alias"],
            &[],
            vec![
                rel("Concept", Some("parent"), None),
                rel("Main Concept", None, None),
                rel("Self Alias", Some("contrast"), None),
                rel("Missing Emergency Law", Some("exception"), None),
                rel("Missing Emergency Law", None, None),
            ],
        )];
        let result = build_stateless(&notes);
        assert_eq!(result.nodes.len(), 2);
        assert_eq!(result.edges.len(), 2);
        let ghost = result
            .nodes
            .iter()
            .find(|n| n.id == "ghost:missing emergency law")
            .unwrap();
        assert!(ghost.is_ghost);
        assert_eq!(ghost.label, "Missing Emergency Law");
        assert_eq!(ghost.in_degree, 2);
        assert_eq!(ghost.out_degree, 0);
        let real = result.nodes.iter().find(|n| n.id == "concept").unwrap();
        assert_eq!(real.out_degree, 2);
        assert_eq!(real.in_degree, 0);
    }

    #[test]
    fn incremental_update_returns_only_changed_nodes_and_edges() {
        let key = "test-session-delta";
        let base = vec![
            note(
                "a",
                "A.md",
                "A",
                &[],
                &[],
                vec![rel("B", Some("basis"), None)],
            ),
            note("b", "B.md", "B", &[], &[], vec![]),
        ];
        let built = session_build(key, &base);
        assert_eq!(built.nodes.len(), 2);
        assert_eq!(built.edges.len(), 1);

        let delta = session_update(
            key,
            &[note(
                "a",
                "A.md",
                "A",
                &[],
                &[],
                vec![rel("B", Some("basis"), None), rel("Missing", None, None)],
            )],
            &[],
        )
        .unwrap();
        assert!(delta.removed_node_ids.is_empty());
        assert!(!delta.edges.iter().any(|e| e.id == "a->b:basis"));
        assert!(delta.edges.iter().any(|e| e.target_id == "ghost:missing"));
        assert!(delta.nodes.iter().any(|n| n.id == "a"));
        assert!(!delta.nodes.iter().any(|n| n.id == "b")); // unchanged node omitted
        assert!(delta.nodes.iter().any(|n| n.is_ghost));

        let delta = session_update(
            key,
            &[note("c", "C.md", "C", &[], &[], vec![rel("B", None, None)])],
            &["a".to_string()],
        )
        .unwrap();
        assert!(delta.removed_node_ids.contains(&"a".to_string()));
        assert!(delta
            .removed_node_ids
            .contains(&"ghost:missing".to_string()));
        assert!(delta.edges.iter().any(|e| e.id == "c->b:"));

        session_remove(key);
        assert!(session_update(key, &[], &[]).is_err());
    }
}
