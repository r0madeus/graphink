import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/mermaid_diagram.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/vault/vault_preferences.dart';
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

  const sampleDiagrams = <String, String>{
    'legislation flow LR': 'flowchart LR\n  TBMM --> Komisyon\n  Komisyon --> GenelKurul\n  GenelKurul --> Cumhurbaskanligi\n  Cumhurbaskanligi --> ResmiGazete',
    'decision TD': 'flowchart TD\n  A[Başvuru] --> B{Yetki var mı?}\n  B -->|Evet| C[İncele]\n  B -->|Hayır| D[Reddet]',
    'edge labels': 'graph RL\n  Kaynak -->|dayanak| Hedef\n  Hedef -->|sonuç| Karar',
    'subgraph': 'flowchart TD\n  subgraph Yasama[Yasama Süreci]\n    A[Teklif] --> B[Komisyon]\n  end\n  subgraph Yürütme[Yürütme]\n    C[Cumhurbaşkanı] --> D[Yayım]\n  end\n  B --> C',
    'styles and classes': 'flowchart LR\n  A[Önemli]:::hot --> B[Normal]\n  classDef hot fill:#eee,stroke:#333',
    'decision diamond alternative': 'flowchart TB\n  Start --> Check{OK?}\n  Check -- Yes --> Done\n  Check -- No --> Fix\n  Fix --> Check',
  };

  testWidgets('M0: sample Mermaid flowchart set renders without errors', (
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

  const flowchart = '''flowchart LR
  A[Başvuru] --> B{Kabul?}
  B -->|Evet| C[Dosya açılır]
  B -->|Hayır| D[Ret gerekçesi]
''';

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

    const broken = 'flowchart TD\n  A[Start] --> {broken';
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
    expect(find.textContaining('flowchart TD'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy code'));
    await tester.pump();
    expect(copied, broken);
  });

  testWidgets('M1: unsupported mermaid diagram type falls back gracefully', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const sequence = 'sequenceDiagram\n  Alice->>Bob: Hello';
    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => MermaidDiagramCard(
            source: sequence,
            l10n: AppLocalizations.of(context)!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('mermaid-error')), findsOneWidget);
    expect(
      find.text('Only flowchart diagrams are supported for now.'),
      findsOneWidget,
    );
    expect(find.textContaining('sequenceDiagram'), findsOneWidget);
  });
}
