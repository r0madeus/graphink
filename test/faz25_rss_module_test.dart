import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/commands.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/core/module.dart';
import 'package:graphink/core/rss/rss.dart';
import 'package:graphink/core/settings.dart';
import 'package:graphink/l10n/app_localizations.dart';
import 'package:graphink/modules/builtin_modules.dart';
import 'package:graphink/modules/rss_module.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/theme/app_theme.dart';
import 'package:graphink/ui/rss_reader_view.dart';
import 'package:graphink/ui/workspace/workspace_components.dart';
import 'package:graphink/vault/vault_preferences.dart';

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  test(
    'RssReaderModule registers Ribbon, Commands, StatusBar, Settings, ViewType and cleans up cleanly via LIFO',
    () async {
      final controller = WorkspaceController();
      var openedCount = 0;
      final actions = ModuleShellActions(
        newNoteDialog: () async {},
        pickVaultFolder: () async {},
        checkForUpdates: () async {},
        openRssReader: () => openedCount++,
      );

      final registry = ModuleRegistry(
        commands: CommandRegistry(),
        keybindings: KeybindingService(),
        settings: SettingsStore(),
      );

      await registry.load(<GraphinkModule>[
        RssReaderModule(controller, actions),
      ]);

      expect(registry.isEnabled('rss-reader'), isTrue);
      expect(
        registry.ribbonActions.any((r) => r.id == 'module.rss'),
        isTrue,
      );
      expect(registry.commands.byId('rss.open'), isNotNull);
      expect(registry.commands.byId('rss.refreshAll'), isNotNull);
      expect(
        registry.statusBarItems.any((s) => s.id == 'module.rss.unread'),
        isTrue,
      );
      expect(registry.settingsSchemas['rss-reader'], isNotNull);
      expect(registry.settingsSchemas['rss-reader']!.fields, hasLength(4));
      expect(registry.viewType('rss'), isNotNull);

      // Executing command invokes shell open callback.
      await registry.commands.byId('rss.open')!.callback!();
      expect(openedCount, 1);

      // Disabling removes every contribution via LIFO CleanupStack.
      await registry.setEnabled('rss-reader', false);
      expect(registry.isEnabled('rss-reader'), isFalse);
      expect(
        registry.ribbonActions.any((r) => r.id == 'module.rss'),
        isFalse,
      );
      expect(registry.commands.byId('rss.open'), isNull);
      expect(registry.commands.byId('rss.refreshAll'), isNull);
      expect(
        registry.statusBarItems.any((s) => s.id == 'module.rss.unread'),
        isFalse,
      );
      expect(registry.settingsSchemas['rss-reader'], isNull);
      expect(registry.viewType('rss'), isNull);

      controller.dispose();
    },
  );

  testWidgets(
    'RssReaderModule renders Ribbon action, StatusBar item, and ViewType(rss) and disappears when disabled',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final tempVault = Directory.systemTemp.createTempSync(
        'graphink_rss_shell_',
      );
      addTearDown(() {
        if (tempVault.existsSync()) {
          tempVault.deleteSync(recursive: true);
        }
      });

      File('${tempVault.path}/Welcome.md').writeAsStringSync('# Welcome\n');
      await tester.runAsync(() async {
        final store = RssStore(vaultPath: tempVault.path, deviceId: 'shell');
        final feed = RssFeed(
          id: 'feed-shell',
          title: 'Shell Feed',
          url: 'https://shell.test/rss',
        );
        await store.saveFeeds(<RssFeed>[feed]);
        await store.saveFeedItems(feed.id, <RssItem>[
          RssItem(
            id: 'item-shell-1',
            feedId: feed.id,
            title: 'Shell RSS Article',
            contentHtml: '<p>Hello from modular RSS</p>',
          ),
        ]);
      });

      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File('${tempVault.path}/.prefs.json'),
        ),
      );
      addTearDown(controller.dispose);
      await tester.runAsync(() => controller.openVaultDirectory(tempVault.path));

      var rssOpened = false;
      final registry = ModuleRegistry(
        commands: CommandRegistry(),
        keybindings: KeybindingService(),
        settings: SettingsStore(),
      );
      addTearDown(() async => registry.unloadAll());

      await tester.runAsync(() async {
        await registry.load(<GraphinkModule>[
          RssReaderModule(
            controller,
            ModuleShellActions(
              newNoteDialog: () async {},
              pickVaultFolder: () async {},
              checkForUpdates: () async {},
              openRssReader: () => rssOpened = true,
            ),
          ),
        ]);
      });

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: ListenableBuilder(
                listenable: registry,
                builder: (context, _) {
                  final l10n = AppLocalizations.of(context)!;
                  final rssView = registry.viewType('rss');
                  return Column(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            WorkspaceRibbon(
                              l10n: l10n,
                              leftSidebarVisible: true,
                              rightSidebarVisible: false,
                              extraActions: registry.ribbonActions,
                              onToggleLeft: () {},
                              onToggleRight: () {},
                              onFiles: () {},
                              onSearch: () {},
                              onBookmarks: () {},
                              onGraph: () {},
                              onRelationQuery: () {},
                              onQuickSwitcher: () {},
                              onCommandPalette: () {},
                              onSettings: () {},
                              onPlugins: () {},
                            ),
                            Expanded(
                              child: rssView != null
                                  ? rssView.builder(context, l10n, null)
                                  : const Text('RSS Disabled'),
                            ),
                          ],
                        ),
                      ),
                      WorkspaceStatusBar(
                        l10n: l10n,
                        vaultLabel: 'Vault',
                        noteLabel: 'Welcome',
                        backlinks: 0,
                        words: 1,
                        modeLabel: 'Reading',
                        extraItems: registry.statusBarItems,
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 160));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      // Enabled state: Ribbon, StatusBar, and RssReaderView with article visible.
      final rssRibbon = find.byTooltip('RSS Reader');
      expect(rssRibbon, findsWidgets);
      expect(find.byType(RssReaderView), findsOneWidget);
      expect(find.text('Shell RSS Article'), findsOneWidget);

      await tester.tap(rssRibbon.first);
      await tester.pump();
      expect(rssOpened, isTrue);

      // Disabling module removes Ribbon, StatusBar, and ViewType live.
      await tester.runAsync(() => registry.setEnabled('rss-reader', false));
      await tester.pump();
      expect(find.byTooltip('RSS Reader'), findsNothing);
      expect(find.byType(RssReaderView), findsNothing);
      expect(find.text('RSS Disabled'), findsOneWidget);
    },
  );
}
