// Sample Locus plugin: vault word counter.
const notes = locus.vault.list().filter((path) => path.endsWith('.md'));

let totalWords = 0;
for (const path of notes) {
  const content = locus.vault.read(path);
  totalWords += content.split(/\s+/).filter(Boolean).length;
}

locus.commands.register('count', 'Count vault words', () => {
  locus.notify(`${notes.length} notes, ${totalWords} words`);
  return { notes: notes.length, words: totalWords };
});

locus.views.register('summary', 'Word count summary', {
  type: 'column',
  children: [
    { type: 'heading', text: 'Word Counter' },
    { type: 'text', text: `${notes.length} notes · ${totalWords} words` },
    { type: 'text', text: 'Built with the Locus plugin API v1.' }
  ]
});
