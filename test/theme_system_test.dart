import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/app.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/theme/app_tokens.dart';
import 'package:locus/theme/locus_palette.dart';
import 'package:locus/theme/theme_store.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  tearDown(() {
    AppTokens.setPalette(LocusPalette.defaultDark);
  });

  group('LocusPalette', () {
    test('parses hex colors and round-trips JSON', () {
      expect(LocusPalette.parseHexColor('#0B0C0E'), const Color(0xFF0B0C0E));
      expect(
        LocusPalette.parseHexColor('80FF0000'),
        const Color(0x80FF0000),
      );
      expect(LocusPalette.parseHexColor('not-a-color'), isNull);
      expect(LocusPalette.toHexColor(const Color(0xFFE10600)), '#E10600');

      final raw = <String, dynamic>{
        'id': 'solar-paper',
        'name': 'Solar Paper',
        'brightness': 'light',
        'colors': <String, dynamic>{
          'canvas': '#FDF6E3',
          'surface': '#EEE8D5',
          'signalRec': '#DC322F',
        },
      };
      final parsed = LocusPalette.fromJson(raw);
      expect(parsed.id, 'solar-paper');
      expect(parsed.name, 'Solar Paper');
      expect(parsed.brightness, Brightness.light);
      expect(parsed.isBuiltIn, isFalse);
      expect(parsed.canvas, const Color(0xFFFDF6E3));
      expect(parsed.surface, const Color(0xFFEEE8D5));
      expect(parsed.signalRec, const Color(0xFFDC322F));
      // Unspecified colors fall back to paperLight for light themes.
      expect(parsed.inkPrimary, LocusPalette.paperLight.inkPrimary);

      final reparsed = LocusPalette.fromJson(parsed.toJson());
      expect(reparsed.id, parsed.id);
      expect(reparsed.canvas, parsed.canvas);
      expect(reparsed.inkPrimary, parsed.inkPrimary);
    });

    test('falls back to dark palette when brightness is omitted or dark', () {
      final parsed = LocusPalette.fromJson(<String, dynamic>{
        'id': 'obsidian-plus',
        'name': 'Obsidian Plus',
        'colors': <String, dynamic>{'canvas': '#050507'},
      });
      expect(parsed.brightness, Brightness.dark);
      expect(parsed.canvas, const Color(0xFF050507));
      expect(parsed.surface, LocusPalette.calmPaperDark.surface);
      expect(
        LocusPalette.builtIns.map((p) => p.id),
        containsAll(<String>[
          LocusPalette.calmPaperDark.id,
          LocusPalette.paperLight.id,
          LocusPalette.neomodernDark.id,
          LocusPalette.midnightInk.id,
        ]),
      );
    });

    test('rejects invalid theme ids', () {
      expect(
        () => LocusPalette.fromJson(<String, dynamic>{
          'id': '../evil',
          'name': 'Bad',
        }),
        throwsFormatException,
      );
    });
  });

  group('ThemeStore', () {
    test('imports, lists, ignores corrupt files, and deletes custom themes',
        () async {
      final vaultDir = Directory.systemTemp.createTempSync(
        'locus_theme_store_',
      );
      final sourceDir = Directory.systemTemp.createTempSync(
        'locus_theme_src_',
      );
      addTearDown(() {
        vaultDir.deleteSync(recursive: true);
        sourceDir.deleteSync(recursive: true);
      });

      final store = const ThemeStore();
      final sourceFile = File(p.join(sourceDir.path, 'forest.json'));
      sourceFile.writeAsStringSync(
        jsonEncode(<String, dynamic>{
          'id': 'forest-night',
          'name': 'Forest Night',
          'brightness': 'dark',
          'colors': <String, dynamic>{
            'canvas': '#0C120E',
            'signalRec': '#4ADE80',
          },
        }),
      );

      final imported = await store.importThemeFile(
        vaultDir.path,
        sourceFile.path,
      );
      expect(imported.id, 'forest-night');
      expect(
        File(
          p.join(vaultDir.path, '.locus', 'themes', 'forest-night.json'),
        ).existsSync(),
        isTrue,
      );

      // Corrupt JSON file in themes dir should be silently skipped.
      File(
        p.join(vaultDir.path, '.locus', 'themes', 'broken.json'),
      ).writeAsStringSync('{not valid json');

      final listed = await store.listCustomThemes(vaultDir.path);
      expect(listed.map((t) => t.id), ['forest-night']);

      // Built-in ID conflict must be rejected on import.
      final conflictFile = File(p.join(sourceDir.path, 'conflict.json'));
      conflictFile.writeAsStringSync(
        jsonEncode(<String, dynamic>{
          'id': LocusPalette.paperLight.id,
          'name': 'Fake Paper',
        }),
      );
      expect(
        () => store.importThemeFile(vaultDir.path, conflictFile.path),
        throwsFormatException,
      );

      // Built-in themes cannot be deleted; custom themes can.
      expect(
        await store.deleteCustomTheme(
          vaultDir.path,
          LocusPalette.neomodernDark.id,
        ),
        isFalse,
      );
      expect(await store.deleteCustomTheme(vaultDir.path, 'forest-night'), isTrue);
      expect(await store.listCustomThemes(vaultDir.path), isEmpty);
    });
  });

  group('WorkspaceController theme management', () {
    test('resolves system/built-in/custom themes and persists preference',
        () async {
      final tmpDir = Directory.systemTemp.createTempSync(
        'locus_theme_ctrl_',
      );
      final vaultDir = Directory(p.join(tmpDir.path, 'vault'))..createSync();
      File(p.join(vaultDir.path, 'Welcome.md')).writeAsStringSync('# Welcome');
      final prefsFile = File(p.join(tmpDir.path, 'prefs.json'));
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final prefs = VaultPreferences(fileOverride: prefsFile);
      final controller = WorkspaceController(preferences: prefs);
      addTearDown(controller.dispose);

      await controller.openVaultDirectory(vaultDir.path);

      // System mode resolves dynamically with platform brightness.
      await controller.setThemeId(LocusPalette.systemThemeId);
      expect(
        controller.resolvePalette(Brightness.light).id,
        LocusPalette.paperLight.id,
      );
      expect(
        controller.resolvePalette(Brightness.dark).id,
        LocusPalette.calmPaperDark.id,
      );

      // Built-in preset persists across fresh controller restore.
      await controller.setThemeId(LocusPalette.midnightInk.id);
      expect(
        controller.resolvePalette(Brightness.light).id,
        LocusPalette.midnightInk.id,
      );

      final restored = WorkspaceController(preferences: prefs);
      addTearDown(restored.dispose);
      await restored.restoreLastVault();
      expect(restored.themeId, LocusPalette.midnightInk.id);

      // Import custom theme -> activates it; delete -> falls back to dark.
      final customSrc = File(p.join(tmpDir.path, 'nord.json'));
      customSrc.writeAsStringSync(
        jsonEncode(<String, dynamic>{
          'id': 'nord-frost',
          'name': 'Nord Frost',
          'brightness': 'dark',
          'colors': <String, dynamic>{'canvas': '#2E3440'},
        }),
      );
      final imported = await restored.importThemeFile(customSrc.path);
      expect(imported?.id, 'nord-frost');
      expect(restored.themeId, 'nord-frost');
      expect(AppTokens.canvas, const Color(0xFF2E3440));

      final deleted = await restored.deleteCustomTheme('nord-frost');
      expect(deleted, isTrue);
      expect(restored.themeId, LocusPalette.calmPaperDark.id);
      expect(AppTokens.canvas, LocusPalette.calmPaperDark.canvas);
    });
  });

  testWidgets('Settings Appearance switches live theme to Paper Light',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tmpDir = Directory.systemTemp.createTempSync(
      'locus_theme_widget_',
    );
    addTearDown(() => tmpDir.deleteSync(recursive: true));

    final prefs = VaultPreferences(
      fileOverride: File(p.join(tmpDir.path, 'prefs.json')),
    );
    final controller = WorkspaceController(preferences: prefs);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      LocusApp(
        controller: controller,
        locale: const Locale('en'),
        enableAmbientMotion: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(AppTokens.canvas, LocusPalette.calmPaperDark.canvas);

    controller.openOverlay(WorkspaceOverlay.settings);
    await tester.pumpAndSettle();

    // Open Appearance category in Settings.
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();

    expect(find.text('System (auto)'), findsOneWidget);
    expect(find.text('Paper Light'), findsOneWidget);

    await tester.tap(find.text('Paper Light'));
    await tester.pumpAndSettle();

    expect(controller.themeId, LocusPalette.paperLight.id);
    expect(AppTokens.canvas, LocusPalette.paperLight.canvas);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme?.brightness, Brightness.light);
  });
}
