import 'package:flutter/services.dart';

/// Lightweight auto-pair formatter for Markdown writing: wraps typed opening
/// brackets/quotes, skips over an existing closing character, and deletes empty
/// pairs on backspace. Markdown emphasis markers (`*`, `_`, `` ` ``) pair only
/// when typing the first marker of the pair.
class AutoPairFormatter extends TextInputFormatter {
  AutoPairFormatter({this.enabled = true});

  final bool enabled;

  static const Map<String, String> _pairs = <String, String>{
    '(': ')',
    '[': ']',
    '{': '}',
    '"': '"',
    "'": "'",
    '`': '`',
    '*': '*',
    '_': '_',
  };

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!enabled) return newValue;
    final oldText = oldValue.text;
    final newText = newValue.text;
    final selection = newValue.selection;
    if (!selection.isValid || !selection.isCollapsed) return newValue;

    // Single inserted character.
    if (newText.length == oldText.length + 1 &&
        oldValue.selection.isValid &&
        oldValue.selection.isCollapsed) {
      final oldCursor = oldValue.selection.baseOffset.clamp(0, oldText.length);
      final newCursor = selection.baseOffset.clamp(0, newText.length);
      final inserted = newText.substring(
        oldCursor.clamp(0, newCursor),
        newCursor.clamp(oldCursor, newText.length),
      );
      if (inserted.length == 1) {
        // Skip over an existing closing character.
        if ((inserted == ')' ||
                inserted == ']' ||
                inserted == '}' ||
                inserted == '"' ||
                inserted == "'" ||
                inserted == '`') &&
            newCursor < newText.length &&
            newText[newCursor] == inserted) {
          return TextEditingValue(
            text: oldText,
            selection: TextSelection.collapsed(offset: newCursor),
          );
        }
        final close = _pairs[inserted];
        if (close != null) {
          // Do not double-close if a matching closer already follows.
          if ((inserted == '(' || inserted == '[' || inserted == '{') &&
              newCursor < newText.length &&
              newText[newCursor] == close) {
            return newValue;
          }
          // Only auto-close quotes/emphasis at token boundaries for * and _.
          if ((inserted == '*' || inserted == '_')) {
            final before = oldCursor > 0 ? oldText[oldCursor - 1] : '';
            final after = oldCursor < oldText.length ? oldText[oldCursor] : '';
            bool alnum(String c) => RegExp(r'[A-Za-z0-9]').hasMatch(c);
            if (alnum(before) || alnum(after)) return newValue;
          }
          final wrapped =
              '${newText.substring(0, newCursor)}$close'
              '${newText.substring(newCursor)}';
          return TextEditingValue(
            text: wrapped,
            selection: TextSelection.collapsed(offset: newCursor),
          );
        }
      }
    }

    // Backspace on an empty pair removes both characters.
    if (newText.length == oldText.length - 1 &&
        oldValue.selection.isValid &&
        oldValue.selection.isCollapsed) {
      final cursor = oldValue.selection.baseOffset.clamp(0, oldText.length);
      if (cursor > 0 && cursor < oldText.length) {
        final open = oldText[cursor - 1];
        final close = oldText[cursor];
        if (_pairs[open] == close &&
            newText ==
                oldText.substring(0, cursor - 1) + oldText.substring(cursor)) {
          return TextEditingValue(
            text:
                oldText.substring(0, cursor - 1) +
                oldText.substring(cursor + 1),
            selection: TextSelection.collapsed(offset: cursor - 1),
          );
        }
      }
    }
    return newValue;
  }
}
