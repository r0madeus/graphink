// Sample Graphink plugin: vault word counter.
const notes = graphink.vault.list().filter((path) => path.endsWith('.md'));

let totalWords = 0;
for (const path of notes) {
  const content = graphink.vault.read(path);
  totalWords += content.split(/\s+/).filter(Boolean).length;
}

graphink.commands.register('count', 'Count vault words', () => {
  graphink.notify(`${notes.length} notes, ${totalWords} words`);
  return { notes: notes.length, words: totalWords };
});

graphink.views.register('summary', 'Word count summary', {
  type: 'column',
  children: [
    { type: 'heading', text: 'Word Counter' },
    { type: 'text', text: `${notes.length} notes · ${totalWords} words` },
    { type: 'text', text: 'Built with the Graphink plugin API v1.' }
  ]
});
