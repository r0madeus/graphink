import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:locus/theme/app_theme.dart';
import 'package:locus/theme/app_tokens.dart';
import 'package:locus/theme/locus_palette.dart';
import 'package:locus/ui/locus_ui.dart';

void main() {
  group('Calm Paper design tokens & palette cohesion', () {
    test('layout geometry, concentric radii, and 4-tier optical icon scale', () {
      expect(AppTokens.topBarHeight, 44);
      expect(AppTokens.mobileTopBarHeight, 52);
      expect(AppTokens.statusBarHeight, 28);
      expect(AppTokens.ribbonWidth, 46);
      expect(AppTokens.modalHeaderHeight, 52);

      expect(AppTokens.radiusXs, 6);
      expect(AppTokens.radiusSm, 8);
      expect(AppTokens.radiusMd, 12);
      expect(AppTokens.radiusLg, 16);
      expect(AppTokens.radiusFull, 9999);

      expect(AppTokens.iconXs, 14);
      expect(AppTokens.iconSm, 16);
      expect(AppTokens.iconMd, 18);
      expect(AppTokens.iconLg, 24);
    });

    test('built-in palettes expose subtle borders, optical hover, and tints', () {
      const cardKeys = <String>[
        'amber',
        'teal',
        'rose',
        'indigo',
        'sage',
      ];
      const swatchKeys = <String>[
        '1',
        '2',
        '3',
        '4',
        '5',
        '6',
        'unknown',
      ];

      for (final palette in LocusPalette.builtIns) {
        AppTokens.setPalette(palette);
        expect(AppTokens.borderSubtle.a, lessThan(1.0));
        expect(AppTokens.hoverBg.a, greaterThan(0.0));
        expect(AppTokens.hoverBg.a, lessThan(0.25));
        expect(AppTokens.scrimColor.a, greaterThan(0.2));

        for (final key in cardKeys) {
          final tint = AppTokens.cardTint(key);
          expect(tint.a, greaterThan(0.0));
        }
        expect(AppTokens.cardTint('default'), Colors.transparent);

        for (final key in swatchKeys) {
          final swatch = AppTokens.canvasSwatch(key);
          expect(swatch.a, greaterThan(0.0));
        }
      }
      AppTokens.setPalette(LocusPalette.defaultDark);
    });

    test('AppTheme tabular figures and directional elevation shadows', () {
      final tabularStyle = AppTheme.ui(tabular: true);
      expect(tabularStyle.fontFeatures, isNotNull);
      expect(
        tabularStyle.fontFeatures!.any((f) => f.feature == 'tnum'),
        isTrue,
      );

      final plainStyle = AppTheme.ui();
      expect(plainStyle.fontFeatures, isNull);

      expect(AppTheme.floatingShadow().length, 2);
      expect(AppTheme.elevatedShadow().length, 2);
    });
  });

  group('Shared locus_ui Calm Paper primitives', () {
    testWidgets('render and respond to interaction without overflow', (
      tester,
    ) async {
      var iconClicks = 0;
      var chipClicks = 0;
      var selectedMode = 'list';

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.fromPalette(LocusPalette.defaultDark),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LocusViewToolbar(
                    title: 'Notes',
                    titleIcon: LucideIcons.fileText,
                    trailing: [
                      LocusBadge(label: '42', accent: true),
                      const SizedBox(width: AppTokens.space2),
                      LocusIconButton(
                        icon: LucideIcons.plus,
                        tooltip: 'New note',
                        showDot: true,
                        onPressed: () => iconClicks += 1,
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.all(AppTokens.space4),
                    child: Wrap(
                      spacing: AppTokens.space2,
                      runSpacing: AppTokens.space2,
                      children: [
                        LocusPillChip(
                          label: 'Pinned',
                          icon: LucideIcons.pin,
                          selected: chipClicks.isOdd,
                          onTap: () => setState(() => chipClicks += 1),
                        ),
                        LocusSegmentedSwitch<String>(
                          segments: const [
                            (value: 'list', label: 'List', icon: LucideIcons.list),
                            (
                              value: 'grid',
                              label: 'Grid',
                              icon: LucideIcons.layoutGrid,
                            ),
                          ],
                          selected: selectedMode,
                          onChanged: (next) =>
                              setState(() => selectedMode = next),
                        ),
                      ],
                    ),
                  ),
                  const LocusSectionLabel(
                    'Recent notes',
                    trailing: LocusBadge(label: '3'),
                  ),
                  const Expanded(
                    child: LocusEmptyState(
                      icon: LucideIcons.compass,
                      title: 'Nothing here yet',
                      detail: 'Create a note to get started.',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Notes'), findsOneWidget);
      expect(find.text('42'), findsOneWidget);
      expect(find.text('Recent notes'), findsOneWidget);
      expect(find.text('Nothing here yet'), findsOneWidget);

      await tester.tap(find.byTooltip('New note'));
      await tester.tap(find.text('Pinned'));
      await tester.tap(find.text('Grid'));
      await tester.pumpAndSettle();

      expect(iconClicks, 1);
      expect(chipClicks, 1);
      expect(selectedMode, 'grid');
    });
  });
}
