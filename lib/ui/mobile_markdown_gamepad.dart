import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Obsidian Mobile-style unboxed 44px keyboard accessory bar for smart
/// Markdown wrapping, line-start block toggles, long-press cursor navigation,
/// accessible undo/redo, media insertion, and keyboard dismiss.
class MobileMarkdownGamepad extends StatefulWidget {
  const MobileMarkdownGamepad({
    required this.onInsertSnippet,
    required this.onMoveCursor,
    required this.onIndent,
    this.onWrapSelection,
    this.onToggleLinePrefix,
    this.onOpenInsertSheet,
    this.onUndo,
    this.onRedo,
    this.canUndo = true,
    this.canRedo = true,
    this.onDismissKeyboard,
    super.key,
  });

  /// Inserts raw Markdown snippet at the active editor cursor.
  final void Function(String snippet, int cursorOffsetFromEnd) onInsertSnippet;

  /// Wraps the active selection (or inserts pair with centered cursor).
  final void Function(String prefix, [String? suffix])? onWrapSelection;

  /// Toggles a line-start block prefix (e.g. `# `, `- [ ] `, `> `).
  final ValueChanged<String>? onToggleLinePrefix;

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

  /// Whether undo is currently available.
  final bool canUndo;

  /// Whether redo is currently available.
  final bool canRedo;

  /// Dismisses the on-screen keyboard.
  final VoidCallback? onDismissKeyboard;

  @override
  State<MobileMarkdownGamepad> createState() => _MobileMarkdownGamepadState();
}

class _MobileMarkdownGamepadState extends State<MobileMarkdownGamepad> {
  bool _gamepadMode = false;
  Timer? _repeatTimer;

  @override
  void dispose() {
    _repeatTimer?.cancel();
    super.dispose();
  }

  void _haptic() {
    HapticFeedback.selectionClick();
  }

  void _wrap(String prefix, String fallbackSnippet, int fallbackOffset) {
    _haptic();
    final wrap = widget.onWrapSelection;
    if (wrap != null) {
      wrap(prefix);
    } else {
      widget.onInsertSnippet(fallbackSnippet, fallbackOffset);
    }
  }

  void _linePrefix(String prefix) {
    _haptic();
    final toggle = widget.onToggleLinePrefix;
    if (toggle != null) {
      toggle(prefix);
    } else {
      widget.onInsertSnippet(prefix, 0);
    }
  }

  void _startRepeat(VoidCallback action) {
    _repeatTimer?.cancel();
    _haptic();
    action();
    _repeatTimer = Timer.periodic(
      const Duration(milliseconds: 90),
      (_) => action(),
    );
  }

