import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/app.dart';
import 'package:graphink/core/base_model.dart';
import 'package:graphink/core/canvas_model.dart';
import 'package:graphink/core/graphink_core.dart';
import 'package:graphink/state/workspace_controller.dart';
import 'package:graphink/theme/app_tokens.dart';
import 'package:graphink/theme/graphink_palette.dart';
import 'package:graphink/ui/base_view.dart';
import 'package:graphink/ui/canvas_board.dart';
import 'package:graphink/ui/mobile_markdown_gamepad.dart';
import 'package:graphink/vault/vault_preferences.dart';

void main() {
  setUpAll(() async {
    await GraphinkCore.ensureInitialized();
  });

  tearDown(() {
    AppTokens.setPalette(GraphinkPalette.neomodernDark);
  });

  group('CanvasDocument JSON Canvas 1.0', () {
    test('round-trips nodes and edges to .canvas file', () {
      final dir = Directory.systemTemp.createTempSync('graphink_canvas_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/Board.canvas');

      final doc = CanvasDocument(
        nodes: [
          CanvasNode(id: 'n1', type: 'text', x: 10, y: 20, text: 'Hello'),
          CanvasNode(id: 'n2', type: 'file', x: 300, y: 20, file: 'Note.md'),
        ],
        edges: [
          CanvasEdge(id: 'e1', fromNode: 'n1', toNode: 'n2', label: 'supports'),
        ],
      );
      doc.saveToFile(file);

      final loaded = CanvasDocument.loadFromFile(file);
      expect(loaded.nodes.length, 2);
      expect(loaded.edges.length, 1);
      expect(loaded.edges.first.label, 'supports');
      expect(loaded.nodes[1].file, 'Note.md');
    });
  });

  group('BaseConfig (.base)', () {
    test('filters notes by folder/tag and round-trips JSON', () {
      final dir = Directory.systemTemp.createTempSync('graphink_base_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/Vault.base');

      final cfg = BaseConfig(
        name: 'Hukuk Base',
        folderFilter: 'Hukuk',
        tagFilter: '#sinav',
        mode: BaseViewMode.kanban,
        groupBy: 'status',
      );
      cfg.saveToFile(file);

      final loaded = BaseConfig.loadFromFile(file);
      expect(loaded.name, 'Hukuk Base');
      expect(loaded.mode, BaseViewMode.kanban);
      expect(loaded.groupBy, 'status');
    });
  });

  group('Quick Capture, Math, Footnotes, Canvas, Bases & Gamepad UI', () {
    testWidgets('Quick Capture deep link creates note and renders math/footnotes', (
      tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('graphink_adv_');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/Formula.md').writeAsStringSync(
        '---\nstatus: active\n---\n# Formula\n\nMetin[^1]\n\n\$\$\n\\alpha + \\beta = \\sum x\n\$\$\n\n[^1]: Dipnot aciklamasi\n',
      );

      final prefs = VaultPreferences(
        fileOverride: File('${dir.path}/.prefs.json'),
      );
      final controller = WorkspaceController(preferences: prefs);
      await tester.runAsync(() => controller.openVaultDirectory(dir.path));

      // Quick Capture deep link creates a new note.
      await tester.runAsync(
        () => controller.handleDeepLink(
          Uri.parse('graphink://capture?title=CapturedNote&text=Hello+world'),
        ),
      );
      expect(
        controller.snapshot.notes.any((n) => n.title == 'CapturedNote'),
        isTrue,
      );

      await tester.runAsync(
        () => controller.openNoteByPath('Formula.md', openDrawer: true),
      );
      controller.setEditing(false);

      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        GraphinkApp(
          controller: controller,
          locale: const Locale('en'),
          enableAmbientMotion: false,
        ),
      );
      await tester.pumpAndSettle();

      // Math block prettified symbols & Footnotes section rendered.
      expect(find.textContaining('α + β = ∑ x'), findsOneWidget);
      expect(find.textContaining('Dipnot aciklamasi'), findsOneWidget);

      // Open Canvas tab via Ribbon button.
      await tester.tap(find.byTooltip('Canvas'));
      await tester.pumpAndSettle();
      expect(find.byType(CanvasBoardView), findsOneWidget);

      // Open Bases tab via Ribbon button and switch to Kanban.
      await tester.tap(find.byTooltip('Bases'));
      await tester.pumpAndSettle();
      expect(find.byType(BasesWorkspaceView), findsOneWidget);
      await tester.tap(find.text('Kanban'));
      await tester.pumpAndSettle();
      expect(find.text('active'), findsOneWidget);
    });

    testWidgets('MobileMarkdownGamepad toggles between format and gamepad mode', (
      tester,
    ) async {
      String? inserted;
      int moved = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MobileMarkdownGamepad(
              onInsertSnippet: (s, _) => inserted = s,
              onMoveCursor: ({int charDelta = 0, int lineDelta = 0}) =>
                  moved += charDelta,
              onIndent: (_) {},
            ),
          ),
        ),
      );
      await tester.tap(find.text('H1'));
      expect(inserted, '# ');

      // Switch to Gamepad D-pad mode.
      await tester.tap(find.byType(InkWell).first);
      await tester.pump();
      await tester.tap(find.byType(InkWell).at(2));
      expect(moved, 1);
    });
  });
}
