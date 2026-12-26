function buildSchema() {
  const notes = graphink.vault.list().filter((path) => path.endsWith('.md'));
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

graphink.views.register('notes-table', 'Notes table', buildSchema());
graphink.onUiEvent((viewId, event) => {
  if (viewId === 'notes-table' && event.type === 'click' && event.id === 'refresh') {
    graphink.views.update('notes-table', buildSchema());
  }
});
