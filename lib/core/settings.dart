import 'package:flutter/foundation.dart';

import '../l10n/app_localizations.dart';

typedef SettingLabelBuilder = String Function(AppLocalizations l10n);

enum SettingKind { toggle, text, number, dropdown }

/// Declarative setting field rendered by the generic settings screen.
class SettingField {
  const SettingField({
    required this.key,
    required this.label,
    required this.kind,
    this.defaultValue,
    this.options = const <String>[],
    this.optionLabelBuilder,
  });

  final String key;
  final SettingLabelBuilder label;
  final SettingKind kind;
  final Object? defaultValue;
  final List<String> options;
  final String Function(AppLocalizations l10n, String option)?
  optionLabelBuilder;
}

/// A module's settings schema.
class SettingsSchema {
  const SettingsSchema({required this.moduleId, required this.fields});

  final String moduleId;
  final List<SettingField> fields;
}

/// Persistent key/value settings store shared by modules and UI preferences.
class SettingsStore extends ChangeNotifier {
  SettingsStore([Map<String, dynamic>? initial]) {
    if (initial != null) {
      _values.addAll(Map<String, dynamic>.of(initial));
    }
  }

  final Map<String, dynamic> _values = <String, dynamic>{};
  Future<void> Function(Map<String, dynamic> values)? persister;

  T? get<T>(String key, [T? fallback]) {
    final value = _values[key];
    if (value is T) return value;
    return fallback;
  }

  bool getBool(String key, {bool fallback = false}) =>
      get<bool>(key, fallback) ?? fallback;

  String getString(String key, {String fallback = ''}) =>
      get<String>(key, fallback) ?? fallback;

  int getInt(String key, {int fallback = 0}) =>
      get<int>(key, fallback) ?? fallback;

  Future<void> set(String key, Object? value) async {
    if (_values[key] == value) return;
    _values[key] = value;
    notifyListeners();
    await persister?.call(export());
  }

  Map<String, dynamic> export() => Map<String, dynamic>.of(_values);

  void replaceAll(Map<String, dynamic> values) {
    _values
      ..clear()
      ..addAll(values);
    notifyListeners();
  }
}
