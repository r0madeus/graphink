import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/dictionary_service.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/theme/app_tokens.dart';
import 'package:locus/theme/locus_palette.dart';
import 'package:locus/ui/dictionary_lookup_card.dart';

const DictionaryLookupResult _sampleResult = DictionaryLookupResult(
  query: 'run',
  entries: <DictionaryEntry>[
    DictionaryEntry(
      packId: 'en-oewn-2026',
      language: 'en',
      word: 'run',
      groups: <DictionaryPosGroup>[
        DictionaryPosGroup(
          pos: 'v',
          senses: <DictionarySense>[
            DictionarySense(
              definition: 'move fast by using one\'s feet, with one foot off the ground at any given time',
              examples: <String>['She ran to school.'],
              synonyms: <String>['sprint', 'jog', 'dash'],
            ),
            DictionarySense(
              definition: 'operate a machine or a vehicle',
              synonyms: <String>['operate', 'work'],
            ),
            DictionarySense(definition: 'have a particular form or tendency'),
          ],
        ),
        DictionaryPosGroup(
          pos: 'n',
          senses: <DictionarySense>[
            DictionarySense(
              definition: 'an act of running',
              examples: <String>['He took a short run.'],
            ),
            DictionarySense(definition: 'a score in baseball'),
          ],
        ),
      ],
    ),
  ],
);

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
  final lucide = FontLoader('packages/lucide_icons_flutter/Lucide');
  lucide.addFont(
    rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
  );
  await lucide.load();
}

Widget _wrap(Widget child, LocusPalette palette) {
  AppTokens.setPalette(palette);
  final brightness = palette == LocusPalette.paperLight
      ? Brightness.light
      : Brightness.dark;
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: ThemeData(brightness: brightness),
    home: Scaffold(
      backgroundColor: AppTokens.canvas,
      body: Stack(
        children: [
          Positioned.fill(
            child: Center(
              child: Text(
                'Selected text stays visible behind the card.',
                style: TextStyle(color: AppTokens.inkPrimary, fontSize: 16),
              ),
            ),
          ),
          Positioned(
            left: 40,
            top: 40,
            width: DictionaryLookupCard.width,
            child: child,
          ),
        ],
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

  testWidgets('dictionary card golden — Calm Paper dark', (tester) async {
    tester.view.physicalSize = const Size(420, 520);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _wrap(
        DictionaryLookupCard(result: _sampleResult, onClose: () {}),
        LocusPalette.defaultDark,
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/dictionary_card_dark.png'),
    );
  });

  testWidgets('dictionary card golden — Paper Light', (tester) async {
    tester.view.physicalSize = const Size(420, 520);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _wrap(
        DictionaryLookupCard(result: _sampleResult, onClose: () {}),
        LocusPalette.paperLight,
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/dictionary_card_light.png'),
    );
  });
}
