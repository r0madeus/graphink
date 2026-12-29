import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/base_model.dart';
import 'package:locus/core/canvas_model.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/module.dart';
import 'package:locus/core/settings.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/base_view.dart';
import 'package:locus/ui/canvas_board.dart';
import 'package:locus/ui/mobile_markdown_gamepad.dart';
import 'package:locus/ui/quick_notes_board.dart';
import 'package:locus/ui/relation_query.dart';
import 'package:locus/ui/responsive_utils.dart';
import 'package:locus/ui/settings_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

Widget _wrapTest(Widget child, {Locale locale = const Locale('en')}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

class _TestSchemaModule extends LocusModule {
  @override
  String get id => 'test-mod';

  @override
  String Function(AppLocalizations l10n) get nameBuilder => (_) => 'Test Mod';

  @override
  Future<void> enable(ModuleContext ctx) async {
    ctx.registerSettings(
      SettingsSchema(
        moduleId: id,
        fields: [
          SettingField(
            key: 'test-mod.flag',
            label: (_) => 'Reactive Schema Flag',
            kind: SettingKind.toggle,
            defaultValue: false,
          ),
        ],
      ),
    );
  }
}

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('Phases 5-8 UI/UX Regression Suite', () {
    test('Phase 7: CanvasDocument preserves unknown Obsidian JSON Canvas fields', () {
      const raw = '''
{
  "metadata": {"version": 1},
  "nodes": [
    {
      "id": "n1",
      "type": "link",
      "x": 10,
      "y": 20,
      "width": 200,
      "height": 100,
      "url": "https://obsidian.md",
      "background": "cover.png"
    }
  ],
  "edges": [
    {
      "id": "e1",
      "fromNode": "n1",
      "toNode": "n1",
      "fromSide": "right",
      "toSide": "left",
      "toEnd": "arrow"
    }
  ]
}
''';
      final doc = CanvasDocument.fromJsonString(raw);
      final roundTripped = CanvasDocument.fromJsonString(doc.toJsonString());

      expect(roundTripped.extra['metadata'], {'version': 1});
      expect(roundTripped.nodes.single.extra['url'], 'https://obsidian.md');
      expect(roundTripped.nodes.single.extra['background'], 'cover.png');
      expect(roundTripped.edges.single.extra['fromSide'], 'right');
      expect(roundTripped.edges.single.extra['toSide'], 'left');
      expect(roundTripped.edges.single.extra['toEnd'], 'arrow');
    });

    testWidgets('Phase 7: CanvasBoardView reloads on didUpdateWidget tab switch', (
      WidgetTester tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('locus_test_');
      addTearDown(() => dir.delete(recursive: true));

      CanvasDocument(
        nodes: [
          CanvasNode(id: 'a', type: 'text', x: 0, y: 0, text: 'Alpha Canvas Card'),
        ],
      ).saveToFile(File(p.join(dir.path, 'A.canvas')));
      CanvasDocument(
        nodes: [
          CanvasNode(id: 'b', type: 'text', x: 0, y: 0, text: 'Beta Canvas Card'),
        ],
      ).saveToFile(File(p.join(dir.path, 'B.canvas')));

      final controller = WorkspaceController();
      addTearDown(controller.dispose);
      await tester.runAsync(() => controller.openVaultDirectory(dir.path));

      await tester.pumpWidget(
        _wrapTest(
          CanvasBoardView(controller: controller, canvasRelativePath: 'A.canvas'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Alpha Canvas Card'), findsOneWidget);

      await tester.pumpWidget(
        _wrapTest(
          CanvasBoardView(controller: controller, canvasRelativePath: 'B.canvas'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Beta Canvas Card'), findsOneWidget);
      expect(find.textContaining('Alpha Canvas Card'), findsNothing);
    });

    testWidgets('Phase 7: BasesWorkspaceView reloads on didUpdateWidget tab switch', (
      WidgetTester tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('locus_base_switch_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      BaseConfig(name: 'First Base').saveToFile(File(p.join(dir.path, 'A.base')));
      BaseConfig(name: 'Second Base').saveToFile(File(p.join(dir.path, 'B.base')));

      final controller = WorkspaceController();
      addTearDown(controller.dispose);
      await tester.runAsync(() => controller.openVaultDirectory(dir.path));

      await tester.pumpWidget(
        _wrapTest(
          BasesWorkspaceView(controller: controller, baseRelativePath: 'A.base'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('First Base'), findsOneWidget);

      await tester.pumpWidget(
        _wrapTest(
          BasesWorkspaceView(controller: controller, baseRelativePath: 'B.base'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Second Base'), findsOneWidget);
    });

    testWidgets('Phase 5: RelationQueryOverlay filters by Turkish relation label and shows condition', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapTest(
          RelationQueryOverlay(
            controller: controller,
            embedded: true,
            onClose: () {},
          ),
          locale: const Locale('tr'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'istisna');
      await tester.pumpAndSettle();

      expect(find.textContaining('core rights'), findsWidgets);
    });

    testWidgets('Phase 6: MobileMarkdownGamepad calls wrapSelection and toggleLinePrefix', (
      WidgetTester tester,
    ) async {
      String? wrappedPrefix;
      String? toggledLinePrefix;

      await tester.pumpWidget(
        _wrapTest(
          MobileMarkdownGamepad(
            onInsertSnippet: (_, _) {},
            onWrapSelection: (prefix, [suffix]) => wrappedPrefix = prefix,
            onToggleLinePrefix: (prefix) => toggledLinePrefix = prefix,
            onMoveCursor: ({int charDelta = 0, int lineDelta = 0}) {},
            onIndent: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(LucideIcons.bold));
      await tester.pump();
      expect(wrappedPrefix, '**');

      await tester.tap(find.text('H1'));
      await tester.pump();
      expect(toggledLinePrefix, '# ');
    });

    testWidgets('Phase 6: Large Android tablet (>= 960px) uses desktop shell with touch targets', (
      WidgetTester tester,
    ) async {
      bool? mobileShell;
      bool? touchLayout;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(1024, 768)),
          child: Theme(
            data: ThemeData(platform: TargetPlatform.android),
            child: Builder(
              builder: (context) {
                mobileShell = isMobileShellLayout(context);
                touchLayout = isTouchLayout(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      expect(mobileShell, isFalse);
      expect(touchLayout, isTrue);
    });

    testWidgets('Phase 7: QuickNotesBoardView keeps user on board after creating note', (
      WidgetTester tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('locus_quick_notes_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      final controller = WorkspaceController();
      addTearDown(controller.dispose);
      await tester.runAsync(() => controller.openVaultDirectory(dir.path));
      controller.setDrawerOpen(false);

      await tester.pumpWidget(
        _wrapTest(
          QuickNotesBoardView(
            controller: controller,
            onOpenNote: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Expand composer and save a note.
      await tester.tap(find.text('Take a note...'));
      await tester.pumpAndSettle();
      final bodyField = find.byType(TextField).last;
      await tester.enterText(bodyField, 'Buy coffee beans');
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();

      expect(controller.isDrawerOpen, isFalse);
      expect(
        controller.snapshot.notes.any((n) => n.body.contains('Buy coffee beans')),
        isTrue,
      );
    });

    testWidgets('Phase 5: SettingsOverlay updates Core Plugin schema toggle immediately', (
      WidgetTester tester,
    ) async {
      final controller = WorkspaceController();
      addTearDown(controller.dispose);
      final registry = ModuleRegistry();
      await registry.load(<LocusModule>[_TestSchemaModule()]);

      await tester.pumpWidget(
        _wrapTest(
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

      // Search directly by schema field label.
      await tester.enterText(find.byType(TextField).first, 'Reactive Schema Flag');
      await tester.pumpAndSettle();

      expect(find.text('Reactive Schema Flag'), findsWidgets);
      final sw = find.byType(Switch).first;
      expect(tester.widget<Switch>(sw).value, isFalse);

      await tester.tap(sw);
      await tester.pumpAndSettle();
      expect(registry.settings.getBool('test-mod.flag'), isTrue);
      expect(tester.widget<Switch>(sw).value, isTrue);
    });
  });
}
