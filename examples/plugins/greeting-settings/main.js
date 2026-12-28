locus.settings.register({
  fields: [
    { key: 'greeting', label: 'Greeting text', type: 'text', defaultValue: 'Merhaba' }
  ]
});

locus.commands.register('create-greeting', 'Create greeting note', () => {
  const data = locus.data.load() || {};
  const greeting = data.greeting || 'Merhaba';
  const path = locus.vault.create('Plugin Greeting.md', `# ${greeting}\n\nThis note was created by a plugin.\n`);
  locus.notify('Created ' + path);
  return { path };
});
