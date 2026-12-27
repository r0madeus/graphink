// Kanun & İçtihat Bağlayıcı — QuickJS API v2
const STATUTE_RE = /\b(TBK|TMK|TCK|CMK|HMK|TTK|İİK|IIK|AY|Anayasa|İYUK|IYUK)\s*(?:m\.|md\.|madde)?\s*(\d+(?:\/\d+)?)/gi;
const COURT_RE = /\b(Yargıtay\s+\d+\.\s*(?:HD|CD|Hukuk\s+Dairesi|Ceza\s+Dairesi)|HGK|CGK|Danıştay\s+\d+\.\s*D\.?|AYM)\b[^,\n.;)]*/gi;

function extractCitations(text) {
  const seen = {};
  const rows = [];
  if (!text) return rows;
  let m;
  STATUTE_RE.lastIndex = 0;
  while ((m = STATUTE_RE.exec(text)) !== null) {
    const code = m[1].toUpperCase();
    const art = m[2];
    const label = `${code} m. ${art}`;
    if (!seen[label]) {
      seen[label] = true;
      rows.push(['Kanun', label, `[[Kanun/${label}|${label}]]`]);
    }
  }
  COURT_RE.lastIndex = 0;
  while ((m = COURT_RE.exec(text)) !== null) {
    const label = m[0].trim();
    if (!seen[label]) {
      seen[label] = true;
      rows.push(['İçtihat', label, `[[Ictihat/${label}|${label}]]`]);
    }
  }
  return rows;
}

function buildSchema(notePath, rows) {
  return {
    type: 'column',
    children: [
      { type: 'heading', text: 'Kanun & İçtihat Atıfları' },
      { type: 'text', text: notePath ? `Aktif not: ${notePath}` : 'Bir not açın.' },
      { type: 'button', id: 'refresh', text: 'Notu Tara' },
      rows.length === 0
        ? { type: 'text', text: 'Bu notta kanun maddesi veya karar atfı bulunamadı.' }
        : { type: 'table', columns: ['Tür', 'Atıf', 'Önerilen Bağlantı'], rows }
    ]
  };
}

function refreshActiveNote() {
  const active = graphink.editor.getActiveNote();
  const path = active && active.path ? active.path : '';
  let content = active && typeof active.content === 'string' ? active.content : '';
  if (!content && path) {
    try { content = graphink.vault.read(path); } catch (_) {}
  }
  const rows = extractCitations(content);
  graphink.views.update('citations', buildSchema(path, rows));
  return rows.length;
}

graphink.views.register('citations', 'Kanun & İçtihat', buildSchema('', []), { location: 'right' });

graphink.commands.register('link-selection', 'Seçili kanun/madde atfını [[link]] yap', () => {
  const sel = graphink.editor.getSelection();
  const text = sel && sel.text ? sel.text.trim() : '';
  if (!text) {
    graphink.notify('Önce bir kanun maddesi veya karar metni seçin.');
    return { linked: false };
  }
  const isCourt = /^(Yargıtay|HGK|CGK|Danıştay|AYM)/i.test(text);
  const folder = isCourt ? 'Ictihat' : 'Kanun';
  const target = `[[${folder}/${text}|${text}]]`;
  graphink.editor.replaceSelection(target);
  graphink.notify(`Bağlandı: ${target}`);
  return { linked: true, target };
});

graphink.commands.register('scan-note', 'Aktif nottaki kanun atıflarını tara', () => {
  const count = refreshActiveNote();
  graphink.notify(`${count} hukuki atıf bulundu.`);
  return { count };
});

graphink.keybindings.register('link-selection', 'Ctrl+Shift+L');
graphink.events.onNoteOpen(() => refreshActiveNote());
graphink.events.onNoteSave(() => refreshActiveNote());
graphink.onUiEvent((viewId, ev) => {
  if (viewId === 'citations' && ev && ev.id === 'refresh') refreshActiveNote();
});
