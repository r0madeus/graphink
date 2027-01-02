//! Pure-Rust line-based 3-way merge (`base`, `local`, `external`) for calm
//! note save conflict resolution.
//!
//! Uses a Myers O((N+M)D) line diff to align `base -> local` and
//! `base -> external`, then walks the base coordinate space (diff3-style) to
//! auto-merge non-overlapping edits and isolate conflicting hunks with standard
//! markers.

use crate::api::vault_api::{MergeHunk, MergeHunkKind, ThreeWayMergeResult};

#[derive(Clone, Debug, PartialEq, Eq)]
struct ChangeSpan {
    base_start: usize,
    base_end: usize,
    other_start: usize,
    other_end: usize,
}

fn split_lines(text: &str) -> Vec<&str> {
    if text.is_empty() {
        return Vec::new();
    }
    let normalized = text.strip_suffix('\n').unwrap_or(text);
    normalized
        .split('\n')
        .map(|line| line.strip_suffix('\r').unwrap_or(line))
        .collect()
}

/// Computes minimal edit spans transforming `base` into `other` using Myers'
/// O((N+M)D) algorithm on line slices, with fast common prefix/suffix trimming.
fn diff_spans(base: &[&str], other: &[&str]) -> Vec<ChangeSpan> {
    let mut prefix = 0usize;
    let min_len = base.len().min(other.len());
    while prefix < min_len && base[prefix] == other[prefix] {
        prefix += 1;
    }

    let mut suffix = 0usize;
    while suffix < (base.len() - prefix)
        && suffix < (other.len() - prefix)
        && base[base.len() - 1 - suffix] == other[other.len() - 1 - suffix]
    {
        suffix += 1;
    }

    let b_mid = &base[prefix..base.len() - suffix];
    let o_mid = &other[prefix..other.len() - suffix];
    if b_mid.is_empty() && o_mid.is_empty() {
        return Vec::new();
    }
    if b_mid.is_empty() || o_mid.is_empty() {
        return vec![ChangeSpan {
            base_start: prefix,
            base_end: base.len() - suffix,
            other_start: prefix,
            other_end: other.len() - suffix,
        }];
    }

    let matches = myers_matches(b_mid, o_mid);
    let mut spans = Vec::new();
    let mut bi = 0usize;
    let mut oi = 0usize;
    for (mb, mo) in matches {
        if bi < mb || oi < mo {
            spans.push(ChangeSpan {
                base_start: prefix + bi,
                base_end: prefix + mb,
                other_start: prefix + oi,
                other_end: prefix + mo,
            });
        }
        bi = mb + 1;
        oi = mo + 1;
    }
    if bi < b_mid.len() || oi < o_mid.len() {
        spans.push(ChangeSpan {
            base_start: prefix + bi,
            base_end: prefix + b_mid.len(),
            other_start: prefix + oi,
            other_end: prefix + o_mid.len(),
        });
    }
    spans
}

/// Returns ordered `(base_idx, other_idx)` pairs of matching lines via Myers
/// shortest edit script.
fn myers_matches(a: &[&str], b: &[&str]) -> Vec<(usize, usize)> {
    let n = a.len();
    let m = b.len();
    let max_d = n + m;
    let offset = max_d as isize;
    let mut v = vec![0isize; 2 * max_d + 1];
    let mut trace: Vec<Vec<isize>> = Vec::new();

    'outer: for d in 0..=max_d {
        trace.push(v.clone());
        let d_isize = d as isize;
        let mut k = -d_isize;
        while k <= d_isize {
            let idx = (k + offset) as usize;
            let mut x = if k == -d_isize || (k != d_isize && v[idx - 1] < v[idx + 1]) {
                v[idx + 1]
            } else {
                v[idx - 1] + 1
            };
            let mut y = x - k;
            while (x as usize) < n && (y as usize) < m && a[x as usize] == b[y as usize] {
                x += 1;
                y += 1;
            }
            v[idx] = x;
            if (x as usize) >= n && (y as usize) >= m {
                break 'outer;
            }
            k += 2;
        }
    }

    // Backtrack through trace to collect diagonal (matching) steps.
    let mut matches = Vec::new();
    let mut x = n as isize;
    let mut y = m as isize;
    for d in (0..trace.len()).rev() {
        let v_prev = &trace[d];
        let k = x - y;
        let d_isize = d as isize;
        let prev_k = if d == 0 {
            0
        } else if k == -d_isize
            || (k != d_isize
                && v_prev[(k - 1 + offset) as usize] < v_prev[(k + 1 + offset) as usize])
        {
            k + 1
        } else {
            k - 1
        };
        let prev_x = if d == 0 {
            0
        } else {
            v_prev[(prev_k + offset) as usize]
        };
        let prev_y = prev_x - prev_k;

        while x > prev_x && y > prev_y {
            x -= 1;
            y -= 1;
            matches.push((x as usize, y as usize));
        }
        if d > 0 {
            x = prev_x;
            y = prev_y;
        }
    }
    matches.reverse();
    matches
}

