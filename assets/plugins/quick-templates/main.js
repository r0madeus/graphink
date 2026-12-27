// Hızlı Şablonlar — QuickJS API v2
function stamp() {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')} ${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
}

const TEMPLATES = {
  lecture: () => `## Ders Notu (${stamp()})\n\n- **Konu:** \n- **Dayanak:** \n- **Temel Kavramlar:** \n\n### Özet\n\n### Sorular / Tekrar (SRS)\n- Soru:: Cevap\n`,
  caseCard: () => "```olay\nTaraflar: \nHukuki Sorun: \nDayanak Madde: \nSonuç: \n```\n",
  quickLog: () => `- [${stamp()}] `
};

function insertTemplate(key, label) {
  const text = TEMPLATES[key]();
  graphink.editor.insertAtCursor(text);
  graphink.notify(`Şablon eklendi: ${label}`);
  return { inserted: key };
}

graphink.commands.register('insert-lecture', 'Şablon: Hukuk Ders Notu', () => insertTemplate('lecture', 'Hukuk Ders Notu'));
graphink.commands.register('insert-case', 'Şablon: Olay / Pratik Kartı', () => insertTemplate('caseCard', 'Olay Kartı'));
graphink.commands.register('insert-log', 'Şablon: Tarihli Hızlı Kayıt', () => insertTemplate('quickLog', 'Hızlı Kayıt'));

graphink.keybindings.register('insert-lecture', 'Ctrl+Alt+1');
graphink.keybindings.register('insert-case', 'Ctrl+Alt+2');
graphink.keybindings.register('insert-log', 'Ctrl+Alt+3');

graphink.views.register('templates', 'Hızlı Şablonlar', {
  type: 'column',
  children: [
    { type: 'heading', text: 'Hızlı Şablonlar' },
    { type: 'button', id: 'lecture', text: 'Hukuk Ders Notu (Ctrl+Alt+1)' },
    { type: 'button', id: 'caseCard', text: 'Olay / Pratik Kartı (Ctrl+Alt+2)' },
    { type: 'button', id: 'quickLog', text: 'Tarihli Hızlı Kayıt (Ctrl+Alt+3)' }
  ]
}, { location: 'right' });

graphink.onUiEvent((viewId, ev) => {
  if (viewId !== 'templates' || !ev) return;
  if (ev.id === 'lecture') insertTemplate('lecture', 'Hukuk Ders Notu');
  else if (ev.id === 'caseCard') insertTemplate('caseCard', 'Olay Kartı');
  else if (ev.id === 'quickLog') insertTemplate('quickLog', 'Hızlı Kayıt');
});
