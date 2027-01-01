import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';

import 'bridge/generated/api/archive_api.dart' as archive_bridge;
import 'locus_core.dart';

/// Loads a bundled or downloaded dictionary asset by its absolute asset path.
typedef DictionaryAssetLoader = Future<Uint8List> Function(String assetPath);

/// One meaning of a headword.
class DictionarySense {
  const DictionarySense({
    required this.definition,
    this.examples = const <String>[],
    this.synonyms = const <String>[],
  });

  final String definition;
  final List<String> examples;
  final List<String> synonyms;
}

/// Senses of one headword grouped by part of speech (`n`, `v`, `a`, `r`).
class DictionaryPosGroup {
  const DictionaryPosGroup({required this.pos, required this.senses});

  final String pos;
  final List<DictionarySense> senses;
}

/// A resolved headword entry from a single language pack.
class DictionaryEntry {
  const DictionaryEntry({
    required this.packId,
    required this.language,
    required this.word,
    required this.groups,
  });

  final String packId;
  final String language;
  final String word;
  final List<DictionaryPosGroup> groups;
}

/// Result of looking up a word across all enabled language packs.
class DictionaryLookupResult {
  const DictionaryLookupResult({
    required this.query,
    this.entries = const <DictionaryEntry>[],
  });

  final String query;
  final List<DictionaryEntry> entries;

  bool get isFound => entries.isNotEmpty;
}

/// Language-specific normalization helpers. Kept separate so the lookup
/// service and the dictionary data packs stay language agnostic.
abstract class DictionaryLanguageRules {
  const DictionaryLanguageRules();

  String get languageCode;

  /// Candidate base forms to try after an exact headword lookup fails.
  List<String> lemmaCandidates(String normalizedWord);
}

/// Regular English inflection rules. Irregular forms are shipped in the
/// pack's alias map and resolved before these candidates are tried.
class EnglishDictionaryRules extends DictionaryLanguageRules {
  const EnglishDictionaryRules();

  @override
  String get languageCode => 'en';

  @override
  List<String> lemmaCandidates(String word) {
    final candidates = <String>[];
    void add(String candidate) {
      if (candidate.length > 1 &&
          candidate != word &&
          !candidates.contains(candidate)) {
        candidates.add(candidate);
      }
    }

    if (word.endsWith("'s")) add(word.substring(0, word.length - 2));
    if (word.endsWith("s'")) add(word.substring(0, word.length - 2));
    final w = word.replaceAll("'", '');

    if (w.length > 4 && w.endsWith('ies')) {
      add('${w.substring(0, w.length - 3)}y');
    }
    if (w.length > 3 && w.endsWith('es')) {
      add(w.substring(0, w.length - 2));
      add(w.substring(0, w.length - 1));
    }
    if (w.length > 2 && w.endsWith('s') && !w.endsWith('ss')) {
      add(w.substring(0, w.length - 1));
    }

    if (w.length > 4 && w.endsWith('ied')) {
      add('${w.substring(0, w.length - 3)}y');
    }
    if (w.length > 3 && w.endsWith('ed')) {
      final base = w.substring(0, w.length - 2);
      add(base);
      add('${base}e');
      if (base.length > 2 && base.endsWith(base[base.length - 2])) {
        add(base.substring(0, base.length - 1));
      }
    }

    if (w.length > 4 && w.endsWith('ing')) {
      final base = w.substring(0, w.length - 3);
      add(base);
      add('${base}e');
      if (base.length > 2 && base.endsWith(base[base.length - 2])) {
        add(base.substring(0, base.length - 1));
      }
    }

    for (final suffix in const <String>['est', 'er']) {
      if (w.length > suffix.length + 2 && w.endsWith(suffix)) {
        final base = w.substring(0, w.length - suffix.length);
        add(base);
        add('${base}e');
        if (base.length > 2 && base.endsWith(base[base.length - 2])) {
          add(base.substring(0, base.length - 1));
        }
        if (base.endsWith('i')) {
          add('${base.substring(0, base.length - 1)}y');
        }
      }
    }
    return candidates;
  }
}

/// Metadata of one installed language pack (`manifest.json`).
class DictionaryPackManifest {
  const DictionaryPackManifest({
    required this.id,
    required this.language,
    required this.name,
    required this.sourceName,
    required this.sourceUrl,
    required this.license,
    required this.attribution,
    required this.format,
    required this.basePath,
    required this.bucketAssetTemplate,
    required this.aliasesAsset,
    required this.compressed,
    required this.entryCount,
    required this.senseCount,
  });

