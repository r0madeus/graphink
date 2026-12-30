import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'responsive_utils.dart';

/// Unified Obsidian-style modal container used across Locus overlays
/// (Settings, Global Search, Quick Switcher, Command Palette, Context Panel,
/// Vault Manager, Plugin Manager, Workspace Layouts, Relation Query).
class LocusModalShell extends StatelessWidget {
  const LocusModalShell({
    required this.child,
    this.width,
    this.maxWidth = 680,
    this.maxHeight,
    this.title,
    this.titleIcon,
    this.trailingActions = const <Widget>[],
    this.onClose,
    this.closeTooltip,
    this.showHeader = true,
    super.key,
  });

  final Widget child;
  final double? width;
  final double maxWidth;
  final double? maxHeight;
  final String? title;
  final IconData? titleIcon;
  final List<Widget> trailingActions;
  final VoidCallback? onClose;
  final String? closeTooltip;
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final touch = isTouchLayout(context);
    final resolvedWidth = width ??
        (screen.width - (touch ? 16 : 40)).clamp(280.0, maxWidth);
    final resolvedMaxHeight = maxHeight ?? (screen.height * 0.82);

    return SafeArea(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: resolvedWidth,
          constraints: BoxConstraints(maxHeight: resolvedMaxHeight),
          decoration: BoxDecoration(
            color: AppTokens.overlay,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: AppTokens.borderSubtle, width: 1),
            boxShadow: AppTheme.elevatedShadow(),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showHeader && (title != null || onClose != null))
                Container(
                  height: touch ? AppTokens.mobileTopBarHeight : AppTokens.modalHeaderHeight,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTokens.surface,
                    border: Border(
                      bottom: BorderSide(
                        color: AppTokens.borderSubtle,
                        width: 0.75,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      if (titleIcon != null) ...[
                        Icon(
                          titleIcon,
                          size: AppTokens.iconMd,
                          color: AppTokens.inkSecondary,
                        ),
                        const SizedBox(width: AppTokens.space2 + 2),
                      ],
                      if (title != null)
                        Expanded(
                          child: Text(
                            title!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ui(
                              size: AppTokens.textSection,
                              weight: FontWeight.w600,
                              color: AppTokens.inkPrimary,
                            ),
                          ),
                        )
                      else
                        const Spacer(),
                      ...trailingActions,
                      if (onClose != null) ...[
                        const SizedBox(width: AppTokens.space2),
                        LocusModalCloseButton(
                          onPressed: onClose!,
                          tooltip: closeTooltip,
                        ),
                      ],
                    ],
                  ),
                ),
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Consistent modal close button (32x32 on desktop, 44x44 on touch).
class LocusModalCloseButton extends StatelessWidget {
  const LocusModalCloseButton({
    required this.onPressed,
    this.tooltip,
    super.key,
  });

  final VoidCallback onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final touch = isTouchLayout(context);
    final size = touch ? kMinTouchTarget : 32.0;
    final button = SizedBox(
      width: size,
      height: size,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Center(
          child: Icon(
            LucideIcons.x,
            size: touch ? AppTokens.iconMd : AppTokens.iconSm,
            color: AppTokens.inkSecondary,
          ),
        ),
      ),
    );
    if (tooltip == null || tooltip!.isEmpty) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}
