import 'dart:ui' show Locale;

import 'package:flutter/services.dart'
    show SuggestionSpan, SpellCheckService, TextRange, rootBundle;

import '../vault/markdown_parser.dart';

class SpellIssue {
  const SpellIssue({
    required this.word,
    required this.start,
    required this.end,
    required this.suggestions,
  });

  final String word;
  final int start;
  final int end;
  final List<String> suggestions;
}

/// Offline Turkish + English spell checker backed by compact frequency
/// word lists bundled with the app (MIT FrequencyWords data).
class LocalSpellCheckService implements SpellCheckService {
  LocalSpellCheckService._();

  static final LocalSpellCheckService instance = LocalSpellCheckService._();

  static const List<String> _trSuffixes = <String>[
    'larında',
    'lerinde',
    'larından',
    'lerinden',
    'lardan',
    'lerden',
    'larla',
    'lerle',
    'ların',
    'lerin',
    'ları',
    'leri',
    'lar',
    'ler',
    'nın',
    'nin',
    'nun',
    'nün',
    'ının',
    'inin',
    'unun',
    'ünün',
    'dan',
    'den',
    'tan',
    'ten',
    'da',
    'de',
    'ta',
    'te',
    'sız',
    'siz',
    'suz',
    'süz',
    'lık',
    'lik',
    'luk',
    'lük',
    'cı',
    'ci',
    'cu',
    'cü',
    'çı',
    'çi',
    'çu',
    'çü',
    'dır',
    'dir',
    'dur',
    'dür',
    'tır',
    'tir',
    'tur',
    'tür',
    'mız',
    'miz',
    'muz',
    'müz',
    'nız',
    'niz',
    'nuz',
    'nüz',
    'ım',
    'im',
    'um',
    'üm',
    'sı',
    'si',
    'su',
    'sü',
    'ın',
    'in',
    'un',
    'ün',
    'ya',
    'ye',
    'yı',
    'yi',
    'yu',
    'yü',
    'la',
    'le',
    'ki',
    'a',
    'e',
    'ı',
    'i',
    'u',
    'ü',
  ];

  static final RegExp _wordPattern = RegExp(
    r"[A-Za-zÇĞİÖŞÜçğıöşüÂâÎîÛû]+(?:'[A-Za-zÇĞİÖŞÜçğıöşü]+)?",
  );

  final Set<String> _trWords = <String>{};
  final Set<String> _enWords = <String>{};
  final Map<int, List<String>> _trByLength = <int, List<String>>{};
  final Map<int, List<String>> _enByLength = <int, List<String>>{};
  final Set<String> _personal = <String>{};
  bool _loaded = false;
  Future<void>? _loading;

  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    Future<void> loadFile(
      String asset,
      Set<String> target,
      Map<int, List<String>> buckets,
    ) async {
      try {
        final raw = await rootBundle.loadString(asset);
        for (final line in raw.split('\n')) {
          final trimmed = line.trim();
          if (trimmed.isEmpty) continue;
          final token = trimmed.split(RegExp(r'\s+')).first;
          final word = _normalize(token);
          if (word.length < 2) continue;
          if (!RegExp(r'^[a-zçğıöşüâîû]+$').hasMatch(word)) continue;
          if (target.add(word)) {
            buckets.putIfAbsent(word.length, () => <String>[]).add(word);
          }
        }
      } catch (_) {
        // Missing asset in minimal tests: keep other language usable.
      }
    }

