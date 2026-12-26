import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/core/module.dart';
import 'package:graphink/core/workspace_v2.dart';
import 'package:graphink/l10n/app_localizations.dart';
import 'package:graphink/state/note_tab_state.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/state/workspace_session.dart';
import 'package:graphink/ui/note_drawer.dart';
import 'package:graphink/ui/workspace/workspace_components.dart';
import 'package:graphink/ui/workspace/workspace_sidebars.dart';
import 'package:graphink/vault/vault_preferences.dart';
import 'package:livemd_flutter/livemd_flutter.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

class _TestUiModule extends GraphinkModule {
  const _TestUiModule();

  @override
  String get id => 'test.ui-mod';

  @override
  ModuleLabelBuilder get nameBuilder => (_) => 'Test UI Module';

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerRibbonAction(
      RibbonActionContribution(
        id: 'test.ribbon',
        moduleId: id,
        icon: LucideIcons.sparkles,
        tooltipBuilder: (_) => 'Custom Ribbon',
        onTap: () {},
      ),
    );
    ctx.registerSidebarPanel(
      SidebarPanelContribution(
        id: 'test.left',
        moduleId: id,
        side: SidebarSide.left,
        icon: LucideIcons.compass,
        labelBuilder: (_) => 'Custom Left',
        builder: (_, _) => const Text('Left Panel Body'),
      ),
    );
    ctx.registerSidebarPanel(
      SidebarPanelContribution(
        id: 'test.right',
        moduleId: id,
        side: SidebarSide.right,
        icon: LucideIcons.sparkles,
        labelBuilder: (_) => 'Custom Right',
        builder: (_, _) => const Text('Right Panel Body'),
      ),
    );
    ctx.registerViewType(
      ViewTypeContribution(
        kind: 'custom-board',
        moduleId: id,
        labelBuilder: (_) => 'Custom Board',
        builder: (_, _, _) => const Text('Custom Board View'),
      ),
    );
    ctx.registerStatusBarItem(
      StatusBarItemContribution(
        id: 'test.status',
        moduleId: id,
        textBuilder: (_) => 'SYNC OK',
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

Future<({Directory dir, WorkspaceController controller})> _openTempDiskVault(
  WidgetTester tester,
  Map<String, String> files,
) async {
  final dir = Directory.systemTemp.createTempSync('graphink_p2_');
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
      fileOverride: File(p.join(dir.path, 'prefs.json')),
    ),
  );
  addTearDown(controller.dispose);
  await tester.runAsync(() async {
    await controller.openVaultDirectory(dir.path);
  });
  return (dir: dir, controller: controller);
}

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  test(
    'Phase C: ModuleContext registers 4 UI contribution points and cleans them up on disable',
    () async {
      final registry = ModuleRegistry();
      await registry.load(const [_TestUiModule()]);

      expect(registry.ribbonActions.length, 1);
      expect(registry.sidebarPanelsFor(SidebarSide.left).length, 1);
      expect(registry.sidebarPanelsFor(SidebarSide.right).length, 1);
      expect(registry.viewType('custom-board'), isNotNull);
      expect(registry.statusBarItems.length, 1);

      await registry.setEnabled('test.ui-mod', false);
      expect(registry.ribbonActions, isEmpty);
      expect(registry.sidebarPanelsFor(SidebarSide.left), isEmpty);
      expect(registry.sidebarPanelsFor(SidebarSide.right), isEmpty);
      expect(registry.viewType('custom-board'), isNull);
      expect(registry.statusBarItems, isEmpty);
    },
  );