  final String id;
  final String language;
  final String name;
  final String sourceName;
  final String sourceUrl;
  final String license;
  final String attribution;
  final int format;
  final String basePath;
  final String bucketAssetTemplate;
  final String aliasesAsset;
  final bool compressed;
  final int entryCount;
  final int senseCount;

  static DictionaryPackManifest fromJson(Map<String, dynamic> json) {
    return DictionaryPackManifest(
      id: json['id'] as String,
      language: json['language'] as String,
      name: json['name'] as String? ?? json['language'] as String,
      sourceName: json['sourceName'] as String? ?? '',
      sourceUrl: json['sourceUrl'] as String? ?? '',
      license: json['license'] as String? ?? '',
      attribution: json['attribution'] as String? ?? '',
      format: json['format'] as int? ?? 1,
      basePath: json['basePath'] as String? ?? '',
      bucketAssetTemplate:
          json['bucketAssetTemplate'] as String? ?? 'dict/{bucket}.dict.gz',
      aliasesAsset: json['aliasesAsset'] as String? ?? 'aliases.json.gz',
      compressed: json['compressed'] as bool? ?? true,
      entryCount: json['entryCount'] as int? ?? 0,
      senseCount: json['senseCount'] as int? ?? 0,
    );
  }
}

class _BucketIndex {
  _BucketIndex(this.bytes) : data = ByteData.sublistView(bytes) {
    if (bytes.length < 20 ||
        bytes[0] != 0x4C ||
        bytes[1] != 0x43 ||
        bytes[2] != 0x54 ||
        bytes[3] != 0x44) {
      throw const FormatException('Invalid dictionary pack header');
    }
    version = data.getUint16(4, Endian.little);
    if (version != 1) {
      throw FormatException('Unsupported dictionary pack version $version');
    }
    entryCount = data.getUint32(8, Endian.little);
    indexBase = data.getUint32(12, Endian.little);
    recordsBase = data.getUint32(16, Endian.little);
  }

  final Uint8List bytes;
  final ByteData data;
  late final int version;
  late final int entryCount;
  late final int indexBase;
  late final int recordsBase;

  int _entryOffset(int i) => data.getUint32(20 + i * 4, Endian.little);
  int _entryPos(int i) => indexBase + _entryOffset(i);

  String keyAt(int i) {
    var pos = _entryPos(i);
    final len = data.getUint16(pos, Endian.little);
    pos += 2;
    return utf8.decode(Uint8List.sublistView(bytes, pos, pos + len));
  }

  int _recordOffset(int i) {
    final pos = _entryPos(i) + 2 + data.getUint16(_entryPos(i), Endian.little);
    return data.getUint32(pos, Endian.little);
  }

  int? findKey(String key) {
    var lo = 0;
    var hi = entryCount - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final candidate = keyAt(mid);
      final cmp = candidate.compareTo(key);
      if (cmp == 0) return mid;
      if (cmp < 0) {
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return null;
  }

  DictionaryEntry? entryAt(
    int index, {
    required String packId,
    required String language,
  }) {
    var pos = recordsBase + _recordOffset(index);
    final wordLen = data.getUint16(pos, Endian.little);
    pos += 2;
    final word = utf8.decode(Uint8List.sublistView(bytes, pos, pos + wordLen));
    pos += wordLen;
    final groupCount = bytes[pos++];
    final groups = <DictionaryPosGroup>[];
    for (var g = 0; g < groupCount; g++) {
      final posCode = bytes[pos++];
      final senseCount = data.getUint16(pos, Endian.little);
      pos += 2;
      final senses = <DictionarySense>[];
      for (var s = 0; s < senseCount; s++) {
        final defLen = data.getUint16(pos, Endian.little);
        pos += 2;
        final definition = utf8.decode(
          Uint8List.sublistView(bytes, pos, pos + defLen),
        );
        pos += defLen;
        final exampleCount = bytes[pos++];
        final examples = <String>[];
        for (var e = 0; e < exampleCount; e++) {
          final exLen = data.getUint16(pos, Endian.little);
          pos += 2;
          examples.add(
            utf8.decode(Uint8List.sublistView(bytes, pos, pos + exLen)),
          );
          pos += exLen;
        }
        final synCount = bytes[pos++];
        final synonyms = <String>[];
        for (var y = 0; y < synCount; y++) {
          final synLen = data.getUint16(pos, Endian.little);
          pos += 2;
          synonyms.add(
            utf8.decode(Uint8List.sublistView(bytes, pos, pos + synLen)),
          );
          pos += synLen;
        }
        senses.add(
          DictionarySense(
            definition: definition,
            examples: List<String>.unmodifiable(examples),
            synonyms: List<String>.unmodifiable(synonyms),
          ),
        );
      }
      groups.add(
        DictionaryPosGroup(
          pos: String.fromCharCode(posCode),
          senses: List<DictionarySense>.unmodifiable(senses),
        ),
      );
    }
    return DictionaryEntry(
      packId: packId,
      language: language,
      word: word,
      groups: List<DictionaryPosGroup>.unmodifiable(groups),
    );
  }
}

/// One installed dictionary pack. Buckets are decompressed lazily and an LRU
/// cache keeps only a few letter buckets in memory at a time.
class DictionaryPack {
  DictionaryPack({
    required this.manifest,
    required DictionaryAssetLoader loader,
    this.maxCachedBuckets = 3,
  }) : _loader = loader;

