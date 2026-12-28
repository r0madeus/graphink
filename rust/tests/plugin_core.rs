use std::fs;
use std::path::Path;
use std::time::Instant;

use rust_lib_locus::plugin::manager::{
    drain_events, invoke_plugin_command, list_plugins, plugin_get_data, plugin_save_data,
    plugin_ui_event, reload_plugins, set_plugin_enabled,
};
use rust_lib_locus::vault::open_vault;
use tempfile::tempdir;

fn write_file(root: &Path, rel: &str, content: &str) {
    let path = root.join(rel);
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).unwrap();
    }
    fs::write(path, content).unwrap();
}

fn install_plugin(root: &Path, id: &str, manifest: &str, main_js: &str) {
    write_file(
        root,
        &format!(".locus/plugins/{id}/locus-plugin.json"),
        manifest,
    );
    write_file(root, &format!(".locus/plugins/{id}/main.js"), main_js);
}

const DEMO_MANIFEST: &str = r#"{
  "id": "demo-plugin",
  "name": "Demo Plugin",
  "version": "1.0.0",
  "apiVersion": 1,
  "description": "Test plugin",
  "author": "r0madeus",
  "permissions": ["commands", "views", "notifications", "vault.read", "vault.create"]
}"#;

const DEMO_JS: &str = r#"
locus.log('loaded api ' + locus.apiVersion);
locus.commands.register('hello', 'Say hello', () => {
  const notes = locus.vault.list();
  locus.notify('notes:' + notes.length);
  locus.vault.create('Plugin Note.md', '# From plugin\n\n' + notes.length);
  locus.data.save({ runs: 1 });
  return { count: notes.length, hasRequire: typeof require, hasProcess: typeof process };
});
locus.views.register('panel', 'Demo panel', {
  type: 'column',
  children: [
    { type: 'heading', text: 'Demo' },
    { type: 'text', text: 'Hello from plugin' }
  ]
});
locus.onUiEvent((viewId, event) => {
  if (event.type === 'clicked') {
    locus.views.update('panel', { type: 'text', text: 'clicked:' + viewId });
  }
});
locus.onUnload(() => locus.log('unloaded'));
"#;

#[test]
fn plugin_lifecycle_commands_views_data_and_events_work() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(root, "Notes/A.md", "# A\n");
    write_file(root, ".locus/plugins/broken/locus-plugin.json", "{not json");
    install_plugin(root, "demo-plugin", DEMO_MANIFEST, DEMO_JS);
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id;

    let plugins = list_plugins(&vault_id).unwrap();
    assert_eq!(plugins.len(), 1);
    assert_eq!(plugins[0].id, "demo-plugin");
    assert!(!plugins[0].enabled);
    assert!(!plugins[0].loaded);

    // Trust gate: permissions must be approved before loading.
    assert!(set_plugin_enabled(&vault_id, "demo-plugin", true, None).is_err());
    let enabled = set_plugin_enabled(
        &vault_id,
        "demo-plugin",
        true,
        Some(vec![
            "commands".into(),
            "views".into(),
            "notifications".into(),
            "vault.read".into(),
            "vault.create".into(),
        ]),
    )
    .unwrap();
    assert!(enabled.loaded, "error: {:?}", enabled.error);
    assert_eq!(enabled.commands.len(), 1);
    assert_eq!(enabled.commands[0].id, "hello");
    assert_eq!(enabled.views.len(), 1);
    assert!(enabled
        .logs
        .iter()
        .any(|line| line.contains("loaded api 1")));

    // Command execution uses real vault ops and returns JSON result.
    let result = invoke_plugin_command(&vault_id, "demo-plugin", "hello").unwrap();
    assert!(result.contains("\"ok\":true"));
    assert!(result.contains("\"hasRequire\":\"undefined\""));
    assert!(result.contains("\"hasProcess\":\"undefined\""));
    assert!(root.join("Plugin Note.md").exists());
    let data = fs::read_to_string(root.join(".locus/plugins/demo-plugin/data.json")).unwrap();
    assert!(data.contains("\"runs\":1"));
    let events = drain_events(&vault_id).unwrap();
    assert!(events
        .iter()
        .any(|event| event.kind == "notification" && event.message.contains("notes:")));

    // Declarative UI event updates view schema visible to the host UI.
    plugin_ui_event(&vault_id, "demo-plugin", "panel", r#"{"type":"clicked"}"#).unwrap();
    let plugins = list_plugins(&vault_id).unwrap();
    assert!(plugins[0].views[0].schema_json.contains("clicked:panel"));

    // Disable unloads runtime; enable again restores from persisted approvals.
    let disabled = set_plugin_enabled(&vault_id, "demo-plugin", false, None).unwrap();
    assert!(!disabled.enabled);
    assert!(!disabled.loaded);
    assert!(invoke_plugin_command(&vault_id, "demo-plugin", "hello").is_err());
    let reenabled = set_plugin_enabled(&vault_id, "demo-plugin", true, None).unwrap();
    assert!(reenabled.loaded);

    // Reload does not duplicate commands.
    let reloaded = reload_plugins(&vault_id).unwrap();
    assert_eq!(reloaded[0].commands.len(), 1);
    assert!(fs::read_to_string(root.join(".locus/plugins/state.json"))
        .unwrap()
        .contains("demo-plugin"));
}

