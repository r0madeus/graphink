import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Obsidian Mobile-style unboxed 44px keyboard accessory bar for clean
/// Markdown formatting, cursor navigation, media insertion, and keyboard dismiss.
class MobileMarkdownGamepad extends StatefulWidget {
  const MobileMarkdownGamepad({
    required this.onInsertSnippet,
    required this.onMoveCursor,
    required this.onIndent,
    this.onOpenInsertSheet,
    this.onUndo,
    this.onRedo,
    this.onDismissKeyboard,
    super.key,
  });

  /// Inserts or wraps Markdown snippet at the active editor cursor.
  final void Function(String snippet, int cursorOffsetFromEnd) onInsertSnippet;

  /// Moves cursor by character delta (-1 left, +1 right) or line delta.
  final void Function({int charDelta, int lineDelta}) onMoveCursor;

  /// Indents (+1) or outdents (-1) the current line.
  final ValueChanged<int> onIndent;

  /// Opens the unified Insert bottom sheet (voice, camera, image, relations, table).
  final VoidCallback? onOpenInsertSheet;

  /// Triggers undo in the active editor.
  final VoidCallback? onUndo;

  /// Triggers redo in the active editor.
  final VoidCallback? onRedo;

  /// Dismisses the on-screen keyboard.
  final VoidCallback? onDismissKeyboard;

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
        border: Border(
          top: BorderSide(
            color: AppTokens.border.withValues(alpha: 0.5),
            width: 0.75,
          ),
        ),
      ),
      child: Row(
        children: [
          _iconButton(
            icon: _gamepadMode ? LucideIcons.type : LucideIcons.gamepad2,
            active: _gamepadMode,
            tooltip: _gamepadMode ? 'Formatting' : 'Cursor & indent',
            onTap: () => setState(() => _gamepadMode = !_gamepadMode),
          ),
          Expanded(
            child: _gamepadMode ? _buildGamepadStrip() : _buildFormatStrip(),
          ),
          if (widget.onDismissKeyboard != null)
            _iconButton(
              icon: LucideIcons.chevronDown,
              tooltip: 'Hide keyboard',
              onTap: widget.onDismissKeyboard!,
            ),
        ],
      ),
    );
  }

  Widget _buildFormatStrip() {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      children: [
        if (widget.onOpenInsertSheet != null)
          _iconButton(
            icon: LucideIcons.plus,
            tooltip: 'Insert',
            onTap: widget.onOpenInsertSheet!,
          ),
        _textButton('H1', () => widget.onInsertSnippet('# ', 0)),
        _textButton('H2', () => widget.onInsertSnippet('## ', 0)),
        _iconButton(
          icon: LucideIcons.bold,
          tooltip: 'Bold',
          onTap: () => widget.onInsertSnippet('****', 2),
        ),
        _iconButton(
          icon: LucideIcons.italic,
          tooltip: 'Italic',
          onTap: () => widget.onInsertSnippet('**', 1),
        ),
        _iconButton(
          icon: LucideIcons.squareCheck,
          tooltip: 'Checklist',
          onTap: () => widget.onInsertSnippet('- [ ] ', 0),
        ),
        _textButton('[[', () => widget.onInsertSnippet('[[]]', 2)),
        _iconButton(
          icon: LucideIcons.quote,
          tooltip: 'Quote',
          onTap: () => widget.onInsertSnippet('> ', 0),
        ),
        _iconButton(
          icon: LucideIcons.code,
          tooltip: 'Inline code',
          onTap: () => widget.onInsertSnippet('``', 1),
        ),
        _iconButton(
          icon: LucideIcons.strikethrough,
          tooltip: 'Strikethrough',
          onTap: () => widget.onInsertSnippet('~~~~', 2),
        ),
        _iconButton(
          icon: LucideIcons.highlighter,
          tooltip: 'Highlight',
          onTap: () => widget.onInsertSnippet('====', 2),
        ),
        if (widget.onUndo != null)
          _iconButton(
            icon: LucideIcons.undo2,
            tooltip: 'Undo',
            onTap: widget.onUndo!,
          ),
        if (widget.onRedo != null)
          _iconButton(
            icon: LucideIcons.redo2,
            tooltip: 'Redo',
            onTap: widget.onRedo!,
          ),
      ],
    );
  }

  Widget _buildGamepadStrip() {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      children: [
        _iconButton(
          icon: LucideIcons.arrowLeft,
          tooltip: 'Move left',
          onTap: () => widget.onMoveCursor(charDelta: -1),
        ),
        _iconButton(
          icon: LucideIcons.arrowRight,
          tooltip: 'Move right',
          onTap: () => widget.onMoveCursor(charDelta: 1),
        ),
        _iconButton(
          icon: LucideIcons.arrowUp,
          tooltip: 'Move up',
          onTap: () => widget.onMoveCursor(lineDelta: -1),
        ),
        _iconButton(
          icon: LucideIcons.arrowDown,
          tooltip: 'Move down',
          onTap: () => widget.onMoveCursor(lineDelta: 1),
        ),
        _iconButton(
          icon: LucideIcons.indentDecrease,
          tooltip: 'Outdent',
          onTap: () => widget.onIndent(-1),
        ),
        _iconButton(
          icon: LucideIcons.indentIncrease,
          tooltip: 'Indent',
          onTap: () => widget.onIndent(1),
        ),
      ],
    );
  }

  Widget _textButton(String label, VoidCallback onTap) {
    return Center(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: SizedBox(
          width: 38,
          height: 36,
          child: Center(
            child: Text(
              label,
              style: AppTheme.mono(
                size: 12,
                color: AppTokens.inkSecondary,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _iconButton({
    required IconData icon,
    required VoidCallback onTap,
    String? tooltip,
    bool active = false,
  }) {
    final child = Center(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: Container(
          width: 38,
          height: 36,
          alignment: Alignment.center,
          decoration: active
              ? BoxDecoration(
                  color: AppTokens.elevated,
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                )
              : null,
          child: Icon(
            icon,
            size: 17,
            color: active ? AppTokens.inkPrimary : AppTokens.inkSecondary,
          ),
        ),
      ),
    );
    if (tooltip == null) return child;
    return Tooltip(message: tooltip, child: child);
  }
}
