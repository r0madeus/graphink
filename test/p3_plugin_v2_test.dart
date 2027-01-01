import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/plugin_installer.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/app.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/note_drawer.dart';
import 'package:locus/ui/plugin_manager.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

/// Builds a minimal valid STORED (uncompressed) ZIP archive in memory.
Uint8List _buildStoredZip(Map<String, String> files) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  var count = 0;

  for (final entry in files.entries) {
    final nameBytes = utf8.encode(entry.key);
    final contentBytes = utf8.encode(entry.value);
    final localOffset = out.length;

    final localHeader = ByteData(30);
    localHeader.setUint32(0, 0x04034b50, Endian.little);
    localHeader.setUint16(4, 20, Endian.little);
    localHeader.setUint16(8, 0, Endian.little); // STORED
    localHeader.setUint32(18, contentBytes.length, Endian.little);
    localHeader.setUint32(22, contentBytes.length, Endian.little);
    localHeader.setUint16(26, nameBytes.length, Endian.little);
    out.add(localHeader.buffer.asUint8List());
    out.add(nameBytes);
    out.add(contentBytes);

    final centralHeader = ByteData(46);
    centralHeader.setUint32(0, 0x02014b50, Endian.little);
    centralHeader.setUint16(4, 20, Endian.little);
    centralHeader.setUint16(6, 20, Endian.little);
    centralHeader.setUint16(10, 0, Endian.little);
    centralHeader.setUint32(20, contentBytes.length, Endian.little);
    centralHeader.setUint32(24, contentBytes.length, Endian.little);
    centralHeader.setUint16(28, nameBytes.length, Endian.little);
    centralHeader.setUint32(42, localOffset, Endian.little);
    central.add(centralHeader.buffer.asUint8List());
    central.add(nameBytes);
    count += 1;
  }

  final centralOffset = out.length;
  final centralBytes = central.toBytes();
  out.add(centralBytes);

  final eocd = ByteData(22);
  eocd.setUint32(0, 0x06054b50, Endian.little);
  eocd.setUint16(8, count, Endian.little);
  eocd.setUint16(10, count, Endian.little);
  eocd.setUint32(12, centralBytes.length, Endian.little);
  eocd.setUint32(16, centralOffset, Endian.little);
  out.add(eocd.buffer.asUint8List());
  return out.toBytes();
}

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  test('Phase D: PluginInstaller extracts valid ZIP and rejects zip-slip', () async {
    final target = await Directory.systemTemp.createTemp('locus-zip-test-');
    try {
      final goodZip = _buildStoredZip(<String, String>{
        'mini-srs/locus-plugin.json': '{"id":"mini-srs","name":"Mini SRS","version":"1.0.0"}',
        'mini-srs/main.js': 'locus.log("hi");',
      });
      await PluginInstaller.extractZipBytes(goodZip, target);
      expect(
        File(p.join(target.path, 'mini-srs', 'locus-plugin.json')).existsSync(),
        isTrue,
      );

      final badZip = _buildStoredZip(<String, String>{
        '../escape.txt': 'evil',
      });
      await expectLater(
        () => PluginInstaller.extractZipBytes(badZip, target),
        throwsA(isA<FormatException>()),
      );
    } finally {
      await target.delete(recursive: true);
    }
  });

  testWidgets(
    'Phase D: SRS v2 plugin installs from ZIP, renders status bar, tab/sidebar views, code block and uninstalls',
    (tester) async {
      final vaultDir = Directory.systemTemp.createTempSync('locus-p3-srs-');
      final zipFile = File(p.join(vaultDir.path, 'srs-pkg.zip'));
      addTearDown(() {
        if (vaultDir.existsSync()) {
          vaultDir.deleteSync(recursive: true);
        }
      });
      File(p.join(vaultDir.path, 'Study.md')).writeAsStringSync(
        '# Study\n\n```srs\nQ: What is FTS5?\nA: SQLite full-text search\n```\n',
      );
      final zipBytes = _buildStoredZip(<String, String>{
        'srs-mini/locus-plugin.json': jsonEncode(<String, dynamic>{
          'id': 'srs-mini',
          'name': 'Mini SRS',
          'version': '2.0.0',
          'apiVersion': 2,
          'main': 'main.js',
          'permissions': <String>[
            'commands',
            'keybindings',
            'views',
            'codeblocks',
            'events',
            'notifications',
          ],
        }),
        'srs-mini/main.js': '''
            locus.statusBar.set("SRS: 2 due");
            locus.views.register("srs-deck", "SRS Deck", {
              type: "column",
              children: [{ type: "heading", text: "Daily SRS Deck" }]
            }, { location: "tab" });
            locus.views.register("srs-queue", "SRS Queue", {
              type: "text",
              text: "Next card ready"
            }, { location: "right" });
            locus.registerCodeBlock("srs", (source, ctx) => ({
              type: "column",
              children: [
                { type: "heading", text: "SRS Flashcard" },
                { type: "text", text: source.trim() }
              ]
            }));
          ''',
      });
      zipFile.writeAsBytesSync(zipBytes, flush: true);

      final controller = WorkspaceController(
        preferences: VaultPreferences(
          fileOverride: File(p.join(vaultDir.path, 'prefs.json')),
        ),
      );
      addTearDown(controller.dispose);
      await tester.runAsync(() async {
        await controller.openVaultDirectory(vaultDir.path);
        final installed = await PluginInstaller.installFromZip(
          controller,
          zipFile.path,
        );
        expect(installed, isNotNull);
        expect(installed!.id, 'srs-mini');
        final enabled = await controller.setPluginEnabled(
          'srs-mini',
          true,
          permissions: installed.permissions,
        );
        expect(enabled?.loaded, isTrue);
        expect(enabled?.statusText, 'SRS: 2 due');
        controller.updatePluginCodeBlockLanguages(enabled!.codeBlocks);
      });

      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.runAsync(() async {
        await tester.pumpWidget(
          LocusApp(
            controller: controller,
            locale: const Locale('en'),
            enableAmbientMotion: false,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // 1. Status bar shows plugin's statusBar.set text.
      expect(find.text('SRS: 2 due'), findsOneWidget);

      // 2. Ribbon exposes tab view action for SRS Deck.
      expect(find.byTooltip('SRS Deck · Mini SRS'), findsOneWidget);

      // 3. Tapping ribbon action opens SRS Deck as a real workspace tab!
      await tester.tap(find.byTooltip('SRS Deck · Mini SRS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Daily SRS Deck'), findsOneWidget);

      // 4. NoteDrawer renders `srs` fenced code block via declarative PluginViewPanel.
      await tester.runAsync(() async {
        await controller.openNoteByPath('Study.md', openDrawer: true);
        controller.setEditing(false);
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(body: NoteDrawer(controller: controller, width: 600)),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('SRS Flashcard'), findsOneWidget);
      expect(find.textContaining('SQLite full-text search'), findsOneWidget);

      // 5. PluginManagerOverlay exposes install/uninstall controls and uninstalls cleanly.
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: PluginManagerOverlay(controller: controller, onClose: () {}),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      expect(find.byTooltip('Install from folder'), findsOneWidget);
      expect(find.byTooltip('Install from .zip'), findsOneWidget);
      await tester.tap(find.byTooltip('Plugin actions'));
      await tester.pumpAndSettle();
      expect(find.text('Uninstall'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        final after = await controller.pluginUninstall('srs-mini');
        expect(after, isEmpty);
      });
    },
  );
}
