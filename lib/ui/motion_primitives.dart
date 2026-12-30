import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Smoothly animates a modal overlay (Settings, Quick Switcher, Command
/// Palette, Search, etc.) with a fade backdrop and a subtle card scale
/// transition (only the modal card scales, never the full-screen backdrop)
/// while respecting [reducedMotion].
class AnimatedOverlayTransition extends StatefulWidget {
  const AnimatedOverlayTransition({
    required this.visible,
    required this.child,
    required this.onDismiss,
    this.reducedMotion = false,
    this.backdropAlpha,
    super.key,
  });

  final bool visible;
  final Widget? child;
  final VoidCallback onDismiss;
  final bool reducedMotion;
  final double? backdropAlpha;

  @override
  State<AnimatedOverlayTransition> createState() =>
      _AnimatedOverlayTransitionState();
}

class _AnimatedOverlayTransitionState extends State<AnimatedOverlayTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Widget? _renderedChild;

  @override
  void initState() {
    super.initState();
    _renderedChild = widget.child;
    _controller = AnimationController(
      vsync: this,
      duration: AppTokens.duration(
        AppTokens.motionModal,
        reducedMotion: widget.reducedMotion,
      ),
      value: widget.visible && widget.child != null ? 1.0 : 0.0,
    );
    _controller.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && !widget.visible && mounted) {
      setState(() => _renderedChild = null);
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedOverlayTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = AppTokens.duration(
      AppTokens.motionModal,
      reducedMotion: widget.reducedMotion,
    );
    final shouldShow = widget.visible && widget.child != null;
    if (shouldShow) {
      _renderedChild = widget.child;
      if (_controller.status != AnimationStatus.completed &&
          _controller.status != AnimationStatus.forward) {
        if (widget.reducedMotion) {
          _controller.value = 1.0;
        } else {
          _controller.forward();
        }
      }
    } else {
      if (widget.reducedMotion) {
        _controller.value = 0.0;
        _renderedChild = null;
      } else if (_controller.status != AnimationStatus.dismissed &&
          _controller.status != AnimationStatus.reverse) {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_onStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final active = _renderedChild != null && !_controller.isDismissed;
        if (!active && !widget.visible) {
          return const SizedBox.shrink();
        }
        final fade = CurvedAnimation(
          parent: _controller,
          curve: AppTokens.curveStandard,
          reverseCurve: Curves.easeInCubic,
        );
        final scale = Tween<double>(begin: 0.97, end: 1.0).animate(fade);
        final content = widget.visible ? widget.child : _renderedChild;
        return IgnorePointer(
          ignoring: !widget.visible,
          child: Stack(
            children: [
              Positioned.fill(
                child: FadeTransition(
                  opacity: fade,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onDismiss,
                    child: ColoredBox(
                      color: widget.backdropAlpha != null
                          ? AppTokens.scrimColor.withValues(
                              alpha: widget.backdropAlpha!,
                            )
                          : AppTokens.scrimColor,
                    ),
                  ),
                ),
              ),
              if (content != null)
                Center(
                  child: FadeTransition(
                    opacity: fade,
                    child: widget.reducedMotion
                        ? content
                        : ScaleTransition(scale: scale, child: content),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Smoothly expands or collapses a desktop sidebar horizontally without
/// snapping layout abruptly. Keeps child mounted through the collapse
/// animation and unmounts once fully dismissed; tracks pointer drags with
/// zero lag when [isResizing] is true.
class AnimatedSidebarHost extends StatefulWidget {
  const AnimatedSidebarHost({
    required this.visible,
    required this.width,
    required this.child,
    this.reducedMotion = false,
    this.fromRight = false,
    this.isResizing = false,
    super.key,
  });

  final bool visible;
  final double width;
  final Widget child;
  final bool reducedMotion;
  final bool fromRight;
  final bool isResizing;

  @override
  State<AnimatedSidebarHost> createState() => _AnimatedSidebarHostState();
}

class _AnimatedSidebarHostState extends State<AnimatedSidebarHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppTokens.duration(
        AppTokens.motionPanel,
        reducedMotion: widget.reducedMotion,
      ),
      value: widget.visible ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant AnimatedSidebarHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = AppTokens.duration(
      AppTokens.motionPanel,
      reducedMotion: widget.reducedMotion,
    );
    if (widget.visible != oldWidget.visible) {
      if (widget.reducedMotion || widget.isResizing) {
        _controller.value = widget.visible ? 1.0 : 0.0;
      } else if (widget.visible) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        if (_controller.isDismissed && !widget.visible) {
          return const SizedBox.shrink();
        }
        final factor = widget.isResizing
            ? (widget.visible ? 1.0 : 0.0)
            : AppTokens.curveStandard.transform(_controller.value);
        final currentWidth = widget.width * factor;
        return ClipRect(
          child: SizedBox(
            width: currentWidth,
            child: OverflowBox(
              alignment: widget.fromRight
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              minWidth: widget.width,
              maxWidth: widget.width,
              child: widget.child,
            ),
          ),
        );
      },
    );
  }
}

/// Smoothly slides an edge drawer (left, right, or bottom) into view over a
/// dimmed backdrop, used on phones and tablets. Keeps child mounted during
/// exit animation and unmounts once fully dismissed.
class AnimatedEdgeDrawer extends StatefulWidget {
  const AnimatedEdgeDrawer({
    required this.visible,
    required this.alignment,
    required this.beginOffset,
    required this.onDismiss,
    required this.child,
    this.reducedMotion = false,
    this.backdropAlpha,
    super.key,
  });

  final bool visible;
  final Alignment alignment;
  final Offset beginOffset;
  final VoidCallback onDismiss;
  final Widget child;
  final bool reducedMotion;
  final double? backdropAlpha;

  @override
  State<AnimatedEdgeDrawer> createState() => _AnimatedEdgeDrawerState();
}

class _AnimatedEdgeDrawerState extends State<AnimatedEdgeDrawer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppTokens.duration(
        AppTokens.motionPanel,
        reducedMotion: widget.reducedMotion,
      ),
      value: widget.visible ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant AnimatedEdgeDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = AppTokens.duration(
      AppTokens.motionPanel,
      reducedMotion: widget.reducedMotion,
    );
    if (widget.visible != oldWidget.visible) {
      if (widget.reducedMotion) {
        _controller.value = widget.visible ? 1.0 : 0.0;
      } else if (widget.visible) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        if (_controller.isDismissed && !widget.visible) {
          return const SizedBox.shrink();
        }
        final slideAnim = Tween<Offset>(
          begin: widget.beginOffset,
          end: Offset.zero,
        ).animate(
          CurvedAnimation(
            parent: _controller,
            curve: AppTokens.curveEmphasized,
            reverseCurve: Curves.easeInCubic,
          ),
        );
        final opacityAnim = CurvedAnimation(
          parent: _controller,
          curve: AppTokens.curveStandard,
        );
        return IgnorePointer(
          ignoring: !widget.visible,
          child: Stack(
            children: [
              Positioned.fill(
                child: FadeTransition(
                  opacity: opacityAnim,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onDismiss,
                    child: ColoredBox(
                      color: widget.backdropAlpha != null
                          ? AppTokens.scrimColor.withValues(
                              alpha: widget.backdropAlpha!,
                            )
                          : AppTokens.scrimColor,
                    ),
                  ),
                ),
              ),
              Align(
                alignment: widget.alignment,
                child: SlideTransition(
                  position: slideAnim,
                  child: widget.child,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Smoothly fades and slides a floating popover (such as graph filters).
/// Keeps child mounted during exit animation and unmounts once dismissed.
class AnimatedPopoverCard extends StatefulWidget {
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
  State<AnimatedPopoverCard> createState() => _AnimatedPopoverCardState();
}

class _AnimatedPopoverCardState extends State<AnimatedPopoverCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppTokens.duration(
        AppTokens.motionMicro,
        reducedMotion: widget.reducedMotion,
      ),
      value: widget.visible ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant AnimatedPopoverCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = AppTokens.duration(
      AppTokens.motionMicro,
      reducedMotion: widget.reducedMotion,
    );
    if (widget.visible != oldWidget.visible) {
      if (widget.reducedMotion) {
        _controller.value = widget.visible ? 1.0 : 0.0;
      } else if (widget.visible) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        if (_controller.isDismissed && !widget.visible) {
          return const SizedBox.shrink();
        }
        final curved = CurvedAnimation(
          parent: _controller,
          curve: AppTokens.curveStandard,
          reverseCurve: Curves.easeInCubic,
        );
        final offset = Tween<Offset>(
          begin: const Offset(0, -0.04),
          end: Offset.zero,
        ).animate(curved);
        return IgnorePointer(
          ignoring: !widget.visible,
          child: FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: offset,
              child: widget.child,
            ),
          ),
        );
      },
    );
  }
}
