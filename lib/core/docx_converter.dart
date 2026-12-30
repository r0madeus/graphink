import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

class DocxConversionResult {
  const DocxConversionResult({
    required this.markdown,
    required this.blockCount,
  });

  final String markdown;
  final int blockCount;
}

/// Converts a `.docx` document (OOXML `word/document.xml`) into readable
/// Markdown for preview and vault import without a full Word renderer.
class DocxConverter {
  DocxConverter._();

  static const int _maxDocxBytes = 50 * 1024 * 1024;
  static const int _maxDocumentXmlBytes = 20 * 1024 * 1024;

  static DocxConversionResult convertBytes(List<int> bytes) {
    if (bytes.isEmpty) {
      throw const FormatException('Empty DOCX file');
    }
    if (bytes.length > _maxDocxBytes) {
      throw const FormatException('DOCX file exceeds 50 MB limit');
    }
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(
        Uint8List.fromList(bytes),
        verify: false,
      );
    } catch (err) {
      throw FormatException('Invalid DOCX archive: $err');
    }
    ArchiveFile? document;
    for (final entry in archive) {
      if (!entry.isFile || entry.isSymbolicLink) continue;
      if (entry.name == 'word/document.xml') {
        document = entry;
        break;
      }
    }
    if (document == null) {
      throw const FormatException('word/document.xml not found');
    }
    if (document.size > _maxDocumentXmlBytes) {
      throw const FormatException('word/document.xml exceeds size limit');
    }
    final raw = document.readBytes();
    if (raw == null || raw.length > _maxDocumentXmlBytes) {
      throw const FormatException('word/document.xml is empty or too large');
    }
    final xmlText = utf8.decode(raw, allowMalformed: true);
    final doc = XmlDocument.parse(xmlText);
    final body = _findFirst(doc.rootElement, 'body');
    final parser = _DocxMarkdownWriter();
    if (body != null) {
      parser.walkBody(body);
    } else {
      parser.walkBody(doc.rootElement);
    }
    return DocxConversionResult(
      markdown: parser.finish(),
      blockCount: parser.blockCount,
    );
  }

  static XmlElement? _findFirst(XmlElement element, String localName) {
    for (final child in element.descendants.whereType<XmlElement>()) {
      if (child.name.local == localName) return child;
    }
    return null;
  }
}

class _DocxMarkdownWriter {
  final List<String> _blocks = <String>[];
  int blockCount = 0;

  void walkBody(XmlElement body) {
    for (final child in body.childElements) {
      switch (child.name.local) {
        case 'p':
          final text = _paragraphMarkdown(child);
          if (text.trim().isNotEmpty) {
            _blocks.add(text.trimRight());
            blockCount++;
          }
        case 'tbl':
          final table = _tableMarkdown(child);
          if (table.trim().isNotEmpty) {
            _blocks.add(table);
            blockCount++;
          }
        case 'sdt':
          for (final inner in child.descendants.whereType<XmlElement>()) {
            if (inner.name.local == 'p' &&
                _parentLocal(inner) == 'sdtContent') {
              final text = _paragraphMarkdown(inner);
              if (text.trim().isNotEmpty) {
                _blocks.add(text.trimRight());
                blockCount++;
              }
            }
          }
        default:
          break;
      }
    }
  }

  static String? _parentLocal(XmlElement element) {
    final parent = element.parent;
    return parent is XmlElement ? parent.name.local : null;
  }

