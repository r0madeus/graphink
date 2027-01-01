import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/theme/app_tokens.dart';
import 'package:locus/theme/locus_palette.dart';
import 'package:locus/ui/mermaid_diagram.dart';

const String _flowchart = '''flowchart LR
  A[Başvuru] --> B{Kabul?}
  B -->|Evet| C[Dosya açılır]
  B -->|Hayır| D[Ret gerekçesi]
''';

Future<void> _loadFonts() async {
  final loader = FontLoader('Plus Jakarta Sans');
  for (final path in const <String>[
    'assets/fonts/PlusJakartaSans-Regular.ttf',
    'assets/fonts/PlusJakartaSans-Medium.ttf',
    'assets/fonts/PlusJakartaSans-SemiBold.ttf',
    'assets/fonts/PlusJakartaSans-Bold.ttf',
  ]) {
    loader.addFont(rootBundle.load(path));
  }
  await loader.load();
  final mono = FontLoader('JetBrains Mono');
  mono.addFont(rootBundle.load('assets/fonts/JetBrainsMono-Regular.ttf'));
  await mono.load();
  final lucide = FontLoader('packages/lucide_icons_flutter/Lucide');
  lucide.addFont(
    rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
  );
  await lucide.load();
}

Widget _wrap(LocusPalette palette) {
  AppTokens.setPalette(palette);
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: ThemeData(
      brightness: palette.brightness,
      fontFamily: 'Plus Jakarta Sans',
      scaffoldBackgroundColor: AppTokens.canvas,
    ),
    home: Scaffold(
      backgroundColor: AppTokens.canvas,
      body: Center(
        child: SizedBox(
          width: 660,
          child: Builder(
            builder: (context) => MermaidDiagramCard(
              source: _flowchart,
              l10n: AppLocalizations.of(context)!,
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await LocusCore.ensureInitialized();
    await _loadFonts();
  });

  for (final entry in <String, LocusPalette>{
    'mermaid_card_light': LocusPalette.paperLight,
    'mermaid_card_dark': LocusPalette.calmPaperDark,
  }.entries) {
    testWidgets('mermaid card golden — ${entry.key}', (tester) async {
      tester.view.physicalSize = const Size(760, 460);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_wrap(entry.value));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/${entry.key}.png'),
      );
    });
  }
}
