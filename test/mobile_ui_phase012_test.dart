import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livemd_flutter/livemd_flutter.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/graph_viewport_fit.dart';
import 'package:locus/ui/mobile_markdown_gamepad.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('GraphViewportFit', () {
    test('mobile fit centers the connected cluster inside the viewport', () {
      final cluster = <Offset>[
        const Offset(-120, -80),
        const Offset(160, -40),
        const Offset(0, 140),
        const Offset(-40, 40),
      ];
      const viewport = Size(360, 700);
      final fit = GraphViewportFit.compute(
        positions: cluster,
        viewport: viewport,
        minScale: 0.22,
        screenPadding: 28,
      );
      expect(fit.scale, greaterThan(0.22));
      final mapped = cluster.map((pos) => pos * fit.scale + fit.translation);
      for (final point in mapped) {
        expect(point.dx, inInclusiveRange(28, viewport.width - 28));
        expect(point.dy, inInclusiveRange(28, viewport.height - 28));
      }
      // Bounding box center lands on the viewport center.
      final xs = mapped.map((o) => o.dx);
      final ys = mapped.map((o) => o.dy);
      expect(
        (xs.reduce((a, b) => a < b ? a : b) +
                xs.reduce((a, b) => a > b ? a : b)) /
            2,
        closeTo(viewport.width / 2, 0.01),
      );
      expect(
        (ys.reduce((a, b) => a < b ? a : b) +
                ys.reduce((a, b) => a > b ? a : b)) /
            2,
        closeTo(viewport.height / 2, 0.01),
      );
    });

    test('isolated far nodes no longer shrink the connected cluster', () {
      const cluster = [Offset(-80, -40), Offset(80, 40)];
      const isolates = [Offset(-4000, 0), Offset(4000, 0)];
      const viewport = Size(360, 700);
      final all = GraphViewportFit.compute(
        positions: [...cluster, ...isolates],
        viewport: viewport,
        minScale: 0.22,
        screenPadding: 28,
      );
      final connected = GraphViewportFit.compute(
        positions: cluster,
        viewport: viewport,
        minScale: 0.22,
        screenPadding: 28,
      );
      expect(all.scale, closeTo(0.22, 0.001));
      expect(connected.scale, greaterThan(all.scale * 2));
    });
  });

  testWidgets(
    'phone note header uses Obsidian icons and keeps the title in the document',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('locus_mob_header_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final folder = Directory(p.join(dir.path, '40 Arşiv'))
        ..createSync(recursive: true);
      File(p.join(folder.path, 'Düşünme İskeleti.md'))
          .writeAsStringSync('# Düşünme İskeleti\n\nGövde metni.\n');
      final prefs = VaultPreferences(
        fileOverride: File(p.join(dir.path, '.prefs.json')),
      );
      final controller = WorkspaceController(preferences: prefs);
      addTearDown(controller.dispose);
      await tester.runAsync(() => controller.openVaultDirectory(dir.path));
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        LocusApp(
          controller: controller,
          locale: const Locale('tr'),
          enableAmbientMotion: false,
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await controller.openNoteByPath(
          '40 Arşiv/Düşünme İskeleti.md',
          openDrawer: true,
        );
        controller.setEditing(false);
      });
      await tester.pumpAndSettle();
      expect(find.byType(NoteDrawer), findsOneWidget);
      // Obsidian-style top bar: left drawer, overflow menu, right sidebar.
      expect(find.byKey(const ValueKey('mobile-header-left')), findsOneWidget);
      expect(find.byKey(const ValueKey('mobile-header-more')), findsOneWidget);
      expect(find.byKey(const ValueKey('mobile-header-right')), findsOneWidget);
      // No breadcrumb/title clutter in the header.
      expect(
        find.byKey(const ValueKey('mobile-header-breadcrumb')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('mobile-header-title')), findsNothing);
      // The duplicate external title is suppressed when the body starts with
      // its own H1; the title appears once in the document.
      expect(find.byKey(const ValueKey('note-reader-title')), findsNothing);
      expect(
        find.descendant(
          of: find.byType(NoteDrawer),
          matching: find.text('Düşünme İskeleti'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('live preview renders list rows with a hanging indent', (
    tester,
  ) async {
    const longText =
        'Giriş paragrafı.\n'
        '1. **Birinci adım:** Fikri dar bir çekirdeğe indir. Yeni bir düşünceye başladığında önce kendine şunu sor: Ben burada aslında ne açıklamaya çalışıyorum?\n'
        '    - Yeni bir düşünceye başladığında önce kendine şunu sor ve cevabı tek cümleye indirmeye çalış.\n'
        '2. **İkinci adım:** Kapsam sınırı koy. Bu adımı genelde atlıyorsun.';
    final controller = LiveMarkdownController(
      text: longText,
      selection: const TextSelection.collapsed(offset: 0),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            height: 500,
            child: LiveMarkdownEditor(controller: controller),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final firstRow = find.byWidgetPredicate(
      (widget) =>
          widget is GestureDetector &&
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('rendered-list-'),
    ).first;
    expect(firstRow, findsOneWidget);
    final rowRect = tester.getRect(firstRow);
    expect(rowRect.width, lessThanOrEqualTo(360));
    final richText = find.descendant(
      of: firstRow,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('Birinci adım'),
      ),
    );
    expect(richText, findsOneWidget);
    final contentRect = tester.getRect(richText);
    // Content column starts after the marker column and wraps inside it.
    expect(contentRect.left, greaterThan(rowRect.left + 12));
    expect(contentRect.right, lessThanOrEqualTo(rowRect.right + 0.5));
    // Four-space nested list items are parsed and rendered as hanging-indent
    // rows too (not leaked as raw dashed lines).
    final renderedRows = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('rendered-list-'),
    );
    expect(renderedRows, findsNWidgets(3));
    final nestedContent = find.byWidgetPredicate(
      (widget) =>
          widget is RichText &&
          widget.text.toPlainText().startsWith('Yeni bir düşünceye'),
    );
    expect(nestedContent, findsOneWidget);
    expect(tester.getRect(nestedContent).left, greaterThan(contentRect.left));
    // Tapping the rendered row moves the caret into the list line, which
    // reveals editable source without losing the line.
    await tester.tap(firstRow);
    await tester.pump();
    expect(controller.selection.isCollapsed, isTrue);
    expect(controller.selection.extentOffset, greaterThan(0));
  });

  testWidgets('mobile format strip exposes list tools before the right edge', (
    tester,
  ) async {
    var checklistTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: MobileMarkdownGamepad(
              onInsertSnippet: (_, _) {},
              onMoveCursor: ({charDelta = 0, lineDelta = 0}) {},
              onIndent: (_) {},
              onOpenInsertSheet: () {},
              onUndo: () {},
              onRedo: () {},
              onToggleLinePrefix: (prefix) {
                if (prefix == '- [ ] ') checklistTapped = true;
              },
              onDismissKeyboard: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    // The strip is horizontally scrollable; list tools sit just after the
    // primary H1/H2/B/I controls.
    await tester.drag(find.byType(ListView).first, const Offset(-180, 0));
    await tester.pumpAndSettle();
    final checklist = find.byTooltip('Checklist');
    expect(checklist, findsOneWidget);
    await tester.tap(checklist);
    expect(checklistTapped, isTrue);
    expect(tester.takeException(), isNull);
  });
}
