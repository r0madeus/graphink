import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/dictionary_service.dart';

Future<Uint8List> _fileLoader(String assetPath) async {
  return Uint8List.fromList(File(assetPath).readAsBytesSync());
}

void main() {
  group('DictionaryService (bundled OEWN pack)', () {
    late DictionaryService service;
    late List<String> requestedAssets;

    setUp(() {
      requestedAssets = <String>[];
      service = DictionaryService(
        assetLoader: (path) {
          requestedAssets.add(path);
          return _fileLoader(path);
        },
        maxCachedBuckets: 2,
      );
    });

    test('loads lazily and only fetches the manifest before a lookup', () async {
      expect(requestedAssets, isEmpty);
      await service.ensureBundledPacksLoaded();
      expect(requestedAssets, <String>['assets/dictionaries/en/manifest.json']);
      final pack = service.packs.single;
      expect(pack.manifest.id, 'en-oewn-2026');
      expect(pack.manifest.language, 'en');
      expect(pack.manifest.license, 'CC BY 4.0');
      expect(pack.manifest.entryCount, greaterThan(100000));
      expect(pack.manifest.attribution, contains('Open English WordNet'));
    });

    test('looks up exact headwords with grouped senses', () async {
      final result = await service.lookup('run');
      expect(result.isFound, isTrue);
      final entry = result.entries.single;
      expect(entry.word, 'run');
      expect(entry.language, 'en');
      expect(entry.groups.map((g) => g.pos), containsAll(<String>['n', 'v']));
      final noun = entry.groups.firstWhere((g) => g.pos == 'n');
      expect(noun.senses.first.definition, isNotEmpty);
      expect(
        entry.groups
            .expand((g) => g.senses)
            .any((s) => s.definition.toLowerCase().contains('move')),
        isTrue,
      );
    });

    test('normalizes case, whitespace and surrounding punctuation', () async {
      final result = await service.lookup('  “Running,” ');
      expect(result.query, 'running');
      expect(result.isFound, isTrue);
      expect(result.entries.single.word, 'running');
      expect(DictionaryService.normalizeQuery('  “Hello!” '), 'hello');
      expect(DictionaryService.normalizeQuery(''), '');
    });

    test('resolves irregular forms through the pack alias map', () async {
      final went = await service.lookup('went');
      expect(went.isFound, isTrue);
      expect(went.entries.single.word, 'go');
      final children = await service.lookup('children');
      expect(children.entries.single.word, 'child');
      final mice = await service.lookup('mice');
      expect(mice.entries.single.word, 'mouse');
    });

    test('resolves regular inflections with English rules', () async {
      expect((await service.lookup('books')).entries.single.word, 'book');
      expect((await service.lookup('studies')).entries.single.word, 'study');
      expect((await service.lookup('cities')).entries.single.word, 'city');
      expect((await service.lookup('jumped')).entries.single.word, 'jump');
      expect((await service.lookup('walked')).entries.single.word, 'walk');
      expect((await service.lookup('running')).isFound, isTrue);
      expect((await service.lookup('tables')).entries.single.word, 'table');
    });

    test('reports unknown words as not found', () async {
      final result = await service.lookup('xylofonicallyzzz');
      expect(result.isFound, isFalse);
      expect(result.entries, isEmpty);
      final empty = await service.lookup('   ');
      expect(empty.isFound, isFalse);
    });

    test('keeps only the configured number of letter buckets cached', () async {
      Iterable<String> bucketLoads() =>
          requestedAssets.where((p) => p.endsWith('.dict.gz'));
      await service.lookup('apple');
      await service.lookup('banana');
      expect(bucketLoads(), hasLength(2));
      // Reusing a cached bucket does not reload it.
      await service.lookup('apricot');
      expect(bucketLoads(), hasLength(2));
      // A third bucket evicts the least recently used one ('a').
      await service.lookup('cherry');
      expect(bucketLoads(), hasLength(3));
      // 'a' is still cached after 'cherry' evicted 'b' (LRU, max two).
      await service.lookup('apple');
      expect(bucketLoads(), hasLength(3));
      // Fetching 'banana' evicts the older of ('c', 'a') — 'c' was used
      // before 'a'; 'cherry' then evicts 'a' and 'apricot' evicts 'b'.
      await service.lookup('banana');
      expect(bucketLoads(), hasLength(4));
      await service.lookup('cherry');
      expect(bucketLoads(), hasLength(5));
      await service.lookup('apricot');
      expect(bucketLoads(), hasLength(6));
    });

    test('a missing pack asset is tolerated', () async {
      final broken = DictionaryService(
        assetLoader: (path) async => throw StateError('missing $path'),
      );
      final result = await broken.lookup('run');
      expect(result.isFound, isFalse);
    });
  });
}