  final DictionaryPackManifest manifest;
  final int maxCachedBuckets;
  final DictionaryAssetLoader _loader;
  final LinkedHashMap<String, _BucketIndex> _buckets =
      LinkedHashMap<String, _BucketIndex>();
  Map<String, String>? _aliases;
  Future<Map<String, String>>? _aliasesLoading;

  static String bucketFor(String key) {
    if (key.isEmpty) return '_';
    final first = key[0];
    if (first.codeUnitAt(0) >= 0x61 && first.codeUnitAt(0) <= 0x7A) {
      return first;
    }
    return '_';
  }

  static Future<Uint8List> _decodeGzip(Uint8List raw) async {
    if (!LocusCore.isInitialized) {
      await LocusCore.ensureInitialized();
    }
    try {
      return archive_bridge.decodeGzipBytes(bytes: raw);
    } on AnyhowException catch (error) {
      throw FormatException(error.message);
    }
  }

  Future<_BucketIndex> _bucket(String bucket) async {
    final cached = _buckets.remove(bucket);
    if (cached != null) {
      _buckets[bucket] = cached;
      return cached;
    }
    final path =
        '${manifest.basePath}'
        '${manifest.bucketAssetTemplate.replaceAll('{bucket}', bucket)}';
    final raw = await _loader(path);
    final bytes = manifest.compressed ? await _decodeGzip(raw) : raw;
    final index = _BucketIndex(bytes);
    _buckets[bucket] = index;
    while (_buckets.length > maxCachedBuckets) {
      _buckets.remove(_buckets.keys.first);
    }
    return index;
  }

