import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:locus/theme/app_theme.dart';
import 'package:locus/theme/app_tokens.dart';
import 'package:locus/theme/locus_palette.dart';
import 'package:locus/ui/locus_ui.dart';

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

Widget _showcase(LocusPalette palette) {
  return MaterialApp(
    theme: AppTheme.fromPalette(palette),
    home: Scaffold(
      backgroundColor: AppTokens.canvas,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Capsule surfaces',
                style: AppTheme.heading(size: AppTokens.textHero),
              ),
              const SizedBox(height: AppTokens.space4),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  CapsuleSurface(
                    label: 'All notes',
                    icon: LucideIcons.layers,
                    selected: true,
                    onTap: () {},
                  ),
                  CapsuleSurface(
                    label: 'Pinned',
                    icon: LucideIcons.pin,
                    onTap: () {},
                  ),
                  CapsuleSurface(
                    label: 'Tasks',
                    selected: true,
                    onTap: () {},
                  ),
                  CapsuleSurface(
                    label: 'Compact',
                    density: CapsuleDensity.compact,
                    onTap: () {},
                  ),
                  CapsuleSurface(
                    label: 'Delete',
                    icon: LucideIcons.trash2,
                    destructive: true,
                    onTap: () {},
                  ),
                  LocusPillChip(label: 'Quick filter', onTap: () {}),
                  const LocusBadge(label: '42', accent: true),
                ],
              ),
              const SizedBox(height: AppTokens.space5),
              Text(
                'Long labels truncate',
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  weight: FontWeight.w600,
                  color: AppTokens.inkSecondary,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              SizedBox(
                width: 280,
                child: Row(
                  children: [
                    Expanded(
                      child: CapsuleSurface(
                        label:
                            'Çok uzun bir kapsül etiketi buraya sığmayacak kadar uzun olabilir',
                        onTap: () {},
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
  });

  Future<void> pumpCapsule(
    WidgetTester tester, {
    required bool touch,
  }) async {
    debugDefaultTargetPlatformOverride = touch
        ? TargetPlatform.android
        : TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = touch ? const Size(360, 640) : const Size(800, 420);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('desktop capsule uses stadium geometry and compact height', (
    tester,
  ) async {
    final palette = LocusPalette.calmPaperDark;
    AppTokens.setPalette(palette);
    await pumpCapsule(tester, touch: false);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.fromPalette(palette),
        home: Scaffold(
          body: Center(
            child: CapsuleSurface(
              label: 'Pinned',
              icon: LucideIcons.pin,
              selected: true,
              density: CapsuleDensity.compact,
              onTap: () => taps += 1,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final material = tester.widget<Material>(
      find.descendant(
        of: find.byType(CapsuleSurface),
        matching: find.byType(Material),
      ),
    );
    expect(material.shape, isA<StadiumBorder>());
    final label = tester.widget<Text>(find.text('Pinned'));
    expect(label.maxLines, 1);
    expect(label.overflow, TextOverflow.ellipsis);
    expect(tester.getSize(find.byType(CapsuleSurface)).height, 28);

    await tester.tap(find.text('Pinned'));
    expect(taps, 1);
  });

  testWidgets('touch capsule expands hit target to 44px with 36px visual', (
    tester,
  ) async {
    final palette = LocusPalette.calmPaperDark;
    AppTokens.setPalette(palette);
    await pumpCapsule(tester, touch: true);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.fromPalette(palette),
        home: Scaffold(
          body: Center(
            child: CapsuleSurface(
              label: 'Filter',
              selected: true,
              onTap: () => taps += 1,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(CapsuleSurface)).height, 44);
    final materialSize = tester.getSize(
      find.descendant(
        of: find.byType(CapsuleSurface),
        matching: find.byType(Material),
      ),
    );
    expect(materialSize.height, 36);

    await tester.tap(find.text('Filter'));
    expect(taps, 1);
  });

  for (final palette in <LocusPalette>[
    LocusPalette.calmPaperDark,
    LocusPalette.paperLight,
  ]) {
    final mode = palette.brightness == Brightness.dark ? 'dark' : 'light';

    testWidgets('capsule desktop golden — $mode', (tester) async {
      AppTokens.setPalette(palette);
      await pumpCapsule(tester, touch: false);
      await tester.pumpWidget(_showcase(palette));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/capsule_desktop_$mode.png'),
      );
    });

    testWidgets('capsule mobile golden — $mode', (tester) async {
      AppTokens.setPalette(palette);
      await pumpCapsule(tester, touch: true);
      await tester.pumpWidget(_showcase(palette));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/capsule_mobile_$mode.png'),
      );
    });
  }
}
