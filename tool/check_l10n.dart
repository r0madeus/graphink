// Verifies that every ARB key exists in both English and Turkish files and
// that placeholder names match. Run from the project root:
//   dart run tool/check_l10n.dart
import 'dart:convert';
import 'dart:io';

void main() {
  final en = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync()) as Map<String, dynamic>;
  final tr = jsonDecode(File('lib/l10n/app_tr.arb').readAsStringSync()) as Map<String, dynamic>;
  final enKeys = en.keys.where((k) => !k.startsWith('@')).toSet();
  final trKeys = tr.keys.where((k) => !k.startsWith('@')).toSet();
  final problems = <String>[];
  for (final key in enKeys.difference(trKeys)) {
    problems.add('Missing in app_tr.arb: $key');
  }
  for (final key in trKeys.difference(enKeys)) {
    problems.add('Missing in app_en.arb: $key');
  }
  final placeholder = RegExp(r'\{([a-zA-Z0-9_]+)\}');
  for (final key in enKeys.intersection(trKeys)) {
    final enNames = placeholder.allMatches(en[key].toString()).map((m) => m.group(1)).toSet();
    final trNames = placeholder.allMatches(tr[key].toString()).map((m) => m.group(1)).toSet();
    if (enNames.length != trNames.length || !enNames.containsAll(trNames)) {
      problems.add('Placeholder mismatch for $key: en=$enNames tr=$trNames');
    }
  }
  if (problems.isEmpty) {
    stdout.writeln('l10n ok: ${enKeys.length} keys present in both locales');
  } else {
    for (final problem in problems) {
      stderr.writeln(problem);
    }
    exitCode = 1;
  }
}
