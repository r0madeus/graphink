/// Produces a short, clean plain-text excerpt for compact previews (mobile tab
/// switcher, lists) without leaking Markdown syntax, image paths or embeds.
String notePreviewText(String source, {int maxLength = 160}) {
  if (source.trim().isEmpty) return '';
  var text = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  // Defensive: body is normally frontmatter-free, but strip it if present.
  if (text.startsWith('---\n')) {
    final closing = text.indexOf('\n---', 4);
    if (closing >= 0) {
      final after = text.indexOf('\n', closing + 4);
      text = after >= 0 ? text.substring(after + 1) : '';
    }
  }

  text = text.replaceAll(RegExp(r'<!--[\s\S]*?-->'), ' ');
  text = text.replaceAll(RegExp(r'^\s*(```|~~~).*$', multiLine: true), ' ');
  // Embeds / images before normal links/wikilinks.
  text = text.replaceAll(RegExp(r'!\[\[[^\]]*\]\]'), ' ');
  text = text.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), ' ');
  // Wikilinks: keep the human label (or target without heading/alias noise).
  text = text.replaceAllMapped(RegExp(r'\[\[([^\]|]+)(?:\|([^\]]+))?\]\]'), (
    match,
  ) {
    final label = match.group(2)?.trim();
    if (label != null && label.isNotEmpty) return label;
    final target = match.group(1)!.split('#').first.trim();
    return target.isEmpty ? '' : target;
  });
  // Markdown links: keep link text only.
  text = text.replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) {
    return m.group(1) ?? '';
  });
  // Raw file paths / attachment file names often leak into note prose
  // (exported screenshots, clip paths); keep previews clean.
  text = text.replaceAll(
    RegExp(
      r'''['"‘’“”]?(?:[\w.-]+/)+[\w.-]+\.\w{2,5}['"‘’“”]?''',
    ),
    ' ',
  );
  text = text.replaceAll(
    RegExp(
      r'''['"‘’“”]?[A-Za-z0-9][A-Za-z0-9_-]*\.(?:jpg|jpeg|png|gif|webp|bmp|svg|mp4|mov|mkv|webm|mp3|wav|m4a|pdf|zip|docx|xlsx)['"‘’“”]?''',
      caseSensitive: false,
    ),
    ' ',
  );
  // Inline code / emphasis markers / strikethrough / highlight.
  text = text
      .replaceAll('`', '')
      .replaceAll('**', '')
      .replaceAll('__', '')
      .replaceAll('~~', '')
      .replaceAll('==', '')
      .replaceAll('*', '');

  final lines = <String>[];
  for (final rawLine in text.split('\n')) {
    var line = rawLine.trim();
    if (line.isEmpty) continue;
    if (RegExp(r'^([-*_]\s*){3,}$').hasMatch(line)) continue;
    // Strip blockquotes, headings, list/checklist markers in any nesting order.
    while (RegExp(r'^>\s?').hasMatch(line)) {
      line = line.replaceFirst(RegExp(r'^>\s?'), '').trimLeft();
    }
    line = line.replaceFirst(RegExp(r'^#{1,6}\s+'), '');
    line = line.replaceFirst(RegExp(r'^[-+*]\s+'), '');
    line = line.replaceFirst(RegExp(r'^\d+[.)]\s+'), '');
    line = line.replaceFirst(RegExp(r'^\[[ xX]\]\s+'), '');
    if (line.isEmpty) continue;
    lines.add(line);
  }
  var plain = lines.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (plain.length <= maxLength) return plain;
  final cut = plain.substring(0, maxLength);
  final lastSpace = cut.lastIndexOf(' ');
  final trimmed = lastSpace > maxLength * 0.6
      ? cut.substring(0, lastSpace)
      : cut;
  return '${trimmed.trimRight()}…';
}