fn spans_overlap(a: &ChangeSpan, b: &ChangeSpan) -> bool {
    if a.base_start == a.base_end && b.base_start == b.base_end {
        return a.base_start == b.base_start;
    }
    if a.base_start == a.base_end {
        return a.base_start >= b.base_start && a.base_start <= b.base_end;
    }
    if b.base_start == b.base_end {
        return b.base_start >= a.base_start && b.base_start <= a.base_end;
    }
    a.base_start < b.base_end && b.base_start < a.base_end
}

fn reconstruct_side<'a>(
    base: &[&'a str],
    other: &[&'a str],
    spans: &[ChangeSpan],
    region_start: usize,
    region_end: usize,
) -> Vec<&'a str> {
    let mut out = Vec::new();
    let mut pos = region_start;
    for span in spans {
        if span.base_end < region_start || span.base_start > region_end {
            continue;
        }
        if span.base_start == region_end && span.base_start != span.base_end {
            continue;
        }
        if span.base_start > pos {
            out.extend_from_slice(&base[pos..span.base_start.min(region_end)]);
        }
        out.extend_from_slice(&other[span.other_start..span.other_end]);
        pos = span.base_end.min(region_end);
    }
    if pos < region_end {
        out.extend_from_slice(&base[pos..region_end]);
    }
    out
}

fn join_lines(lines: &[&str], trailing_newline: bool) -> String {
    if lines.is_empty() {
        return String::new();
    }
    let mut out = lines.join("\n");
    if trailing_newline {
        out.push('\n');
    }
    out
}

