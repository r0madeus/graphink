import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Mobile Formatting Keyboard & Markdown Gamepad strip for one-thumb / two-thumb
/// Markdown editing on phones and tablets.
class MobileMarkdownGamepad extends StatefulWidget {
  const MobileMarkdownGamepad({
    required this.onInsertSnippet,
    required this.onMoveCursor,
    required this.onIndent,
    super.key,
  });

  /// Inserts or wraps Markdown snippet at the active editor cursor.
  final void Function(String snippet, int cursorOffsetFromEnd) onInsertSnippet;

  /// Moves cursor by character delta (-1 left, +1 right) or line delta.
  final void Function({int charDelta, int lineDelta}) onMoveCursor;

  /// Indents (+1) or outdents (-1) the current line.
  final ValueChanged<int> onIndent;

  @override
  State<MobileMarkdownGamepad> createState() => _MobileMarkdownGamepadState();
}

class _MobileMarkdownGamepadState extends State<MobileMarkdownGamepad> {
  bool _gamepadMode = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(top: BorderSide(color: AppTokens.border, width: 1)),
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: InkWell(
              onTap: () => setState(() => _gamepadMode = !_gamepadMode),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: _gamepadMode ? AppTokens.elevated : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  border: Border.all(color: AppTokens.border),
                ),
                child: Icon(
                  _gamepadMode ? LucideIcons.type : LucideIcons.gamepad2,
                  size: 14,
                  color: AppTokens.inkPrimary,
                ),
              ),
            ),
          ),
          VerticalDivider(width: 1, color: AppTokens.border),
          Expanded(
            child: _gamepadMode ? _buildGamepadStrip() : _buildFormatStrip(),
          ),
        ],
      ),
    );
  }

  Widget _buildFormatStrip() {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      children: [
        _key('H1', () => widget.onInsertSnippet('# ', 0)),
        _key('H2', () => widget.onInsertSnippet('## ', 0)),
        _key('B', () => widget.onInsertSnippet('****', 2)),
        _key('I', () => widget.onInsertSnippet('**', 1)),
        _key('~~', () => widget.onInsertSnippet('~~~~', 2)),
        _key('==', () => widget.onInsertSnippet('====', 2)),
        _key('` `', () => widget.onInsertSnippet('``', 1)),
        _key('[ ]', () => widget.onInsertSnippet('- [ ] ', 0)),
        _key('[[ ]]', () => widget.onInsertSnippet('[[]]', 2)),
        _key('>', () => widget.onInsertSnippet('> ', 0)),
        _key(r'$$', () => widget.onInsertSnippet('\$\$\n\n\$\$', 3)),
        _key('[^1]', () => widget.onInsertSnippet('[^1]', 0)),
        _key(
          'Table',
          () => widget.onInsertSnippet(
            '| Col 1 | Col 2 |\n| --- | --- |\n|  |  |\n',
            0,
          ),
        ),
      ],
    );
  }

  Widget _buildGamepadStrip() {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      children: [
        _iconKey(LucideIcons.arrowLeft, () => widget.onMoveCursor(charDelta: -1)),
        _iconKey(LucideIcons.arrowRight, () => widget.onMoveCursor(charDelta: 1)),
        _iconKey(LucideIcons.arrowUp, () => widget.onMoveCursor(lineDelta: -1)),
        _iconKey(LucideIcons.arrowDown, () => widget.onMoveCursor(lineDelta: 1)),
        _iconKey(LucideIcons.indentDecrease, () => widget.onIndent(-1)),
        _iconKey(LucideIcons.indentIncrease, () => widget.onIndent(1)),
      ],
    );
  }

  Widget _key(String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppTokens.elevated,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          child: Text(
            label,
            style: AppTheme.mono(
              size: AppTokens.textKicker,
              color: AppTokens.inkPrimary,
              weight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _iconKey(IconData icon, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: Container(
          width: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppTokens.elevated,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          child: Icon(icon, size: 15, color: AppTokens.inkPrimary),
        ),
      ),
    );
  }
}