  testWidgets(
    'Phase C: Ribbon, StatusBar and Sidebars render contributed items and hide disabled core modules',
    (tester) async {
      final registry = ModuleRegistry();
      await registry.load(const [_TestUiModule()]);
      final vault = await _openTempDiskVault(tester, {
        'Alpha.md': '# Alpha\n\nBody.\n',
      });
      final session = WorkspaceSession();
      addTearDown(session.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          Builder(
            builder: (context) {
              final l10n = AppLocalizations.of(context)!;
              return Column(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        WorkspaceRibbon(
                          l10n: l10n,
                          leftSidebarVisible: true,
                          rightSidebarVisible: true,
                          isModuleEnabled: (id) => id != 'graph',
                          extraActions: registry.ribbonActions,
                          onToggleLeft: () {},
                          onToggleRight: () {},
                          onFiles: () {},
                          onSearch: () {},
                          onBookmarks: () {},
                          onQuickSwitcher: () {},
                          onCommandPalette: () {},
                          onGraph: () {},
                          onRelationQuery: () {},
                          onSettings: () {},
                          onPlugins: () {},
                        ),
                        SizedBox(
                          width: 240,
                          child: WorkspaceRightSidebar(
                            controller: vault.controller,
                            session: session,
                            l10n: l10n,
                            extraPanels: registry.sidebarPanelsFor(
                              SidebarSide.right,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  WorkspaceStatusBar(
                    l10n: l10n,
                    vaultLabel: 'Vault',
                    noteLabel: 'Alpha',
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
      );
      await tester.pumpAndSettle();

      // Disabled core module ('graph') button is hidden from ribbon.
      expect(find.byIcon(LucideIcons.network), findsNothing);
      // Contributed ribbon action and status bar item are visible.
      expect(find.byTooltip('Custom Ribbon'), findsOneWidget);
      expect(find.text('SYNC OK'), findsOneWidget);
      // Tapping contributed right sidebar panel renders its body.
      await tester.tap(find.byTooltip('Custom Right'));
      await tester.pumpAndSettle();
      expect(find.text('Right Panel Body'), findsOneWidget);
    },
  );

  testWidgets(
    'Phase C: NoteDrawer preserves Live/Source mode per tab via NoteTabStateStore',
    (tester) async {
      final vault = await _openTempDiskVault(tester, {
        'One.md': '# One\n\nBody one.\n',
        'Two.md': '# Two\n\nBody two.\n',
      });
      final controller = vault.controller;
      final store = NoteTabStateStore();
      final oneId = controller.snapshot.notes
          .firstWhere((n) => n.relativePath == 'One.md')
          .id;
      final twoId = controller.snapshot.notes
          .firstWhere((n) => n.relativePath == 'Two.md')
          .id;

      controller.selectNode(oneId, openDrawer: true);
      controller.setEditing(true);
      final drawerKey = GlobalKey<NoteDrawerState>();
      var activeTabId = 'tab-one';

      await tester.pumpWidget(
        _wrapWithApp(
          StatefulBuilder(
            builder: (context, setState) => AnimatedBuilder(
              animation: controller,
              builder: (context, _) => NoteDrawer(
                key: drawerKey,
                controller: controller,
                width: 520,
                tabId: activeTabId,
                tabStateStore: store,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch Tab One to Source mode.
      expect(find.byType(LiveMarkdownEditor), findsOneWidget);
      drawerKey.currentState!.toolbarToggleMode();
      await tester.pumpAndSettle();
      expect(find.byType(LiveMarkdownEditor), findsNothing);

      // Switch to Tab Two (should stay in Live mode, its default).
      activeTabId = 'tab-two';
      controller.selectNode(twoId, openDrawer: true);
      controller.setEditing(true);
      await tester.pumpWidget(
        _wrapWithApp(
          AnimatedBuilder(
            animation: controller,
            builder: (context, _) => NoteDrawer(
              key: drawerKey,
              controller: controller,
              width: 520,
              tabId: activeTabId,
              tabStateStore: store,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch back to Tab One: Source mode must be restored from NoteTabStateStore.
      activeTabId = 'tab-one';
      controller.selectNode(oneId, openDrawer: true);
      controller.setEditing(true);
      await tester.pumpWidget(
        _wrapWithApp(
          AnimatedBuilder(
            animation: controller,
            builder: (context, _) => NoteDrawer(
              key: drawerKey,
              controller: controller,
              width: 520,
              tabId: activeTabId,
              tabStateStore: store,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LiveMarkdownEditor), findsNothing);
      expect(store.get('tab-one')?.liveMode, isFalse);
    },
  );

  testWidgets(
    'Phase C: Right sidebar Tags and Outgoing panels load from Rust index APIs on disk vaults',
    (tester) async {
      final vault = await _openTempDiskVault(tester, {
        'Source.md': '''---
title: Source
tags: [hukuk, anayasa]
---
# Source

See [[Target]] for details.
''',
        'Target.md': '# Target\n\nDetails.\n',
      });
      final controller = vault.controller;
      final session = WorkspaceSession();
      addTearDown(session.dispose);
      final sourceId = controller.snapshot.notes
          .firstWhere((n) => n.relativePath == 'Source.md')
          .id;
      controller.selectNode(sourceId, openDrawer: true);
      session.setRightPanel(WorkspaceRightPanel.outgoing);

      await tester.runAsync(() async {
        await tester.pumpWidget(
          _wrapWithApp(
            Builder(
              builder: (context) => SizedBox(
                width: 280,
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
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(find.text('Target'), findsOneWidget);

      session.setRightPanel(WorkspaceRightPanel.tags);
      await tester.runAsync(() async {
        await tester.pumpWidget(
          _wrapWithApp(
            Builder(
              builder: (context) => SizedBox(
                width: 280,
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
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(find.text('#hukuk'), findsOneWidget);
      expect(find.text('#anayasa'), findsOneWidget);
    },
  );
}
