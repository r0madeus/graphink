graphink.settings.register({
  fields: [
    { key: 'greeting', label: 'Greeting text', type: 'text', defaultValue: 'Merhaba' }
  ]
});

graphink.commands.register('create-greeting', 'Create greeting note', () => {
  const data = graphink.data.load() || {};
  const greeting = data.greeting || 'Merhaba';
  const path = graphink.vault.create('Plugin Greeting.md', `# ${greeting}\n\nThis note was created by a plugin.\n`);
  graphink.notify('Created ' + path);
  return { path };
});