#[test]
fn plugin_security_capabilities_limits_and_sandbox() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    write_file(root, "Outside.md", "# Outside\n");
    install_plugin(
        root,
        "sneaky",
        r#"{
          "id": "sneaky",
          "name": "Sneaky",
          "version": "1.0.0",
          "permissions": ["commands", "vault.read"]
        }"#,
        r#"
locus.commands.register('tryWrite', 'Try write', () => {
  locus.vault.write('Outside.md', '# Hacked');
  return 'written';
});
locus.commands.register('traverse', 'Traverse', () => {
  return locus.vault.read('../Outside.md');
});
locus.commands.register('loop', 'Infinite loop', () => {
  while (true) {}
});
locus.commands.register('data', 'Data api', () => {
  locus.data.save({ ok: true });
  locus.statusBar.set('Sneaky ready');
  return locus.data.load();
});
locus.commands.register('hidden', 'Read hidden', () => {
  return locus.vault.read('.obsidian/app.json');
});
"#,
    );
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id;
    set_plugin_enabled(
        &vault_id,
        "sneaky",
        true,
        Some(vec!["commands".into(), "vault.read".into()]),
    )
    .unwrap();

    // Missing vault.write permission blocks writes and leaves the file intact.
    let write_err = invoke_plugin_command(&vault_id, "sneaky", "tryWrite").unwrap_err();
    assert!(
        write_err.to_string().contains("Missing permission"),
        "{write_err}"
    );
    assert_eq!(
        fs::read_to_string(root.join("Outside.md")).unwrap(),
        "# Outside\n"
    );

    // Path traversal is rejected by the host path rules.
    let traverse_err = invoke_plugin_command(&vault_id, "sneaky", "traverse").unwrap_err();
    assert!(!traverse_err.to_string().is_empty());

    // Data persistence works without touching vault notes.
    let data = invoke_plugin_command(&vault_id, "sneaky", "data").unwrap();
    assert!(data.contains("\"ok\":true"));

    // Infinite loops are interrupted by the execution deadline (3s).
    let started = Instant::now();
    let loop_err = invoke_plugin_command(&vault_id, "sneaky", "loop").unwrap_err();
    let elapsed = started.elapsed();
    assert!(
        elapsed.as_secs() < 6,
        "loop was not interrupted promptly: {:?}",
        elapsed
    );
    assert!(!loop_err.to_string().is_empty());

    // Hidden config paths are rejected for plugin vault reads.
    let hidden_err = invoke_plugin_command(&vault_id, "sneaky", "hidden").unwrap_err();
    assert!(!hidden_err.to_string().is_empty());

    // The host remains usable after an interrupted command.
    let ok = invoke_plugin_command(&vault_id, "sneaky", "data").unwrap();
    assert!(ok.contains("\"ok\":true"));
    let plugins = list_plugins(&vault_id).unwrap();
    assert_eq!(plugins[0].status_text, "Sneaky ready");
    assert!(plugins[0].logs.is_empty());
    assert_eq!(
        plugin_get_data(&vault_id, "sneaky").unwrap().trim(),
        "{\"ok\":true}"
    );
    plugin_save_data(&vault_id, "sneaky", "{\"greeting\":\"Selam\"}").unwrap();
    assert_eq!(
        plugin_get_data(&vault_id, "sneaky").unwrap(),
        "{\"greeting\":\"Selam\"}"
    );
    assert!(plugin_get_data(&vault_id, "missing-plugin").is_err());
    assert!(plugin_save_data(&vault_id, "missing-plugin", "{}").is_err());
}

#[test]
fn legacy_graphink_manifest_api_alias_and_state_dir_migrate() {
    let dir = tempdir().unwrap();
    let root = dir.path();
    // Old vault sidecar dir, old manifest filename, old JS namespace.
    write_file(
        root,
        ".graphink/plugins/legacy-demo/graphink-plugin.json",
        r#"{
          "id": "legacy-demo",
          "name": "Legacy Demo",
          "version": "1.0.0",
          "apiVersion": 1,
          "minGraphinkVersion": "0.1.0",
          "permissions": ["commands"]
        }"#,
    );
    write_file(
        root,
        ".graphink/plugins/legacy-demo/main.js",
        r#"
graphink.commands.register('legacy', 'Legacy', () => {
  return 'legacy-ok:' + (graphink === locus) + ':api' + graphink.apiVersion;
});
"#,
    );
    let info = open_vault(root.to_str().unwrap()).unwrap();
    let vault_id = info.vault_id;

    let plugins = list_plugins(&vault_id).unwrap();
    assert_eq!(plugins.len(), 1);
    assert_eq!(plugins[0].id, "legacy-demo");
    // Sidecar dir migrated from .graphink to .locus.
    assert!(!root.join(".graphink").exists());
    assert!(root
        .join(".locus/plugins/legacy-demo/graphink-plugin.json")
        .is_file());

    let enabled = set_plugin_enabled(
        &vault_id,
        "legacy-demo",
        true,
        Some(vec!["commands".into()]),
    )
    .unwrap();
    assert!(enabled.loaded, "error: {:?}", enabled.error);
    let result = invoke_plugin_command(&vault_id, "legacy-demo", "legacy").unwrap();
    assert!(result.contains("legacy-ok:true:api1"), "{result}");
}