/// Performs a line-based 3-way merge of `local` and `external` against their
/// common ancestor `base`.
pub fn merge_three_way(base: &str, local: &str, external: &str) -> ThreeWayMergeResult {
    let trailing_newline =
        local.ends_with('\n') || external.ends_with('\n') || base.ends_with('\n');

    if local == external {
        let base_lines = split_lines(base);
        let local_lines = split_lines(local);
        let kind = if base_lines == local_lines {
            MergeHunkKind::Equal
        } else {
            MergeHunkKind::LocalOnly
        };
        let text = join_lines(&local_lines, trailing_newline);
        let hunks = if local_lines.is_empty() && base_lines.is_empty() {
            Vec::new()
        } else {
            vec![MergeHunk {
                kind,
                base_text: join_lines(&base_lines, false),
                local_text: join_lines(&local_lines, false),
                external_text: join_lines(&local_lines, false),
            }]
        };
        return ThreeWayMergeResult {
            merged: text,
            has_conflicts: false,
            conflict_count: 0,
            hunks,
        };
    }

    let base_lines = split_lines(base);
    let local_lines = split_lines(local);
    let ext_lines = split_lines(external);

    let local_spans = diff_spans(&base_lines, &local_lines);
    let ext_spans = diff_spans(&base_lines, &ext_lines);

    let mut merged_lines: Vec<String> = Vec::new();
    let mut hunks: Vec<MergeHunk> = Vec::new();
    let mut conflict_count: u32 = 0;

    let mut li = 0usize;
    let mut ei = 0usize;
    let mut base_pos = 0usize;

    while li < local_spans.len() || ei < ext_spans.len() {
        let next_start = match (local_spans.get(li), ext_spans.get(ei)) {
            (Some(l), Some(e)) => l.base_start.min(e.base_start),
            (Some(l), None) => l.base_start,
            (None, Some(e)) => e.base_start,
            (None, None) => break,
        };

        if next_start > base_pos {
            let eq = &base_lines[base_pos..next_start];
            let joined = eq.join("\n");
            for line in eq {
                merged_lines.push((*line).to_string());
            }
            hunks.push(MergeHunk {
                kind: MergeHunkKind::Equal,
                base_text: joined.clone(),
                local_text: joined.clone(),
                external_text: joined,
            });
        }

        let take_local_only = match (local_spans.get(li), ext_spans.get(ei)) {
            (Some(l), None) => {
                let _ = l;
                true
            }
            (Some(l), Some(e)) => !spans_overlap(l, e) && l.base_end <= e.base_start,
            _ => false,
        };

        if take_local_only {
            let l = &local_spans[li];
            let b_slice = &base_lines[l.base_start..l.base_end];
            let l_slice = &local_lines[l.other_start..l.other_end];
            for line in l_slice {
                merged_lines.push((*line).to_string());
            }
            hunks.push(MergeHunk {
                kind: MergeHunkKind::LocalOnly,
                base_text: b_slice.join("\n"),
                local_text: l_slice.join("\n"),
                external_text: b_slice.join("\n"),
            });
            base_pos = l.base_end;
            li += 1;
            continue;
        }

        let take_ext_only = match (local_spans.get(li), ext_spans.get(ei)) {
            (None, Some(_)) => true,
            (Some(l), Some(e)) => !spans_overlap(l, e) && e.base_end <= l.base_start,
            _ => false,
        };

        if take_ext_only {
            let e = &ext_spans[ei];
            let b_slice = &base_lines[e.base_start..e.base_end];
            let e_slice = &ext_lines[e.other_start..e.other_end];
            for line in e_slice {
                merged_lines.push((*line).to_string());
            }
            hunks.push(MergeHunk {
                kind: MergeHunkKind::ExternalOnly,
                base_text: b_slice.join("\n"),
                local_text: b_slice.join("\n"),
                external_text: e_slice.join("\n"),
            });
            base_pos = e.base_end;
            ei += 1;
            continue;
        }

        // Overlapping edits: expand region until neither side overlaps further.
        let region_start = next_start;
        let mut region_end = local_spans[li].base_end.max(ext_spans[ei].base_end);
        let l_start_idx = li;
        let e_start_idx = ei;
        li += 1;
        ei += 1;

        loop {
            let mut expanded = false;
            while li < local_spans.len()
                && (local_spans[li].base_start < region_end
                    || (local_spans[li].base_start == region_end
                        && local_spans[li].base_start == local_spans[li].base_end))
            {
                region_end = region_end.max(local_spans[li].base_end);
                li += 1;
                expanded = true;
            }
            while ei < ext_spans.len()
                && (ext_spans[ei].base_start < region_end
                    || (ext_spans[ei].base_start == region_end
                        && ext_spans[ei].base_start == ext_spans[ei].base_end))
            {
                region_end = region_end.max(ext_spans[ei].base_end);
                ei += 1;
                expanded = true;
            }
            if !expanded {
                break;
            }
        }

        let b_slice = &base_lines[region_start..region_end];
        let l_reconstructed = reconstruct_side(
            &base_lines,
            &local_lines,
            &local_spans[l_start_idx..li],
            region_start,
            region_end,
        );
        let e_reconstructed = reconstruct_side(
            &base_lines,
            &ext_lines,
            &ext_spans[e_start_idx..ei],
            region_start,
            region_end,
        );

        if l_reconstructed == e_reconstructed {
            let joined = l_reconstructed.join("\n");
            for line in &l_reconstructed {
                merged_lines.push((*line).to_string());
            }
            hunks.push(MergeHunk {
                kind: MergeHunkKind::Equal,
                base_text: b_slice.join("\n"),
                local_text: joined.clone(),
                external_text: joined,
            });
        } else {
            conflict_count += 1;
            merged_lines.push("<<<<<<< Local".to_string());
            for line in &l_reconstructed {
                merged_lines.push((*line).to_string());
            }
            merged_lines.push("=======".to_string());
            for line in &e_reconstructed {
                merged_lines.push((*line).to_string());
            }
            merged_lines.push(">>>>>>> External".to_string());

            hunks.push(MergeHunk {
                kind: MergeHunkKind::Conflict,
                base_text: b_slice.join("\n"),
                local_text: l_reconstructed.join("\n"),
                external_text: e_reconstructed.join("\n"),
            });
        }
        base_pos = region_end;
    }

    if base_pos < base_lines.len() {
        let eq = &base_lines[base_pos..];
        let joined = eq.join("\n");
        for line in eq {
            merged_lines.push((*line).to_string());
        }
        hunks.push(MergeHunk {
            kind: MergeHunkKind::Equal,
            base_text: joined.clone(),
            local_text: joined.clone(),
            external_text: joined,
        });
    }

    let mut merged = merged_lines.join("\n");
    if trailing_newline && !merged.is_empty() {
        merged.push('\n');
    }

    ThreeWayMergeResult {
        merged,
        has_conflicts: conflict_count > 0,
        conflict_count,
        hunks,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn auto_merges_non_overlapping_edits() {
        let base = "# Başlık\n\nParagraf 1.\n\nParagraf 2.\n";
        let local = "# Başlık (Yerel)\n\nParagraf 1.\n\nParagraf 2.\n";
        let external = "# Başlık\n\nParagraf 1.\n\nParagraf 2 (Harici).\n";

        let res = merge_three_way(base, local, external);
        assert!(!res.has_conflicts);
        assert_eq!(res.conflict_count, 0);
        assert_eq!(
            res.merged,
            "# Başlık (Yerel)\n\nParagraf 1.\n\nParagraf 2 (Harici).\n"
        );
    }

    #[test]
    fn identical_edits_on_both_sides_do_not_conflict() {
        let base = "a\nb\nc\n";
        let local = "a\nB\nc\n";
        let external = "a\nB\nc\n";

        let res = merge_three_way(base, local, external);
        assert!(!res.has_conflicts);
        assert_eq!(res.merged, "a\nB\nc\n");
    }

    #[test]
    fn detects_overlapping_conflict_with_markers_and_hunks() {
        let base = "Satır 1\nSatır 2\nSatır 3\n";
        let local = "Satır 1\nYerel değişiklik\nSatır 3\n";
        let external = "Satır 1\nHarici değişiklik\nSatır 3\n";

        let res = merge_three_way(base, local, external);
        assert!(res.has_conflicts);
        assert_eq!(res.conflict_count, 1);
        assert_eq!(
            res.merged,
            "Satır 1\n<<<<<<< Local\nYerel değişiklik\n=======\nHarici değişiklik\n>>>>>>> External\nSatır 3\n"
        );
        assert!(res.hunks.iter().any(|h| h.kind == MergeHunkKind::Conflict));
    }

    #[test]
    fn handles_appends_and_deletions_cleanly() {
        let base = "line 1\nline 2\nline 3\n";
        let local = "line 1\nline 3\n";
        let external = "line 1\nline 2\nline 3\nline 4\n";

        let res = merge_three_way(base, local, external);
        assert!(!res.has_conflicts);
        assert_eq!(res.merged, "line 1\nline 3\nline 4\n");
    }

    #[test]
    fn handles_crlf_inputs_without_false_conflicts() {
        let base = "one\r\ntwo\r\nthree\r\n";
        let local = "ONE\ntwo\nthree\n";
        let external = "one\r\ntwo\r\nTHREE\r\n";

        let res = merge_three_way(base, local, external);
        assert!(!res.has_conflicts);
        assert_eq!(res.merged, "ONE\ntwo\nTHREE\n");
    }
}
