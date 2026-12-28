import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_localizations.dart';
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
    final l10n = AppLocalizations.of(context)!;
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
            tooltip: _gamepadMode ? l10n.mobileFormattingTooltip : l10n.mobileCursorIndentTooltip,
            onTap: () => setState(() => _gamepadMode = !_gamepadMode),
          ),
          Expanded(
            child: _gamepadMode ? _buildGamepadStrip(l10n) : _buildFormatStrip(l10n),
          ),
          if (widget.onDismissKeyboard != null)
            _iconButton(
              icon: LucideIcons.chevronDown,
              tooltip: l10n.mobileHideKeyboard,
              onTap: widget.onDismissKeyboard!,
            ),
        ],
      ),
    );
  }

  Widget _buildFormatStrip(AppLocalizations l10n) {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      children: [
        if (widget.onOpenInsertSheet != null)
          _iconButton(
            icon: LucideIcons.plus,
            tooltip: l10n.mobileInsert,
            onTap: widget.onOpenInsertSheet!,
          ),
        _textButton('H1', () => widget.onInsertSnippet('# ', 0)),
        _textButton('H2', () => widget.onInsertSnippet('## ', 0)),
        _iconButton(
          icon: LucideIcons.bold,
          tooltip: l10n.mobileEditorBold,
          onTap: () => widget.onInsertSnippet('****', 2),
        ),
        _iconButton(
          icon: LucideIcons.italic,
          tooltip: l10n.mobileItalic,
          onTap: () => widget.onInsertSnippet('**', 1),
        ),
        _iconButton(
          icon: LucideIcons.squareCheck,
          tooltip: l10n.mobileChecklist,
          onTap: () => widget.onInsertSnippet('- [ ] ', 0),
        ),
        _textButton('[[', () => widget.onInsertSnippet('[[]]', 2)),
        _iconButton(
          icon: LucideIcons.quote,
          tooltip: l10n.mobileQuote,
          onTap: () => widget.onInsertSnippet('> ', 0),
        ),
        _iconButton(
          icon: LucideIcons.code,
          tooltip: l10n.mobileInlineCode,
          onTap: () => widget.onInsertSnippet('``', 1),
        ),
        _iconButton(
          icon: LucideIcons.strikethrough,
          tooltip: l10n.mobileStrikethrough,
          onTap: () => widget.onInsertSnippet('~~~~', 2),
        ),
        _iconButton(
          icon: LucideIcons.highlighter,
          tooltip: l10n.mobileHighlight,
          onTap: () => widget.onInsertSnippet('====', 2),
        ),
        if (widget.onUndo != null)
          _iconButton(
            icon: LucideIcons.undo2,
            tooltip: l10n.undoLabel,
            onTap: widget.onUndo!,
          ),
        if (widget.onRedo != null)
          _iconButton(
            icon: LucideIcons.redo2,
            tooltip: l10n.redoLabel,
            onTap: widget.onRedo!,
          ),
      ],
    );
  }

  Widget _buildGamepadStrip(AppLocalizations l10n) {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      children: [
        _iconButton(
          icon: LucideIcons.arrowLeft,
          tooltip: l10n.mobileMoveLeft,
          onTap: () => widget.onMoveCursor(charDelta: -1),
        ),
        _iconButton(
          icon: LucideIcons.arrowRight,
          tooltip: l10n.mobileMoveRight,
          onTap: () => widget.onMoveCursor(charDelta: 1),
        ),
        _iconButton(
          icon: LucideIcons.arrowUp,
          tooltip: l10n.mobileMoveUp,
          onTap: () => widget.onMoveCursor(lineDelta: -1),
        ),
        _iconButton(
          icon: LucideIcons.arrowDown,
          tooltip: l10n.mobileMoveDown,
          onTap: () => widget.onMoveCursor(lineDelta: 1),
        ),
        _iconButton(
          icon: LucideIcons.indentDecrease,
          tooltip: l10n.mobileOutdent,
          onTap: () => widget.onIndent(-1),
        ),
        _iconButton(
          icon: LucideIcons.indentIncrease,
          tooltip: l10n.mobileIndent,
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
          width: 44,
          height: 44,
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
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: active
              ? BoxDecoration(
                  color: AppTokens.elevated,
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                )
              : null,
          child: Icon(
            icon,
            size: 18,
            color: active ? AppTokens.inkPrimary : AppTokens.inkSecondary,
          ),
        ),
      ),
    );
    if (tooltip == null) return child;
    return Tooltip(message: tooltip, child: child);
  }
}
