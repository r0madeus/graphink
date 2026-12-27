// Odak & Kelime Ölçer — QuickJS API v2
function todayKey() {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}

let store = graphink.data.load() || { dailyGoal: 500, days: {} };
if (!store.days) store.days = {};

graphink.settings.register({
  fields: [
    { id: 'dailyGoal', label: 'Günlük Kelime Hedefi', type: 'text', default: String(store.dailyGoal || 500) }
  ]
});

function updateMeter() {
  const active = graphink.editor.getActiveNote();
  const path = active && active.path ? active.path : '';
  const content = active && typeof active.content === 'string' ? active.content : '';
  const words = content.trim() ? content.trim().split(/\s+/).length : 0;
  const mins = Math.max(1, Math.ceil(words / 200));
  const day = todayKey();
  if (!Array.isArray(store.days[day])) store.days[day] = [];
  if (path && store.days[day].indexOf(path) === -1) {
    store.days[day].push(path);
    graphink.data.save(store);
  }
  const touched = store.days[day].length;
  graphink.statusBar.set(`${words} kelime · ~${mins} dk · bugün ${touched} not`);
  graphink.views.update('focus', {
    type: 'column',
    children: [
      { type: 'heading', text: 'Odak Özeti' },
      { type: 'text', text: path ? `Aktif not: ${path}` : 'Açık not yok.' },
      { type: 'text', text: `${words} kelime · tahmini okuma ~${mins} dakika` },
      { type: 'text', text: `Bugün dokunulan not (${touched}):` },
      store.days[day].length > 0
        ? { type: 'list', items: store.days[day] }
        : { type: 'text', text: 'Henüz kayıt yok.' }
    ]
  });
  return { words, mins, touched };
}

graphink.views.register('focus', 'Odak Ölçer', { type: 'column', children: [] }, { location: 'right' });
graphink.commands.register('status', 'Odak özetini yenile', () => updateMeter());
graphink.events.onNoteOpen(() => updateMeter());
graphink.events.onNoteSave(() => updateMeter());
updateMeter();
