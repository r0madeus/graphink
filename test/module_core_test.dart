import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/commands.dart';
import 'package:graphink/core/module.dart';
import 'package:graphink/core/settings.dart';
import 'package:graphink/core/workspace_layout.dart';
import 'package:graphink/l10n/app_localizations_en.dart';

class _TestModule extends GraphinkModule {
  _TestModule(
    this.id, {
    this.requires = const <String>[],
    this.defaultEnabled = true,
  });

  @override
  final String id;
  @override
  final List<String> requires;
  @override
  final bool defaultEnabled;
  int enableCount = 0;
  int disableCount = 0;
  int cleanupCount = 0;
  void Function()? onLayoutReadyRegister;

  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => 'Module $id';

  @override
  Future<void> enable(ModuleContext ctx) async {
    enableCount++;
    ctx.registerCommand(
      AppCommand(
        id: '$id:run',
        labelBuilder: (l10n) => 'Run $id',
        callback: () async {},
      ),
      defaults: const <String>['Ctrl+Alt+R'],
    );
    ctx.registerSettings(
      SettingsSchema(
        moduleId: id,
        fields: <SettingField>[
          SettingField(
            key: '$id.flag',
            label: (l10n) => 'Flag $id',
            kind: SettingKind.toggle,
            defaultValue: true,
          ),
        ],
      ),
    );
    ctx.cleanups.add(() => cleanupCount++);
    if (onLayoutReadyRegister != null) {
      ctx.onLayoutReady(onLayoutReadyRegister!);
    }
  }

  @override
  Future<void> disable(ModuleContext ctx) async {
    disableCount++;
  }
}

void main() {
  test('WorkspaceLayout opens, splits, persists and collapses panes', () {
    final layout = WorkspaceLayout.empty();
    expect(layout.openNote('A.md'), 'main');
    expect(layout.leaves.length, 1);
    expect(layout.openNote('B.md'), 'main');
    expect(layout.firstLeaf.tabs, <String>['A.md', 'B.md']);
    expect(layout.firstLeaf.activePath, 'B.md');

    final splitPaneId = layout.splitPane(
      'main',
      SplitAxis.vertical,
      notePath: 'A.md',
    );
    expect(layout.leaves.length, 2);
    final decoded = WorkspaceLayout.decode(layout.encode());
    expect(decoded.leaves.length, 2);
    expect(decoded.root, isA<PaneSplit>());
    expect((decoded.root as PaneSplit).axis, SplitAxis.vertical);

    decoded.closeTab('main', 'A.md');
    decoded.closeTab('main', 'B.md');
    expect(decoded.leaves.length, 1);
    expect(decoded.firstLeaf.id, splitPaneId);
    expect(decoded.firstLeaf.activePath, 'A.md');
    expect(WorkspaceLayout.decode('{broken').firstLeaf.tabs, isEmpty);
  });

  test('KeyChord parses and formats shortcuts and KeybindingService persists overrides', () {
    final chord = KeyChord.parse('Ctrl+Shift+F');
    expect(chord, isNotNull);
    expect(chord!.trigger, LogicalKeyboardKey.keyF);
    expect(chord.control, isTrue);
    expect(chord.shift, isTrue);
    expect(KeyChord.format(chord), 'Ctrl+Shift+F');
    expect(KeyChord.parse('Ctrl+O')!.trigger, LogicalKeyboardKey.keyO);
    expect(KeyChord.parse('Meta+P')!.meta, isTrue);
    expect(KeyChord.parse('NotAKey'), isNull);

    final service = KeybindingService();
    service.registerDefaults('search', <String>['Ctrl+Shift+F']);
    service.registerDefaults('palette', <String>['Ctrl+P']);
    expect(
      KeyChord.format(service.bindingsFor('search').single),
      contains('Ctrl'),
    );

    expect(service.bind('search', <String>['Alt+S']), isTrue);
    expect(service.exportOverrides().keys, contains('search'));
    expect(service.exportOverrides()['palette'], isNull);

    final restored = KeybindingService()
      ..registerDefaults('search', <String>['Ctrl+Shift+F']);
    restored.importOverrides(service.exportOverrides());
    expect(KeyChord.format(restored.bindingsFor('search').single), 'Alt+S');
    restored.reset('search');
    expect(
      KeyChord.format(restored.bindingsFor('search').single),
      'Ctrl+Shift+F',
    );

    final commands = CommandRegistry();
    var ran = 0;
    commands.register(
      AppCommand(
        id: 'search',
        labelBuilder: (l10n) => 'Search',
        callback: () async => ran++,
      ),
    );
    final map = restored.buildBindings(commands);
    expect(map.length, 1);
    map.values.single();
    expect(ran, 1);
  });

  test(
    'ModuleRegistry manages dependencies, commands, settings and cleanup',
    () async {
      final registry = ModuleRegistry();
      final base = _TestModule('base');
      final feature = _TestModule(
        'feature',
        requires: const <String>['base'],
        defaultEnabled: false,
      );
      final stored = _TestModule('stored', defaultEnabled: false);
      var layoutReadyFired = 0;
      base.onLayoutReadyRegister = () => layoutReadyFired++;

      await registry.load(
        <GraphinkModule>[base, feature, stored],
        enabledOverrides: <String, bool>{'stored': true},
      );
      expect(registry.isEnabled('base'), isTrue);
      expect(registry.isEnabled('feature'), isFalse);
      expect(registry.isEnabled('stored'), isTrue);
      expect(registry.commands.byId('stored:run'), isNotNull);
      expect(registry.settingsSchemas.keys, contains('stored'));

      await registry.settings.set('base.flag', false);
      expect(registry.settings.getBool('base.flag', fallback: true), isFalse);
      expect(registry.settings.getBool('missing.key', fallback: true), isTrue);

      var changed = 0;
      registry.onEnabledChanged = (map) async => changed++;
      await registry.setEnabled('feature', true);
      expect(registry.isEnabled('feature'), isTrue);
      expect(registry.commands.byId('feature:run'), isNotNull);
      expect(
        KeyChord.format(registry.keybindings.bindingsFor('feature:run').single),
        'Ctrl+Alt+R',
      );
      expect(changed, 1);

      // Disabling base cascades to its dependent feature.
      await registry.setEnabled('base', false);
      expect(registry.isEnabled('feature'), isFalse);
      expect(registry.commands.byId('feature:run'), isNull);
      expect(registry.commands.byId('base:run'), isNull);
      expect(base.cleanupCount, 1);
      expect(feature.cleanupCount, 1);

      registry.markLayoutReady();
      expect(layoutReadyFired, 1);
      await registry.setEnabled('base', true);
      expect(layoutReadyFired, 2); // onLayoutReady fires immediately after layout is ready

      final l10n = AppLocalizationsEn();
      expect(registry.commands.search('run', l10n).length, 2);
      await registry.unloadAll();
      expect(registry.commands.commands, isEmpty);
    },
  );
}
