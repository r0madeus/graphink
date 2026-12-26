import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/core/commands.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/core/module.dart';
import 'package:graphink/core/workspace_v2.dart';
import 'package:graphink/l10n/app_localizations.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/state/workspace_session.dart';
import 'package:graphink/ui/note_drawer.dart';
import 'package:graphink/ui/palette_overlay.dart';
import 'package:graphink/ui/settings_screen.dart';
import 'package:graphink/ui/workspace/workspace_sidebars.dart';
import 'package:graphink/vault/vault_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

Future<({Directory dir, WorkspaceController controller})> _openTempDiskVault(
  WidgetTester tester,
  Map<String, String> files,
) async {
  final dir = Directory.systemTemp.createTempSync('graphink_p1_');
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

Widget _wrapWithApp(Widget child) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  testWidgets(
    'P1-Settings: searches inside setting labels and hotkeys and adapts to narrow width',
    (tester) async {
      tester.view.physicalSize = const Size(380, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final vault = await _openTempDiskVault(tester, {
        'Alpha.md': '# Alpha\n\nBody.\n',
      });
      final registry = ModuleRegistry();
      registry.commands.register(
        AppCommand(
          id: 'app.quick-switcher',
          labelBuilder: (l10n) => l10n.quickSwitcherTitle,
          callback: () async {},
        ),
      );

      await tester.pumpWidget(
        _wrapWithApp(
          Center(
            child: SettingsOverlay(
              controller: vault.controller,
              registry: registry,
              onClose: () {},
              onOpenVault: () async {},
              onReloadVault: () async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Search for a setting label inside Appearance ("Font size").
      await tester.enterText(find.byType(TextField).first, 'Font size');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ListView),
          matching: find.text('Font size'),
        ),
        findsOneWidget,
      );

      // Search for a hotkey command name ("Quick switcher").
      await tester.enterText(find.byType(TextField).first, 'Quick switcher');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ListView),
          matching: find.text('Quick switcher'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'P1-Bookmarks: displays saved searches alongside bookmarked notes',
    (tester) async {
      final vault = await _openTempDiskVault(tester, {
        'Alpha.md': '# Alpha\n\nBody.\n',
      });
      await tester.runAsync(() async {
        await vault.controller.toggleBookmark('Alpha.md');
        await vault.controller.saveSearch('task-todo:call');
      });

      await tester.pumpWidget(
        _wrapWithApp(
          Builder(
            builder: (context) => SizedBox(
              width: 280,
              height: 500,
              child: WorkspaceBookmarksSidebar(
                controller: vault.controller,
                l10n: AppLocalizations.of(context)!,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('task-todo:call'), findsOneWidget);
    },
  );

  testWidgets(
    'P1-Outline: ignores headings inside fenced code blocks and allows tapping headings',
    (tester) async {
      final vault = await _openTempDiskVault(tester, {
        'CodeNote.md': '''# Real Title

```python
# Not a heading comment
## Also not a heading
```

## Second Section
''',
      });
      final controller = vault.controller;
      final session = WorkspaceSession();
      addTearDown(session.dispose);
      final noteId = controller.snapshot.notes.single.id;
      controller.selectNode(noteId, openDrawer: false);
      session.setRightPanel(WorkspaceRightPanel.outline);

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
      await tester.pumpAndSettle();

      expect(find.text('Real Title'), findsOneWidget);
      expect(find.text('Second Section'), findsOneWidget);
      expect(find.text('Not a heading comment'), findsNothing);
      expect(find.text('Also not a heading'), findsNothing);

      await tester.tap(find.text('Second Section'));
      await tester.pumpAndSettle();
      expect(controller.isDrawerOpen, isTrue);
    },
  );

  testWidgets(
    'P1-Palette: header X closes overlay and ArrowRight mid-text does not open submenu',
    (tester) async {
      var closed = false;
      await tester.pumpWidget(
        _wrapWithApp(
          PaletteOverlay(
            title: 'Test Palette',
            hint: 'Search...',
            emptyLabel: 'Empty',
            onClose: () => closed = true,
            load: (_) => [
              PaletteEntry(
                id: 'item1',
                title: 'Alpha Note',
                submenu: [
                  PaletteEntry(
                    id: 'sub1',
                    title: 'Submenu Action',
                    onSelect: () {},
                  ),
                ],
                onSelect: () {},
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Place cursor in the middle of query text and press ArrowRight.
      await tester.enterText(find.byType(TextField), 'Alpha');
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField));
      field.controller!.selection = const TextSelection.collapsed(offset: 2);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(find.text('Submenu Action'), findsNothing);

      // Tap the header X icon to close the palette.
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pump();
      expect(closed, isTrue);
    },
  );

  testWidgets(
    'P1-Reading: task checkbox toggle preserves frontmatter and updates exact line',
    (tester) async {
      final vault = await _openTempDiskVault(tester, {
        'Tasks.md': '''---
title: Tasks
tags: [work]
---
# Tasks

- [ ] First task
- [ ] Second task
''',
      });
      final controller = vault.controller;
      final noteId = controller.snapshot.notes.single.id;
      controller.selectNode(noteId, openDrawer: true);
      controller.setEditing(false);

      await tester.pumpWidget(
        _wrapWithApp(
          AnimatedBuilder(
            animation: controller,
            builder: (context, _) => NoteDrawer(
              controller: controller,
              width: 520,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap the second unchecked task checkbox via its stable ValueKey.
      final secondCheckbox = find.byKey(const ValueKey<String>('reading-task-3'));
      expect(secondCheckbox, findsOneWidget);
      await tester.tap(secondCheckbox);
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        final content = File(
          p.join(vault.dir.path, 'Tasks.md'),
        ).readAsStringSync();
        if (content.contains('- [x] Second task')) break;
      }

      final updated = File(
        p.join(vault.dir.path, 'Tasks.md'),
      ).readAsStringSync();
      expect(updated, contains('title: Tasks'));
      expect(updated, contains('- [ ] First task'));
      expect(updated, contains('- [x] Second task'));
    },
  );
}
