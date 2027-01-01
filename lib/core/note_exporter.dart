import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:markdown/markdown.dart' as md;
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../vault/markdown_parser.dart';
import '../vault/models.dart';
import 'mermaid_export.dart';

/// Exports Locus notes to self-contained HTML and styled PDF documents.
class NoteExporter {
  NoteExporter._();

  static final RegExp _wikilink = RegExp(r'\[\[([^\[\]\r\n]+)\]\]');
  static final RegExp _imageEmbed = RegExp(r'!\[\[([^\[\]\r\n]+)\]\]');
  static final RegExp _mdImage = RegExp(r'!\[([^\]]*)\]\(([^)\r\n]+)\)');
  static final RegExp _mdLink = RegExp(r'\[([^\]]+)\]\(([^)\r\n]+)\)');

  static String sanitizeFileName(String title) {
    final cleaned = title
        .trim()
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '-')
        .replaceAll(RegExp(r'\s+'), ' ');
    return cleaned.isEmpty ? 'Locus Note' : cleaned;
  }

  static String _escapeHtml(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static bool _isImagePath(String path) => RegExp(
    r'\.(png|jpe?g|gif|webp|bmp)$',
    caseSensitive: false,
  ).hasMatch(path);

  static File? _resolveVaultFile(String vaultRoot, String rawTarget) {
    var target = rawTarget.trim();
    target = target.split('|').first.trim();
    target = target.split('#').first.trim();
    if (target.isEmpty) return null;
    if (target.startsWith('<') && target.endsWith('>')) {
      target = target.substring(1, target.length - 1).trim();
    }
    String cleaned;
    try {
      cleaned = Uri.decodeFull(target);
    } catch (_) {
      cleaned = target;
    }
    final rootTrimmed = vaultRoot.trim();
    if (rootTrimmed.isEmpty) return null;
    final String canonicalRoot;
    try {
      canonicalRoot = Directory(rootTrimmed).resolveSymbolicLinksSync();
    } catch (_) {
      return null;
    }
    File? checkWithinVault(File candidate) {
      if (!candidate.existsSync()) return null;
      try {
        final canonicalFile = candidate.resolveSymbolicLinksSync();
        if (p.isWithin(canonicalRoot, canonicalFile)) {
          return candidate;
        }
      } catch (_) {}
      return null;
    }

    if (p.isAbsolute(cleaned)) {
      return checkWithinVault(File(cleaned));
    }
    final direct = checkWithinVault(File(p.join(rootTrimmed, cleaned)));
    if (direct != null) return direct;
    return checkWithinVault(
      File(p.join(rootTrimmed, 'attachments', p.basename(cleaned))),
    );
  }

  static String _embedHtml(String vaultRoot, String inner) {
    final parts = inner.split('|');
    final target = parts.first.trim();
    final base = target.split('#').first.trim();
    final file = _resolveVaultFile(vaultRoot, base);
    if (file != null && _isImagePath(base)) {
      try {
        if (file.lengthSync() <= 8 * 1024 * 1024) {
          final bytes = file.readAsBytesSync();
          final mime = switch (p.extension(base).toLowerCase()) {
            '.png' => 'image/png',
            '.jpg' || '.jpeg' => 'image/jpeg',
            '.gif' => 'image/gif',
            '.webp' => 'image/webp',
            _ => 'application/octet-stream',
          };
          final alt = parts.length > 1 ? parts[1].trim() : p.basename(base);
          return '<img class="embed-image" alt="${_escapeHtml(alt)}" '
              'src="data:$mime;base64,${base64Encode(bytes)}">';
        }
      } catch (_) {}
    }
    final label = parts.length > 1 && parts[1].trim().isNotEmpty
        ? parts[1].trim()
        : target;
    return '<span class="embed">${_escapeHtml(label)}</span>';
  }

  static String _prepareHtmlMarkdown(String body, String vaultRoot) {
    var text = body.replaceAllMapped(_imageEmbed, (match) {
      return _embedHtml(vaultRoot, match.group(1) ?? '');
    });
    text = text.replaceAllMapped(_mdImage, (match) {
      final alt = match.group(1) ?? '';
      final raw = match.group(2) ?? '';
      final file = _resolveVaultFile(vaultRoot, raw);
      if (file != null && _isImagePath(raw)) {
        try {
          if (file.lengthSync() <= 8 * 1024 * 1024) {
            final bytes = file.readAsBytesSync();
            final ext = p.extension(raw).toLowerCase();
            final mime = ext == '.png'
                ? 'image/png'
                : ext == '.gif'
                ? 'image/gif'
                : ext == '.webp'
                ? 'image/webp'
                : 'image/jpeg';
            return '![$alt](data:$mime;base64,${base64Encode(bytes)})';
          }
        } catch (_) {}
      }
      return match.group(0) ?? '';
    });
    text = text.replaceAllMapped(_wikilink, (match) {
      final inner = match.group(1) ?? '';
      final parts = inner.split('|');
      final target = parts.first.trim();
      final base = target.split('#').first.trim();
      if (base.toLowerCase().endsWith('.pdf')) {
        return '<a class="wikilink" href="${_escapeHtml(Uri.encodeComponent(base))}">'
            '${_escapeHtml(parts.length > 1 ? parts[1].trim() : target)}</a>';
      }
      final label = parts.length > 1 && parts[1].trim().isNotEmpty
          ? parts[1].trim()
          : target;
      return '<a class="wikilink" href="${_escapeHtml(Uri.encodeComponent(base))}">'
          '${_escapeHtml(label)}</a>';
    });
    return text;
  }

  static String _embedMermaidHtml(String body) {
    final lines = body.split('\n');
    final out = <String>[];
    var i = 0;
    while (i < lines.length) {
      final trimmed = lines[i].trimLeft();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        final fence = trimmed.startsWith('```') ? '```' : '~~~';
        final info = trimmed.substring(3).trim();
        final language = info.isEmpty
            ? ''
            : info.split(RegExp(r'\s+')).first.toLowerCase();
        final start = i;
        final blockLines = <String>[];
        i++;
        while (i < lines.length &&
            !lines[i].trimLeft().startsWith(fence)) {
          blockLines.add(lines[i]);
          i++;
        }
        if (i < lines.length) i++;
        if (language == 'mermaid') {
          try {
            final svg = renderMermaidSvg(
              blockLines.join('\n'),
              theme: exportMermaidTheme,
            );
            out
              ..add('')
              ..add('<figure class="mermaid-diagram">$svg</figure>')
              ..add('');
            continue;
          } catch (_) {
            // Fall back to the original source fence below.
          }
        }
        out.addAll(lines.sublist(start, i));
      } else {
        out.add(lines[i]);
        i++;
      }
    }
    return out.join('\n');
  }

  /// Builds a self-contained HTML document with inline Calm Paper styling.
  static String buildStandaloneHtml(
    NoteDocument note, {
    required String vaultRoot,
  }) {
    final (_, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
    final prepared = _prepareHtmlMarkdown(_embedMermaidHtml(body), vaultRoot);
    final rendered = md.markdownToHtml(
      prepared,
      extensionSet: md.ExtensionSet.gitHubWeb,
      encodeHtml: false,
    );
    final title = _escapeHtml(note.title);
    return '''<!DOCTYPE html>
<html lang="tr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$title</title>
<style>
  :root { color-scheme: light; --canvas:#F7F6F2; --surface:#FFFFFF; --ink:#18181B; --muted:#6B6B70; --line:#E4E2DC; --accent:#C2412D; --code:#F0EFEA; }
  * { box-sizing: border-box; }
  body { margin: 0; background: var(--canvas); color: var(--ink); font: 16px/1.65 "Plus Jakarta Sans", system-ui, -apple-system, "Segoe UI", sans-serif; }
  main { max-width: 780px; margin: 0 auto; padding: 48px 28px 72px; background: var(--surface); }
  h1,h2,h3,h4,h5,h6 { line-height: 1.25; margin: 1.3em 0 0.45em; }
  h1 { font-size: 2rem; margin-top: 0; }
  h2 { font-size: 1.5rem; } h3 { font-size: 1.22rem; } h4 { font-size: 1.05rem; }
  p { margin: 0.7em 0; }
  a { color: var(--accent); text-decoration-color: color-mix(in srgb, var(--accent) 45%, transparent); }
  code { font-family: "JetBrains Mono", ui-monospace, monospace; font-size: .9em; background: var(--code); padding: 2px 5px; border-radius: 4px; }
  pre { background: var(--code); border: 1px solid var(--line); border-radius: 10px; padding: 14px; overflow-x: auto; }
  pre code { padding: 0; background: transparent; }
  blockquote { margin: 1em 0; padding: 2px 0 2px 14px; border-left: 3px solid var(--accent); color: var(--muted); }
  table { width: 100%; border-collapse: collapse; margin: 1em 0; }
  th, td { border: 1px solid var(--line); padding: 8px 10px; text-align: left; vertical-align: top; }
  th { background: var(--code); font-weight: 600; }
  hr { border: 0; border-top: 1px solid var(--line); margin: 2em 0; }
  img { max-width: 100%; height: auto; border-radius: 8px; }
  .wikilink { text-decoration: none; border-bottom: 1px dashed color-mix(in srgb, var(--accent) 55%, transparent); }
  .mermaid-diagram { margin: 1.2em 0; padding: 12px; background: #fff; border: 1px solid var(--line); border-radius: 10px; }
  .mermaid-diagram svg { display: block; max-width: 100%; height: auto; margin: 0 auto; }
  @media print { body { background: #fff; } main { max-width: none; padding: 0; } }
</style>
</head>
<body><main>
$rendered
</main></body></html>
''';
  }

  static Future<void> writeHtml(
    NoteDocument note, {
    required String vaultRoot,
    required String destinationPath,
  }) async {
    final html = buildStandaloneHtml(note, vaultRoot: vaultRoot);
    await File(destinationPath).writeAsString(html, flush: true);
  }

  static String _plainInline(String raw) {
    var text = raw;
    text = text.replaceAllMapped(_imageEmbed, (match) {
      final inner = match.group(1) ?? '';
      final parts = inner.split('|');
      return parts.length > 1 && parts[1].trim().isNotEmpty
          ? parts[1].trim()
          : parts.first.trim();
    });
    text = text.replaceAllMapped(_mdImage, (match) => match.group(1) ?? '');
    text = text.replaceAllMapped(_mdLink, (match) {
      final label = match.group(1) ?? '';
      final url = match.group(2) ?? '';
      return url.isEmpty ? label : '$label ($url)';
    });
    text = text.replaceAllMapped(_wikilink, (match) {
      final inner = match.group(1) ?? '';
      final parts = inner.split('|');
      return parts.length > 1 && parts[1].trim().isNotEmpty
          ? parts[1].trim()
          : parts.first.trim();
    });
    text = text.replaceAll(RegExp(r'\*\*|__|~~|==|`'), '');
    text = text.replaceAllMapped(RegExp(r'(?<!\*)\*(?!\*)'), (_) => '');
    text = text.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    text = text.replaceAll(RegExp(r'<[^>]+>'), '');
    return text.trim();
  }

  static bool _isTableSeparator(String line) {
    final cells = line.trim().replaceAll(RegExp(r'^\||\|$'), '').split('|');
    if (cells.isEmpty) return false;
    return cells.every(
      (cell) =>
          RegExp(r'^:?-{1,}:?$').hasMatch(cell.trim().replaceAll(' ', '')),
    );
  }

  static List<String> _tableCells(String line) {
    var trimmed = line.trim();
    if (trimmed.startsWith('|')) trimmed = trimmed.substring(1);
    if (trimmed.endsWith('|'))
      trimmed = trimmed.substring(0, trimmed.length - 1);
    return trimmed
        .split(RegExp(r'(?<!\\)\|'))
        .map((cell) => cell.replaceAll(r'\|', '|').trim())
        .toList();
  }

  static Future<Uint8List> buildPdfBytes(
    NoteDocument note, {
    required String vaultRoot,
    DateTime? generatedAt,
  }) async {
    Future<pw.Font> loadFont(String asset) async =>
        pw.Font.ttf(await rootBundle.load(asset));

    final regular = await loadFont('assets/fonts/PlusJakartaSans-Regular.ttf');
    final bold = await loadFont('assets/fonts/PlusJakartaSans-Bold.ttf');
    final mono = await loadFont('assets/fonts/JetBrainsMono-Regular.ttf');
    final ink = PdfColor.fromInt(0xFF18181B);
    final muted = PdfColor.fromInt(0xFF6B6B70);
    final line = PdfColor.fromInt(0xFFE4E2DC);
    final codeBg = PdfColor.fromInt(0xFFF0EFEA);

    final (_, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
    final lines = body
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    final widgets = <pw.Widget>[];

    void addParagraph(String text, {pw.TextStyle? style}) {
      if (text.trim().isEmpty) return;
      widgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 6),
          child: pw.Text(
            _plainInline(text),
            style:
                style ??
                pw.TextStyle(fontSize: 10.5, color: ink, lineSpacing: 3),
          ),
        ),
      );
    }

    var paragraph = <String>[];
    void flushParagraph() {
      if (paragraph.isEmpty) return;
      addParagraph(paragraph.join(' '));
      paragraph = <String>[];
    }

    var index = 0;
    while (index < lines.length) {
      final raw = lines[index];
      final trimmed = raw.trim();
      if (trimmed.isEmpty) {
        flushParagraph();
        index++;
        continue;
      }
      // Fenced code blocks.
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        flushParagraph();
        final fence = trimmed.substring(0, 3);
        final info = trimmed.substring(3).trim();
        final language = info.isEmpty
            ? ''
            : info.split(RegExp(r'\s+')).first.toLowerCase();
        final codeLines = <String>[];
        index++;
        while (index < lines.length &&
            !lines[index].trimLeft().startsWith(fence)) {
          codeLines.add(lines[index]);
          index++;
        }
        if (index < lines.length) index++;
        if (language == 'mermaid') {
          try {
            final bytes = await renderMermaidPng(
              codeLines.join('\n'),
              theme: exportMermaidTheme,
            );
            widgets.add(
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 8),
                child: pw.Center(
                  child: pw.Image(
                    pw.MemoryImage(bytes),
                    width: 480,
                    fit: pw.BoxFit.contain,
                  ),
                ),
              ),
            );
            continue;
          } catch (_) {
            // Fall back to a plain code block below.
          }
        }
        widgets.add(
          pw.Container(
            width: double.infinity,
            margin: const pw.EdgeInsets.only(bottom: 8),
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              color: codeBg,
              borderRadius: pw.BorderRadius.circular(5),
              border: pw.Border.all(color: line, width: 0.5),
            ),
            child: pw.Text(
              codeLines.join('\n'),
              style: pw.TextStyle(
                font: mono,
                fontSize: 8.2,
                color: ink,
                lineSpacing: 2,
              ),
            ),
          ),
        );
        continue;
      }
      // ATX headings.
      final heading = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(trimmed);
      if (heading != null) {
        flushParagraph();
        final level = heading.group(1)!.length;
        final sizes = <double>[22, 16.5, 13.5, 11.8, 10.8, 10.2];
        widgets.add(
          pw.Padding(
            padding: pw.EdgeInsets.only(top: level <= 2 ? 10 : 7, bottom: 4),
            child: pw.Text(
              _plainInline(heading.group(2)!),
              style: pw.TextStyle(
                font: bold,
                fontSize: sizes[level - 1],
                color: ink,
              ),
            ),
          ),
        );
        index++;
        continue;
      }
      // Horizontal rule.
      if (RegExp(r'^([-*_])\1{2,}\s*$').hasMatch(trimmed)) {
        flushParagraph();
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 6),
            child: pw.Divider(height: 0.5, thickness: 0.5, color: line),
          ),
        );
        index++;
        continue;
      }
      // Markdown tables.
      if (trimmed.startsWith('|') &&
          index + 1 < lines.length &&
          _isTableSeparator(lines[index + 1])) {
        flushParagraph();
        final rows = <List<String>>[_tableCells(lines[index])];
        index += 2;
        while (index < lines.length && lines[index].trim().startsWith('|')) {
          rows.add(_tableCells(lines[index]));
          index++;
        }
        final columns = rows.first.length;
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 8),
            child: pw.Table(
              border: pw.TableBorder.all(color: line, width: 0.5),
              children: [
                for (var r = 0; r < rows.length; r++)
                  pw.TableRow(
                    decoration: r == 0 ? pw.BoxDecoration(color: codeBg) : null,
                    children: [
                      for (var c = 0; c < columns; c++)
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            _plainInline(c < rows[r].length ? rows[r][c] : ''),
                            style: pw.TextStyle(
                              font: r == 0 ? bold : regular,
                              fontSize: 8.8,
                              color: ink,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
        continue;
      }
      // Blockquotes.
      if (trimmed.startsWith('>')) {
        flushParagraph();
        final quoteLines = <String>[];
        while (index < lines.length && lines[index].trim().startsWith('>')) {
          var quoted = lines[index].trim().substring(1);
          if (quoted.startsWith(' ')) quoted = quoted.substring(1);
          quoteLines.add(quoted);
          index++;
        }
        final plain = quoteLines
            .map(
              (l) => _plainInline(
                l.replaceFirst(RegExp(r'^\[![^\]]+\][+-]?\s*'), ''),
              ),
            )
            .where((l) => l.isNotEmpty)
            .join('\n');
        if (plain.isNotEmpty) {
          widgets.add(
            pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 8),
              padding: const pw.EdgeInsets.fromLTRB(8, 4, 4, 4),
              decoration: pw.BoxDecoration(
                border: pw.Border(left: pw.BorderSide(color: muted, width: 2)),
              ),
              child: pw.Text(
                plain,
                style: pw.TextStyle(
                  fontSize: 10,
                  color: muted,
                  lineSpacing: 2.5,
                ),
              ),
            ),
          );
        }
        continue;
      }
      // Lists (ordered, unordered, task).
      final listMatch = RegExp(r'^(\s*)([-*+]|\d+\.)\s+(\[[ xX]\]\s+)?(.*)$')
          .firstMatch(raw);
      if (listMatch != null) {
        flushParagraph();
        final bullet = listMatch.group(2)!;
        final indent =
            (listMatch.group(1)!.length / 2).floor().clamp(0, 4) * 12.0;
        final task = listMatch.group(3)?.trim();
        final prefix = task != null
            ? (task.toLowerCase().startsWith('[x') ? '[x] ' : '[ ] ')
            : (bullet.endsWith('.') ? bullet : '•');
        widgets.add(
          pw.Padding(
            padding: pw.EdgeInsets.only(left: 8 + indent, bottom: 2.5),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: 16,
                  child: pw.Text(
                    prefix,
                    style: pw.TextStyle(fontSize: 10.2, color: muted),
                  ),
                ),
                pw.Expanded(
                  child: pw.Text(
                    _plainInline(listMatch.group(4) ?? ''),
                    style: pw.TextStyle(
                      fontSize: 10.2,
                      color: ink,
                      lineSpacing: 2.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        index++;
        continue;
      }
      // Standalone local image embeds.
      final embedMatch = RegExp(r'^!\[\[([^\]]+)\]\]$').firstMatch(trimmed);
      final mdImageMatch = RegExp(r'^!\[[^\]]*\]\(([^)]+)\)$')
          .firstMatch(trimmed);
      final imageTarget = embedMatch?.group(1) ?? mdImageMatch?.group(1);
      if (imageTarget != null) {
        final base = imageTarget.split('|').first.split('#').first.trim();
        if (RegExp(r'\.(png|jpe?g)$', caseSensitive: false).hasMatch(base)) {
          final file = _resolveVaultFile(vaultRoot, base);
          if (file != null) {
            try {
              flushParagraph();
              widgets.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 8),
                  child: pw.Center(
                    child: pw.Image(
                      pw.MemoryImage(file.readAsBytesSync()),
                      height: 220,
                      fit: pw.BoxFit.contain,
                    ),
                  ),
                ),
              );
              index++;
              continue;
            } catch (_) {}
          }
        }
      }
      paragraph.add(trimmed);
      index++;
    }
    flushParagraph();
    if (widgets.isEmpty) {
      addParagraph(note.summary.isEmpty ? note.title : note.summary);
    }

    final doc = pw.Document(
      title: note.title,
      author: 'Locus',
      creator: 'Locus',
    );
    final generated = generatedAt ?? DateTime.now();
    final theme = pw.ThemeData.withFont(
      base: regular,
      bold: bold,
      italic: regular,
      boldItalic: bold,
      fontFallback: [regular],
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(42, 40, 42, 44),
        theme: theme,
        header: (context) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 10),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: pw.Text(
                  note.title,
                  maxLines: 1,
                  style: pw.TextStyle(font: bold, fontSize: 9, color: muted),
                ),
              ),
              pw.Text(
                note.relativePath,
                style: pw.TextStyle(fontSize: 8, color: muted),
              ),
            ],
          ),
        ),
        footer: (context) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Locus · ${generated.toIso8601String().split('T').first}',
                style: pw.TextStyle(fontSize: 8, color: muted),
              ),
              pw.Text(
                '${context.pageNumber} / ${context.pagesCount}',
                style: pw.TextStyle(fontSize: 8, color: muted),
              ),
            ],
          ),
        ),
        build: (context) => [
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 12),
            child: pw.Text(
              note.title,
              style: pw.TextStyle(font: bold, fontSize: 24, color: ink),
            ),
          ),
          ...widgets,
        ],
      ),
    );
    return doc.save();
  }

  static Future<void> writePdf(
    NoteDocument note, {
    required String vaultRoot,
    required String destinationPath,
    DateTime? generatedAt,
  }) async {
    final bytes = await buildPdfBytes(
      note,
      vaultRoot: vaultRoot,
      generatedAt: generatedAt,
    );
    await File(destinationPath).writeAsBytes(bytes, flush: true);
  }
}
