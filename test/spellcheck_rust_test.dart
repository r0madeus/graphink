import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/spellcheck_service.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/vault/vault_preferences.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  test('Rust Hunspell engine handles Turkish and English morphology and suggestions', () async {
    final service = LocalSpellCheckService.instance;
    service
      ..setActiveLanguages(const ['tr_TR', 'en_US'])
      ..replacePersonalWords(const []);
    await service.ensureLoaded();

    for (final word in <String>[
      'hukuk',
      'kitaplar',
      'kitaplarımızdan',
      'yapabileceklerimizden',
      'ağacı',
      "Türkiye'nin",
      "İstanbul'a",
      'law',
      'constitutional',
      'jurisdiction',
      'unconstitutionally',
      "doesn't",
      "court's",
    ]) {
      expect(service.isKnownWord(word), isTrue, reason: word);
    }
    expect(service.isKnownWord('hukuukk'), isFalse);
    expect(service.suggestionsFor('hukuukk'), isNotEmpty);

    // English-only mode verifies Hunspell suggestions and rejects Turkish words.
    service.setActiveLanguages(const ['en_US']);
    expect(service.isKnownWord('hukuk'), isFalse);
    expect(service.isKnownWord('jurisdictin'), isFalse);
    expect(
      service.suggestionsFor('jurisdictin').map((s) => s.toLowerCase()),
      contains('jurisdiction'),
    );

    // Turkish-only mode must reject an English-only word.
    service.setActiveLanguages(const ['tr_TR']);
    expect(service.isKnownWord('law'), isFalse);
    service.setActiveLanguages(const ['tr_TR', 'en_US']);

    // Personal words participate in checks and suggestions stop flagging them.
    service.addPersonalWord('LocusKasa');
    expect(service.isKnownWord('LocusKasa'), isTrue);
    service.removePersonalWord('LocusKasa');
    expect(service.isKnownWord('LocusKasa'), isFalse);
  });

  test('Markdown check skips code, links, tags and frontmatter', () async {
    final service = LocalSpellCheckService.instance;
    await service.ensureLoaded();
    const raw =
        '---\ntitle: Hukuukk\n---\n```\nzzzqqq\n```\nHukuk metni hukuukk ve [[Yanlışş]] `koddd` https://x.test/bozukkk #etikettt.\n';
    final issues = await service.checkText(raw);
    expect(issues.map((issue) => issue.word), <String>['hukuukk']);
    expect(raw.substring(issues.single.start, issues.single.end), 'hukuukk');
  });

  test(
    'controller persists spellcheck languages and personal dictionary',
    () async {
      final dir = await Directory.systemTemp.createTemp('locus_spellcheck_');
      addTearDown(() => dir.delete(recursive: true));
      await File(p.join(dir.path, 'Not.md')).writeAsString('# Not\n');
      final prefs = VaultPreferences(
        fileOverride: File(p.join(dir.path, 'prefs.json')),
      );
      final controller = WorkspaceController(preferences: prefs);
      addTearDown(controller.dispose);
      await controller.openVaultDirectory(dir.path);
      await controller.setSpellcheckLanguages(const ['tr_TR']);
      expect(controller.spellcheckLanguages, <String>{'tr_TR'});
      expect(LocalSpellCheckService.instance.activeLanguages, <String>[
        'tr_TR',
      ]);

      await controller.addSpellcheckPersonalWord('LocusKasa');
      await controller.addSpellcheckPersonalWord('İstisnaKelime');
      expect(LocalSpellCheckService.instance.isKnownWord('LocusKasa'), isTrue);
      final file = File(p.join(dir.path, '.locus', 'spellcheck.json'));
      expect(file.existsSync(), isTrue);
      final saved = file.readAsStringSync();
      expect(saved, contains('LocusKasa'));
      expect(saved, contains('tr_TR'));
      expect(saved, contains('İstisnaKelime'));

      // A fresh controller loads the same language selection and personal word.
      LocalSpellCheckService.instance
        ..setActiveLanguages(const ['tr_TR', 'en_US'])
        ..replacePersonalWords(const []);
      final reloaded = WorkspaceController(preferences: prefs);
      addTearDown(reloaded.dispose);
      await reloaded.openVaultDirectory(dir.path);
      expect(reloaded.spellcheckLanguages, <String>{'tr_TR'});
      expect(
        LocalSpellCheckService.instance.personalWords,
        contains('LocusKasa'),
      );
    },
  );
}
