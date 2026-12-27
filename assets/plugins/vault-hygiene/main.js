// Kasa Sağlığı & Kırık Link Avcısı — QuickJS API v2
const WIKILINK_RE = /\[\[([^\]|#]+)(?:#[^\]|]+)?(?:\|[^\]]+)?\]\]/g;

function normalizeName(path) {
  const base = path.split('/').pop() || path;
  return base.replace(/\.md$/i, '').trim().toLowerCase();
}

function auditVault() {
  const files = graphink.vault.list().filter((p) => p.endsWith('.md'));
  const known = {};
  for (const f of files) {
    known[normalizeName(f)] = f;
    known[f.replace(/\.md$/i, '').toLowerCase()] = f;
  }
  const incoming = {};
  const outgoing = {};
  const broken = [];
  for (const f of files) {
    incoming[f] = 0;
    outgoing[f] = 0;
  }
  for (const f of files) {
    let text = '';
    try { text = graphink.vault.read(f); } catch (_) { continue; }
    WIKILINK_RE.lastIndex = 0;
    let m;
    while ((m = WIKILINK_RE.exec(text)) !== null) {
      const raw = m[1].trim();
      const key = raw.replace(/\.md$/i, '').toLowerCase();
      const target = known[key] || known[normalizeName(raw)];
      if (target) {
        outgoing[f] += 1;
        incoming[target] = (incoming[target] || 0) + 1;
      } else {
        broken.push([f, raw]);
      }
    }
  }
  const orphans = files.filter((f) => (incoming[f] || 0) === 0 && (outgoing[f] || 0) === 0);
  graphink.statusBar.set(`Sağlık: ${broken.length} kırık · ${orphans.length} yetim`);
  graphink.views.update('hygiene', {
    type: 'column',
    children: [
      { type: 'heading', text: 'Kasa Sağlığı Raporu' },
      { type: 'text', text: `${files.length} not · ${broken.length} kırık bağlantı · ${orphans.length} yetim not` },
      { type: 'button', id: 'refresh', text: 'Yeniden Denetle' },
      broken.length > 0
        ? { type: 'table', columns: ['Not', 'Kırık Bağlantı'], rows: broken.slice(0, 30) }
        : { type: 'text', text: 'Kırık bağlantı yok.' },
      orphans.length > 0
        ? { type: 'list', items: orphans.slice(0, 30) }
        : { type: 'text', text: 'Yetim not yok.' }
    ]
  });
  return { files: files.length, broken: broken.length, orphans: orphans.length };
}

graphink.views.register('hygiene', 'Kasa Sağlığı', { type: 'column', children: [] }, { location: 'right' });
graphink.commands.register('audit', 'Kasa sağlığını denetle', () => {
  const r = auditVault();
  graphink.notify(`${r.broken} kırık bağlantı, ${r.orphans} yetim not.`);
  return r;
});
graphink.events.onVaultChange(() => auditVault());
graphink.onUiEvent((viewId, ev) => {
  if (viewId === 'hygiene' && ev && ev.id === 'refresh') auditVault();
});
auditVault();
