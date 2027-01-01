import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/theme/app_theme.dart';
import 'package:locus/theme/app_tokens.dart';
import 'package:locus/theme/locus_palette.dart';
import 'package:locus/ui/calendar_view.dart';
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

final DateTime _clock = DateTime(2027, 1, 15, 10);

Future<WorkspaceController> _controllerFor(
  WidgetTester tester,
  Directory dir,
) async {
  final daily = File(p.join(dir.path, 'Günlük', '2027-01-15.md'));
  daily.parent.createSync(recursive: true);
  daily.writeAsStringSync('''# 2027-01-15

- [ ] Anayasa özeti due:: 2027-01-15 10:00
- [ ] Ceza hukuku tekrarı 📅 2027-01-18
''');
  File(p.join(dir.path, 'Hukuk', 'Sınav.md'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('''---
date: 2027-01-15
exam_date: 2027-01-22
title: Anayasa Final
---
# Anayasa Final

Çalışma planı.
''');
  File(p.join(dir.path, 'Notlar', 'Toplantı.md'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('''---
date: 2027-01-27
title: Kulüp Toplantısı
---
# Kulüp Toplantısı
''');
  final controller = WorkspaceController(
    preferences: VaultPreferences(
      fileOverride: File(p.join(dir.path, '.prefs.json')),
    ),
  );
  addTearDown(controller.dispose);
  await tester.runAsync(() => controller.openVaultDirectory(dir.path));
  return controller;
}

Future<void> _pumpCalendar(
  WidgetTester tester,
  WorkspaceController controller,
  LocusPalette palette, {
  required Size size,
}) async {
  AppTokens.setPalette(palette);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.fromPalette(palette),
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: CalendarView(
          controller: controller,
          initialDate: _clock,
          clock: () => _clock,
          openNote: (path, {int? line}) async {},
          openDailyNote: (date) async {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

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
    testWidgets('calendar month golden — $mode', (tester) async {
      final dir = Directory.systemTemp.createTempSync('locus_cal_golden_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final controller = await _controllerFor(tester, dir);
      await _pumpCalendar(
        tester,
        controller,
        palette,
        size: const Size(1280, 820),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/calendar_month_$mode.png'),
      );
    });
  }

  testWidgets('calendar week golden — dark', (tester) async {
    final dir = Directory.systemTemp.createTempSync('locus_cal_golden_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final controller = await _controllerFor(tester, dir);
    await _pumpCalendar(
      tester,
      controller,
      LocusPalette.calmPaperDark,
      size: const Size(1280, 820),
    );
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/calendar_week_dark.png'),
    );
  });

  testWidgets('calendar phone month golden — dark', (tester) async {
    final dir = Directory.systemTemp.createTempSync('locus_cal_golden_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final controller = await _controllerFor(tester, dir);
    await _pumpCalendar(
      tester,
      controller,
      LocusPalette.calmPaperDark,
      size: const Size(390, 844),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/calendar_month_phone_dark.png'),
    );
  });
}
