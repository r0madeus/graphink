import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/bridge/generated/api/plugin_api.dart' as plugin_bridge;
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/module.dart';
import 'package:locus/core/settings.dart';
import 'package:locus/core/note_composer.dart';
import 'package:locus/core/workspace_v2.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/modules/builtin_modules.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/state/workspace_session.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/ui/plugin_manager.dart';
import 'package:locus/ui/settings_screen.dart';
import 'package:locus/ui/workspace/workspace_sidebars.dart';
import 'package:locus/vault/models.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

class _FakePluginController extends WorkspaceController {
  _FakePluginController()
    : super(
        preferences: VaultPreferences(
          fileOverride: File(p.join(Directory.systemTemp.path, 'locus_fake_prefs.json')),
        ),
      );

  static const plugin = plugin_bridge.PluginInfo(
    id: 'calibre-test',
    name: 'Yerel Calibre Köprüsü',
    version: '1.0.0',
    apiVersion: 2,
    description: 'Yerel Calibre sunucusunda arama yapar.',
    author: 'Locus',
    permissions: <String>['network:127.0.0.1', 'settings'],
    approvedPermissions: <String>['network:127.0.0.1', 'settings'],
    enabled: true,
    loaded: true,
    logs: <String>[],
    commands: <plugin_bridge.PluginCommandInfo>[],
    views: <plugin_bridge.PluginViewInfo>[],
    keybindings: <plugin_bridge.PluginKeybindingInfo>[],
    codeBlocks: <String>[],
    settingsSchemaJson:
        '{"fields":[{"key":"serverUrl","label":"Calibre Sunucu URL","type":"text","defaultValue":"http://127.0.0.1:8080"}]}',
    statusText: 'Hazır',
  );

  @override
  Future<List<plugin_bridge.PluginInfo>> listPlugins() async => [plugin];

  @override
  Future<String> pluginGetData(String pluginId) async => '{}';

  @override
  Future<plugin_bridge.PluginInfo?> setPluginEnabled(
    String pluginId,
    bool enabled, {
    List<String>? permissions,
  }) async => plugin;

  @override
  Future<List<plugin_bridge.PluginInfo>> reloadPlugins() async => [plugin];

  @override
  Future<List<plugin_bridge.PluginInfo>> pluginUninstall(String pluginId) async =>
      const <plugin_bridge.PluginInfo>[];
}

class _TestSchemaModule extends LocusModule {
  const _TestSchemaModule();

  @override
  String get id => 'demo-graph';

  @override
  ModuleLabelBuilder get nameBuilder => (_) => 'Graph settings test';

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerSettings(
      const SettingsSchema(
        moduleId: 'demo-graph',
        fields: <SettingField>[
          SettingField(
            key: 'graph.ambientMotion',
            label: _ambientLabel,
            kind: SettingKind.toggle,
            defaultValue: false,
          ),
        ],
      ),
    );
  }
}

String _ambientLabel(AppLocalizations l10n) => l10n.settingsGraphAmbientMotion;

class _CatalogFakeController extends _FakePluginController {
  @override
  VaultSnapshot get snapshot => VaultSnapshot(
    rootPath: '/tmp/locus-catalog-fake',
    name: 'catalog-fake',
    notes: const <NoteDocument>[],
    scannedAt: DateTime.fromMillisecondsSinceEpoch(0),
  );

  @override
  Future<List<plugin_bridge.PluginInfo>> listPlugins() async =>
      const <plugin_bridge.PluginInfo>[];
}

Widget _wrap(Widget child) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

Future<({Directory dir, WorkspaceController controller})> _openTempVault(
  WidgetTester tester,
  Map<String, String> files,
) async {
  final dir = Directory.systemTemp.createTempSync('locus_backlog_');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  for (final entry in files.entries) {
    final file = File(p.join(dir.path, entry.key));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(entry.value);
  }
  final controller = WorkspaceController(
    preferences: VaultPreferences(
      fileOverride: File(p.join(dir.path, '.prefs.json')),
    ),
  );
  addTearDown(controller.dispose);
  await tester.runAsync(() async {
    await controller.openVaultDirectory(dir.path);
  });
  return (dir: dir, controller: controller);
}