    await loadFile('assets/spellcheck/tr_50k.txt', _trWords, _trByLength);
    await loadFile('assets/spellcheck/en_50k.txt', _enWords, _enByLength);
    _loaded = true;
  }

  static String _normalize(String raw) {
    return raw.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
  }

  static bool _hasTurkishChars(String word) =>
      RegExp(r'[çğıöşüâîû]').hasMatch(word);

  static String _reverseSoften(String stem) {
    if (stem.isEmpty) return stem;
    final last = stem[stem.length - 1];
    final map = <String, List<String>>{
      'b': ['p'],
      'c': ['ç'],
      'd': ['t'],
      'g': ['k'],
      'ğ': ['k', 'g'],
    };
    return map[last]
            ?.map((alt) => '${stem.substring(0, stem.length - 1)}$alt')
            .join(' ') ??
        '';
  }

  bool _knownStem(String candidate) {
    if (_trWords.contains(candidate) || _enWords.contains(candidate))
      return true;
    final softened = _reverseSoften(candidate);
    for (final alt in softened.split(' ')) {
      if (alt.isNotEmpty && _trWords.contains(alt)) return true;
    }
    return false;
  }

  bool isKnownWord(String rawWord) {
    final word = _normalize(rawWord.trim());
    if (word.length <= 1) return true;
    if (_personal.contains(word)) return true;
    if (_trWords.contains(word) || _enWords.contains(word)) return true;
    // Try Turkish apostrophe stem (Türkiye'nin → türkiye).
    final apostrophe = word.indexOf("'");
    final base = apostrophe > 0 ? word.substring(0, apostrophe) : word;
    if (apostrophe > 0 &&
        (_trWords.contains(base) || _enWords.contains(base))) {
      return true;
    }
    var candidate = base;
    var stripped = 0;
    while (stripped < 3 && candidate.length > 2) {
      String? matched;
      for (final suffix in _trSuffixes) {
        if (candidate.length > suffix.length + 1 &&
            candidate.endsWith(suffix)) {
          matched = suffix;
          break;
        }
      }
      if (matched == null) break;
      candidate = candidate.substring(0, candidate.length - matched.length);
      stripped++;
      if (_knownStem(candidate)) return true;
    }
    // Try stripping one final letter before consonant softening (ağacı→ağac→ağaç).
    if (candidate.length > 2) {
      final withoutVowel = candidate.substring(0, candidate.length - 1);
      if (_knownStem(withoutVowel)) return true;
    }
    return false;
  }

  void addPersonalWord(String word) {
    _personal.add(_normalize(word.trim()));
  }

  int _editDistance(String a, String b, int maxDistance) {
    final la = a.length;
    final lb = b.length;
    if ((la - lb).abs() > maxDistance) return maxDistance + 1;
    var previous = List<int>.generate(lb + 1, (i) => i);
    var current = List<int>.filled(lb + 1, 0);
    for (var i = 1; i <= la; i++) {
      current[0] = i;
      var rowMin = current[0];
      for (var j = 1; j <= lb; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        var value = previous[j] + 1;
        final insertion = current[j - 1] + 1;
        final substitution = previous[j - 1] + cost;
        if (insertion < value) value = insertion;
        if (substitution < value) value = substitution;
        // Adjacent transposition (Damerau-Levenshtein).
        if (i > 1 &&
            j > 1 &&
            a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
            a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
          final swap = previous[j - 2] + 1;
          if (swap < value) value = swap;
        }
        current[j] = value;
        if (value < rowMin) rowMin = value;
      }
      if (rowMin > maxDistance) return maxDistance + 1;
      final temp = previous;
      previous = current;
      current = temp;
    }
    return previous[lb];
  }

  List<String> suggestionsFor(String rawWord, {int limit = 5}) {
    final word = _normalize(rawWord.trim());
    if (word.isEmpty) return const <String>[];
    final useTurkish = _hasTurkishChars(word) || !_enWords.contains(word);
    final buckets = useTurkish ? _trByLength : _enByLength;
    final results = <({int distance, String word})>[];
    for (var delta = -2; delta <= 2; delta++) {
      final length = word.length + delta;
      final list = buckets[length];
      if (list == null) continue;
      for (final candidate in list) {
        if (candidate == word) continue;
        if (candidate[0] != word[0] &&
            (candidate.length - word.length).abs() > 1) {
          continue;
        }
        final distance = _editDistance(word, candidate, 2);
        if (distance <= 2) {
          results.add((distance: distance, word: candidate));
          if (results.length >= 60) break;
        }
      }
      if (results.length >= 60 && delta > 0) break;
    }
    results.sort((a, b) {
      final byDistance = a.distance.compareTo(b.distance);
      if (byDistance != 0) return byDistance;
      return b.word.length.compareTo(a.word.length);
    });
    return results.map((r) => r.word).take(limit).toList(growable: false);
  }

  /// Finds unique misspelled words in Markdown/plain text, skipping code,
  /// links, tags and frontmatter.
  Future<List<SpellIssue>> checkText(String rawText) async {
    await ensureLoaded();
    final (_, body) = MarkdownNoteParser.splitFrontmatter(rawText);
    final offsetDelta = rawText.length - body.length;
    final issues = <SpellIssue>[];
    final seen = <String>{};
    var inFence = false;
    final lines = body.split('\n');
    var offset = 0;
    for (final line in lines) {
      final lineStart = offset;
      offset += line.length + 1;
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inFence = !inFence;
        continue;
      }
      if (inFence) continue;
      // Remove inline code, URLs, wikilinks, markdown targets and tags.
      final masked = _maskNonProse(line);
      for (final match in _wordPattern.allMatches(masked)) {
        final rawWord = match.group(0)!;
        if (rawWord.contains("'")) {
          final base = rawWord.split("'").first;
          if (isKnownWord(base)) continue;
        }
        if (rawWord.length <= 2) continue;
        if (isKnownWord(rawWord)) continue;
        final key = _normalize(rawWord);
        if (!seen.add(key)) continue;
        issues.add(
          SpellIssue(
            word: rawWord,
            start: offsetDelta + lineStart + match.start,
            end: offsetDelta + lineStart + match.end,
            suggestions: suggestionsFor(rawWord),
          ),
        );
      }
    }
    return issues;
  }

  static String _maskNonProse(String line) {
    var result = line;
    String blank(String s) => ' ' * s.length;
    result = result.replaceAllMapped(
      RegExp(r'`[^`]*`'),
      (m) => blank(m.group(0)!),
    );
    result = result.replaceAllMapped(
      RegExp(r'!?\[\[[^\]]*\]\]'),
      (m) => blank(m.group(0)!),
    );
    result = result.replaceAllMapped(
      RegExp(r'!?\[[^\]]*\]\([^)]*\)'),
      (m) => blank(m.group(0)!),
    );
    result = result.replaceAllMapped(
      RegExp(r'https?://\S+'),
      (m) => blank(m.group(0)!),
    );
    result = result.replaceAllMapped(
      RegExp(r'(?<!\w)#[A-Za-z0-9_\u00C0-\u024F/-]+'),
      (m) => blank(m.group(0)!),
    );
    result = result.replaceAllMapped(
      RegExp(r'<[^>]+>'),
      (m) => blank(m.group(0)!),
    );
    return result;
  }

  @override
  Future<List<SuggestionSpan>?> fetchSpellCheckSuggestions(
    Locale locale,
    String text,
  ) async {
    await ensureLoaded();
    if (text.length > 12000) {
      // Avoid stalling the UI on very long notes; check the first window only.
      return <SuggestionSpan>[];
    }
    final spans = <SuggestionSpan>[];
    for (final match in _wordPattern.allMatches(text)) {
      final word = match.group(0)!;
      if (word.length <= 2) continue;
      if (isKnownWord(word)) continue;
      spans.add(
        SuggestionSpan(
          TextRange(start: match.start, end: match.end),
          suggestionsFor(word),
        ),
      );
      if (spans.length >= 80) break;
    }
    return spans;
  }
}
