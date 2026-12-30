// Not İçi Flashcard (SM-2) — QuickJS API v2
const DAY_MS = 24 * 60 * 60 * 1000;
let state = locus.data.load() || {};
if (!state.cards) state.cards = {};
if (!state.stats) state.stats = { reviewed: 0, days: {} };

let queue = [];
let showAnswer = false;
let lastResult = null;

function todayKey() {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}

function cleanText(raw) {
  return raw.replace(/^[-*+]\s*/, '').trim();
}

function scanCards() {
  const found = [];
  const seen = {};
  const files = locus.vault.list().filter((p) => p.endsWith('.md'));
  for (const path of files) {
    let text = '';
    try { text = locus.vault.read(path); } catch (_) { continue; }
    let inFence = false;
    let inFrontmatter = false;
    let lineNo = 0;
    for (const raw of text.split(/\r?\n/)) {
      lineNo += 1;
      const t = raw.trim();
      if (lineNo === 1 && t === '---') { inFrontmatter = true; continue; }
      if (inFrontmatter) {
        if (t === '---' || t === '...') inFrontmatter = false;
        continue;
      }
      if (t.startsWith('```') || t.startsWith('~~~')) { inFence = !inFence; continue; }
      if (inFence) continue;
      if (t.startsWith('|')) continue; // skip table rows
      if (t.startsWith('#')) continue; // skip headings
      const idx = t.indexOf('::');
      if (idx <= 0 || idx >= t.length - 2) continue;
      const q = cleanText(t.slice(0, idx));
      let a = t.slice(idx + 2).trim();
      if (!q || !a || q.length > 400 || a.length > 800) continue;
      // Skip common URL/time false positives such as https://...
      if (/^[a-z]+$/.test(q) && q.length <= 3 && /^\/\//.test(a)) continue;
      const id = `${path}#${q.toLowerCase()}`;
      if (seen[id]) continue;
      seen[id] = true;
      found.push({ id, path, q, a, line: lineNo });
    }
  }
  const now = Date.now();
  queue = found.filter((c) => {
    const rec = state.cards[c.id];
    return !rec || !rec.due || rec.due <= now;
  });
  const today = todayKey();
  let reviewedToday = (state.stats.days && state.stats.days[today]) || 0;
  showAnswer = false;
  lastResult = null;
  locus.statusBar.set(`SRS: ${queue.length}/${found.length} kart · bugün ${reviewedToday}`);
  render(found.length, queue.length, reviewedToday);
  return { total: found.length, due: queue.length, reviewedToday: reviewedToday };
}

function gradeCurrent(quality) {
  if (queue.length === 0) return null;
  const card = queue.shift();
  const prev = state.cards[card.id] || { reps: 0, interval: 1, ease: 2.5, lapses: 0 };
  let reps = prev.reps || 0;
  let interval = prev.interval || 1;
  let ease = prev.ease || 2.5;
  let lapses = prev.lapses || 0;
  if (quality < 3) {
    reps = 0;
    interval = 1;
    lapses += 1;
    queue.push(card);
  } else {
    reps += 1;
    if (reps === 1) interval = 1;
    else if (reps === 2) interval = 6;
    else interval = Math.max(1, Math.round(interval * ease));
    ease = Math.max(1.3, ease + (0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02)));
  }
  const today = todayKey();
  state.cards[card.id] = {
    reps,
    interval,
    ease,
    lapses,
    lastQuality: quality,
    due: Date.now() + interval * DAY_MS,
  };
  state.stats.reviewed = (state.stats.reviewed || 0) + 1;
  if (!state.stats.days) state.stats.days = {};
  state.stats.days[today] = (state.stats.days[today] || 0) + 1;
  // keep only last 60 day counters
  const keys = Object.keys(state.stats.days).sort();
  while (keys.length > 60) {
    const old = keys.shift();
    delete state.stats.days[old];
  }
  lastResult = { quality, interval, ease: Math.round(ease * 100) / 100 };
  locus.data.save(state);
  showAnswer = false;
  scanCards();
  return state.cards[card.id];
}