  Future<DictionaryEntry?> lookupExact(String key) async {
    try {
      final index = await _bucket(bucketFor(key));
      final match = index.findKey(key);
      if (match == null) return null;
      return index.entryAt(
        match,
        packId: manifest.id,
        language: manifest.language,
      );
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>> _loadAliases() async {
    final existing = _aliases;
    if (existing != null) return existing;
    return _aliasesLoading ??= () async {
      try {
        final raw = await _loader(
          '${manifest.basePath}${manifest.aliasesAsset}',
        );
        final bytes = manifest.compressed ? await _decodeGzip(raw) : raw;
        final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        final map = <String, String>{
          for (final entry in decoded.entries) entry.key: entry.value as String,
        };
        _aliases = map;
        return map;
      } catch (_) {
        _aliases = const <String, String>{};
        return _aliases!;
      }
    }();
  }

  Future<String?> resolveAlias(String key) async {
    final aliases = await _loadAliases();
    return aliases[key];
  }
}

/// Offline dictionary lookup backed by bundled language packs. The service
/// contains no language data and no language-specific UI logic; future
/// languages or user-provided packs register through [registerPack].
class DictionaryService {
  DictionaryService({
    DictionaryAssetLoader? assetLoader,
    List<String>? bundledManifestAssets,
    List<DictionaryLanguageRules>? languageRules,
    int maxCachedBuckets = 3,
  }) : _loader = assetLoader ?? _rootBundleLoader,
       _bundledManifestAssets =
           bundledManifestAssets ??
           const <String>['assets/dictionaries/en/manifest.json'],
       _maxCachedBuckets = maxCachedBuckets,
       _rules = <String, DictionaryLanguageRules>{
         for (final rule
             in languageRules ??
                 const <DictionaryLanguageRules>[EnglishDictionaryRules()])
           rule.languageCode: rule,
       };

  static final DictionaryService instance = DictionaryService();

  static const List<String> _punctTrim = <String>[
    '.',
    ',',
    ';',
    ':',
    '!',
    '?',
    '"',
    "'",
    '“',
    '”',
    '‘',
    '’',
    '(',
    ')',
    '[',
    ']',
    '{',
    '}',
    '«',
    '»',
    '…',
    '—',
    '–',
    '-',
  ];

  static Future<Uint8List> _rootBundleLoader(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  final DictionaryAssetLoader _loader;
  final List<String> _bundledManifestAssets;
  final int _maxCachedBuckets;
  final Map<String, DictionaryLanguageRules> _rules;
  final LinkedHashMap<String, DictionaryPack> _packs =
      LinkedHashMap<String, DictionaryPack>();
  Future<void>? _bundledLoading;

  Iterable<DictionaryPack> get packs => _packs.values;

  bool get hasPacks => _packs.isNotEmpty;

  /// Registers an installed pack. Later this is also how downloaded or
  /// user-provided packs are added without touching the lookup logic.
  void registerPack(DictionaryPack pack) {
    _packs[pack.manifest.id] = pack;
  }

  Future<void> ensureBundledPacksLoaded() {
    return _bundledLoading ??= _loadBundledPacks();
  }

  Future<void> _loadBundledPacks() async {
    for (final manifestPath in _bundledManifestAssets) {
      try {
        final raw = await _loader(manifestPath);
        final json = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
        final manifest = DictionaryPackManifest.fromJson(json);
        registerPack(
          DictionaryPack(
            manifest: manifest,
            loader: _loader,
            maxCachedBuckets: _maxCachedBuckets,
          ),
        );
      } catch (_) {
        // A missing or malformed pack must not break the rest of the app.
      }
    }
  }

  /// Normalizes raw selected text or typed input into a lookup key.
  static String normalizeQuery(String raw) {
    var text = raw
        .replaceAll(RegExp('[\u2018\u2019]'), "'")
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toLowerCase();
    while (text.isNotEmpty) {
      final first = text[0];
      if (!_punctTrim.contains(first)) break;
      text = text.substring(1);
    }
    while (text.isNotEmpty) {
      final last = text[text.length - 1];
      if (!_punctTrim.contains(last)) break;
      text = text.substring(0, text.length - 1);
    }
    return text.trim();
  }

  DictionaryLanguageRules? _rulesFor(String language) =>
      _rules[language] ?? _rules['en'];

  Future<DictionaryEntry?> _lookupInPack(
    DictionaryPack pack,
    String key,
  ) async {
    final exact = await pack.lookupExact(key);
    if (exact != null) return exact;
    final alias = await pack.resolveAlias(key);
    if (alias != null) {
      final entry = await pack.lookupExact(alias);
      if (entry != null) return entry;
    }
    final rules = _rulesFor(pack.manifest.language);
    if (rules == null) return null;
    for (final candidate in rules.lemmaCandidates(key)) {
      final entry = await pack.lookupExact(candidate);
      if (entry != null) return entry;
      final candidateAlias = await pack.resolveAlias(candidate);
      if (candidateAlias != null) {
        final aliased = await pack.lookupExact(candidateAlias);
        if (aliased != null) return aliased;
      }
    }
    return null;
  }

  Future<DictionaryLookupResult> lookup(
    String rawText, {
    String? language,
  }) async {
    final query = normalizeQuery(rawText);
    if (query.isEmpty) {
      return const DictionaryLookupResult(query: '');
    }
    await ensureBundledPacksLoaded();
    final entries = <DictionaryEntry>[];
    for (final pack in _packs.values) {
      if (language != null && pack.manifest.language != language) continue;
      final entry = await _lookupInPack(pack, query);
      if (entry != null) entries.add(entry);
    }
    return DictionaryLookupResult(
      query: query,
      entries: List<DictionaryEntry>.unmodifiable(entries),
    );
  }
}