  String _paragraphMarkdown(XmlElement p) {
    final buffer = StringBuffer();
    var isList = false;
    String? style;
    for (final child in p.descendants.whereType<XmlElement>()) {
      final local = child.name.local;
      if (local == 'pStyle') {
        style = _attr(child, 'val');
      } else if (local == 'numPr') {
        isList = true;
      }
    }
    for (final node in _inlineNodes(p)) {
      final local = node.name.local;
      if (local == 't') {
        var text = _unescape(node.innerText);
        if (_hasAncestor(node, 'r')) {
          final run = _nearestAncestor(node, 'r');
          if (run != null) {
            final bold = _hasDirectDescendant(run, 'b');
            final italic = _hasDirectDescendant(run, 'i');
            if (bold && text.trim().isNotEmpty) text = '**$text**';
            if (italic && text.trim().isNotEmpty) text = '*$text*';
          }
        }
        buffer.write(text);
      } else if (local == 'tab') {
        buffer.write('    ');
      } else if (local == 'br' || local == 'cr') {
        buffer.write('  \n');
      }
    }
    var line = buffer.toString().trimRight();
    if (line.trim().isEmpty) return '';
    final heading = _headingLevel(style);
    if (heading != null) {
      line = '${'#' * heading} $line';
    } else if (isList) {
      line = '- $line';
    }
    return line;
  }

  Iterable<XmlElement> _inlineNodes(XmlElement p) sync* {
    for (final child in p.descendants.whereType<XmlElement>()) {
      final local = child.name.local;
      if (local == 't' || local == 'tab' || local == 'br' || local == 'cr') {
        // Skip text inside nested text boxes? keep simple.
        yield child;
      }
    }
  }

  bool _hasAncestor(XmlElement element, String local) =>
      _nearestAncestor(element, local) != null;

  XmlElement? _nearestAncestor(XmlElement element, String local) {
    var current = element.parent;
    while (current is XmlElement) {
      if (current.name.local == local) return current;
      current = current.parent;
    }
    return null;
  }

  bool _isTruthyToggle(XmlElement element) {
    final val = _attr(element, 'val')?.trim().toLowerCase();
    return val != '0' && val != 'false' && val != 'off';
  }

  bool _hasDirectDescendant(XmlElement element, String local) {
    for (final child in element.childElements) {
      if (child.name.local == local) return _isTruthyToggle(child);
      if (child.name.local == 'rPr') {
        for (final c in child.childElements) {
          if (c.name.local == local) return _isTruthyToggle(c);
        }
      }
    }
    return false;
  }

  int? _headingLevel(String? style) {
    if (style == null) return null;
    final lower = style.toLowerCase();
    if (lower == 'title') return 1;
    final match = RegExp(r'^heading\s*([1-6])$').firstMatch(lower);
    if (match != null) return int.parse(match.group(1)!);
    return null;
  }

  String _tableMarkdown(XmlElement table) {
    final rows = <List<String>>[];
    for (final tr in table.descendants.whereType<XmlElement>()) {
      if (tr.name.local != 'tr') continue;
      final cells = <String>[];
      for (final tc in tr.childElements.where((c) => c.name.local == 'tc')) {
        final parts = <String>[];
        for (final p in tc.descendants.whereType<XmlElement>()) {
          if (p.name.local != 'p') continue;
          if (_nearestAncestor(p, 'tc') != tc) continue;
          final text = _paragraphMarkdown(p);
          if (text.trim().isNotEmpty) {
            parts.add(text.replaceAll('**', '').replaceAll('|', r'\|'));
          }
        }
        cells.add(parts.join(' ').trim());
      }
      if (cells.any((c) => c.isNotEmpty)) rows.add(cells);
    }
    if (rows.isEmpty) return '';
    final width = rows.fold<int>(
      0,
      (max, row) => row.length > max ? row.length : max,
    );
    for (final row in rows) {
      while (row.length < width) {
        row.add('');
      }
    }
    final buffer = StringBuffer();
    buffer.writeln('| ${rows.first.join(' | ')} |');
    buffer.writeln('| ${List<String>.filled(width, '---').join(' | ')} |');
    for (final row in rows.skip(1)) {
      buffer.writeln('| ${row.join(' | ')} |');
    }
    return buffer.toString().trimRight();
  }

  static String? _attr(XmlElement element, String localName) {
    for (final attr in element.attributes) {
      if (attr.name.local == localName) return attr.value;
    }
    return null;
  }

  static String _unescape(String text) => text
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'");

  String finish() {
    if (_blocks.isEmpty) return '';
    return '${_blocks.join('\n\n')}\n';
  }
}
