// Yerel Calibre Content Server Köprüsü — QuickJS API v2
let config = graphink.data.load() || { serverUrl: 'http://127.0.0.1:8080' };
if (!config.serverUrl) config.serverUrl = 'http://127.0.0.1:8080';

let lastQuery = '';
let lastResults = [];
let statusText = 'Calibre Content Server hazır (varsayılan: http://127.0.0.1:8080).';

graphink.settings.register({
  fields: [
    { id: 'serverUrl', label: 'Calibre Sunucu URL', type: 'text', default: config.serverUrl }
  ]
});

function render() {
  const children = [
    { type: 'heading', text: 'Calibre Kütüphanesi' },
    { type: 'input', id: 'query', label: 'Kitap veya yazar ara', value: lastQuery },
    { type: 'button', id: 'search', text: 'Ara' },
    { type: 'text', text: statusText }
  ];
  if (lastResults.length > 0) {
    children.push({
      type: 'table',
      columns: ['ID', 'Kitap', 'Yazar'],
      rows: lastResults.map((b) => [String(b.id), b.title, b.authors])
    });
    for (let i = 0; i < Math.min(lastResults.length, 5); i++) {
      const b = lastResults[i];
      children.push({ type: 'button', id: `cite:${i}`, text: `Künye Ekle: ${b.title}` });
    }
  }
  graphink.views.update('calibre', { type: 'column', children });
}

function searchCalibre(query) {
  lastQuery = String(query || '').trim();
  const base = String(config.serverUrl || 'http://127.0.0.1:8080').replace(/\/+$/, '');
  const url = `${base}/ajax/search?num=10&query=${encodeURIComponent(lastQuery)}`;
  try {
    const res = graphink.http.fetch(url, { timeoutMs: 4000 });
    if (!res || res.status < 200 || res.status >= 300) {
      statusText = `Sunucu yanıtı: ${res ? res.status : 'erişilemedi'}`;
      lastResults = [];
      render();
      return { ok: false };
    }
    const parsed = JSON.parse(res.body || '{}');
    const ids = Array.isArray(parsed.book_ids) ? parsed.book_ids.slice(0, 8) : [];
    if (ids.length === 0) {
      statusText = 'Eşleşen kitap bulunamadı.';
      lastResults = [];
      render();
      return { ok: true, count: 0 };
    }
    const metaRes = graphink.http.fetch(`${base}/ajax/books?ids=${ids.join(',')}`, { timeoutMs: 4000 });
    const meta = JSON.parse((metaRes && metaRes.body) || '{}');
    lastResults = ids.map((id) => {
      const item = meta[String(id)] || {};
      return {
        id,
        title: item.title || `Kitap #${id}`,
        authors: Array.isArray(item.authors) ? item.authors.join(', ') : (item.authors || 'Bilinmiyor')
      };
    });
    statusText = `${lastResults.length} kitap bulundu.`;
    render();
    return { ok: true, count: lastResults.length };
  } catch (err) {
    statusText = `Bağlantı hatası: ${err}`;
    lastResults = [];
    render();
    return { ok: false, error: String(err) };
  }
}

graphink.views.register('calibre', 'Calibre', { type: 'column', children: [] }, { location: 'right' });
graphink.commands.register('search', 'Calibre kütüphanesinde ara', () => searchCalibre(lastQuery));
graphink.onUiEvent((viewId, ev) => {
  if (viewId !== 'calibre' || !ev) return;
  if (ev.id === 'search') {
    const q = ev.values && ev.values.query !== undefined ? ev.values.query : lastQuery;
    searchCalibre(q);
  } else if (typeof ev.id === 'string' && ev.id.startsWith('cite:')) {
    const idx = parseInt(ev.id.slice(5), 10);
    const book = lastResults[idx];
    if (book) {
      const citation = `> **${book.title}** — *${book.authors}* (Calibre #${book.id})\n`;
      graphink.editor.insertAtCursor(citation);
      graphink.notify(`Künye eklendi: ${book.title}`);
    }
  }
});
render();