function skipCurrent() {
  if (queue.length <= 1) return;
  const card = queue.shift();
  queue.push(card);
  showAnswer = false;
  render(queue.length + 1, queue.length, 0);
}

function render(total, due, reviewedToday) {
  const today = todayKey();
  if (typeof total !== 'number') {
    total = Object.keys(state.cards).length;
  }
  if (typeof reviewedToday !== 'number') {
    reviewedToday = (state.stats.days && state.stats.days[today]) || 0;
  }
  const dueCount = typeof due === 'number' ? due : queue.length;
  let children;
  if (queue.length === 0) {
    children = [
      { type: 'heading', text: 'Flashcard Tekrar' },
      { type: 'text', text: `Bekleyen kart yok. Bugün ${reviewedToday} tekrar yapıldı.` },
      { type: 'text', text: 'Notlara "Soru:: Cevap" satırı ekleyin.' },
      { type: 'row', children: [
        { type: 'button', id: 'rescan', text: 'Kasayı Yeniden Tara' }
      ]}
    ];
  } else {
    const card = queue[0];
    children = [
      { type: 'heading', text: `Tekrar (${queue.length} kart kaldı)` },
      { type: 'text', text: `Kaynak: ${card.path} · satır ${card.line}` },
      { type: 'code', text: card.q }
    ];
    if (!showAnswer) {
      children.push({ type: 'row', children: [
        { type: 'button', id: 'reveal', text: 'Cevabı Göster' },
        { type: 'button', id: 'skip', text: 'Atla' }
      ]});
    } else {
      children.push({ type: 'markdown', text: card.a });
      children.push({
        type: 'row',
        children: [
          { type: 'button', id: 'again', text: 'Tekrar' },
          { type: 'button', id: 'hard', text: 'Zor' },
          { type: 'button', id: 'good', text: 'İyi' },
          { type: 'button', id: 'easy', text: 'Kolay' }
        ]
      });
    }
    if (lastResult) {
      children.push({
        type: 'text',
        text: `Son puan: ${lastResult.quality} · sonraki tekrar ${lastResult.interval} gün sonra`
      });
    }
  }
  const schema = {
    type: 'column',
    children: [
      ...children,
      { type: 'text', text: `${dueCount}/${total} kart tekrar bekliyor · bugün ${reviewedToday} tekrar` }
    ]
  };
  locus.views.update('srs', schema);
  locus.views.update('srs-recall', schema);
}

locus.views.register('srs', 'Flashcard SRS', { type: 'column', children: [] }, { location: 'right' });
locus.views.register('srs-recall', 'Active Recall', { type: 'column', children: [] }, { location: 'tab' });
locus.commands.register('scan', 'Flashcard kartlarını tara', () => {
  const res = scanCards();
  locus.notify(`${res.due}/${res.total} kart tekrar bekliyor.`);
  return res;
});
locus.commands.register('recall', 'Active Recall oturumu başlat', () => {
  const res = scanCards();
  locus.notify(`Active Recall: ${res.due} kart bekliyor.`);
  return res;
});
locus.events.onNoteSave(() => scanCards());
locus.events.onVaultChange(() => scanCards());
locus.onUiEvent((viewId, ev) => {
  if (viewId !== 'srs' && viewId !== 'srs-recall') return;
  if (!ev) return;
  if (ev.id === 'rescan') scanCards();
  else if (ev.id === 'reveal') { showAnswer = true; render(); }
  else if (ev.id === 'skip') skipCurrent();
  else if (ev.id === 'again') gradeCurrent(1);
  else if (ev.id === 'hard') gradeCurrent(3);
  else if (ev.id === 'good') gradeCurrent(4);
  else if (ev.id === 'easy') gradeCurrent(5);
});
scanCards();
