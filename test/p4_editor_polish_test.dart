import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  testWidgets(
    'P4: foldable callouts, syntax-highlighted code blocks, inline backlinks, heading jump and image attachment insert',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('locus_p4_');
      addTearDown(() async {
        // The vault watcher may still flush a sidecar write right after the
        // widget tree is disposed; retry briefly instead of flaking on a
        // non-empty directory.
        for (var attempt = 0; attempt < 20; attempt++) {
          try {
            if (dir.existsSync()) dir.deleteSync(recursive: true);
            return;
          } catch (_) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        }
      });

      File(
        p.join(dir.path, 'Source.md'),
      ).writeAsStringSync('# Source\n\nReferences [[Target#Section Two]].\n');
      File(p.join(dir.path, 'Target.md')).writeAsStringSync('''# Target

> [!note]- Hidden Details
> Secret callout body

> [!tip]+ Open Tip
> Visible tip body

```dart
// sample comment
final count = 42;
const msg = "hello";
```

## Section Two

Line inside section two.
''');
      final sampleImg = File(p.join(dir.path, 'sample.png'));
      sampleImg.writeAsBytesSync(<int>[137, 80, 78, 71]);

      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(dir.path, 'prefs.json')),
        ),
      );
      addTearDown(controller.dispose);

      await tester.runAsync(() async {
        await controller.openVaultDirectory(dir.path);
        await controller.openNoteByPath('Target.md', openDrawer: true);
        controller.setEditing(false);
      });

      final drawerKey = GlobalKey<NoteDrawerState>();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => NoteDrawer(
                key: drawerKey,
                controller: controller,
                width: 640,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Foldable callouts: `-` starts collapsed, `+` starts expanded.
      expect(find.text('Hidden Details'), findsOneWidget);
      expect(find.textContaining('Secret callout body'), findsNothing);
      expect(find.text('Open Tip'), findsOneWidget);
      expect(find.textContaining('Visible tip body'), findsOneWidget);

      await tester.tap(find.text('Hidden Details'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Secret callout body'), findsOneWidget);

      await tester.tap(find.text('Open Tip'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Visible tip body'), findsNothing);

      // 2. Code block syntax highlighting uses SelectableText.rich with colored spans.
      final codeText = tester
          .widgetList<SelectableText>(find.byType(SelectableText))
          .firstWhere((w) => (w.textSpan?.children?.length ?? 0) > 1);
      final children = codeText.textSpan!.children!;
      expect(children.length, greaterThan(4));

      // 3. Inline backlinks footer shows Source linking to Target.
      expect(find.text('Backlinks (1)'), findsOneWidget);
      expect(find.text('Source'), findsOneWidget);

      // 4. Heading jump in edit mode places selection at "## Section Two".
      controller.setEditing(true);
      await tester.pumpAndSettle();
      controller.requestJumpToHeading('Section Two');
      await tester.pumpAndSettle();
      expect(controller.pendingJumpHeading, isNull);

      // 5. Image attachment import copies file to attachments/ and embeds ![[attachments/sample.png]].
      bool inserted = false;
      await tester.runAsync(() async {
        inserted = await drawerKey.currentState!.insertImageFromPath(
          sampleImg.path,
        );
      });
      expect(inserted, isTrue);
      expect(
        File(p.join(dir.path, 'attachments', 'sample.png')).existsSync(),
        isTrue,
      );
      expect(
        controller.selectedNode?.note?.rawContent,
        contains('![[attachments/sample.png]]'),
      );
    },
  );
}
