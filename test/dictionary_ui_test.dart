import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/dictionary_lookup_coordinator.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/dictionary_service.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/theme/app_tokens.dart';
import 'package:locus/theme/locus_palette.dart';
import 'package:locus/ui/dictionary_lookup_card.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:livemd_flutter/livemd_flutter.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(backgroundColor: AppTokens.canvas, body: child),
  );
}

DictionaryLookupResult _foundResult() {
  return const DictionaryLookupResult(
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
                definition: 'move fast by using one\'s feet',
                examples: <String>['She ran to school.'],
                synonyms: <String>['sprint', 'jog'],
              ),
              DictionarySense(definition: 'operate a machine'),
            ],
          ),
          DictionaryPosGroup(
            pos: 'n',
            senses: <DictionarySense>[
              DictionarySense(definition: 'an act of running'),
            ],
          ),
        ],
      ),
    ],
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AppTokens.setPalette(LocusPalette.defaultDark);
    await LocusCore.ensureInitialized();
  });

  group('DictionaryLookupCard', () {
    testWidgets('renders headword, grouped senses, examples and synonyms', (
      tester,
    ) async {
      var closed = false;
      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 600,
            height: 700,
            child: Center(
              child: SizedBox(
                width: DictionaryLookupCard.width,
                child: DictionaryLookupCard(
                  result: _foundResult(),
                  onClose: () => closed = true,
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('run'), findsOneWidget);
      expect(find.text('verb'), findsOneWidget);
      expect(find.text('noun'), findsOneWidget);
      expect(find.text('move fast by using one\'s feet'), findsOneWidget);
      expect(find.text('“She ran to school.”'), findsOneWidget);
      expect(find.text('Synonyms: sprint, jog'), findsOneWidget);
      expect(find.text('an act of running'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      expect(closed, isTrue);
    });

    testWidgets('shows not-found message', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: DictionaryLookupCard.width,
            child: DictionaryLookupCard(
              result: DictionaryLookupResult(query: 'xyzzy'),
              onClose: _noop,
            ),
          ),
        ),
      );
      expect(
        find.text('“xyzzy” was not found in the dictionary.'),
        findsOneWidget,
      );
    });

    testWidgets('shows a loading state while result is pending', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: DictionaryLookupCard.width,
            child: DictionaryLookupCard(result: null, onClose: _noop),
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('long entries scroll inside the card', (tester) async {
      final senses = <DictionarySense>[
        for (var i = 1; i <= 30; i++) DictionarySense(definition: 'sense $i'),
      ];
      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 600,
            height: 400,
            child: Center(
              child: SizedBox(
                width: DictionaryLookupCard.width,
                height: 260,
                child: DictionaryLookupCard(
                  result: DictionaryLookupResult(
                    query: 'many',
                    entries: <DictionaryEntry>[
                      DictionaryEntry(
                        packId: 'p',
                        language: 'en',
                        word: 'many',
                        groups: <DictionaryPosGroup>[
                          DictionaryPosGroup(pos: 'n', senses: senses),
                        ],
                      ),
                    ],
                  ),
                  onClose: _noop,
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('sense 30'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('sense 30'), findsOneWidget);
    });
  });

  group('NoteDrawer dictionary integration', () {
    Future<(WorkspaceController, LiveMarkdownEditor)> pumpEditing(
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = WorkspaceController();
      addTearDown(controller.dispose);
      await tester.runAsync(() async {
        await DictionaryService.instance.ensureBundledPacksLoaded();
        await DictionaryService.instance.lookup('run');
      });
      controller.selectNode('constitution');
      controller.setEditing(true);
      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 900,
            height: 700,
            child: NoteDrawer(controller: controller, width: double.infinity),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final editorFinder = find.byType(LiveMarkdownEditor);
      expect(editorFinder, findsOneWidget);
      return (controller, tester.widget<LiveMarkdownEditor>(editorFinder));
    }

    testWidgets('context menu item looks up the selected word in a card', (
      tester,
    ) async {
      final (controller, editor) = await pumpEditing(tester);
      editor.controller.setValue(
        const TextEditingValue(
          text: 'I run every day.',
          selection: TextSelection(baseOffset: 2, extentOffset: 5),
        ),
      );
      await tester.pump();
      final editorFinder = find.byType(LiveMarkdownEditor);
      final editableFinder = find
          .descendant(of: editorFinder, matching: find.byType(EditableText))
          .first;
      final editable = tester.state<EditableTextState>(editableFinder);
      final items = editor.contextMenuItemsBuilder!(
        tester.element(editorFinder),
        editable,
      );
      final lookup = items.firstWhere(
        (item) => item.label == 'Look up in dictionary',
      );
      lookup.onPressed!();
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DictionaryLookupCard), findsOneWidget);
      expect(find.textContaining('move'), findsWidgets);
      // Selection stays intact while the popover is open.
      expect(editor.controller.selection.baseOffset, 2);
      expect(editor.controller.selection.extentOffset, 5);
      // Escape closes the card.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DictionaryLookupCard), findsNothing);
      expect(controller.isEditing, isTrue);
    });

    testWidgets(
      'command coordinator opens a searchable card without selection',
      (tester) async {
        await pumpEditing(tester);
        await tester.runAsync(
          () => DictionaryLookupCoordinator.instance.lookupSelection(),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DictionaryLookupCard), findsOneWidget);
        final search = find.widgetWithText(TextField, 'Search a word');
        expect(search, findsOneWidget);
        await tester.enterText(search, 'apple');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 120)),
        );
        await tester.pumpAndSettle();
        expect(find.text('apple'), findsWidgets);
        expect(find.textContaining('fruit'), findsWidgets);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(DictionaryLookupCard), findsNothing);
      },
    );
  });
}

void _noop() {}
