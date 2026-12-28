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
  const active = locus.editor.getActiveNote();
  const path = active && active.path ? active.path : '';
  let content = active && typeof active.content === 'string' ? active.content : '';
  if (!content && path) {
    try { content = locus.vault.read(path); } catch (_) {}
  }
  const rows = extractCitations(content);
  locus.views.update('citations', buildSchema(path, rows));
  return rows.length;
}

locus.views.register('citations', 'Kanun & İçtihat', buildSchema('', []), { location: 'right' });

locus.commands.register('link-selection', 'Seçili kanun/madde atfını [[link]] yap', () => {
  const sel = locus.editor.getSelection();
  const text = sel && sel.text ? sel.text.trim() : '';
  if (!text) {
    locus.notify('Önce bir kanun maddesi veya karar metni seçin.');
    return { linked: false };
  }
  const isCourt = /^(Yargıtay|HGK|CGK|Danıştay|AYM)/i.test(text);
  const folder = isCourt ? 'Ictihat' : 'Kanun';
  const target = `[[${folder}/${text}|${text}]]`;
  locus.editor.replaceSelection(target);
  locus.notify(`Bağlandı: ${target}`);
  return { linked: true, target };
});

locus.commands.register('scan-note', 'Aktif nottaki kanun atıflarını tara', () => {
  const count = refreshActiveNote();
  locus.notify(`${count} hukuki atıf bulundu.`);
  return { count };
});

locus.keybindings.register('link-selection', 'Ctrl+Shift+L');
locus.events.onNoteOpen(() => refreshActiveNote());
locus.events.onNoteSave(() => refreshActiveNote());
locus.onUiEvent((viewId, ev) => {
  if (viewId === 'citations' && ev && ev.id === 'refresh') refreshActiveNote();
});
