// Not İçi Flashcard (SM-2) — QuickJS API v2
const DAY_MS = 24 * 60 * 60 * 1000;
let state = graphink.data.load() || { cards: {} };
if (!state.cards) state.cards = {};

let queue = [];
let showAnswer = false;

function scanCards() {
  const found = [];
  const files = graphink.vault.list().filter((p) => p.endsWith('.md'));
  for (const path of files) {
    let text = '';
    try { text = graphink.vault.read(path); } catch (_) { continue; }
    let inFence = false;
    for (const raw of text.split(/\r?\n/)) {
      const t = raw.trim();
      if (t.startsWith('```') || t.startsWith('~~~')) { inFence = !inFence; continue; }
      if (inFence) continue;
      const idx = t.indexOf('::');
      if (idx > 0 && idx < t.length - 2) {
        const q = t.slice(0, idx).replace(/^[-*]\s*/, '').trim();
        const a = t.slice(idx + 2).trim();
        if (q && a) {
          const id = `${path}#${q}`;
          found.push({ id, path, q, a });
        }
      }
    }
  }
  const now = Date.now();
  queue = found.filter((c) => {
    const rec = state.cards[c.id];
    return !rec || !rec.due || rec.due <= now;
  });
  showAnswer = false;
  render();
  return { total: found.length, due: queue.length };
}

function gradeCurrent(quality) {
  if (queue.length === 0) return;
  const card = queue.shift();
  const prev = state.cards[card.id] || { reps: 0, interval: 1, ease: 2.5 };
  let reps = prev.reps || 0;
  let interval = prev.interval || 1;
  let ease = prev.ease || 2.5;
  if (quality < 3) {
    reps = 0;
    interval = 1;
    queue.push(card);
  } else {
    reps += 1;
    if (reps === 1) interval = 1;
    else if (reps === 2) interval = 6;
    else interval = Math.round(interval * ease);
    ease = Math.max(1.3, ease + (0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02)));
  }
  state.cards[card.id] = { reps, interval, ease, due: Date.now() + interval * DAY_MS };
  graphink.data.save(state);
  showAnswer = false;
  render();
}

function render() {
  if (queue.length === 0) {
    graphink.views.update('srs', {
      type: 'column',
      children: [
        { type: 'heading', text: 'Flashcard Tekrar' },
        { type: 'text', text: 'Bekleyen kart yok. Notlara "Soru:: Cevap" satırı ekleyin.' },
        { type: 'button', id: 'rescan', text: 'Kasayı Yeniden Tara' }
      ]
    });
    return;
  }
  const card = queue[0];
  const children = [
    { type: 'heading', text: `Tekrar (${queue.length} kart kaldı)` },
    { type: 'text', text: `Kaynak: ${card.path}` },
    { type: 'code', text: card.q }
  ];
  if (!showAnswer) {
    children.push({ type: 'button', id: 'reveal', text: 'Cevabı Göster' });
  } else {
    children.push({ type: 'text', text: `Cevap: ${card.a}` });
    children.push({
      type: 'row',
      children: [
        { type: 'button', id: 'again', text: 'Tekrar' },
        { type: 'button', id: 'good', text: 'İyi' },
        { type: 'button', id: 'easy', text: 'Kolay' }
      ]
    });
  }
  graphink.views.update('srs', { type: 'column', children });
}

graphink.views.register('srs', 'Flashcard SRS', { type: 'column', children: [] }, { location: 'right' });
graphink.commands.register('scan', 'Flashcard kartlarını tara', () => {
  const res = scanCards();
  graphink.notify(`${res.due}/${res.total} kart tekrar bekliyor.`);
  return res;
});
graphink.onUiEvent((viewId, ev) => {
  if (viewId !== 'srs' || !ev) return;
  if (ev.id === 'rescan') scanCards();
  else if (ev.id === 'reveal') { showAnswer = true; render(); }
  else if (ev.id === 'again') gradeCurrent(1);
  else if (ev.id === 'good') gradeCurrent(4);
  else if (ev.id === 'easy') gradeCurrent(5);
});
scanCards();
