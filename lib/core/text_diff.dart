enum DiffLineType { equal, delete, insert }

class DiffLine {
  const DiffLine({
    required this.type,
    required this.text,
    this.oldLine,
    this.newLine,
  });

  final DiffLineType type;
  final String text;
  final int? oldLine;
  final int? newLine;
}

/// Computes a line-oriented LCS diff between [oldText] and [newText].
List<DiffLine> diffTextLines(String oldText, String newText) {
  final oldLines = oldText.split('\n');
  final newLines = newText.split('\n');
  final result = <DiffLine>[];

  // Fast path for very large notes: common prefix/suffix + replace middle.
  if (oldLines.length > 1400 || newLines.length > 1400) {
    var prefix = 0;
    while (prefix < oldLines.length &&
        prefix < newLines.length &&
        oldLines[prefix] == newLines[prefix]) {
      result.add(
        DiffLine(
          type: DiffLineType.equal,
          text: oldLines[prefix],
          oldLine: prefix + 1,
          newLine: prefix + 1,
        ),
      );
      prefix++;
    }
    var suffix = 0;
    while (suffix < oldLines.length - prefix &&
        suffix < newLines.length - prefix &&
        oldLines[oldLines.length - 1 - suffix] ==
            newLines[newLines.length - 1 - suffix]) {
      suffix++;
    }
    for (var i = prefix; i < oldLines.length - suffix; i++) {
      result.add(
        DiffLine(type: DiffLineType.delete, text: oldLines[i], oldLine: i + 1),
      );
    }
    for (var i = prefix; i < newLines.length - suffix; i++) {
      result.add(
        DiffLine(type: DiffLineType.insert, text: newLines[i], newLine: i + 1),
      );
    }
    for (var i = oldLines.length - suffix; i < oldLines.length; i++) {
      final newIndex =
          newLines.length - suffix + (i - (oldLines.length - suffix));
      result.add(
        DiffLine(
          type: DiffLineType.equal,
          text: oldLines[i],
          oldLine: i + 1,
          newLine: newIndex + 1,
        ),
      );
    }
    return result;
  }

  final m = oldLines.length;
  final n = newLines.length;
  final dp = List<List<int>>.generate(m + 1, (_) => List<int>.filled(n + 1, 0));
  for (var i = m - 1; i >= 0; i--) {
    for (var j = n - 1; j >= 0; j--) {
      dp[i][j] = oldLines[i] == newLines[j]
          ? dp[i + 1][j + 1] + 1
          : (dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
    }
  }
  var i = 0;
  var j = 0;
  while (i < m && j < n) {
    if (oldLines[i] == newLines[j]) {
      result.add(
        DiffLine(
          type: DiffLineType.equal,
          text: oldLines[i],
          oldLine: i + 1,
          newLine: j + 1,
        ),
      );
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      result.add(
        DiffLine(type: DiffLineType.delete, text: oldLines[i], oldLine: i + 1),
      );
      i++;
    } else {
      result.add(
        DiffLine(type: DiffLineType.insert, text: newLines[j], newLine: j + 1),
      );
      j++;
    }
  }
  while (i < m) {
    result.add(
      DiffLine(type: DiffLineType.delete, text: oldLines[i], oldLine: i + 1),
    );
    i++;
  }
  while (j < n) {
    result.add(
      DiffLine(type: DiffLineType.insert, text: newLines[j], newLine: j + 1),
    );
    j++;
  }
  return result;
}

/// Collapses long unchanged runs into a small context window around changes.
List<DiffLine> compactDiff(
  List<DiffLine> lines, {
  int context = 2,
  int maxLines = 400,
}) {
  if (lines.isEmpty) return lines;
  final keep = List<bool>.filled(lines.length, false);
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].type != DiffLineType.equal) {
      final start = (i - context).clamp(0, lines.length - 1);
      final end = (i + context).clamp(0, lines.length - 1);
      for (var j = start; j <= end; j++) {
        keep[j] = true;
      }
    }
  }
  final out = <DiffLine>[];
  for (var i = 0; i < lines.length && out.length < maxLines; i++) {
    if (keep[i]) {
      out.add(lines[i]);
    } else if (i > 0 && keep[i - 1]) {
      out.add(const DiffLine(type: DiffLineType.equal, text: '⋯'));
    }
  }
  return out;
}
