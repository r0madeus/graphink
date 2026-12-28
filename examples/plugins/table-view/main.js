function buildSchema() {
  const notes = locus.vault.list().filter((path) => path.endsWith('.md'));
  const rows = notes.map((path) => [path]);
  return {
    type: 'column',
    children: [
      { type: 'heading', text: 'Vault notes' },
      { type: 'text', text: `${notes.length} Markdown notes` },
      { type: 'table', columns: ['Path'], rows },
      { type: 'button', id: 'refresh', text: 'Refresh' }
    ]
  };
}

locus.views.register('notes-table', 'Notes table', buildSchema());
locus.onUiEvent((viewId, event) => {
  if (viewId === 'notes-table' && event.type === 'click' && event.id === 'refresh') {
    locus.views.update('notes-table', buildSchema());
  }
});
