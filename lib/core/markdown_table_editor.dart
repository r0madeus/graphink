import 'dart:math' as math;

/// Column alignment for a GFM Markdown table.
enum MarkdownTableAlignment { left, center, right, none }

/// A parsed GFM table at a concrete UTF-16 source range.
class MarkdownTableEditor {
  MarkdownTableEditor({
    required this.header,
    required this.rows,
    required this.alignments,
    required this.startOffset,
    required this.endOffset,
  });

  final List<String> header;
  final List<List<String>> rows;
  final List<MarkdownTableAlignment> alignments;
  final int startOffset;
  final int endOffset;

  int get columnCount => header.length;

  static final RegExp _separatorCell = RegExp(r'^:?-{1,}:?$');

  static List<String> _splitRow(String line) {
    var trimmed = line.trim();
    if (trimmed.startsWith('|')) trimmed = trimmed.substring(1);
    if (trimmed.endsWith('|') && !trimmed.endsWith(r'\|')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    final cells = <String>[];
    final buffer = StringBuffer();
    var escaped = false;
    for (final rune in trimmed.runes) {
      final ch = String.fromCharCode(rune);
      if (escaped) {
        buffer.write(ch);
        escaped = false;
        continue;
      }
      if (ch == r'\') {
        escaped = true;
        buffer.write(ch);
        continue;
      }
      if (ch == '|') {
        cells.add(buffer.toString().trim());
        buffer.clear();
      } else {
        buffer.write(ch);
      }
    }
    cells.add(buffer.toString().trim());
    return cells;
  }

  static bool _isSeparatorLine(String line) {
    final cells = _splitRow(line);
    if (cells.isEmpty) return false;
    return cells.every(
      (cell) => _separatorCell.hasMatch(cell.replaceAll(' ', '')),
    );
  }

  static MarkdownTableAlignment _alignmentForSeparator(String cell) {
    final clean = cell.replaceAll(' ', '');
    final left = clean.startsWith(':');
    final right = clean.endsWith(':');
    if (left && right) return MarkdownTableAlignment.center;
    if (right) return MarkdownTableAlignment.right;
    if (left) return MarkdownTableAlignment.left;
    return MarkdownTableAlignment.none;
  }

  /// Parses the Markdown table surrounding [offset], or returns null when the
  /// caret is not inside a GFM table.
  static MarkdownTableEditor? parseAt(String text, int offset) {
    if (text.isEmpty) return null;
    final safeOffset = offset.clamp(0, text.length);
    final lineStarts = <int>[0];
    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) == 10) lineStarts.add(i + 1);
    }
    final lines = <({int start, int end, String raw})>[];
    for (var i = 0; i < lineStarts.length; i++) {
      final start = lineStarts[i];
      var end = i + 1 < lineStarts.length ? lineStarts[i + 1] - 1 : text.length;
      if (end > start && text.codeUnitAt(end - 1) == 13) end -= 1;
      lines.add((start: start, end: end, raw: text.substring(start, end)));
    }
    // Prefer the line whose span contains the offset; a caret at column 0 of a
    // line sits at that line's start, not at the previous line's newline.
    int lineIndex = lines.indexWhere(
      (l) => safeOffset >= l.start && safeOffset <= l.end,
    );
    if (lineIndex == -1) {
      lineIndex = lines.indexWhere(
        (l) => safeOffset >= l.start && safeOffset <= l.end + 1,
      );
    }
    if (lineIndex == -1) lineIndex = lines.length - 1;

    bool looksLikeRow(int index) {
      if (index < 0 || index >= lines.length) return false;
      final raw = lines[index].raw;
      if (raw.trim().isEmpty) return false;
      return raw.contains('|');
    }

    var anchor = lineIndex;
    if (!looksLikeRow(anchor)) return null;
    // Find separator line in either direction from the caret line.
    var sepIndex = -1;
    for (var i = anchor; i >= math.max(0, anchor - 12); i--) {
      if (_isSeparatorLine(lines[i].raw)) {
        if (i + 1 <= lines.length && looksLikeRow(i + 1)) {
          sepIndex = i;
          break;
        }
      }
    }
    if (sepIndex == -1) {
      for (var i = anchor; i <= math.min(lines.length - 1, anchor + 12); i++) {
        if (_isSeparatorLine(lines[i].raw)) {
          if (i + 1 <= lines.length && looksLikeRow(i + 1)) {
            sepIndex = i;
            break;
          }
        }
      }
    }
    if (sepIndex <= 0 || !looksLikeRow(sepIndex - 1)) return null;

    var tableStartIndex = sepIndex - 1;
    while (tableStartIndex > 0 && looksLikeRow(tableStartIndex - 1)) {
      // Do not absorb an unrelated paragraph line that merely contains a pipe.
      final prev = lines[tableStartIndex - 1].raw.trim();
      if (prev.startsWith('#')) break;
      tableStartIndex -= 1;
    }
    var tableEndIndex = sepIndex;
    while (tableEndIndex + 1 < lines.length &&
        looksLikeRow(tableEndIndex + 1)) {
      tableEndIndex += 1;
    }
    if (anchor < tableStartIndex || anchor > tableEndIndex) return null;

    final headerCells = _splitRow(lines[sepIndex - 1].raw);
    final separatorCells = _splitRow(lines[sepIndex].raw);
    if (headerCells.isEmpty || headerCells.length != separatorCells.length) {
      return null;
    }
    final alignments = separatorCells.map(_alignmentForSeparator).toList();
    final rows = <List<String>>[];
    for (var i = sepIndex + 1; i <= tableEndIndex; i++) {
      final cells = _splitRow(lines[i].raw);
      while (cells.length < headerCells.length) {
        cells.add('');
      }
      if (cells.length > headerCells.length) {
        cells.removeRange(headerCells.length, cells.length);
      }
      rows.add(cells);
    }
    return MarkdownTableEditor(
      header: headerCells,
      rows: rows,
      alignments: alignments,
      startOffset: lines[tableStartIndex].start,
      endOffset: lines[tableEndIndex].end,
    );
  }

  static String _escapeCell(String value) => value
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll('\n', '<br>')
      .replaceAll('|', r'\|')
      .trim();

  static String _alignmentMarker(MarkdownTableAlignment alignment) {
    return switch (alignment) {
      MarkdownTableAlignment.left => ':---',
      MarkdownTableAlignment.center => ':---:',
      MarkdownTableAlignment.right => '---:',
      MarkdownTableAlignment.none => '---',
    };
  }

  String serialize() {
    final buffer = StringBuffer();
    void writeRow(List<String> cells) {
      buffer.write('| ');
      buffer.write(
        List<String>.generate(
          columnCount,
          (i) => _escapeCell(i < cells.length ? cells[i] : ''),
        ).join(' | '),
      );
      buffer.writeln(' |');
    }

    writeRow(header);
    buffer.write('| ');
    buffer.write(
      List<String>.generate(
        columnCount,
        (i) => _alignmentMarker(
          i < alignments.length ? alignments[i] : MarkdownTableAlignment.none,
        ),
      ).join(' | '),
    );
    buffer.writeln(' |');
    for (final row in rows) {
      writeRow(row);
    }
    return buffer.toString().trimRight();
  }

  MarkdownTableEditor _copy({
    List<String>? header,
    List<List<String>>? rows,
    List<MarkdownTableAlignment>? alignments,
    int? startOffset,
    int? endOffset,
  }) {
    return MarkdownTableEditor(
      header: header ?? List<String>.of(this.header),
      rows: rows ?? this.rows.map(List<String>.of).toList(),
      alignments:
          alignments ?? List<MarkdownTableAlignment>.of(this.alignments),
      startOffset: startOffset ?? this.startOffset,
      endOffset: endOffset ?? this.endOffset,
    );
  }

  MarkdownTableEditor insertRow(int index) {
    final target = index.clamp(0, rows.length);
    final next = rows.map(List<String>.of).toList()
      ..insert(target, List<String>.filled(columnCount, ''));
    return _copy(rows: next);
  }

  MarkdownTableEditor deleteRow(int index) {
    if (index < 0 || index >= rows.length) return this;
    final next = rows.map(List<String>.of).toList()..removeAt(index);
    return _copy(rows: next);
  }

  MarkdownTableEditor insertColumn(int index) {
    final target = index.clamp(0, columnCount);
    final nextHeader = List<String>.of(header)..insert(target, '');
    final nextAlignments = List<MarkdownTableAlignment>.of(alignments)
      ..insert(target, MarkdownTableAlignment.none);
    final nextRows = rows.map((row) {
      final copy = List<String>.of(row)..insert(target, '');
      return copy;
    }).toList();
    return _copy(
      header: nextHeader,
      rows: nextRows,
      alignments: nextAlignments,
    );
  }

  MarkdownTableEditor deleteColumn(int index) {
    if (index < 0 || index >= columnCount || columnCount <= 1) return this;
    final nextHeader = List<String>.of(header)..removeAt(index);
    final nextAlignments = List<MarkdownTableAlignment>.of(alignments)
      ..removeAt(index);
    final nextRows = rows.map((row) {
      final copy = List<String>.of(row)..removeAt(index);
      return copy;
    }).toList();
    return _copy(
      header: nextHeader,
      rows: nextRows,
      alignments: nextAlignments,
    );
  }

  MarkdownTableEditor setAlignment(
    int column,
    MarkdownTableAlignment alignment,
  ) {
    if (column < 0 || column >= columnCount) return this;
    final next = List<MarkdownTableAlignment>.of(alignments);
    next[column] = alignment;
    return _copy(alignments: next);
  }

  /// Returns new markdown after replacing the table source with [next].

  /// Returns the trimmed source range of the cell at [row] (-1 = header) and
  /// [col] within the current [text] table span.
  static ({int start, int end})? cellSourceRange(
    String text,
    MarkdownTableEditor table,
    int row,
    int col,
  ) {
    if (col < 0 || col >= table.columnCount) return null;
    final lineIndex = row < 0 ? 0 : row + 2;
    final lines = <({int start, String raw})>[];
    var cursor = table.startOffset;
    while (cursor <= table.endOffset && cursor <= text.length) {
      var end = text.indexOf('\n', cursor);
      if (end == -1 || end > table.endOffset) end = table.endOffset;
      lines.add((start: cursor, raw: text.substring(cursor, end)));
      if (end >= table.endOffset) break;
      cursor = end + 1;
    }
    if (lineIndex < 0 || lineIndex >= lines.length) return null;
    final line = lines[lineIndex];
    final pipes = <int>[];
    var escaped = false;
    for (var i = 0; i < line.raw.length; i++) {
      final ch = line.raw[i];
      if (escaped) {
        escaped = false;
        continue;
      }
      if (ch == r'\') {
        escaped = true;
        continue;
      }
      if (ch == '|') pipes.add(i);
    }
    if (pipes.isEmpty) return null;
    final ranges = <({int start, int end})>[];
    for (var i = 0; i < pipes.length; i++) {
      final segStart = pipes[i] + 1;
      final segEnd = i + 1 < pipes.length ? pipes[i + 1] : line.raw.length;
      if (i + 1 == pipes.length &&
          line.raw.substring(segStart).trim().isEmpty) {
        break;
      }
      var s = segStart;
      var e = segEnd;
      while (s < e && (line.raw[s] == ' ' || line.raw[s] == '\t')) {
        s++;
      }
      while (e > s && (line.raw[e - 1] == ' ' || line.raw[e - 1] == '\t')) {
        e--;
      }
      ranges.add((start: line.start + s, end: line.start + e));
    }
    if (col >= ranges.length) {
      final fallback = line.start + line.raw.length;
      return (start: fallback, end: fallback);
    }
    return ranges[col];
  }

  /// Moves the caret/selection to the next (Tab) or previous (Shift+Tab) table
  /// cell. Tabbing past the last cell appends a fresh row. Returns `null` when
  /// [offset] is not inside a GFM table or there is nowhere previous to go.
  static ({String text, int start, int end})? navigateCell(
    String text,
    int offset, {
    bool reverse = false,
  }) {
    final table = parseAt(text, offset);
    if (table == null) return null;
    final clamped = offset.clamp(table.startOffset, table.endOffset);
    final lineOnTable = '\n'
        .allMatches(text.substring(table.startOffset, clamped))
        .length;
    final currentRow = lineOnTable <= 1 ? -1 : lineOnTable - 2;
    final lineStart = clamped == 0
        ? 0
        : text.lastIndexOf('\n', clamped - 1) + 1;
    final nextNewline = text.indexOf('\n', clamped);
    final lineEnd = nextNewline == -1 ? text.length : nextNewline;
    final rowText = text.substring(lineStart, lineEnd);
    final before = clamped - lineStart;
    var pipes = 0;
    var escaped = false;
    for (var i = 0; i < before && i < rowText.length; i++) {
      final ch = rowText[i];
      if (escaped) {
        escaped = false;
        continue;
      }
      if (ch == r'\') {
        escaped = true;
        continue;
      }
      if (ch == '|') pipes++;
    }
    final currentCol = (pipes - 1).clamp(0, table.columnCount - 1);

    int targetRow;
    int targetCol;
    var nextText = text;
    if (!reverse) {
      if (currentCol + 1 < table.columnCount) {
        targetRow = currentRow;
        targetCol = currentCol + 1;
      } else if (currentRow == -1 && table.rows.isNotEmpty) {
        targetRow = 0;
        targetCol = 0;
      } else if (currentRow + 1 < table.rows.length) {
        targetRow = currentRow + 1;
        targetCol = 0;
      } else {
        // Append an empty row at the end of the table.
        final newRow =
            '| ${List<String>.filled(table.columnCount, '').join(' | ')} |';
        nextText = text.replaceRange(
          table.endOffset,
          table.endOffset,
          '\n$newRow',
        );
        targetRow = table.rows.length;
        targetCol = 0;
      }
    } else {
      if (currentCol > 0) {
        targetRow = currentRow;
        targetCol = currentCol - 1;
      } else if (currentRow > 0) {
        targetRow = currentRow - 1;
        targetCol = table.columnCount - 1;
      } else if (currentRow == 0) {
        targetRow = -1;
        targetCol = table.columnCount - 1;
      } else {
        return null;
      }
    }
    final updatedTable = parseAt(nextText, table.startOffset) ?? table;
    final range = cellSourceRange(nextText, updatedTable, targetRow, targetCol);
    if (range == null) return null;
    final collapsed = targetRow >= 0 && targetRow >= updatedTable.rows.length;
    return (
      text: nextText,
      start: range.start,
      end: collapsed ? range.start : range.end,
    );
  }

  static String replaceTable(
    String text,
    MarkdownTableEditor table,
    MarkdownTableEditor next,
  ) {
    return text.replaceRange(
      table.startOffset,
      table.endOffset,
      next.serialize(),
    );
  }

  /// Whether clipboard text looks like a spreadsheet/web table (TSV).
  static bool isTableLikeClipboard(String text) {
    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (!normalized.contains('\t')) return false;
    final rows = normalized.split('\n').where((line) => line.trim().isNotEmpty);
    if (rows.isEmpty) return false;
    return rows.any((line) => line.contains('\t'));
  }

  /// Converts TSV (Excel, Numbers, Google Sheets, browser table selection)
  /// into a GFM Markdown table. The first row becomes the header.
  static String fromTsv(
    String tsv, {
    List<MarkdownTableAlignment>? alignments,
  }) {
    final lines = tsv
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) return '';
    final matrix = lines.map((line) {
      return line.split('\t').map((cell) => cell.trim()).toList();
    }).toList();
    var columns = 1;
    for (final row in matrix) {
      columns = math.max(columns, row.length);
    }
    for (final row in matrix) {
      while (row.length < columns) {
        row.add('');
      }
    }
    final header = matrix.first;
    final body = matrix.length > 1
        ? matrix.sublist(1)
        : <List<String>>[List<String>.filled(columns, '')];
    final table = MarkdownTableEditor(
      header: header,
      rows: body,
      alignments: List<MarkdownTableAlignment>.generate(
        columns,
        (i) => alignments != null && i < alignments.length
            ? alignments[i]
            : MarkdownTableAlignment.none,
      ),
      startOffset: 0,
      endOffset: 0,
    );
    return table.serialize();
  }
}
