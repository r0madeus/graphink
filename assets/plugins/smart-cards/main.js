// Akıllı Kod Bloğu Kartları — QuickJS API v2
function parseKeyValues(source) {
  const rows = [];
  const lines = String(source || '').split(/\r?\n/);
  for (const raw of lines) {
    const line = raw.trim();
    if (!line) continue;
    const idx = line.indexOf(':');
    if (idx > 0) {
      rows.push([line.slice(0, idx).trim(), line.slice(idx + 1).trim()]);
    } else {
      rows.push(['Not', line]);
    }
  }
  return rows;
}

function renderCaseCard(title, source) {
  const rows = parseKeyValues(source);
  return {
    type: 'column',
    children: [
      { type: 'heading', text: title },
      rows.length === 0
        ? { type: 'text', text: 'Alan eklemek için "Alan: Değer" biçiminde satır yazın.' }
        : { type: 'table', columns: ['Alan', 'Detay'], rows }
    ]
  };
}

graphink.registerCodeBlock('olay', (source) => renderCaseCard('Olay Analiz Kartı', source));
graphink.registerCodeBlock('dava', (source) => renderCaseCard('Dava / Karar Kartı', source));
graphink.registerCodeBlock('ozet', (source) => {
  const items = String(source || '')
    .split(/\r?\n/)
    .map((l) => l.replace(/^[-*•]\s*/, '').trim())
    .filter(Boolean);
  return {
    type: 'column',
    children: [
      { type: 'heading', text: 'Hızlı Özet' },
      items.length === 0
        ? { type: 'text', text: 'Boş özet bloğu.' }
        : { type: 'list', items }
    ]
  };
});
