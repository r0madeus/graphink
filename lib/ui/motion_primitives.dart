import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Smoothly animates a modal overlay (Settings, Quick Switcher, Command
/// Palette, Search, etc.) with a subtle fade and scale transition while
/// respecting [reducedMotion].
class AnimatedOverlayTransition extends StatelessWidget {
  const AnimatedOverlayTransition({
    required this.visible,
    required this.child,
    required this.onDismiss,
    this.reducedMotion = false,
    this.backdropAlpha = 0.48,
    super.key,
  });

  final bool visible;
  final Widget? child;
  final VoidCallback onDismiss;
  final bool reducedMotion;
  final double backdropAlpha;

  @override
  Widget build(BuildContext context) {
    final duration = AppTokens.duration(
      AppTokens.motionModal,
      reducedMotion: reducedMotion,
    );
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: AppTokens.curveStandard,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (widget, animation) {
          if (reducedMotion) return widget;
          final scale = Tween<double>(
            begin: 0.965,
            end: 1.0,
          ).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(scale: scale, child: widget),
          );
        },
        child: visible && child != null
            ? Stack(
                key: ValueKey<Object?>(child!.key ?? child.runtimeType),
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onDismiss,
                      child: ColoredBox(
                        color: Colors.black.withValues(alpha: backdropAlpha),
                      ),
                    ),
                  ),
                  Center(child: child!),
                ],
              )
            : const SizedBox.shrink(key: ValueKey<String>('overlay_none')),
      ),
    );
  }
}

/// Smoothly expands or collapses a desktop sidebar horizontally without
/// snapping layout abruptly.
class AnimatedSidebarHost extends StatelessWidget {
  const AnimatedSidebarHost({
    required this.visible,
    required this.width,
    required this.child,
    this.reducedMotion = false,
    this.fromRight = false,
    super.key,
  });

  final bool visible;
  final double width;
  final Widget child;
  final bool reducedMotion;
  final bool fromRight;

  @override
  Widget build(BuildContext context) {
    final duration = AppTokens.duration(
      AppTokens.motionPanel,
      reducedMotion: reducedMotion,
    );
    return ClipRect(
      child: AnimatedContainer(
        duration: duration,
        curve: AppTokens.curveStandard,
        width: visible ? width : 0,
        child: visible
            ? OverflowBox(
                alignment: fromRight
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                minWidth: width,
                maxWidth: width,
                child: child,
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

/// Smoothly slides an edge drawer (left, right, or bottom) into view over a
/// dimmed backdrop, used on phones and tablets.
class AnimatedEdgeDrawer extends StatelessWidget {
  const AnimatedEdgeDrawer({
    required this.visible,
    required this.alignment,
    required this.beginOffset,
    required this.onDismiss,
    required this.child,
    this.reducedMotion = false,
    this.backdropAlpha = 0.45,
    super.key,
  });

  final bool visible;
  final Alignment alignment;
  final Offset beginOffset;
  final VoidCallback onDismiss;
  final Widget child;
  final bool reducedMotion;
  final double backdropAlpha;

  @override
  Widget build(BuildContext context) {
    final duration = AppTokens.duration(
      AppTokens.motionPanel,
      reducedMotion: reducedMotion,
    );
    return IgnorePointer(
      ignoring: !visible,
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedOpacity(
              duration: duration,
              curve: AppTokens.curveStandard,
              opacity: visible ? 1.0 : 0.0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onDismiss,
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: backdropAlpha),
                ),
              ),
            ),
          ),
          Align(
            alignment: alignment,
            child: AnimatedSlide(
              duration: duration,
              curve: AppTokens.curveEmphasized,
              offset: visible ? Offset.zero : beginOffset,
              child: visible ? child : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Smoothly fades and slides a floating popover (such as graph filters).
class AnimatedPopoverCard extends StatelessWidget {
  const AnimatedPopoverCard({
    required this.visible,
    required this.child,
    this.reducedMotion = false,
    super.key,
  });

  final bool visible;
  final Widget child;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final duration = AppTokens.duration(
      AppTokens.motionMicro,
      reducedMotion: reducedMotion,
    );
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        duration: duration,
        curve: AppTokens.curveStandard,
        opacity: visible ? 1.0 : 0.0,
        child: AnimatedSlide(
          duration: duration,
          curve: AppTokens.curveStandard,
          offset: visible ? Offset.zero : const Offset(0, -0.04),
          child: visible ? child : const SizedBox.shrink(),
        ),
      ),
    );
  }
}
