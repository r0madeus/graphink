import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/theme/app_tokens.dart';
import 'package:locus/theme/locus_palette.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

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

const String _note = '''---
tags: [gemini]
---
# Düşünme İskeleti Sağlamlaştırmak

biçimine dönüştürmek için tek bir “tekniğe” ihtiyaç yok; daha çok kendi zihinsel alışkanlıklarını kontrollü bir iskelete oturtman gerekiyor. Sana en uygun olan çerçeve şöyle olur:

1. **Birinci adım: Fikri dar bir çekirdeğe indir.**

   - Yeni bir düşünceye başladığında önce kendine şunu sor: “Ben burada aslında ne açıklamaya çalışıyorum?”
   - Cevap tek cümle olmalı. Eğer iki cümleye çıkıyorsa, fikrin aşırı genişlemiştir.

2. **İkinci adım: Kapsam sınırı koy.**

   - Bu adımı genelde atlıyorsun.
''';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await LocusCore.ensureInitialized();
    await _loadFonts();
  });

  for (final palette in <LocusPalette>[
    LocusPalette.calmPaperDark,
    LocusPalette.paperLight,
  ]) {
    final mode = palette.brightness == Brightness.dark ? 'dark' : 'light';
    testWidgets('mobile reading golden — $mode', (tester) async {
      AppTokens.setPalette(palette);
      final dir = Directory.systemTemp.createTempSync('locus_mob_golden_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final folder = Directory(p.join(dir.path, '40 Arşiv'))
        ..createSync(recursive: true);
      File(p.join(folder.path, 'Not.md')).writeAsStringSync(_note);
      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(dir.path, '.prefs.json')),
        ),
      );
      addTearDown(controller.dispose);
      await tester.runAsync(() async {
        await controller.openVaultDirectory(dir.path);
        await controller.setThemeId(palette.id);
      });
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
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
        await controller.openNoteByPath('40 Arşiv/Not.md', openDrawer: true);
        controller.setEditing(false);
      });
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/mobile_read_$mode.png'),
      );
    });
  }

  testWidgets('mobile editing golden — dark', (tester) async {
    AppTokens.setPalette(LocusPalette.calmPaperDark);
    final dir = Directory.systemTemp.createTempSync('locus_mob_golden_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final folder = Directory(p.join(dir.path, '40 Arşiv'))
      ..createSync(recursive: true);
    File(p.join(folder.path, 'Not.md')).writeAsStringSync(_note);
    final controller = WorkspaceController(
      preferences: VaultPreferences(
        fileOverride: File(p.join(dir.path, '.prefs.json')),
      ),
    );
    addTearDown(controller.dispose);
    await tester.runAsync(() async {
      await controller.openVaultDirectory(dir.path);
      await controller.setThemeId(LocusPalette.calmPaperDark.id);
    });
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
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
      await controller.openNoteByPath('40 Arşiv/Not.md', openDrawer: true);
      controller.setEditing(true);
    });
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/mobile_edit_dark.png'),
    );
  });
}
