import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/mermaid_export.dart';
import 'package:locus/core/note_exporter.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/theme/app_tokens.dart';
import 'package:locus/theme/locus_palette.dart';
import 'package:locus/ui/mermaid_diagram.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/vault/models.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:livemd_flutter/livemd_flutter.dart';
import 'package:path/path.dart' as p;

Widget _wrap(Widget child) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Builder(
        builder: (context) => SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: child,
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  testWidgets('M1: reading view renders mermaid fenced blocks as diagrams', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final dir = Directory.systemTemp.createTempSync('locus_mermaid_reader_');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    File(p.join(dir.path, 'Diagram.md')).writeAsStringSync(
      '# Diagram\n\n```mermaid\nflowchart LR\n  A[Start] --> B[Done]\n```\n',
    );
    final controller = WorkspaceController(
      preferences: VaultPreferences(
        fileOverride: File(p.join(dir.path, 'prefs.json')),
      ),
    );
    addTearDown(controller.dispose);
    await tester.runAsync(() async {
      await controller.openVaultDirectory(dir.path);
    });
    final noteId = controller.snapshot.notes
        .firstWhere((n) => n.relativePath == 'Diagram.md')
        .id;
    // A plugin claiming the mermaid code block must not shadow the built-in
    // Mermaid renderer.
    controller.updatePluginCodeBlockLanguages(const <String>['mermaid']);
    controller.selectNode(noteId, openDrawer: true, editing: false);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: NoteDrawer(
            controller: controller,
            width: 640,
            tabId: 'tab-diagram',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('mermaid-card')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('mermaid-error')), findsNothing);
  });

  const flowchart = '''flowchart LR
  A[Başvuru] --> B{Kabul?}
  B -->|Evet| C[Dosya açılır]
  B -->|Hayır| D[Ret gerekçesi]
''';

  const sampleDiagrams = <String, String>{
    'legislation flow LR':
        'flowchart LR\n  TBMM --> Komisyon\n  Komisyon --> GenelKurul\n  GenelKurul --> Cumhurbaskanligi\n  Cumhurbaskanligi --> ResmiGazete',
    'decision TD':
        'flowchart TD\n  A[Başvuru] --> B{Yetki var mı?}\n  B -->|Evet| C[İncele]\n  B -->|Hayır| D[Reddet]',
    'edge labels':
        'graph RL\n  Kaynak -->|dayanak| Hedef\n  Hedef -->|sonuç| Karar',
    'subgraph':
        'flowchart TD\n  subgraph Yasama[Yasama Süreci]\n    A[Teklif] --> B[Komisyon]\n  end\n  subgraph Yürütme[Yürütme]\n    C[Cumhurbaşkanı] --> D[Yayım]\n  end\n  B --> C',
    'styles and classes':
        'flowchart LR\n  A[Önemli]:::hot --> B[Normal]\n  classDef hot fill:#eee,stroke:#333',
    'decision alternative':
        'flowchart TB\n  Start --> Check{OK?}\n  Check -- Yes --> Done\n  Check -- No --> Fix\n  Fix --> Check',
    'sequence':
        'sequenceDiagram\n  participant M as Mahkeme\n  participant T as Taraf\n  T->>M: Dava açar\n  M-->>T: Tensip tutanağı',
    'state':
        'stateDiagram-v2\n  [*] --> Taslak\n  Taslak --> Inceleme\n  Inceleme --> [*]',
    'class':
        'classDiagram\n  class Dava {\n    +int esasNo\n    +ac()\n  }\n  class Karar\n  Dava --> Karar',
    'er':
        'erDiagram\n  MAHKEME ||--o{ DAVA : görür\n  DAVA ||--o| KARAR : sonuçlanır',
    'gantt':
        'gantt\n  title Süreç\n  dateFormat YYYY-MM-DD\n  section Dosya\n  İnceleme :a1, 2027-01-01, 3d\n  Karar :after a1, 2d',
  };

  testWidgets('M0/M4: sample Mermaid diagram set renders without errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final entry in sampleDiagrams.entries) {
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => MermaidDiagramCard(
              key: ValueKey<String>(entry.key),
              source: entry.value,
              l10n: AppLocalizations.of(context)!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('mermaid-error')),
        findsNothing,
        reason: entry.key,
      );
      expect(
        find.byKey(const ValueKey<String>('mermaid-card')),
        findsOneWidget,
        reason: entry.key,
      );
    }
  });

  testWidgets('M1: mermaid flowchart renders with pan/zoom controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => MermaidDiagramCard(
            source: flowchart,
            l10n: AppLocalizations.of(context)!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('mermaid-card')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('mermaid-error')), findsNothing);
    expect(find.byKey(const ValueKey<String>('mermaid-zoom-in')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('mermaid-zoom-out')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('mermaid-reset')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('mermaid-fit')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('mermaid-zoom-in')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('mermaid-reset')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('mermaid-fit')));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('mermaid-toggle-source')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('mermaid-source')), findsOneWidget);
    expect(find.textContaining('flowchart LR'), findsOneWidget);
  });

  testWidgets('M1: mermaid card opens fullscreen dialog', (tester) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => MermaidDiagramCard(
            source: flowchart,
            l10n: AppLocalizations.of(context)!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mermaid-fullscreen')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byTooltip('Exit fullscreen'), findsOneWidget);
    await tester.tap(find.byTooltip('Exit fullscreen'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('M1: invalid mermaid syntax shows error, source and copy action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    const broken = 'notADiagram\n  A --> B';
    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => MermaidDiagramCard(
            source: broken,
            l10n: AppLocalizations.of(context)!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('mermaid-error')), findsOneWidget);
    expect(find.text('Could not render Mermaid diagram'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('mermaid-source')), findsOneWidget);
    expect(find.textContaining('notADiagram'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy code'));
    await tester.pump();
    expect(copied, broken);
  });

  testWidgets('M3: mermaid export menu copies SVG and exports SVG/PNG/Sketch', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });
    final exports = <({String ext, String label, List<int> bytes})>[];
    final sketches = <String>[];

    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => MermaidDiagramCard(
            source: flowchart,
            l10n: AppLocalizations.of(context)!,
            onExport: (ext, label, bytes) async {
              exports.add((ext: ext, label: label, bytes: bytes));
            },
            onExportToSketch: (source) async {
              sketches.add(source);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> selectMenu(String label) async {
      await tester.tap(find.byKey(const ValueKey<String>('mermaid-export-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await selectMenu('Copy SVG');
    expect(copied, contains('<svg'));
    expect(copied, contains('</svg>'));

    await selectMenu('Export SVG');
    await selectMenu('Export PNG');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    await selectMenu('Export to Sketch');
    expect(exports.map((e) => e.ext).toList(), ['svg', 'png']);
    expect(utf8.decode(exports.first.bytes), contains('<svg'));
    expect(
      exports[1].bytes.take(8).toList(),
      [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
    );
    expect(sketches, [flowchart]);
  });

  testWidgets('M2: Live Preview renders mermaid outside fence and source inside', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const markdown = '# Title\n\n```mermaid\nflowchart LR\n  A --> B\n```\n\nAfter';
    final controller = LiveMarkdownController(text: markdown);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: LiveMarkdownEditor(
            controller: controller,
            codeFencePreviewLanguages: const <String>{'mermaid'},
            codeFencePreviewBuilder: (context, language, source, reveal) {
              return MermaidDiagramCard(
                source: source,
                l10n: AppLocalizations.of(context)!,
                onEditSource: reveal,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MermaidDiagramCard), findsOneWidget);

    // Move the caret into the fence: preview is replaced by source.
    final inside = markdown.indexOf('flowchart LR') + 3;
    controller.setSelection(TextSelection.collapsed(offset: inside));
    await tester.pumpAndSettle();
    expect(find.byType(MermaidDiagramCard), findsNothing);

    // Move the caret back outside and use the edit-source action.
    controller.setSelection(const TextSelection.collapsed(offset: 0));
    await tester.pumpAndSettle();
    expect(find.byType(MermaidDiagramCard), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('mermaid-edit-source')));
    await tester.pumpAndSettle();
    expect(controller.selection.extentOffset, greaterThan(markdown.indexOf('```mermaid')));
    expect(find.byType(MermaidDiagramCard), findsNothing);
  });

  testWidgets('M2: slash command inserts a Mermaid flowchart template', (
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
    controller.selectNode('constitution');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Source').first);
    await tester.pumpAndSettle();
    final field = find.byType(TextField).last;
    await tester.enterText(field, '/mermaid');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('Mermaid diagram'), findsOneWidget);
    await tester.tap(find.text('Mermaid diagram'));
    await tester.pumpAndSettle();
    final widget = tester.widget<TextField>(field);
    expect(widget.controller!.text, startsWith('```mermaid'));
    expect(widget.controller!.text, contains('flowchart LR'));
  });

  testWidgets('M3: NoteExporter embeds Mermaid SVG in HTML and PNG in PDF', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('locus_mermaid_export_');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    final body = '# Diagram\n\n```mermaid\n$flowchart```\n';
    final note = NoteDocument(
      id: 'n1',
      title: 'Diagram',
      relativePath: 'Diagram.md',
      absolutePath: p.join(dir.path, 'Diagram.md'),
      rawContent: body,
      body: body,
      modifiedAt: DateTime.utc(2027, 1, 1),
    );
    final html = NoteExporter.buildStandaloneHtml(note, vaultRoot: dir.path);
    expect(html, contains('mermaid-diagram'));
    expect(html, contains('<svg'));
    final pdf = await tester.runAsync(
      () => NoteExporter.buildPdfBytes(note, vaultRoot: dir.path),
    );
    expect(pdf, isNotNull);
    expect(pdf!.length, greaterThan(1000));
    expect(String.fromCharCodes(pdf.sublist(0, 4)), '%PDF');
  });

  test('M3: Mermaid scene converts to editable Sketch elements', () {
    final scene = mermaidToSketchScene(flowchart);
    expect(scene, isNotNull);
    expect(scene!.elements.where((e) => e.isNode).length, greaterThan(2));
    expect(scene.elements.any((e) => e.type == 'arrow'), isTrue);
  });

  test('M4: large flowchart renders within performance budget', () {
    final lines = <String>['flowchart TD'];
    for (var i = 0; i < 30; i++) {
      lines.add('  N$i[Node $i] --> N${i + 1}[Node ${i + 1}]');
      if (i % 3 == 0) {
        lines.add('  N$i --> X$i{Check $i}');
      }
    }
    final watch = Stopwatch()..start();
    final svg = renderMermaidSvg(lines.join('\n'));
    watch.stop();
    expect(svg, contains('<svg'));
    expect(svg, contains('</svg>'));
    expect(watch.elapsedMilliseconds, lessThan(5000));
  });

  testWidgets('M1: light and dark Calm Paper palettes render diagrams', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppTokens.setPalette(LocusPalette.defaultDark));
    for (final palette in <LocusPalette>[
      LocusPalette.paperLight,
      LocusPalette.calmPaperDark,
    ]) {
      AppTokens.setPalette(palette);
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => MermaidDiagramCard(
              key: ValueKey<String>(palette.id),
              source: flowchart,
              l10n: AppLocalizations.of(context)!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('mermaid-error')), findsNothing);
      expect(find.byType(MermaidDiagramCard), findsOneWidget);
    }
  });
}
