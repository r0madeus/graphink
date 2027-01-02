import 'dart:ui' show Locale;

import 'package:flutter/services.dart'
    show SuggestionSpan, SpellCheckService, TextRange;

import 'bridge/generated/api/spellcheck_api.dart' as spellcheck_bridge;
import 'locus_core.dart';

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

/// Offline Turkish + English spell checker backed by the Rust core.
///
/// Turkish uses the Hunspell `tr_TR` dictionary (MIT, wooorm/dictionaries
/// `dictionary-tr` v2.0.0); English uses the Hunspell `en_US` dictionary
/// (MIT AND BSD / SCOWL, wooorm/dictionaries `dictionary-en` v4.0.0). The engine
/// skips Markdown code/links/tags/frontmatter and returns UTF-16 offsets.
class LocalSpellCheckService implements SpellCheckService {
  LocalSpellCheckService._();

  static final LocalSpellCheckService instance = LocalSpellCheckService._();

  static const List<String> supportedLanguages = <String>['tr_TR', 'en_US'];
  static const List<String> _defaultLanguages = <String>['tr_TR', 'en_US'];

  final Set<String> _allowlist = <String>{};
  Set<String> _languages = <String>{..._defaultLanguages};
  bool _loaded = false;
  Future<void>? _loading;

  List<String> get activeLanguages =>
      supportedLanguages.where(_languages.contains).toList(growable: false);

  Set<String> get personalWords => Set<String>.unmodifiable(_allowlist);

  void setActiveLanguages(Iterable<String> languages) {
    final filtered = languages.where(supportedLanguages.contains).toSet();
    _languages = filtered.isEmpty ? <String>{..._defaultLanguages} : filtered;
  }

  void replacePersonalWords(Iterable<String> words) {
    _allowlist
      ..clear()
      ..addAll(
        words.map((word) => word.trim()).where((word) => word.isNotEmpty),
      );
  }

  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    if (!LocusCore.isInitialized) {
      await LocusCore.ensureInitialized();
    }
    await spellcheck_bridge.spellcheckLoadDefault();
    _loaded = true;
  }

  String _normalize(String raw) {
    return raw.trim().replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
  }

  bool isKnownWord(String rawWord) {
    final word = rawWord.trim();
    if (word.isEmpty) return true;
    try {
      return spellcheck_bridge.spellcheckIsKnownWord(
        word: word,
        languages: activeLanguages,
        personalWords: _allowlist.toList(growable: false),
      );
    } catch (_) {
      return false;
    }
  }

  void addPersonalWord(String word) {
    final normalized = _normalize(word);
    if (normalized.isEmpty) return;
    _allowlist.add(word.trim());
  }

  void removePersonalWord(String word) {
    final normalized = _normalize(word);
    _allowlist.removeWhere((existing) => _normalize(existing) == normalized);
  }

  List<String> suggestionsFor(String rawWord, {int limit = 5}) {
    final word = rawWord.trim();
    if (word.isEmpty || limit <= 0) return const <String>[];
    try {
      return spellcheck_bridge.spellcheckSuggest(
        word: word,
        languages: activeLanguages,
        personalWords: _allowlist.toList(growable: false),
        limit: limit,
      );
    } catch (_) {
      return const <String>[];
    }
  }

  /// Finds unique misspelled words in Markdown/plain text, skipping code,
  /// links, tags and frontmatter.
  Future<List<SpellIssue>> checkText(String rawText) async {
    await ensureLoaded();
    final issues = spellcheck_bridge.spellcheckCheckText(
      text: rawText,
      languages: activeLanguages,
      personalWords: _allowlist.toList(growable: false),
      markdown: true,
      dedupe: true,
    );
    return issues
        .map(
          (issue) => SpellIssue(
            word: issue.word,
            start: issue.start.toInt(),
            end: issue.end.toInt(),
            suggestions: List<String>.unmodifiable(issue.suggestions),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<List<SuggestionSpan>?> fetchSpellCheckSuggestions(
    Locale locale,
    String text,
  ) async {
    await ensureLoaded();
    final issues = spellcheck_bridge.spellcheckCheckText(
      text: text,
      languages: activeLanguages,
      personalWords: _allowlist.toList(growable: false),
      markdown: false,
      dedupe: false,
    );
    final spans = <SuggestionSpan>[
      for (final issue in issues)
        SuggestionSpan(
          TextRange(start: issue.start.toInt(), end: issue.end.toInt()),
          List<String>.unmodifiable(issue.suggestions),
        ),
    ];
    return spans;
  }
}