  void _stopRepeat() {
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
        child: Row(
          children: [
            Expanded(
              child: Container(
                key: const ValueKey<String>('mobile-editor-toolbar-pill'),
                height: 48,
                decoration: BoxDecoration(
                  color: AppTokens.elevated.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                  border: Border.all(
                    color: AppTokens.borderSubtle,
                    width: 0.75,
                  ),
                  boxShadow: AppTheme.floatingShadow(),
                ),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  children: [
                    const SizedBox(width: 2),
                    _iconButton(
                      icon: _gamepadMode
                          ? LucideIcons.type
                          : LucideIcons.gamepad2,
                      active: _gamepadMode,
                      tooltip: _gamepadMode
                          ? l10n.mobileFormattingTooltip
                          : l10n.mobileCursorIndentTooltip,
                      onTap: () {
                        _haptic();
                        setState(() => _gamepadMode = !_gamepadMode);
                      },
                    ),
                    Expanded(
                      child: _gamepadMode
                          ? _buildGamepadStrip(l10n)
                          : ShaderMask(
                              shaderCallback: (bounds) => const LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: <Color>[
                                  Colors.white,
                                  Colors.white,
                                  Colors.transparent,
                                ],
                                stops: <double>[0.0, 0.9, 1.0],
                              ).createShader(bounds),
                              blendMode: BlendMode.dstIn,
                              child: _buildFormatStrip(l10n),
                            ),
                    ),
                    const SizedBox(width: 2),
                  ],
                ),
              ),
            ),
            if (widget.onDismissKeyboard != null) ...[
              const SizedBox(width: 8),
              Tooltip(
                message: l10n.mobileHideKeyboard,
                child: Semantics(
                  button: true,
                  label: l10n.mobileHideKeyboard,
                  child: InkWell(
                    key: const ValueKey<String>('mobile-editor-toolbar-dismiss'),
                    customBorder: const CircleBorder(),
                    onTap: () {
                      _haptic();
                      widget.onDismissKeyboard!();
                    },
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppTokens.elevated.withValues(alpha: 0.96),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppTokens.borderSubtle,
                          width: 0.75,
                        ),
                      ),
                      child: Icon(
                        LucideIcons.chevronDown,
                        size: AppTokens.iconSm,
                        color: AppTokens.inkSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFormatStrip(AppLocalizations l10n) {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      children: [
        if (widget.onOpenInsertSheet != null)
          _iconButton(
            icon: LucideIcons.plus,
            tooltip: l10n.mobileInsert,
            onTap: () {
              _haptic();
              widget.onOpenInsertSheet!();
            },
          ),
        if (widget.onUndo != null)
          _iconButton(
            icon: LucideIcons.undo2,
            tooltip: l10n.undoLabel,
            enabled: widget.canUndo,
            onTap: () {
              _haptic();
              widget.onUndo!();
            },
          ),
        if (widget.onRedo != null)
          _iconButton(
            icon: LucideIcons.redo2,
            tooltip: l10n.redoLabel,
            enabled: widget.canRedo,
            onTap: () {
              _haptic();
              widget.onRedo!();
            },
          ),
        _textButton('H1', l10n.mobileH1, () => _linePrefix('# ')),
        _textButton('H2', l10n.mobileH2, () => _linePrefix('## ')),
        _iconButton(
          icon: LucideIcons.bold,
          tooltip: l10n.mobileEditorBold,
          onTap: () => _wrap('**', '****', 2),
        ),
        _iconButton(
          icon: LucideIcons.italic,
          tooltip: l10n.mobileItalic,
          onTap: () => _wrap('*', '**', 1),
        ),
        _iconButton(
          icon: LucideIcons.squareCheck,
          tooltip: l10n.mobileChecklist,
          onTap: () => _linePrefix('- [ ] '),
        ),
        _iconButton(
          icon: LucideIcons.list,
          tooltip: l10n.mobileBulletList,
          onTap: () => _linePrefix('- '),
        ),
        _iconButton(
          icon: LucideIcons.listOrdered,
          tooltip: l10n.mobileNumberedList,
          onTap: () => _linePrefix('1. '),
        ),
        _textButton('[[', l10n.mobileWikiLink, () {
          _haptic();
          widget.onInsertSnippet('[[', 0);
        }),
        _textButton('H3', l10n.mobileH3, () => _linePrefix('### ')),
        _iconButton(
          icon: LucideIcons.quote,
          tooltip: l10n.mobileQuote,
          onTap: () => _linePrefix('> '),
        ),
        _iconButton(
          icon: LucideIcons.code,
          tooltip: l10n.mobileInlineCode,
          onTap: () => _wrap('`', '``', 1),
        ),
        _iconButton(
          icon: LucideIcons.strikethrough,
          tooltip: l10n.mobileStrikethrough,
          onTap: () => _wrap('~~', '~~~~', 2),
        ),
        _iconButton(
          icon: LucideIcons.highlighter,
          tooltip: l10n.mobileHighlight,
          onTap: () => _wrap('==', '====', 2),
        ),
      ],
    );
  }

  Widget _buildGamepadStrip(AppLocalizations l10n) {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      children: [
        _repeatableIconButton(
          icon: LucideIcons.arrowLeft,
          tooltip: l10n.mobileMoveLeft,
          onAction: () => widget.onMoveCursor(charDelta: -1),
        ),
        _repeatableIconButton(
          icon: LucideIcons.arrowRight,
          tooltip: l10n.mobileMoveRight,
          onAction: () => widget.onMoveCursor(charDelta: 1),
        ),
        _repeatableIconButton(
          icon: LucideIcons.arrowUp,
          tooltip: l10n.mobileMoveUp,
          onAction: () => widget.onMoveCursor(lineDelta: -1),
        ),
        _repeatableIconButton(
          icon: LucideIcons.arrowDown,
          tooltip: l10n.mobileMoveDown,
          onAction: () => widget.onMoveCursor(lineDelta: 1),
        ),
        _iconButton(
          icon: LucideIcons.indentDecrease,
          tooltip: l10n.mobileOutdent,
          onTap: () {
            _haptic();
            widget.onIndent(-1);
          },
        ),
        _iconButton(
          icon: LucideIcons.indentIncrease,
          tooltip: l10n.mobileIndent,
          onTap: () {
            _haptic();
            widget.onIndent(1);
          },
        ),
      ],
    );
  }

  Widget _textButton(String label, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Center(
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            hoverColor: AppTokens.hoverBg,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTokens.elevated.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  ),
                  child: Text(
                    label,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkSecondary,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _repeatableIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onAction,
  }) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: GestureDetector(
          onLongPressStart: (_) => _startRepeat(onAction),
          onLongPressEnd: (_) => _stopRepeat(),
          onLongPressCancel: _stopRepeat,
          child: Center(
            child: InkWell(
              onTap: () {
                _haptic();
                onAction();
              },
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              hoverColor: AppTokens.hoverBg,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: Icon(
                    icon,
                    size: AppTokens.iconSm,
                    color: AppTokens.inkSecondary,
                  ),
                ),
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
    bool enabled = true,
  }) {
    final color = !enabled
        ? AppTokens.inkMuted.withValues(alpha: 0.4)
        : (active ? AppTokens.accentPrimary : AppTokens.inkSecondary);
    final child = Center(
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: active
              ? BoxDecoration(
                  color: AppTokens.activeBg,
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                )
              : null,
          child: Icon(icon, size: AppTokens.iconSm, color: color),
        ),
      ),
    );
    if (tooltip == null) return child;
    return Tooltip(
      message: tooltip,
      child: Semantics(button: true, enabled: enabled, label: tooltip, child: child),
    );
  }
}
