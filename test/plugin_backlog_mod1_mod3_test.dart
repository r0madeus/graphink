import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/bundled_plugins.dart';
import 'package:locus/core/commands.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/module.dart';
import 'package:locus/core/settings.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/plugin_manager.dart';
import 'package:locus/ui/settings_screen.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

class _ModSettingsModule extends LocusModule {
  const _ModSettingsModule(this.moduleId, {this.fieldKey = 'mod.flag'});

  final String moduleId;
  final String fieldKey;

  @override
  String get id => moduleId;

  @override
  ModuleLabelBuilder get nameBuilder => (_) => 'Demo Module';

  @override
  IconData get icon => LucideIcons.sparkles;

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerSettings(
      SettingsSchema(
        moduleId: id,
        fields: <SettingField>[
          SettingField(
            key: fieldKey,
            label: (_) => 'Demo Flag',
            kind: SettingKind.toggle,
            defaultValue: false,
          ),
        ],
      ),
    );
    ctx.registerCommand(
      AppCommand(
        id: '$id.run',
        labelBuilder: (_) => 'Run Demo Module',
        groupBuilder: (_) => 'Demo Module',
        callback: () async {},
      ),
      defaults: const <String>['Ctrl+Alt+D'],
    );
    ctx.registerViewType(
      ViewTypeContribution(
        kind: '$id-view',
        moduleId: id,
        labelBuilder: (_) => 'Demo View',
        builder: (_, _, _) => const SizedBox.shrink(),
      ),
    );
  }
}

Widget _wrapWithApp(Widget child) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  test('bundled plugin version comparison detects newer catalog versions', () {
    expect(BundledPlugins.compareVersions('1.0.0', '1.0.0'), 0);
    expect(BundledPlugins.compareVersions('1.1.0', '1.0.0'), greaterThan(0));
    expect(BundledPlugins.compareVersions('1.0.0', '1.1.0'), lessThan(0));
    expect(BundledPlugins.hasUpdate('flashcards-srs', '1.0.0'), isTrue);
    expect(BundledPlugins.hasUpdate('flashcards-srs', '1.1.0'), isFalse);
    expect(BundledPlugins.hasUpdate('law-linker', '1.0.0'), isFalse);
    expect(BundledPlugins.hasUpdate('unknown-plugin', '1.0.0'), isFalse);
    for (final meta in BundledPlugins.catalog) {
      expect(meta.version, isNotEmpty);
    }
  });

  testWidgets('MOD-1 module row exposes settings and command shortcut actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = WorkspaceController();
    addTearDown(controller.dispose);
    final registry = ModuleRegistry();
    await registry.load(const <LocusModule>[_ModSettingsModule('demo-mod')]);

    await tester.pumpWidget(
      _wrapWithApp(
        SettingsOverlay(
          controller: controller,
          registry: registry,
          onClose: () {},
          onOpenVault: () async {},
          onReloadVault: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Core plugins').last);
    await tester.pumpAndSettle();

    expect(find.text('1 commands · 1 views'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('module-settings-demo-mod')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('module-commands-demo-mod')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('module-settings-demo-mod')),
    );
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(dialog, findsOneWidget);
    expect(
      find.descendant(of: dialog, matching: find.text('Demo Flag')),
      findsOneWidget,
    );
    final flagSwitch = find.descendant(
      of: dialog,
      matching: find.byType(Switch),
    );
    expect(tester.widget<Switch>(flagSwitch).value, isFalse);
    await tester.tap(flagSwitch);
    await tester.pumpAndSettle();
    expect(registry.settings.getBool('mod.flag'), isTrue);
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Close')),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('module-commands-demo-mod')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Run Demo Module'), findsOneWidget);
    expect(find.text('Ctrl+Alt+D'), findsOneWidget);
    await tester.tap(find.text('Open in Hotkeys'));
    await tester.pumpAndSettle();
    expect(find.text('Run Demo Module'), findsOneWidget);
  });

  testWidgets('MOD-1 controller-managed module settings open the Files pane', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = WorkspaceController();
    addTearDown(controller.dispose);
    final registry = ModuleRegistry();
    await registry.load(
      const <LocusModule>[
        _ModSettingsModule('daily-notes', fieldKey: 'daily-notes.folder'),
      ],
    );

    await tester.pumpWidget(
      _wrapWithApp(
        SettingsOverlay(
          controller: controller,
          registry: registry,
          onClose: () {},
          onOpenVault: () async {},
          onReloadVault: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Core plugins').last);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('module-settings-daily-notes')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Daily notes folder'), findsOneWidget);
  });

  testWidgets('MOD-3 plugin manager exposes safe mode toggle and disables plugins', (
    tester,
  ) async {
    final controller = WorkspaceController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapWithApp(
        PluginManagerOverlay(controller: controller, onClose: () {}),
      ),
    );
    await tester.pumpAndSettle();

    final safePill = find.byKey(const ValueKey<String>('plugin-safe-mode'));
    expect(safePill, findsOneWidget);
    expect(find.text('Safe mode'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('plugin-auto-update')),
      findsOneWidget,
    );
    final safeSwitch = find.descendant(
      of: safePill,
      matching: find.byType(Switch),
    );
    expect(tester.widget<Switch>(safeSwitch).value, isFalse);
    await tester.tap(safeSwitch);
    await tester.pumpAndSettle();
    expect(controller.pluginSafeMode, isTrue);
    expect(find.text('Safe mode is on — community plugins are disabled.'), findsOneWidget);
  });

  test('MOD-3 safe mode disables enabled plugins and restores them', () async {
    final dir = Directory.systemTemp.createTempSync('locus_safemode_test_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File(p.join(dir.path, 'Note.md')).writeAsStringSync('# Note\n\nBody.\n');

    final controller = WorkspaceController(
      preferences: VaultPreferences(
        fileOverride: File(p.join(dir.path, '.prefs.json')),
      ),
    );
    addTearDown(controller.dispose);
    await controller.openVaultDirectory(dir.path);

    final installed = await BundledPlugins.installToVault(
      'law-linker',
      controller,
    );
    expect(installed, isNotNull);
    final enabled = await controller.setPluginEnabled(
      'law-linker',
      true,
      permissions: installed!.permissions,
    );
    expect(enabled!.enabled, isTrue);
    expect(enabled.loaded, isTrue);

    await controller.setPluginSafeMode(true);
    expect(controller.pluginSafeMode, isTrue);
    expect(controller.suspendedPluginIds, contains('law-linker'));
    var plugins = await controller.listPlugins();
    var law = plugins.firstWhere((p) => p.id == 'law-linker');
    expect(law.enabled, isFalse);
    expect(law.loaded, isFalse);

    // Persisted safe mode survives reopening the vault.
    final settingsFile = File(
      p.join(dir.path, '.locus', 'settings.json'),
    );
    expect(settingsFile.readAsStringSync(), contains('"pluginSafeMode": true'));

    await controller.setPluginSafeMode(false);
    expect(controller.pluginSafeMode, isFalse);
    plugins = await controller.listPlugins();
    law = plugins.firstWhere((p) => p.id == 'law-linker');
    expect(law.enabled, isTrue);
    expect(law.loaded, isTrue);

    await controller.setPluginAutoUpdateCheck(true);
    expect(controller.pluginAutoUpdateCheck, isTrue);
  });
}