ModuleShellActions _actions({
  Future<void> Function()? split,
  VoidCallback? slides,
  Future<void> Function()? unique,
}) {
  return ModuleShellActions(
    newNoteDialog: () async {},
    pickVaultFolder: () async {},
    checkForUpdates: () async {},
    splitNoteDialog: split,
    openSlides: slides,
    createUniqueNote: unique,
  );
}

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  testWidgets('MOD-2: settings sidebar lists plugins and finds plugin settings fields', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = _FakePluginController();
    addTearDown(controller.dispose);
    final registry = ModuleRegistry();
    await registry.load(const <LocusModule>[_TestSchemaModule()]);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SettingsOverlay(
            controller: controller,
            registry: registry,
            onClose: () {},
            onOpenVault: () async {},
            onReloadVault: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Community plugins'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('settings-plugin-calibre-test')),
      findsOneWidget,
    );
    // Collapsible plugin group hides and restores child entries.
    await tester.tap(find.byTooltip('Collapse section'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('settings-plugin-calibre-test')),
      findsNothing,
    );
    await tester.tap(find.byTooltip('Expand section'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('settings-plugin-calibre-test')),
      findsOneWidget,
    );

    // Search indexes plugin name/description/permissions/settings schema.
    await tester.enterText(find.byType(TextField).first, 'Calibre Sunucu URL');
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('settings-plugin-calibre-test')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('settings-plugin-calibre-test')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PluginManagerOverlay), findsOneWidget);
    expect(find.text('Calibre Sunucu URL'), findsWidgets);

    // Search also finds a module setting label under Core plugins.
    await tester.enterText(find.byType(TextField).first, 'Ambient graph motion');
    await tester.pumpAndSettle();
    expect(find.text('Core plugins'), findsWidgets);
  });

  test('MOD-4: graph settings persist and sync into controller', () async {
    final dir = Directory.systemTemp.createTempSync('locus_mod4_');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    final controller = WorkspaceController(
      preferences: VaultPreferences(
        fileOverride: File(p.join(dir.path, '.prefs.json')),
      ),
    );
    addTearDown(controller.dispose);
    await controller.openVaultDirectory(dir.path);
    final registry = ModuleRegistry();
    await registry.load(buildBuiltInModules(controller, _actions()));
    expect(
      registry.settingsSchemas['graph']?.fields.map((f) => f.key),
      containsAll(<String>['graph.ambientMotion', 'graph.inlineBacklinks']),
    );
    expect(controller.graphAmbientMotion, isFalse);
    expect(controller.inlineBacklinks, isTrue);
    await registry.settings.set('graph.ambientMotion', true);
    await registry.settings.set('graph.inlineBacklinks', false);
    expect(controller.graphAmbientMotion, isTrue);
    expect(controller.inlineBacklinks, isFalse);

    // The module listener persists through controller setters asynchronously;
    // wait until the queued sidecar write reflects the final value.
    final settingsFile = File(p.join(dir.path, '.locus', 'settings.json'));
    for (var i = 0; i < 200; i++) {
      if (settingsFile.existsSync()) {
        final raw = settingsFile.readAsStringSync();
        if (raw.contains('"graphAmbientMotion": true') &&
            raw.contains('"inlineBacklinks": false')) {
          break;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    final reopened = WorkspaceController(
      preferences: VaultPreferences(
        fileOverride: File(p.join(dir.path, '.prefs.json')),
      ),
    );
    addTearDown(reopened.dispose);
    await reopened.openVaultDirectory(dir.path);
    expect(reopened.graphAmbientMotion, isTrue);
    expect(reopened.inlineBacklinks, isFalse);
    await registry.unloadAll();
  });

  test('MOD-5: random note command picks a note and is silent on empty vault', () async {
    final controller = WorkspaceController();
    addTearDown(controller.dispose);
    final registry = ModuleRegistry();
    await registry.load(buildBuiltInModules(controller, _actions()));
    expect(registry.commands.byId('randomNote.open'), isNotNull);
    final before = controller.selectedNode?.id;
    await registry.commands.execute('randomNote.open');
    expect(controller.selectedNode, isNotNull);
    expect(controller.snapshot.notes, isNotEmpty);
    if (controller.snapshot.notes.length > 1) {
      expect(controller.selectedNode?.id, isNot(before));
    }
    await registry.unloadAll();

    final emptyDir = Directory.systemTemp.createTempSync('locus_random_empty_');
    addTearDown(() {
      if (emptyDir.existsSync()) emptyDir.deleteSync(recursive: true);
    });
    final empty = WorkspaceController(
      preferences: VaultPreferences(
        fileOverride: File(p.join(emptyDir.path, '.prefs.json')),
      ),
    );
    addTearDown(empty.dispose);
    await empty.openVaultDirectory(emptyDir.path);
    final emptyRegistry = ModuleRegistry();
    await emptyRegistry.load(buildBuiltInModules(empty, _actions()));
    await emptyRegistry.commands.execute('randomNote.open');
    expect(empty.selectedNode, isNull);
    await emptyRegistry.unloadAll();
  });

  testWidgets('MOD-5: footnotes panel lists footnotes and jumps to source line', (
    tester,
  ) async {
    final vault = await _openTempVault(tester, {
      'Note.md': '# Note\n\nText with footnote[^1].\n\n[^1]: Dipnot aciklamasi\n',
    });
    final controller = vault.controller;
    final noteId = controller.snapshot.notes
        .where((n) => n.relativePath == 'Note.md')
        .first
        .id;
    controller.selectNode(noteId, openDrawer: true, editing: false);
    final session = WorkspaceSession();
    addTearDown(session.dispose);
    session.setRightPanel(WorkspaceRightPanel.footnotes);

    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => SizedBox(
            width: 320,
            height: 500,
            child: WorkspaceRightSidebar(
              controller: controller,
              session: session,
              l10n: AppLocalizations.of(context)!,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dipnot aciklamasi'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('footnote-1')));
    await tester.pump();
    expect(controller.pendingJumpLine, 5);
    expect(controller.pendingJumpHeading, isNull);
  });

  test('MOD-5: NoteComposer splits content and slides helpers', () {
    const raw = '---\ntitle: Test\n---\n# Main\n\nFirst\n\n## Next\nSecond\n';
    final split = NoteComposer.splitContent(raw, 4);
    expect(split, isNotNull);
    expect(split!.suggestedTitle, 'Next');
    expect(split.before, contains('title: Test'));
    expect(split.before, contains('First'));
    expect(split.before, isNot(contains('Second')));
    expect(split.after, contains('## Next'));
    expect(split.after, contains('Second'));
    expect(NoteComposer.splitContent(raw, 0), isNull);
    expect(NoteComposer.splitContent(raw, 99), isNull);

    final slides = NoteComposer.slides(
      '# One\n\nBody\n\n---\n\n# Two\n\n---\n\n```md\n---\n```\n',
    );
    expect(slides.length, 3);
    expect(slides[0], contains('Body'));
    expect(slides[1], contains('# Two'));
    expect(slides[2], contains('```md'));
    expect(slides[2], contains('---'));
  });

  test('MOD-5: controller splits a note at a heading line', () async {
    final dir = Directory.systemTemp.createTempSync('locus_split_');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    File(p.join(dir.path, 'Main.md')).writeAsStringSync(
      '# Main\n\nFirst part\n\n## Next\nSecond part\n',
    );
    final controller = WorkspaceController(
      preferences: VaultPreferences(
        fileOverride: File(p.join(dir.path, '.prefs.json')),
      ),
    );
    addTearDown(controller.dispose);
    await controller.openVaultDirectory(dir.path);
    final note = controller.snapshot.notes.firstWhere(
      (n) => n.relativePath == 'Main.md',
    );
    final created = await controller.splitNoteAtLine(note.id, 4);
    expect(created, 'Next');
    final mainNote = controller.snapshot.notes.firstWhere(
      (n) => n.relativePath == 'Main.md',
    );
    expect(mainNote.body, contains('First part'));
    expect(mainNote.body, isNot(contains('Second part')));
    final next = controller.snapshot.notes.firstWhere((n) => n.title == 'Next');
    expect(next.body, contains('## Next'));
    expect(next.body, contains('Second part'));
    expect(await controller.splitNoteAtLine(note.id, 0), isNull);
  });

  testWidgets('MOD-5: split note dialog opens with heading and cursor options', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final vault = await _openTempVault(tester, {
      'Main.md': '# Main\n\nFirst part\n\n## Next\nSecond part\n',
    });
    final controller = vault.controller;
    final noteId = controller.snapshot.notes
        .where((n) => n.relativePath == 'Main.md')
        .first
        .id;
    controller.selectNode(noteId, openDrawer: true, editing: false);
    final drawerKey = GlobalKey<NoteDrawerState>();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: NoteDrawer(
            key: drawerKey,
            controller: controller,
            width: 640,
            tabId: 'tab-split',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    unawaited(drawerKey.currentState!.openSplitNoteDialog());
    await tester.pumpAndSettle();
    expect(find.text('Split note'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Next'),
      ),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
  });

  testWidgets('MOD-5: slideshow presents --- slides and navigates', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final vault = await _openTempVault(tester, {
      'Deck.md': '# Slide 1\n\nBody one\n\n---\n\n# Slide 2\n\nBody two\n',
    });
    final controller = vault.controller;
    final noteId = controller.snapshot.notes
        .where((n) => n.relativePath == 'Deck.md')
        .first
        .id;
    controller.selectNode(noteId, openDrawer: true, editing: false);
    final drawerKey = GlobalKey<NoteDrawerState>();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: NoteDrawer(
            key: drawerKey,
            controller: controller,
            width: 640,
            tabId: 'tab-slides',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    drawerKey.currentState!.openSlides();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('slides-dialog')), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('slides-next')));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.textContaining('Slide 2'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('slides-dialog')), findsNothing);
  });

  testWidgets('MOD-5: unique note command creates a timestamped note', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = WorkspaceController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      LocusApp(
        controller: controller,
        locale: const Locale('en'),
        enableAmbientMotion: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Create unique note'), findsOneWidget);
    await tester.tap(find.byTooltip('Create unique note'));
    await tester.pumpAndSettle();
    expect(find.text('Unique note'), findsOneWidget);
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(
      controller.snapshot.notes.any((note) => RegExp(r'^\d{12}$').hasMatch(note.title)),
      isTrue,
    );
  });

  testWidgets('MOD-6: plugin manager shows installed/not-installed status badges', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = _CatalogFakeController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _wrap(
        PluginManagerOverlay(
          controller: controller,
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Safe mode'), findsOneWidget);
    await tester.tap(find.text('Built-in catalog'));
    await tester.pumpAndSettle();
    expect(find.text('Not installed'), findsWidgets);
    expect(find.text('Install'), findsWidgets);
  });
}
